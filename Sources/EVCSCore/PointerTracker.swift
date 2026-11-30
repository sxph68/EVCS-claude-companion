import CoreGraphics

public enum Gesture: Equatable {
    case click, dragEnd
}

/// Tells a click from a drag: moving at least `threshold` points turns a press into a drag.
public struct PointerTracker {
    private let threshold: Double
    private var start: CGPoint?
    public private(set) var isDragging = false

    public init(threshold: Double = 4) {
        self.threshold = threshold
    }

    public mutating func down(at p: CGPoint) {
        start = p
        isDragging = false
    }

    public mutating func moved(to p: CGPoint) {
        guard let start, !isDragging else { return }
        if hypot(p.x - start.x, p.y - start.y) >= threshold { isDragging = true }
    }

    public mutating func up(at p: CGPoint) -> Gesture {
        moved(to: p)
        let result: Gesture = isDragging ? .dragEnd : .click
        start = nil
        isDragging = false
        return result
    }
}
