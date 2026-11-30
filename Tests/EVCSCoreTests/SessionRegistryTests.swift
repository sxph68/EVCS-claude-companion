import Foundation
import Testing
@testable import EVCSCore

@Suite struct SessionRegistryTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000)

    func ev(_ id: String, _ name: String = "SessionStart", tool: String? = nil) -> HookEvent {
        HookEvent(sessionId: id, cwd: "/p/\(id)", hookEventName: name, toolName: tool)
    }

    @Test func firstEventSpawns() {
        var r = SessionRegistry()
        let u1 = r.handle(ev("a", "UserPromptSubmit"), now: t0)
        #expect(u1 == RegistryUpdate(sessionId: "a", spawned: true, reactions: []))
        #expect(r.sessions["a"]?.mood == .working)
        #expect(r.sessions["a"]?.project == "a")
        let u2 = r.handle(ev("a", "Stop"), now: t0)
        #expect(u2 == RegistryUpdate(sessionId: "a", spawned: false, reactions: [.celebrate]))
    }

    @Test func colorsInOrder() {
        var r = SessionRegistry()
        for id in ["a", "b", "c"] { _ = r.handle(ev(id), now: t0) }
        #expect(r.colors["a"] == SessionRegistry.palette[0])
        #expect(r.colors["b"] == SessionRegistry.palette[1])
        #expect(r.colors["c"] == SessionRegistry.palette[2])
    }

    @Test func paletteIsTheSpecColors() {
        #expect(SessionRegistry.palette == ["#5b8def", "#ef7a5b", "#4fbf8b", "#b07cf2", "#f2c14e", "#ef5b9a"])
        #expect(SessionRegistry.neutralColor == "#c9ccd3")
    }

    @Test func removedColorIsReused() {
        var r = SessionRegistry()
        for id in ["a", "b", "c"] { _ = r.handle(ev(id), now: t0) }
        r.remove("b")
        #expect(r.sessions["b"] == nil)
        #expect(r.colors["b"] == nil)
        _ = r.handle(ev("d"), now: t0)
        #expect(r.colors["d"] == SessionRegistry.palette[1])
    }

    @Test func seventhSessionWraps() {
        var r = SessionRegistry()
        for id in ["a", "b", "c", "d", "e", "f", "g"] { _ = r.handle(ev(id), now: t0) }
        #expect(r.colors["g"] == SessionRegistry.palette[0])
    }

    @Test func leaveDoesNotRemove() {
        var r = SessionRegistry()
        _ = r.handle(ev("a"), now: t0)
        let u = r.handle(ev("a", "SessionEnd"), now: t0)
        #expect(u.reactions == [.leave])
        #expect(r.sessions["a"] != nil)
    }

    @Test func endOfUnknownSessionSpawnsNothing() {
        var r = SessionRegistry()
        let u = r.handle(ev("ghost", "SessionEnd"), now: t0)
        #expect(u == RegistryUpdate(sessionId: "ghost", spawned: false, reactions: []))
        #expect(r.sessions["ghost"] == nil)
        #expect(r.colors["ghost"] == nil)
        // The next new session still gets the first color.
        _ = r.handle(ev("a"), now: t0)
        #expect(r.colors["a"] == SessionRegistry.palette[0])
    }

    @Test func sweepReturnsOnlyStale() {
        var r = SessionRegistry()
        _ = r.handle(ev("old"), now: t0)
        _ = r.handle(ev("fresh"), now: t0.addingTimeInterval(120))
        let now = t0.addingTimeInterval(6 * 3600 + 60)  // old: 6h01m, fresh: 5h59m
        #expect(r.sweepStale(now: now) == ["old"])
        #expect(r.sessions["old"] != nil)
    }

    @Test func clearAllNeedsYouReturnsClearedIds() {
        var r = SessionRegistry()
        _ = r.handle(ev("a", "PermissionRequest", tool: "Bash"), now: t0)
        _ = r.handle(ev("b", "UserPromptSubmit"), now: t0)
        _ = r.handle(ev("c", "PreToolUse", tool: "AskUserQuestion"), now: t0)
        #expect(Set(r.clearAllNeedsYou(now: t0)) == ["a", "c"])
        #expect(r.sessions["a"]?.mood == .working)
        #expect(r.firstNeedingYou == nil)
    }

    @Test func clearOneNeedsYou() {
        var r = SessionRegistry()
        _ = r.handle(ev("a", "PermissionRequest", tool: "Bash"), now: t0)
        r.clearNeedsYou("a", now: t0)
        #expect(r.sessions["a"]?.mood == .working)
    }

    @Test func firstNeedingYouIsMostRecent() {
        var r = SessionRegistry()
        _ = r.handle(ev("a", "PermissionRequest", tool: "Bash"), now: t0)
        _ = r.handle(ev("b", "PermissionRequest", tool: "Bash"), now: t0.addingTimeInterval(5))
        _ = r.handle(ev("c", "UserPromptSubmit"), now: t0.addingTimeInterval(9))
        #expect(r.firstNeedingYou == "b")
    }

    @Test func tickSettlesAll() {
        var r = SessionRegistry()
        _ = r.handle(ev("a", "Stop"), now: t0)
        r.tick(now: t0.addingTimeInterval(3))
        #expect(r.sessions["a"]?.mood == .idle)
    }
}
