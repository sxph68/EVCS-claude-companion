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

    private static func nearest(to p: CGPoint, in screens: [CGRect]) -> CGRect? {
        screens.min { distance(p, $0) < distance(p, $1) }
    }

    private static func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }
}
