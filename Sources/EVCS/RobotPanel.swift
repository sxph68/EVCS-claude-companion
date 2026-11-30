import AppKit

/// A transparent, borderless panel that floats above everything and never takes focus.
final class RobotPanel: NSPanel {
    static let size = NSSize(width: 260, height: 240)
    /// Where the feet sit, in the view's flipped coordinates.
    static let feet = NSPoint(x: 130, y: 206)

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovable = false
        ignoresMouseEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Moves the panel so the robot's feet land on `feet` (global AppKit coordinates, y up).
    func place(feet: CGPoint) {
        let origin = NSPoint(x: (feet.x - Self.feet.x).rounded(),
                             y: (feet.y - (Self.size.height - Self.feet.y)).rounded())
        if frame.origin != origin { setFrameOrigin(origin) }
    }
}
