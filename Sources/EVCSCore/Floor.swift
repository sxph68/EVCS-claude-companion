import CoreGraphics

/// Where the "floor" is. Screens are visible frames in AppKit global coordinates (y up).
public enum Floor {
    public static let edgeMargin: CGFloat = 40

    public static func screen(containing p: CGPoint, in screens: [CGRect]) -> CGRect? {
        screens.first { $0.contains(p) }
    }

    /// Puts the feet on the floor of the screen they are on, or of the nearest screen.
    public static func clamp(feet: CGPoint, screens: [CGRect]) -> CGPoint {
        guard let target = screen(containing: feet, in: screens) ?? nearest(to: feet, in: screens) else { return feet }
        let lo = target.minX + edgeMargin, hi = target.maxX - edgeMargin
        let x = lo <= hi ? min(max(feet.x, lo), hi) : target.midX
        return CGPoint(x: x, y: target.minY)
    }

    /// Which way a leaving robot should walk: toward the nearer screen edge that has no other screen beyond it.
    /// Returns -1 (left) or 1 (right).
    public static func exitDirection(feet: CGPoint, screens: [CGRect]) -> Double {
        guard let s = screen(containing: feet, in: screens) ?? nearest(to: feet, in: screens) else { return -1 }
        func open(_ edgeX: CGFloat, _ outward: CGFloat) -> Bool {
            !screens.contains { other in
                other != s && other.minY < s.maxY && other.maxY > s.minY
                    && other.minX <= edgeX + outward && other.maxX >= edgeX + outward
            }
        }
        let leftOpen = open(s.minX, -1), rightOpen = open(s.maxX, 1)
        let nearerLeft = feet.x - s.minX <= s.maxX - feet.x
        switch (leftOpen, rightOpen) {
        case (true, false): return -1
        case (false, true): return 1
        default: return nearerLeft ? -1 : 1
        }
    }

    private static func nearest(to p: CGPoint, in screens: [CGRect]) -> CGRect? {
        screens.min { distance(p, $0) < distance(p, $1) }
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }
}
