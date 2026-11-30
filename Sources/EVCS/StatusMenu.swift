import AppKit
import EVCSCore

/// The menu bar item: a little robot head, a blinking ✋ when a session needs you, and the menu.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    struct Actions {
        var robotsVisible: () -> Bool
        var setRobotsVisible: (Bool) -> Void
        var hooksInstalled: () -> Bool
        var installHooks: () -> Void
        var removeHooks: () -> Void
        var sessionNeedingYou: () -> String?
        var goToSession: () -> Void
        var openAtLogin: () -> Bool
        var setOpenAtLogin: (Bool) -> Void
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let actions: Actions
    private var blinkOn = false

    init(actions: Actions) {
        self.actions = actions
        super.init()
        item.button?.image = Self.headIcon()
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "EVCS"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    /// Called twice a second: shows a blinking ✋ while any session needs you.
    func blinkTick() {
        let needs = actions.sessionNeedingYou() != nil
        blinkOn = needs ? !blinkOn : false
        let title = blinkOn ? "✋" : (needs ? "  " : "")
        if item.button?.title != title { item.button?.title = title }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if actions.sessionNeedingYou() != nil {
            menu.addItem(entry("Go to session needing you", #selector(goToSession)))
            menu.addItem(.separator())
        }
        menu.addItem(entry(actions.robotsVisible() ? "Hide robots" : "Show robots", #selector(toggleRobots)))
        menu.addItem(entry(actions.hooksInstalled() ? "Remove hooks" : "Install hooks", #selector(toggleHooks)))
        let login = entry("Open at Login", #selector(toggleLogin))
        login.state = actions.openAtLogin() ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(entry("Quit EVCS", #selector(quit), key: "q"))
    }

    private func entry(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func goToSession() { actions.goToSession() }
    @objc private func toggleRobots() { actions.setRobotsVisible(!actions.robotsVisible()) }
    @objc private func toggleHooks() {
        if actions.hooksInstalled() { actions.removeHooks() } else { actions.installHooks() }
    }
    @objc private func toggleLogin() { actions.setOpenAtLogin(!actions.openAtLogin()) }
    @objc private func quit() { NSApp.terminate(nil) }

    /// An 18 pt template image of the robot's head, drawn with the same voxels as the robots.
    static func headIcon() -> NSImage {
        let pose = RobotPose(face: .normal, eye: .eyeGlow, arms: .down, antennaTip: .white, body: .light)
        let voxels = VoxelRobot.build(pose).filter { $0.z >= 3 }
        let scale = 1.45
        let quads = VoxelPainter.quads(voxels, scale: scale)
        let xs = quads.flatMap { $0.points.map(\.x) }, ys = quads.flatMap { $0.points.map(\.y) }
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0, minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.translateBy(x: (size.width - (maxX - minX)) / 2 - minX, y: (size.height - (maxY - minY)) / 2 - minY)
            for q in quads {
                let isVisorHole = q.color == RGB.dark.shaded(1.1) || q.color == RGB.dark.shaded(0.78) || q.color == RGB.dark.shaded(0.97)
                ctx.beginPath()
                ctx.addLines(between: q.points)
                ctx.closePath()
                ctx.setBlendMode(isVisorHole ? .clear : .normal)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillPath()
            }
            // Put the eyes back on the visor.
            ctx.setBlendMode(.normal)
            for q in quads where q.color == RGB.eyeGlow.shaded(0.97) {
                ctx.beginPath()
                ctx.addLines(between: q.points)
                ctx.closePath()
                ctx.fillPath()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
