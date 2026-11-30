import Foundation

/// Any JSON value. Used for the free-form `tool_input` of a hook event.
public enum JSONValue: Decodable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? c.decode(Double.self) {
            self = .number(n)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([JSONValue].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: JSONValue].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON value")
        }
    }

    /// The string, if this value is a string.
    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
}

/// One Claude Code hook call, as posted raw by the hook command.
public struct HookEvent: Decodable, Equatable, Sendable {
    public let sessionId: String
    public let cwd: String?
    public let hookEventName: String
    public let toolName: String?
    public let toolInput: [String: JSONValue]?
    public let notificationType: String?
    public let message: String?

    /// The project folder's name, or "Claude" when the event has no folder.
    public var projectName: String {
        guard let cwd, !cwd.isEmpty else { return "Claude" }
        let name = URL(fileURLWithPath: cwd).lastPathComponent
        return name.isEmpty || name == "/" ? "Claude" : name
    }

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case cwd
        case hookEventName = "hook_event_name"
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case notificationType = "notification_type"
        case message
    }

    public init(
        sessionId: String,
        cwd: String? = nil,
        hookEventName: String,
        toolName: String? = nil,
        toolInput: [String: JSONValue]? = nil,
        notificationType: String? = nil,
        message: String? = nil
    ) {
        self.sessionId = sessionId
        self.cwd = cwd
        self.hookEventName = hookEventName
        self.toolName = toolName
        self.toolInput = toolInput
        self.notificationType = notificationType
        self.message = message
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try c.decode(String.self, forKey: .sessionId)
        cwd = try c.decodeIfPresent(String.self, forKey: .cwd)
        hookEventName = try c.decode(String.self, forKey: .hookEventName)
        toolName = try c.decodeIfPresent(String.self, forKey: .toolName)
        // A tool_input that is not an object (unusual) is treated as absent rather than failing the event.
        toolInput = (try? c.decodeIfPresent([String: JSONValue].self, forKey: .toolInput)) ?? nil
        notificationType = try c.decodeIfPresent(String.self, forKey: .notificationType)
        message = try c.decodeIfPresent(String.self, forKey: .message)
    }

    public static func decode(_ data: Data) throws -> HookEvent {
        try JSONDecoder().decode(HookEvent.self, from: data)
    }
}
