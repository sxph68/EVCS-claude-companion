import Foundation

/// What happened to the registry when one event arrived.
public struct RegistryUpdate: Equatable, Sendable {
    public let sessionId: String
    public let spawned: Bool
    public let reactions: [Reaction]

    public init(sessionId: String, spawned: Bool, reactions: [Reaction]) {
        self.sessionId = sessionId
        self.spawned = spawned
        self.reactions = reactions
    }
}

/// All live sessions and the color each robot wears.
public struct SessionRegistry: Sendable {
    public static let palette = ["#5b8def", "#ef7a5b", "#4fbf8b", "#b07cf2", "#f2c14e", "#ef5b9a"]
    public static let neutralColor = "#c9ccd3"

    public private(set) var sessions: [String: SessionModel] = [:]
    public private(set) var colors: [String: String] = [:]
    private var createdCount = 0

    public init() {}

    public mutating func handle(_ e: HookEvent, now: Date) -> RegistryUpdate {
        let id = e.sessionId
        if var session = sessions[id] {
            let reactions = session.apply(e, now: now)
            sessions[id] = session
            return RegistryUpdate(sessionId: id, spawned: false, reactions: reactions)
        }
        // A session we never saw is ending (e.g. EVCS restarted mid-session): no robot just to wave goodbye.
        if e.hookEventName == "SessionEnd" {
            return RegistryUpdate(sessionId: id, spawned: false, reactions: [])
        }
        var session = SessionModel(id: id, project: e.projectName, now: now)
        var reactions: [Reaction] = []
        if e.hookEventName != "SessionStart" { reactions = session.apply(e, now: now) }
        sessions[id] = session
        colors[id] = nextColor()
        createdCount += 1
        return RegistryUpdate(sessionId: id, spawned: true, reactions: reactions)
    }

    public mutating func remove(_ id: String) {
        sessions[id] = nil
        colors[id] = nil
    }

    /// Ids of sessions with no event for `maxAge`. They are not removed here.
    public mutating func sweepStale(now: Date, maxAge: TimeInterval = 21600) -> [String] {
        sessions.values
            .filter { now.timeIntervalSince($0.lastEventAt) > maxAge }
            .map(\.id)
            .sorted()
    }

    /// Clears every needs-you and returns the ids that were cleared.
    public mutating func clearAllNeedsYou(now: Date) -> [String] {
        let ids = sessions.values.filter { $0.mood.isNeedsYou }.map(\.id).sorted()
        for id in ids { sessions[id]?.clearNeedsYou(now: now) }
        return ids
    }

    public mutating func clearNeedsYou(_ id: String, now: Date) {
        sessions[id]?.clearNeedsYou(now: now)
    }

    public mutating func tick(now: Date) {
        for id in sessions.keys { sessions[id]?.tick(now: now) }
    }

    /// The session that most recently started needing the user.
    public var firstNeedingYou: String? {
        sessions.values
            .filter { $0.mood.isNeedsYou }
            .max { ($0.moodSince, $1.id) < ($1.moodSince, $0.id) }?
            .id
    }

    private func nextColor() -> String {
        let held = Set(colors.values)
        return Self.palette.first { !held.contains($0) } ?? Self.palette[createdCount % Self.palette.count]
    }
}
