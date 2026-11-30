import AppKit
import EVCSCore

/// One robot on screen: moves it, animates it, and turns mouse input into clicks and drags.
@MainActor
final class RobotController {
    /// The session this robot belongs to. `nil` is the neutral "no sessions" robot.
    var sessionId: String?
    var body: RGB
    var onClick: (() -> Void)?
    /// Right-click → "Send home". For the neutral robot this hides the robots instead.
    var onSendHome: (() -> Void)?

    private let panel = RobotPanel()
    private let view = RobotView(frame: NSRect(origin: .zero, size: RobotPanel.size))
    private var session: SessionModel?

    private enum Motion {
        case walking
        case falling(velocity: Double)
        case landing(start: Date)
        case dragging(offset: CGPoint)
        case leaving(direction: Double, exitX: CGFloat, completion: () -> Void)
    }

    private var motion: Motion
    /// Feet position in global AppKit coordinates (y up).
    private var feet: CGPoint
    private var direction: Double = Bool.random() ? 1 : -1
    private var nextTurn: Date
    private let born = Date()
    private let phase = Double.random(in: 0..<10)
    private var tracker = PointerTracker()
    private var toolBubble: (text: String, until: Date)?
    private var statusUntil: Date?
    private var visible = true
    private var lastFrame: RobotFrame?
    private var quadCache: [RobotPose: [Quad]] = [:]
    private var pathCache: [RobotPose: CGPath] = [:]
    private var spriteCache: [RobotPose: CGImage] = [:]
    private var spriteScale: CGFloat = 0

    init(sessionId: String?, body: RGB, startX: CGFloat, dropIn: Bool) {
        self.sessionId = sessionId
        self.body = body
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let x = min(max(startX, screen.minX + Floor.edgeMargin), screen.maxX - Floor.edgeMargin)
        feet = CGPoint(x: x, y: dropIn ? screen.maxY - 40 : screen.minY)
        motion = dropIn ? .falling(velocity: 0) : .walking
        nextTurn = Date().addingTimeInterval(.random(in: 4...12))

        panel.contentView = view
        view.onMouseDown = { [weak self] e in self?.mouseDown(e) }
        view.onMouseDragged = { [weak self] e in self?.mouseDragged(e) }
        view.onMouseUp = { [weak self] e in self?.mouseUp(e) }
        view.onRightClick = { [weak self] e in self?.showMenu(e) }
        panel.place(feet: feet)
        panel.orderFrontRegardless()
    }

    func update(session: SessionModel?) {
        self.session = session
    }

    func react(_ r: Reaction) {
        switch r {
        case .toolBubble(let e):
            if session?.mood == .working {
                toolBubble = ("\(e)  on it!", Date().addingTimeInterval(2))
            }
        case .celebrate, .flinch, .collapse:
            // The mood drives these animations; just get the status bubble out of the way.
            statusUntil = nil
            toolBubble = nil
        case .leave:
            break  // The app calls beginLeaving so it can remove the session afterwards.
        }
    }

    func beginLeaving(completion: @escaping () -> Void) {
        if case .leaving = motion { return }
        statusUntil = nil
        let screens = NSScreen.screens.map(\.visibleFrame)
        let screen = currentScreen()
        let dir = Floor.exitDirection(feet: feet, screens: screens)
        // Walk until the whole robot is past that edge of the screen it started on.
        let exitX = dir < 0 ? screen.minX - 70 : screen.maxX + 70
        if case .dragging = motion { panel.ignoresMouseEvents = true }
        motion = .leaving(direction: dir, exitX: exitX, completion: completion)
    }

    /// Skips the walk-off animation of a robot that is already leaving.
    func beginLeavingNow() {
        guard case .leaving(_, _, let completion) = motion else { return }
        motion = .walking
        completion()
    }

