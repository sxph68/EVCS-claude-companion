import Foundation

/// Why a session is waiting on the user.
public enum NeedReason: Equatable, Sendable {
    case permission, question, plan, waiting

    public var bubble: String {
        switch self {
        case .permission: "✋ Need your OK!"
        case .question: "❓ Question for you!"
        case .plan: "📋 Plan ready!"
        case .waiting: "👀 Waiting on you"
        }
    }
}

/// What a robot is acting out right now.
public enum Mood: Equatable, Sendable {
    case idle, working, needsYou(NeedReason), done, smallFail, error

    public var isNeedsYou: Bool {
        if case .needsYou = self { return true }
        return false
    }

    /// Whether a robot the user sent home should come back: yes for new work or a real question,
    /// no for a finished session resting quietly.
    public var wakesSentHomeRobot: Bool {
        switch self {
        case .idle, .done, .needsYou(.waiting): false
        default: true
        }
    }

    /// Plain words for the status bubble.
    public var label: String {
        switch self {
        case .idle: "Idle"
        case .working: "Working"
        case .needsYou(let r):
            switch r {
            case .permission: "Needs your OK"
            case .question: "Has a question"
            case .plan: "Plan ready"
            case .waiting: "Waiting on you"
            }
        case .done: "Done"
        case .smallFail: "Hit a snag"
        case .error: "Error"
        }
    }
}

/// One-off animations triggered by an event.
public enum Reaction: Equatable, Sendable {
    case toolBubble(String), celebrate, flinch, collapse, leave
}

/// The live state of one Claude Code session.
public struct SessionModel: Equatable, Sendable {
    public let id: String
    public var project: String
    public private(set) var mood: Mood
    public private(set) var moodSince: Date
    public private(set) var lastEventAt: Date
    public private(set) var activity: String?
    public private(set) var activityEmoji: String?

    /// The tool whose permission/question raised the current needs-you, if any.
    private var raisedBy: String?
    /// True when the last event means "Claude finished and is resting" (Stop or an idle notification).
    private var lastWasRest = false

    public init(id: String, project: String, now: Date) {
        self.id = id
        self.project = project
        self.mood = .idle
        self.moodSince = now
        self.lastEventAt = now
    }

    public mutating func apply(_ e: HookEvent, now: Date) -> [Reaction] {
        lastEventAt = now
        if e.cwd?.isEmpty == false { project = e.projectName }
        let tool = e.toolName ?? ""
        var reactions: [Reaction] = []
        var rest = false

        switch e.hookEventName {
        case "SessionStart":
            set(.idle, now)
        case "UserPromptSubmit":
            set(.working, now)
        case "PreToolUse":
            switch tool {
            case "AskUserQuestion":
                raise(.question, by: tool, now)
            case "ExitPlanMode":
                raise(.plan, by: tool, now)
            default:
                if !mood.isNeedsYou || tool != raisedBy { set(.working, now) }
                activity = ToolActivity.detail(toolName: tool, input: e.toolInput)
                let emoji = ToolActivity.emoji(toolName: tool, input: e.toolInput)
                activityEmoji = emoji
                reactions = [.toolBubble(emoji)]
            }
        case "PermissionRequest":
            // Claude also asks "permission" to show a question or a plan; keep the friendlier reason.
            switch tool {
            case "AskUserQuestion": raise(.question, by: tool, now)
            case "ExitPlanMode": raise(.plan, by: tool, now)
            default: raise(.permission, by: e.toolName, now)
            }
        case "Notification":
            let message = e.message?.lowercased() ?? ""
            if e.notificationType == "permission_prompt" {
                // Upgrades a plain "waiting" to a permission ask, but never replaces a question or plan.
                if !mood.isNeedsYou || mood == .needsYou(.waiting) { raise(.permission, by: raisedBy, now) }
            } else if e.notificationType == "idle_prompt" || message.contains("waiting for your input") {
                rest = true
                if !mood.isNeedsYou { raise(.waiting, by: nil, now) }
            } else {
                rest = lastWasRest  // unrelated notification: keep what we knew
            }
        case "PostToolUse", "PermissionDenied":
            set(.working, now)
        case "PostToolUseFailure":
            set(.smallFail, now)
            reactions = [.flinch]
        case "Stop":
            rest = true
            set(.done, now)
            reactions = [.celebrate]
        case "StopFailure":
            set(.error, now)
            reactions = [.collapse]
        case "SessionEnd":
            reactions = [.leave]
        default:
            rest = lastWasRest
        }
        lastWasRest = rest
        return reactions
    }

    public mutating func clearNeedsYou(now: Date) {
        guard mood.isNeedsYou else { return }
        set(lastWasRest ? .idle : .working, now)
    }

    public mutating func tick(now: Date) {
        let age = now.timeIntervalSince(moodSince)
        switch mood {
        case .done where age >= 3: set(.idle, now)
        case .smallFail where age >= 1.5: set(.working, now)
        case .error where age >= 3: set(.idle, now)
        default: break
        }
    }

    private mutating func raise(_ reason: NeedReason, by tool: String?, _ now: Date) {
        raisedBy = tool
        set(.needsYou(reason), now)
    }

    /// Changes the mood. Leaving needs-you forgets which tool raised it.
    private mutating func set(_ m: Mood, _ now: Date) {
        if !m.isNeedsYou { raisedBy = nil }
        guard m != mood else { return }
        mood = m
        moodSince = now
    }
}
