import EVCSCore
import Foundation
import Network

enum EventServerError: Error {
    case portInUse
    case failed(String)
}

/// Listens on 127.0.0.1:47823 for hook events posted by curl.
final class EventServer: @unchecked Sendable {
    private let port: UInt16
    private let onEvent: @MainActor (HookEvent) -> Void
    private let queue = DispatchQueue(label: "evcs.server")
    private var listener: NWListener?

    init(port: UInt16 = 47823, onEvent: @escaping @MainActor (HookEvent) -> Void) {
        self.port = port
        self.onEvent = onEvent
    }

    /// Starts listening. Waits (up to 3 s) until the port is bound so "already running" can be reported.
    func start() throws {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = false
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        let listener = try NWListener(using: params)

        let ready = DispatchSemaphore(value: 0)
        let outcome = Outcome()
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                outcome.set(nil)
                ready.signal()
            case .failed(let error), .waiting(let error):
                if case .posix(let code) = error, code == .EADDRINUSE {
                    outcome.set(.portInUse)
                } else {
                    outcome.set(.failed("\(error)"))
                }
                listener.cancel()
                ready.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        listener.start(queue: queue)

        if ready.wait(timeout: .now() + 3) == .timedOut {
            listener.cancel()
            throw EventServerError.failed("listener did not start")
        }
        if let error = outcome.get() { throw error }
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Connections

    /// Per-connection state: one growing buffer (no copying per chunk) and whether 100 Continue was sent.
    private final class Pending: @unchecked Sendable {  // only touched on `queue`
        var buffer = Data()
        var sentContinue = false
    }

    private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        // Never hold a half-sent request forever.
        queue.asyncAfter(deadline: .now() + 10) { [weak conn] in conn?.cancel() }
        receive(conn, Pending())
    }

    private func receive(_ conn: NWConnection, _ state: Pending) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] chunk, _, isComplete, error in
            guard let self else { return }
            if let chunk { state.buffer.append(chunk) }
            switch HTTPRequestParser.parse(state.buffer) {
            case .incomplete, .needsContinue:
                if isComplete || error != nil {
                    conn.cancel()
                    return
                }
                // curl waits for this before sending bodies over 1 MB; without it the hook's 1 s limit runs out.
                if HTTPRequestParser.parse(state.buffer) == .needsContinue, !state.sentContinue {
                    state.sentContinue = true
                    conn.send(content: Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), completion: .idempotent)
                }
                self.receive(conn, state)
            case .invalid:
                self.reply(conn, "400 Bad Request")
            case .tooLarge:
                self.reply(conn, "413 Content Too Large")
            case .request(let method, let path, let body):
                state.buffer = Data()
                guard method == "POST", path == "/event" else {
                    self.reply(conn, "404 Not Found")
                    return
                }
                guard let event = try? HookEvent.decode(body) else {
                    self.reply(conn, "400 Bad Request")
                    return
                }
                let handler = self.onEvent
                DispatchQueue.main.async { MainActor.assumeIsolated { handler(event) } }
                self.reply(conn, "204 No Content")
            }
        }
    }

    private func reply(_ conn: NWConnection, _ status: String) {
        let text = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(text.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }
}

/// A thread-safe box for the listener's start result.
private final class Outcome: @unchecked Sendable {
    private let lock = NSLock()
    private var value: EventServerError?
    private var isSet = false

    func set(_ v: EventServerError?) {
        lock.lock(); defer { lock.unlock() }
        guard !isSet else { return }
        value = v
        isSet = true
    }

    func get() -> EventServerError? {
        lock.lock(); defer { lock.unlock() }
        return value
    }
}