    func setVisible(_ v: Bool) {
        visible = v
        if v { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    func close() {
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: - Animation step

    func step(dt: Double, now: Date, screens: [CGRect]) {
        guard visible else { return }
        let t = now.timeIntervalSince(born) + phase
        if let until = statusUntil, now >= until { statusUntil = nil }
        if let tb = toolBubble, now >= tb.until || session?.mood != .working { toolBubble = nil }

        var frame: RobotFrame
        var onFloor = true
        switch motion {
        case .dragging:
            frame = Choreography.dragFrame(t: t, body: body)
            onFloor = false

        case .falling(let velocity):
            let floorPoint = Floor.clamp(feet: feet, screens: screens)
            let v = velocity + 2400 * dt
            feet.y -= v * dt
            feet.x = floorPoint.x
            if feet.y <= floorPoint.y {
                feet.y = floorPoint.y
                motion = .landing(start: now)
            } else {
                motion = .falling(velocity: v)
            }
            frame = Choreography.dragFrame(t: t, body: body)
            onFloor = false

        case .landing(let start):
            let progress = now.timeIntervalSince(start) / 0.25
            frame = Choreography.landFrame(progress: progress, body: body)
            if progress >= 1 { motion = .walking }

        case .leaving(let dir, let exitX, let completion):
            frame = Choreography.leaveFrame(t: t, body: body)
            feet.x += frame.walkSpeed * dt * dir
            // A robot told to leave mid-air (falling or dragged) drops to the floor as it walks off.
            let floorY = Floor.clamp(feet: feet, screens: screens).y
            if feet.y > floorY { feet.y = max(floorY, feet.y - 1800 * dt) }
            if dir < 0 ? feet.x <= exitX : feet.x >= exitX {
                panel.place(feet: feet)
                motion = .walking
                completion()
                return
            }

        case .walking:
            let mood = session?.mood ?? .idle
            let age = session.map { now.timeIntervalSince($0.moodSince) } ?? t
            frame = Choreography.frame(mood: mood, t: t, moodAge: age, body: body)
            if toolBubble != nil, mood == .working { frame.bubble = toolBubble?.text }
            walk(speed: frame.walkSpeed, dt: dt, now: now, screens: screens)
        }

        // Review Focus 4: never leave a robot stranded off-screen.
        if case .leaving = motion {} else if case .dragging = motion {} else {
            if Floor.screen(containing: feet, in: screens) == nil {
                let snapped = Floor.clamp(feet: feet, screens: screens)
                if case .walking = motion { feet = snapped } else { feet.x = snapped.x }
            }
        }

        render(frame, onFloor: onFloor, now: now)
        updateClickThrough()
    }

    private func walk(speed: Double, dt: Double, now: Date, screens: [CGRect]) {
        guard speed > 0 else { return }
        let screen = Floor.screen(containing: feet, in: screens) ?? currentScreen()
        let lo = screen.minX + Floor.edgeMargin, hi = screen.maxX - Floor.edgeMargin
        if now >= nextTurn {
            direction = -direction
            nextTurn = now.addingTimeInterval(.random(in: 4...12))
        }
        feet.x += speed * dt * direction
        if feet.x <= lo { feet.x = lo; direction = 1 }
        if feet.x >= hi { feet.x = hi; direction = -1 }
        feet.y = screen.minY
    }

    private func currentScreen() -> CGRect {
        let screens = NSScreen.screens.map(\.visibleFrame)
        return Floor.screen(containing: CGPoint(x: feet.x, y: max(feet.y, 1)), in: screens)
            ?? screens.min { abs($0.midX - feet.x) < abs($1.midX - feet.x) }
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func render(_ frame: RobotFrame, onFloor: Bool, now: Date) {
        lastFrame = frame
        view.frameData = frame
        view.sprite = sprite(for: frame.pose)
        view.onFloor = onFloor
        view.status = statusUntil != nil ? statusInfo(now: now) : nil
        view.apply(pixelScale: panel.backingScaleFactor)
        panel.place(feet: feet)
    }

    private func quads(for pose: RobotPose) -> [Quad] {
        if let q = quadCache[pose] { return q }
        let q = VoxelPainter.quads(VoxelRobot.build(pose), scale: 8)
        quadCache[pose] = q
        return q
    }

    private func sprite(for pose: RobotPose) -> CGImage? {
        let scale = panel.backingScaleFactor
        if scale != spriteScale {  // moved to a screen with a different pixel density
            spriteCache.removeAll()
            spriteScale = scale
        }
        if let img = spriteCache[pose] { return img }
        guard let img = RobotView.render(quads(for: pose), pixelScale: scale) else { return nil }
        spriteCache[pose] = img
        return img
    }

    private func hitPath(for pose: RobotPose) -> CGPath {
        if let p = pathCache[pose] { return p }
        let path = CGMutablePath()
        for q in quads(for: pose) { path.addLines(between: q.points); path.closeSubpath() }
        pathCache[pose] = path
        return path
    }

    private func statusInfo(now: Date) -> StatusInfo {
        guard let s = session else {
            return StatusInfo(project: "EVCS", state: "No Claude sessions yet",
                              activity: "Start one in Claude's Code tab", since: "I'll be here 💤")
        }
        let activity = s.activity.map { "\(s.activityEmoji ?? "🧠") \($0)" } ?? "Nothing yet"
        return StatusInfo(project: s.project, state: s.mood.label, activity: activity,
                          since: "for \(Self.duration(now.timeIntervalSince(s.moodSince)))")
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }

    // MARK: - Mouse

    /// Lets clicks fall through to the window behind unless the pointer is on the robot's pixels.
    private func updateClickThrough() {
        if case .dragging = motion { return }
        if case .leaving = motion { panel.ignoresMouseEvents = true; return }
        panel.ignoresMouseEvents = !isPointerOnRobot()
    }

    private func isPointerOnRobot() -> Bool {
        guard let f = lastFrame else { return false }
        let global = NSEvent.mouseLocation
        let origin = panel.frame.origin
        let p = CGPoint(x: global.x - origin.x, y: RobotPanel.size.height - (global.y - origin.y))  // flipped view coords
        if let info = view.status, RobotView.statusRect(info, f).insetBy(dx: -2, dy: -2).contains(p) { return true }
        let local = p.applying(RobotView.transform(f).inverted())
        return hitPath(for: f.pose).contains(local, using: .winding)
    }

    private func mouseDown(_ e: NSEvent) {
        let m = NSEvent.mouseLocation
        tracker.down(at: m)
        dragOffset = CGPoint(x: m.x - feet.x, y: m.y - feet.y)
    }

    private var dragOffset = CGPoint.zero

    private func mouseDragged(_ e: NSEvent) {
        if case .leaving = motion { return }
        let m = NSEvent.mouseLocation
        tracker.moved(to: m)
        guard tracker.isDragging else { return }
        if case .dragging = motion {} else {
            motion = .dragging(offset: dragOffset)
            statusUntil = nil
        }
        feet = CGPoint(x: m.x - dragOffset.x, y: m.y - dragOffset.y)
        panel.place(feet: feet)
    }

    private func showMenu(_ e: NSEvent) {
        if case .leaving = motion { return }
        if case .dragging = motion { return }
        let menu = NSMenu()
        let item = NSMenuItem(title: sessionId == nil ? "Hide robots" : "Send home 👋",
                              action: #selector(MenuTarget.fire), keyEquivalent: "")
        let target = MenuTarget { [weak self] in self?.onSendHome?() }
        item.target = target
        item.representedObject = target  // keep the target alive while the menu is open
        menu.addItem(item)
        NSMenu.popUpContextMenu(menu, with: e, for: view)
    }

    private func mouseUp(_ e: NSEvent) {
        let gesture = tracker.up(at: NSEvent.mouseLocation)
        if case .leaving = motion { return }
        switch gesture {
        case .dragEnd:
            motion = .falling(velocity: 0)
        case .click:
            if session?.mood.isNeedsYou == true {
                onClick?()
            } else if statusUntil != nil {
                statusUntil = nil
            } else {
                statusUntil = Date().addingTimeInterval(6)
            }
        }
    }
}

/// Bridges an NSMenuItem action to a closure.
private final class MenuTarget: NSObject {
    private let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func fire() { action() }
}
