import AppKit
import EVCSCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var server: EventServer?
    private var registry = SessionRegistry()
    /// Robots by session id. The neutral robot (no sessions) is kept separately.
    private var robots: [String: RobotController] = [:]
    private var neutral: RobotController?
    private var leaving: Set<String> = []
    private var menu: StatusMenu?
    private var frameTimer: Timer?
    private var sweepTimer: Timer?
    private var blinkTimer: Timer?
    private var lastStep = Date()
    private var robotsVisible = true
    private let bleeper = BleepPlayer()

    private let settingsURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/settings.json")
    private let claudeBundleId = Bundle(url: URL(fileURLWithPath: "/Applications/Claude.app"))?.bundleIdentifier
        ?? "com.anthropic.claudefordesktop"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let server = EventServer { [weak self] event in self?.handle(event) }
        do {
            try server.start()
        } catch EventServerError.portInUse {
            alert("EVCS is already running", "Look for the little robot head in your menu bar.")
            NSApp.terminate(nil)
            return
        } catch {
            alert("EVCS couldn't start", "It could not listen for Claude events: \(error)")
            NSApp.terminate(nil)
            return
        }
        self.server = server

        menu = StatusMenu(actions: .init(
            robotsVisible: { [unowned self] in robotsVisible },
            setRobotsVisible: { [unowned self] in setRobotsVisible($0) },
            hooksInstalled: { [unowned self] in hooksInstalled() },
            installHooks: { [unowned self] in installHooks() },
            removeHooks: { [unowned self] in removeHooks() },
            sessionNeedingYou: { [unowned self] in registry.firstNeedingYou },
            goToSession: { [unowned self] in
                if let id = registry.firstNeedingYou { jump(to: id) }
            },
            openAtLogin: { LoginItem.isEnabled },
            setOpenAtLogin: { [unowned self] on in
                do { try LoginItem.set(on) } catch {
                    alert("Couldn't change Open at Login", "\(error.localizedDescription)\n\nYou can also set it in System Settings → General → Login Items.")
                }
            }))
        LoginItem.applyPreference()

        spawnNeutral(dropIn: true)
        startFrameTimer()
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sweepStale() }
        }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.menu?.blinkTick() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleId = app?.bundleIdentifier
            MainActor.assumeIsolated { self?.appActivated(bundleId) }
        }

        if !hooksInstalled() { askToInstallHooks() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        server?.stop()
    }

    // MARK: - Events

    private func handle(_ e: HookEvent) {
        EventLog.append(e)
        let now = Date()
        let before = registry.sessions[e.sessionId]?.mood
        let update = registry.handle(e, now: now)
        let id = update.sessionId
        if let mood = registry.sessions[id]?.mood, let bleep = Bleep.forChange(from: before, to: mood) {
            bleeper.play(bleep)
        }
        let ending = update.reactions.contains(.leave)
        if update.spawned {
            spawn(id)
        } else if robots[id] == nil, !ending, let mood = registry.sessions[id]?.mood, mood.wakesSentHomeRobot {
            spawn(id)  // a robot that was sent home comes back when its session gets busy again
        }
        guard let robot = robots[id] else {
            if ending { leave(id) }
            return
        }
        robot.update(session: registry.sessions[id])
        for r in update.reactions {
            if r == .leave { leave(id) } else { robot.react(r) }
        }
    }

    private func spawn(_ id: String) {
        let color = RGB(hex: registry.colors[id] ?? SessionRegistry.palette[0])
        if let n = neutral {
            // The idle robot becomes this session's robot.
            neutral = nil
            n.sessionId = id
            n.body = color
            attach(n, id)
            return
        }
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let x = screen.minX + screen.width / 3 + CGFloat(robots.count) * 120
        let r = RobotController(sessionId: id, body: color, startX: x, dropIn: true)
        r.setVisible(robotsVisible)
        attach(r, id)
    }

    private func attach(_ r: RobotController, _ id: String) {
        r.onClick = { [weak self] in self?.robotClicked(id) }
        r.onSendHome = { [weak self] in self?.sendHome(id) }
        robots[id] = r
        r.update(session: registry.sessions[id])
    }

    /// Right-click → Send home: the robot waves and walks off, but its session is remembered.
    private func sendHome(_ id: String) {
        guard let robot = robots[id], !leaving.contains(id) else { return }
        leaving.insert(id)
        let finish = { [weak self] in
            guard let self else { return }
            self.leaving.remove(id)
            if self.robots[id] === robot { self.robots[id] = nil }
            robot.close()
            if self.robots.isEmpty && self.neutral == nil { self.spawnNeutral(dropIn: true) }
        }
        if robotsVisible { robot.beginLeaving(completion: finish) } else { finish() }
    }

    private func spawnNeutral(dropIn: Bool) {
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let r = RobotController(sessionId: nil, body: RGB(hex: SessionRegistry.neutralColor),
                                startX: screen.minX + screen.width / 3, dropIn: dropIn)
        r.update(session: nil)
        r.onSendHome = { [weak self] in self?.setRobotsVisible(false) }
        r.setVisible(robotsVisible)
        neutral = r
    }

    private func leave(_ id: String) {
        guard let robot = robots[id] else {
            if !leaving.contains(id) { registry.remove(id) }  // already sent home: just forget the session
            return
        }
        guard !leaving.contains(id) else { return }
        leaving.insert(id)
        let finish = { [weak self] in
            guard let self else { return }
            self.leaving.remove(id)
            self.registry.remove(id)
            self.robots[id] = nil
            robot.close()
            if self.robots.isEmpty && self.neutral == nil { self.spawnNeutral(dropIn: true) }
        }
        if robotsVisible { robot.beginLeaving(completion: finish) } else { finish() }
    }

    private func sweepStale() {
        for id in registry.sweepStale(now: Date()) { leave(id) }
    }

    // MARK: - Needs you

    private func robotClicked(_ id: String) {
        jump(to: id)
    }

    private func jump(to id: String) {
        registry.clearNeedsYou(id, now: Date())
        robots[id]?.update(session: registry.sessions[id])
        SessionJumper.jump(to: id)
    }

    private func appActivated(_ bundleId: String?) {
        guard bundleId == claudeBundleId else { return }
        for id in registry.clearAllNeedsYou(now: Date()) {
            robots[id]?.update(session: registry.sessions[id])
        }
    }

    // MARK: - Animation

    private func startFrameTimer() {
        frameTimer?.invalidate()
        lastStep = Date()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepAll() }
        }
        RunLoop.main.add(timer, forMode: .common)  // keep animating while a menu is open
        frameTimer = timer
    }

    private func stepAll() {
        let now = Date()
        let dt = min(0.1, now.timeIntervalSince(lastStep))
        lastStep = now
        registry.tick(now: now)
        let screens = NSScreen.screens.map(\.visibleFrame)
        for (id, robot) in robots {
            robot.update(session: registry.sessions[id])
            robot.step(dt: dt, now: now, screens: screens)
        }
        neutral?.step(dt: dt, now: now, screens: screens)
    }

    private func setRobotsVisible(_ visible: Bool) {
        robotsVisible = visible
        robots.values.forEach { $0.setVisible(visible) }
        neutral?.setVisible(visible)
        if visible {
            startFrameTimer()
        } else {
            frameTimer?.invalidate()
            frameTimer = nil
            // Robots that were walking off finish leaving right away.
            for id in leaving { robots[id]?.beginLeavingNow() }
        }
    }

    // MARK: - Hooks

    private func hooksInstalled() -> Bool {
        HookInstaller.isInstalled(try? Data(contentsOf: settingsURL))
    }

    private func askToInstallHooks() {
        let a = NSAlert()
        a.messageText = "Install Claude hooks?"
        a.informativeText = "EVCS needs small hooks in Claude Code's settings (~/.claude/settings.json) so your robots know what each session is doing. Your other settings stay as they are, and a backup is saved first."
        a.addButton(withTitle: "Install")
        a.addButton(withTitle: "Not now")
        NSApp.activate()
        if a.runModal() == .alertFirstButtonReturn { installHooks() }
    }

    private func installHooks() {
        do {
            try HookInstaller.installFile(at: settingsURL, now: Date())
            alert("Hooks installed", "New Claude Code sessions will now get a robot. Sessions that were already open pick it up after a restart.")
        } catch {
            alert("Couldn't install hooks", "~/.claude/settings.json could not be read as JSON, so nothing was changed.\n\n\(error)")
        }
    }

    private func removeHooks() {
        do {
            try HookInstaller.removeFile(at: settingsURL, now: Date())
        } catch {
            alert("Couldn't remove hooks", "~/.claude/settings.json could not be read as JSON, so nothing was changed.\n\n\(error)")
        }
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate()
        a.runModal()
    }
}
