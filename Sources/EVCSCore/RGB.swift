import Foundation

/// A color with channels from 0 to 1.
public struct RGB: Hashable, Sendable {
    public let r, g, b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = min(1, max(0, r))
        self.g = min(1, max(0, g))
        self.b = min(1, max(0, b))
    }

    /// Parses "#rrggbb" (the leading # is optional). Anything unreadable is black.
    public init(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let n = UInt32(digits, radix: 16) ?? 0
        self.init(r: Double((n >> 16) & 0xFF) / 255, g: Double((n >> 8) & 0xFF) / 255, b: Double(n & 0xFF) / 255)
    }

    /// Multiplies every channel by `f`, clamped to 1.
    public func shaded(_ f: Double) -> RGB {
        RGB(r: r * f, g: g * f, b: b * f)
    }

    public static let light = RGB(hex: "#ececef")
    public static let dark = RGB(hex: "#23262d")
    public static let mid = RGB(hex: "#b9bcc4")
    public static let blush = RGB(hex: "#ff9db0")
    public static let white = RGB(hex: "#ffffff")
    public static let eyeGlow = RGB(hex: "#8ff7ff")
    public static let eyeWarn = RGB(hex: "#ffd84a")
    public static let eyeBad = RGB(hex: "#ff5a5a")
}
