import AppKit

/// Brings the user to a Claude session that needs them.
enum SessionJumper {
    enum Mode { case direct, needsInputList }

    /// `.direct` opens the exact session; `.needsInputList` opens Claude's "waiting for you" list.
    static let mode: Mode = .direct

    static let needsInputURL = URL(string: "claude://code/needs-input")!

    static func jump(to sessionId: String) {
        switch mode {
        case .direct:
            var c = URLComponents()
            c.scheme = "claude"
            c.host = "code"
            c.path = "/continue"
            c.queryItems = [URLQueryItem(name: "session", value: sessionId)]
            if let url = c.url, NSWorkspace.shared.open(url) { return }
            NSWorkspace.shared.open(needsInputURL)
        case .needsInputList:
            NSWorkspace.shared.open(needsInputURL)
        }
    }
}
