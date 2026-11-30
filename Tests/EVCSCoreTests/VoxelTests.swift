import Foundation
import Testing
@testable import EVCSCore

@Suite struct VoxelTests {
    let eye = RGB(hex: "#8ff7ff")

    func pose(_ face: Face = .normal, arms: ArmPose = .down) -> RobotPose {
        RobotPose(face: face, eye: eye, arms: arms, antennaTip: RGB(hex: "#ffffff"), body: RGB(hex: "#5b8def"))
    }

    func at(_ v: [Voxel], _ x: Int, _ y: Int, _ z: Int) -> Voxel? {
        v.first { $0.x == x && $0.y == y && $0.z == z }
    }

    @Test func rgbParsesHex() {
        let c = RGB(hex: "#ff8000")
        #expect(c.r == 1)
        #expect(abs(c.g - 128.0 / 255) < 1e-9)
        #expect(c.b == 0)
    }

    @Test func shadedClamps() {
        #expect(RGB(hex: "#ffffff").shaded(1.1).r == 1)
        #expect(abs(RGB(hex: "#808080").shaded(0.5).r - 64.0 / 255) < 1e-9)
    }

    @Test func normalFaceEyes() {
        let v = VoxelRobot.build(pose(.normal))
        for (x, z) in [(0, 5), (0, 4), (4, 5), (4, 4)] {
            #expect(at(v, x, 3, z)?.color == eye)
        }
        #expect(v.filter { $0.color == eye }.count == 4)
    }

    @Test(arguments: Face.allCases)
    func everyFaceHasEyesOnTheVisor(_ face: Face) {
        let eyes = VoxelRobot.build(pose(face)).filter { $0.color == eye }
        #expect(!eyes.isEmpty)
        #expect(eyes.allSatisfy { $0.y == 3 && (-1...5).contains($0.x) && (4...6).contains($0.z) })
    }

    @Test func headCornersRounded() {
        let v = VoxelRobot.build(pose())
        #expect(v.allSatisfy { !($0.x == -2 && $0.z == 8) })
        #expect(v.allSatisfy { !($0.x == 6 && $0.z == 8) })
    }

    @Test func noDuplicatePositions() {
        let v = VoxelRobot.build(pose())
        #expect(Set(v.map { "\($0.x),\($0.y),\($0.z)" }).count == v.count)
    }

    @Test func waveArmRaised() {
        #expect(at(VoxelRobot.build(pose(arms: .wave)), 5, 1, 4) != nil)
        #expect(at(VoxelRobot.build(pose(arms: .wave2)), 6, 1, 4) != nil)
    }

    @Test func antennaTipUsesTipColor() {
        let tip = RGB(hex: "#ff0000")
        var p = pose()
        p.antennaTip = tip
        #expect(at(VoxelRobot.build(p), 2, 1, 10)?.color == tip)
    }

    @Test func twoAdjacentVoxelsGiveFiveQuads() {
        let c = RGB(hex: "#888888")
        let q = VoxelPainter.quads([Voxel(x: 0, y: 0, z: 0, color: c), Voxel(x: 1, y: 0, z: 0, color: c)], scale: 8)
        #expect(q.count == 5)
        #expect(q.allSatisfy { $0.points.count == 4 })
    }

    @Test func quadsOrderedBackToFront() {
        let back = RGB(hex: "#ff0000"), front = RGB(hex: "#0000ff")
        let q = VoxelPainter.quads([Voxel(x: 0, y: 2, z: 0, color: front), Voxel(x: 0, y: 0, z: 0, color: back)], scale: 8)
        #expect(q.first?.color == back.shaded(1.1))
        #expect(q.last?.color == front.shaded(0.97))
    }

    @Test func projectionMatchesMockup() {
        // Top face of voxel (0,3,0): first corner P(0,3,1) = ((0-2.5-0)*s, (-1+0)*s)
        let q = VoxelPainter.quads([Voxel(x: 0, y: 3, z: 0, color: RGB(hex: "#888888"))], scale: 8)
        #expect(q[0].points[0] == CGPoint(x: -20, y: -8))
        // P(1,4,1) = ((1-2.5-0.45)*8, (-1+0.45)*8)
        #expect(abs(q[0].points[2].x - (-15.6)) < 1e-9)
        #expect(abs(q[0].points[2].y - (-4.4)) < 1e-9)
    }
}
