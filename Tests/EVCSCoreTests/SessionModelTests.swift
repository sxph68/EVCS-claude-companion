import Foundation
import Testing
@testable import EVCSCore

@Suite struct SessionModelTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func ev(_ name: String, tool: String? = nil, input: [String: JSONValue]? = nil,
            type: String? = nil, message: String? = nil) -> HookEvent {
        HookEvent(sessionId: "s", cwd: "/x/demo", hookEventName: name, toolName: tool,
                  toolInput: input, notificationType: type, message: message)
    }

    func model() -> SessionModel { SessionModel(id: "s", project: "demo", now: t0) }

    @Test func startsIdle() {
        let m = model()
        #expect(m.mood == .idle)
        #expect(m.moodSince == t0)
    }

    @Test func sessionStartIsIdleWithNoReactions() {
        var m = model()
        #expect(m.apply(ev("SessionStart"), now: t0).isEmpty)
        #expect(m.mood == .idle)
    }

    @Test func userPromptSubmitWorksAndClearsNeeds() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        _ = m.apply(ev("UserPromptSubmit"), now: t0)
        #expect(m.mood == .working)
    }

    @Test func askUserQuestionNeedsYou() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "AskUserQuestion"), now: t0)
        #expect(m.mood == .needsYou(.question))
    }

    @Test func exitPlanModeNeedsYou() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "ExitPlanMode"), now: t0)
        #expect(m.mood == .needsYou(.plan))
    }

    @Test func otherPreToolUseWorksAndBubbles() {
        var m = model()
        let r = m.apply(ev("PreToolUse", tool: "Bash", input: ["command": .string("ls -la")]), now: t0)
        #expect(m.mood == .working)
        #expect(m.activity == "ls -la")
        #expect(m.activityEmoji == "⚙️")
        #expect(r == [.toolBubble("⚙️")])
    }

    @Test func differentToolClearsNeedsYou() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "AskUserQuestion"), now: t0)
        _ = m.apply(ev("PreToolUse", tool: "Read", input: ["file_path": .string("/a/b.swift")]), now: t0)
        #expect(m.mood == .working)
    }

    @Test func permissionRequestNeedsYou() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        #expect(m.mood == .needsYou(.permission))
    }

    @Test func permissionPromptNotificationNeedsYou() {
        var m = model()
        _ = m.apply(ev("Notification", type: "permission_prompt", message: "Claude needs your permission"), now: t0)
        #expect(m.mood == .needsYou(.permission))
    }

    @Test func idlePromptNotificationIsWaiting() {
        var m = model()
        _ = m.apply(ev("Notification", type: "idle_prompt"), now: t0)
        #expect(m.mood == .needsYou(.waiting))
    }

    @Test func waitingMessageNotificationIsWaiting() {
        var m = model()
        _ = m.apply(ev("Notification", message: "Claude is Waiting for your input"), now: t0)
        #expect(m.mood == .needsYou(.waiting))
    }

    @Test func otherNotificationIgnored() {
        var m = model()
        _ = m.apply(ev("UserPromptSubmit"), now: t0)
        #expect(m.apply(ev("Notification", type: "auth_success", message: "ok"), now: t0).isEmpty)
        #expect(m.mood == .working)
    }

    @Test func postToolUseClearsAndWorks() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        _ = m.apply(ev("PostToolUse", tool: "Bash"), now: t0)
        #expect(m.mood == .working)
    }

    @Test func permissionDeniedClearsAndWorks() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        _ = m.apply(ev("PermissionDenied", tool: "Bash"), now: t0)
        #expect(m.mood == .working)
    }

    @Test func postToolUseFailureFlinches() {
        var m = model()
        let r = m.apply(ev("PostToolUseFailure", tool: "Bash"), now: t0)
        #expect(m.mood == .smallFail)
        #expect(r == [.flinch])
    }

    @Test func stopCelebrates() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        let r = m.apply(ev("Stop"), now: t0)
        #expect(m.mood == .done)
        #expect(r == [.celebrate])
    }

    @Test func stopFailureCollapses() {
        var m = model()
        let r = m.apply(ev("StopFailure"), now: t0)
        #expect(m.mood == .error)
        #expect(r == [.collapse])
    }

    @Test func sessionEndLeaves() {
        var m = model()
        #expect(m.apply(ev("SessionEnd"), now: t0) == [.leave])
    }

    @Test func unknownEventIgnored() {
        var m = model()
        _ = m.apply(ev("UserPromptSubmit"), now: t0)
        #expect(m.apply(ev("SomethingNew"), now: t0.addingTimeInterval(5)).isEmpty)
        #expect(m.mood == .working)
        #expect(m.moodSince == t0)
    }

    @Test func everyEventUpdatesLastEventAt() {
        var m = model()
        _ = m.apply(ev("SomethingNew"), now: t0.addingTimeInterval(9))
        #expect(m.lastEventAt == t0.addingTimeInterval(9))
    }

    @Test func moodSinceOnlyMovesOnChange() {
        var m = model()
        _ = m.apply(ev("UserPromptSubmit"), now: t0.addingTimeInterval(1))
        _ = m.apply(ev("PreToolUse", tool: "Bash"), now: t0.addingTimeInterval(2))
        #expect(m.moodSince == t0.addingTimeInterval(1))
    }

    @Test func approvedLongCommandClearsOnPostToolUse() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        _ = m.apply(ev("PreToolUse", tool: "Bash"), now: t0)
        #expect(m.mood == .needsYou(.permission))
        _ = m.apply(ev("PostToolUse", tool: "Bash"), now: t0)
        #expect(m.mood == .working)
    }

    @Test func clearAfterStopGoesIdle() {
        var m = model()
        _ = m.apply(ev("Stop"), now: t0)
        _ = m.apply(ev("Notification", type: "idle_prompt"), now: t0)
        #expect(m.mood == .needsYou(.waiting))
        m.clearNeedsYou(now: t0)
        #expect(m.mood == .idle)
    }

    @Test func clearAfterPermissionGoesWorking() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        m.clearNeedsYou(now: t0)
        #expect(m.mood == .working)
    }

    @Test func clearWhenNotNeedingDoesNothing() {
        var m = model()
        _ = m.apply(ev("Stop"), now: t0)
        m.clearNeedsYou(now: t0.addingTimeInterval(1))
        #expect(m.mood == .done)
    }

    @Test func tickSettlesDoneAfter3s() {
        var m = model()
        _ = m.apply(ev("Stop"), now: t0)
        m.tick(now: t0.addingTimeInterval(2.9))
        #expect(m.mood == .done)
        m.tick(now: t0.addingTimeInterval(3.0))
        #expect(m.mood == .idle)
    }

    @Test func tickSettlesSmallFailAfter1_5s() {
        var m = model()
        _ = m.apply(ev("PostToolUseFailure", tool: "Bash"), now: t0)
        m.tick(now: t0.addingTimeInterval(1.4))
        #expect(m.mood == .smallFail)
        m.tick(now: t0.addingTimeInterval(1.5))
        #expect(m.mood == .working)
    }

    @Test func tickSettlesErrorAfter3s() {
        var m = model()
        _ = m.apply(ev("StopFailure"), now: t0)
        m.tick(now: t0.addingTimeInterval(2.9))
        #expect(m.mood == .error)
        m.tick(now: t0.addingTimeInterval(3.0))
        #expect(m.mood == .idle)
    }

    @Test func idleNotificationDoesNotOverridePermission() {
        var m = model()
        _ = m.apply(ev("PermissionRequest", tool: "Bash"), now: t0)
        _ = m.apply(ev("Notification", type: "idle_prompt"), now: t0)
        #expect(m.mood == .needsYou(.permission))
    }

    @Test func questionPermissionRequestStaysQuestion() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "AskUserQuestion"), now: t0)
        _ = m.apply(ev("PermissionRequest", tool: "AskUserQuestion"), now: t0)
        #expect(m.mood == .needsYou(.question))
    }

    @Test func planPermissionRequestStaysPlan() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "ExitPlanMode"), now: t0)
        _ = m.apply(ev("PermissionRequest", tool: "ExitPlanMode"), now: t0)
        #expect(m.mood == .needsYou(.plan))
    }

    @Test func permissionNotificationKeepsQuestion() {
        var m = model()
        _ = m.apply(ev("PreToolUse", tool: "AskUserQuestion"), now: t0)
        _ = m.apply(ev("Notification", type: "permission_prompt", message: "Claude needs your permission"), now: t0)
        #expect(m.mood == .needsYou(.question))
    }

    @Test func sentHomeRobotWakesOnlyForRealActivity() {
        #expect(Mood.working.wakesSentHomeRobot)
        #expect(Mood.needsYou(.permission).wakesSentHomeRobot)
        #expect(Mood.needsYou(.question).wakesSentHomeRobot)
        #expect(Mood.needsYou(.plan).wakesSentHomeRobot)
        #expect(Mood.smallFail.wakesSentHomeRobot)
        #expect(Mood.error.wakesSentHomeRobot)
        #expect(!Mood.idle.wakesSentHomeRobot)
        #expect(!Mood.done.wakesSentHomeRobot)
        #expect(!Mood.needsYou(.waiting).wakesSentHomeRobot)
    }

    @Test func bubblesMatchCopy() {
        #expect(NeedReason.permission.bubble == "✋ Need your OK!")
        #expect(NeedReason.question.bubble == "❓ Question for you!")
        #expect(NeedReason.plan.bubble == "📋 Plan ready!")
        #expect(NeedReason.waiting.bubble == "👀 Waiting on you")
    }
}
