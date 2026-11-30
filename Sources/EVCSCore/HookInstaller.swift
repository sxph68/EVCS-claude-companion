import Foundation

public enum HookInstallerError: Error, Equatable {
    case notAJSONObject
}

/// Adds and removes the EVCS hooks in Claude Code's settings.json, leaving everything else alone.
public enum HookInstaller {
    public static let command = "curl -s -m 1 -X POST --data-binary @- http://127.0.0.1:47823/event >/dev/null 2>&1 || true"
    public static let events = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "PermissionRequest", "PermissionDenied", "Notification", "Stop", "StopFailure",
    ]
    private static let marker = "127.0.0.1:47823/event"

    public static func install(into settings: Data?) throws -> Data {
        var root = try parse(settings)
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var list = hooks[event] as? [Any] ?? []
            if !list.contains(where: isEVCSEntry) {
                list.append(["hooks": [["type": "command", "command": command, "timeout": 2] as [String: Any]]])
            }
            hooks[event] = list
        }
        root["hooks"] = hooks
        return try serialize(root)
    }

    public static func remove(from settings: Data) throws -> Data {
        var root = try parse(settings)
        guard var hooks = root["hooks"] as? [String: Any] else { return try serialize(root) }
        for (event, value) in hooks {
            guard let list = value as? [Any] else { continue }
            let kept = list.filter { !isEVCSEntry($0) }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        return try serialize(root)
    }

    public static func isInstalled(_ settings: Data?) -> Bool {
        guard let root = try? parse(settings), let hooks = root["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { ((hooks[$0] as? [Any]) ?? []).contains(where: isEVCSEntry) }
    }

    public static func installFile(at url: URL, now: Date) throws {
        try rewrite(url, now: now) { try install(into: $0) }
    }

    public static func removeFile(at url: URL, now: Date) throws {
        try rewrite(url, now: now) { data in
            guard let data else { return nil }
            return try remove(from: data)
        }
    }

    // MARK: - Helpers

    /// Computes the new contents first (so bad JSON throws before anything is touched),
    /// then backs up the old file and writes the new one atomically.
    private static func rewrite(_ link: URL, now: Date, _ transform: (Data?) throws -> Data?) throws {
        let fm = FileManager.default
        // Write through a symlinked settings.json (dotfiles setups) instead of replacing the link.
        let url = link.resolvingSymlinksInPath()
        let old = fm.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
        guard let new = try transform(old) else { return }
        if let old {
            try old.write(to: backupURL(for: url, now: now))
        } else {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try new.write(to: url, options: .atomic)
    }

    private static func backupURL(for url: URL, now: Date) -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let base = "\(url.lastPathComponent).evcs-backup-\(f.string(from: now))"
        let dir = url.deletingLastPathComponent()
        var candidate = dir.appendingPathComponent(base)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(n)")
            n += 1
        }
        return candidate
    }

    private static func isEVCSEntry(_ entry: Any) -> Bool {
        guard let hooks = (entry as? [String: Any])?["hooks"] as? [Any] else { return false }
        return hooks.contains { (($0 as? [String: Any])?["command"] as? String)?.contains(marker) == true }
    }

    private static func parse(_ data: Data?) throws -> [String: Any] {
        guard let data, !data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) else { return [:] }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HookInstallerError.notAJSONObject
        }
        return root
    }

    private static func serialize(_ root: [String: Any]) throws -> Data {
        var data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        data.append(0x0A)
        return data
    }
}
