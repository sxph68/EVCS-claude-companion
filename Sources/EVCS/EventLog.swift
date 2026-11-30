import EVCSCore
import Foundation

/// A small plain-text record of every hook event, for troubleshooting.
enum EventLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/EVCS/events.log")
    static let maxSize = 1_000_000

    static func append(_ e: HookEvent, now: Date = Date()) {
        let line = "\(now.ISO8601Format()) \(e.hookEventName) \(e.sessionId) \(e.toolName ?? "-")\n"
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxSize {
            try? Data().write(to: url)
        }
        if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(line.utf8))
    }
}
