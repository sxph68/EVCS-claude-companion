import Foundation

/// Turns a tool call into the emoji and short text a robot shows while working.
public enum ToolActivity {
    private static let testPattern = try! NSRegularExpression(
        pattern: #"(?i)\b(test|tests|pytest|jest|vitest|xctest|rspec)\b"#)

    public static func emoji(toolName: String, input: [String: JSONValue]?) -> String {
        switch toolName {
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
            return "✏️"
        case "Read", "Grep", "Glob", "LS":
            return "🔍"
        case "Bash":
            return isTestCommand(input?["command"]?.stringValue ?? "") ? "🧪" : "⚙️"
        case "WebFetch", "WebSearch":
            return "🌐"
        case "Task", "Agent":
            return "🤖"
        default:
            return "🧠"
        }
    }

    public static func detail(toolName: String, input: [String: JSONValue]?) -> String {
        func field(_ key: String) -> String? {
            guard let s = input?[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !s.isEmpty else { return nil }
            return s
        }
        let text: String?
        switch toolName {
        case "Edit", "Write", "MultiEdit", "Read":
            text = field("file_path").map { URL(fileURLWithPath: $0).lastPathComponent }
        case "NotebookEdit":
            text = (field("notebook_path") ?? field("file_path")).map { URL(fileURLWithPath: $0).lastPathComponent }
        case "Bash":
            text = field("command")
        case "Grep", "Glob":
            text = field("pattern")
        case "LS":
            text = field("path").map { URL(fileURLWithPath: $0).lastPathComponent }
        case "WebFetch":
            text = field("url").flatMap { URL(string: $0)?.host() ?? $0 }
        case "WebSearch":
            text = field("query")
        case "Task", "Agent":
            text = field("description")
        default:
            text = nil
        }
        return truncate(text ?? toolName)
    }

    private static func isTestCommand(_ cmd: String) -> Bool {
        testPattern.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)) != nil
    }

    private static func truncate(_ s: String, to limit: Int = 40) -> String {
        let oneLine = s.replacingOccurrences(of: "\n", with: " ")
        return oneLine.count > limit ? String(oneLine.prefix(limit)) + "…" : oneLine
    }
}
