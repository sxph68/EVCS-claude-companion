import CoreGraphics
import Foundation

/// One filled four-corner face, ready to draw.
public struct Quad: Sendable {
    public let points: [CGPoint]
    public let color: RGB

    public init(points: [CGPoint], color: RGB) {
        self.points = points
        self.color = color
    }
}

/// Projects voxels to flat faces, ported from the mockup's `drawRobot()`.
/// Origin (0,0) is the feet center; y grows downward.
public enum VoxelPainter {
    public static let depthRatio = 0.45

    public static func quads(_ voxels: [Voxel], scale s: Double) -> [Quad] {
        struct Key: Hashable { let x, y, z: Int }
        let filled = Set(voxels.map { Key(x: $0.x, y: $0.y, z: $0.z) })
        func has(_ x: Int, _ y: Int, _ z: Int) -> Bool { filled.contains(Key(x: x, y: y, z: z)) }
        let k = depthRatio
        func P(_ x: Int, _ y: Int, _ z: Int) -> CGPoint {
            CGPoint(x: (Double(x) - 2.5 - Double(y - 3) * k) * s, y: (Double(-z) + Double(y - 3) * k) * s)
        }
        let sorted = voxels.sorted { a, b in
            if a.y != b.y { return a.y < b.y }
            if a.z != b.z { return a.z < b.z }
            return a.x < b.x
        }
        var out: [Quad] = []
        out.reserveCapacity(sorted.count * 2)
        for v in sorted {
            let (x, y, z) = (v.x, v.y, v.z)
            if !has(x, y, z + 1) {
                out.append(Quad(points: [P(x, y, z + 1), P(x + 1, y, z + 1), P(x + 1, y + 1, z + 1), P(x, y + 1, z + 1)],
                                color: v.color.shaded(1.1)))
            }
            if !has(x + 1, y, z) {
                out.append(Quad(points: [P(x + 1, y, z), P(x + 1, y + 1, z), P(x + 1, y + 1, z + 1), P(x + 1, y, z + 1)],
                                color: v.color.shaded(0.78)))
            }
            if !has(x, y + 1, z) {
                out.append(Quad(points: [P(x, y + 1, z), P(x + 1, y + 1, z), P(x + 1, y + 1, z + 1), P(x, y + 1, z + 1)],
                                color: v.color.shaded(0.97)))
            }
        }
        return out
    }
}
