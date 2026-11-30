import AppKit
import EVCSCore

// Temporary (Task 9 visual check): five robots, one per mood.
@MainActor
final class Demo {
    var controllers: [RobotController] = []
    var sessions: [SessionModel] = []
    var timer: Timer?
    var last = Date()
    var tick = 0

    func start() {
        let now = Date()
        let screen = NSScreen.main!.visibleFrame
        let specs: [(String, [String])] = [
            ("#5b8def", ["UserPromptSubmit"]),
            ("#ef7a5b", ["PermissionRequest"]),
            ("#4fbf8b", ["Stop"]),
            ("#b07cf2", ["StopFailure"]),
            ("#f2c14e", ["SessionStart"]),
        ]
        for (i, (color, events)) in specs.enumerated() {
            var s = SessionModel(id: "demo\(i)", project: "demo-\(i)", now: now)
            for e in events { _ = s.apply(HookEvent(sessionId: s.id, cwd: "/x/demo-\(i)", hookEventName: e, toolName: "Bash"), now: now) }
            sessions.append(s)
            let c = RobotController(sessionId: s.id, body: RGB(hex: color),
                                    startX: screen.minX + screen.width * 0.15 + CGFloat(i) * 220, dropIn: true)
            c.update(session: s)
            c.onClick = { print("needs-you robot clicked: \(s.id)") }
            controllers.append(c)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            MainActor.assumeIsolated { self.step() }
        }
    }

    func step() {
        let now = Date()
        let dt = min(0.1, now.timeIntervalSince(last))
        last = now
        tick += 1
        if tick % 120 == 0 { replay(2, ["UserPromptSubmit", "Stop"], now) }
        if tick % 120 == 60 { replay(3, ["UserPromptSubmit", "StopFailure"], now) }
        if tick % 60 == 0 {
            let r = sessions[0].apply(HookEvent(sessionId: "demo0", hookEventName: "PreToolUse", toolName: ["Bash", "Edit", "Grep"][tick / 60 % 3]), now: now)
            controllers[0].update(session: sessions[0])
            r.forEach(controllers[0].react)
        }
        let screens = NSScreen.screens.map(\.visibleFrame)
        for c in controllers { c.step(dt: dt, now: now, screens: screens) }
    }

    func replay(_ i: Int, _ events: [String], _ now: Date) {
        for e in events { _ = sessions[i].apply(HookEvent(sessionId: sessions[i].id, hookEventName: e), now: now) }
        controllers[i].update(session: sessions[i])
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let demo = MainActor.assumeIsolated { Demo() }
MainActor.assumeIsolated { demo.start() }
app.run()
