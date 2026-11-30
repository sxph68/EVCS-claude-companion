import Foundation

public enum Face: Hashable, Sendable, CaseIterable {
    case normal, focus, alarm, happy, dead, sleepy, lookL, lookR
}

public enum ArmPose: Hashable, Sendable {
    case down, wave, wave2, up, flail
}

/// Everything that decides which voxels a robot is made of.
public struct RobotPose: Hashable, Sendable {
    public var face: Face
    public var eye: RGB
    public var arms: ArmPose
    public var antennaTip: RGB
    public var body: RGB

    public init(face: Face, eye: RGB, arms: ArmPose, antennaTip: RGB, body: RGB) {
        self.face = face
        self.eye = eye
        self.arms = arms
        self.antennaTip = antennaTip
        self.body = body
    }
}

/// One colored cube. +x is the robot's left-to-right, +y is toward the viewer, +z is up.
public struct Voxel: Hashable, Sendable {
    public let x, y, z: Int
    public let color: RGB

    public init(x: Int, y: Int, z: Int, color: RGB) {
        self.x = x
        self.y = y
        self.z = z
        self.color = color
    }
}

/// The Chibi + visor robot, ported from the approved mockup's `build()` and `FACES`.
public enum VoxelRobot {
    /// Visor is 7 cols × 3 rows; col 0…6 → x −1…5, row 0…2 → z 6…4 (row 0 on top).
    static let faces: [Face: [(Int, Int)]] = [
        .normal: [(1, 1), (1, 2), (5, 1), (5, 2)],
        .focus: [(0, 0), (1, 1), (0, 2), (6, 0), (5, 1), (6, 2)],
        .alarm: [(1, 0), (2, 0), (1, 1), (2, 1), (1, 2), (2, 2), (4, 0), (5, 0), (4, 1), (5, 1), (4, 2), (5, 2)],
        .happy: [(0, 1), (1, 0), (2, 1), (4, 1), (5, 0), (6, 1)],
        .dead: [(0, 0), (2, 0), (1, 1), (0, 2), (2, 2), (4, 0), (6, 0), (5, 1), (4, 2), (6, 2)],
        .sleepy: [(0, 1), (1, 1), (2, 1), (4, 1), (5, 1), (6, 1)],
        .lookL: [(0, 1), (0, 2), (4, 1), (4, 2)],
        .lookR: [(2, 1), (2, 2), (6, 1), (6, 2)],
    ]

    private struct Key: Hashable { let x, y, z: Int }

    public static func build(_ pose: RobotPose) -> [Voxel] {
        var order: [Key] = []
        var cells: [Key: RGB] = [:]
        func put(_ x: Int, _ y: Int, _ z: Int, _ c: RGB) {
            let k = Key(x: x, y: y, z: z)
            if cells[k] == nil { order.append(k) }
            cells[k] = c
        }
        func del(_ x: Int, _ y: Int, _ z: Int) {
            cells[Key(x: x, y: y, z: z)] = nil
        }
        func box(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int, _ z0: Int, _ z1: Int, _ c: RGB) {
            for x in x0...x1 { for y in y0...y1 { for z in z0...z1 { put(x, y, z, c) } } }
        }
        let light = RGB.light, dark = RGB.dark

        put(1, 1, 0, dark); put(3, 1, 0, dark)            // feet
        box(1, 3, 0, 2, 1, 2, pose.body)                  // body
        put(2, 2, 1, light)                               // belly button
        switch pose.arms {
        case .down:
            box(0, 0, 1, 1, 1, 2, light); box(4, 4, 1, 1, 1, 2, light)
        case .wave:
            box(0, 0, 1, 1, 1, 2, light); put(4, 1, 2, light); put(5, 1, 3, light); put(5, 1, 4, light)
        case .wave2:
            box(0, 0, 1, 1, 1, 2, light); put(4, 1, 2, light); put(5, 1, 3, light); put(6, 1, 4, light)
        case .up:
            put(0, 1, 2, light); put(-1, 1, 3, light); put(-1, 1, 4, light)
            put(4, 1, 2, light); put(5, 1, 3, light); put(5, 1, 4, light)
        case .flail:
            put(0, 1, 2, light); put(-1, 1, 2, light); put(4, 1, 1, light); put(5, 1, 0, light)
        }
        box(-2, 6, -1, 3, 3, 8, light)                    // big head
        for (x, z) in [(-2, 8), (6, 8), (-2, 3), (6, 3)] { for y in -1...3 { del(x, y, z) } }
        box(-1, 5, 3, 3, 4, 6, dark)                      // visor
        for (c, r) in faces[pose.face] ?? [] { put(c - 1, 3, 6 - r, pose.eye) }
        put(-2, 3, 4, RGB.blush); put(6, 3, 4, RGB.blush)
        put(2, 1, 9, RGB.mid); put(2, 1, 10, pose.antennaTip) // antenna

        return order.compactMap { k in cells[k].map { Voxel(x: k.x, y: k.y, z: k.z, color: $0) } }
    }
}
