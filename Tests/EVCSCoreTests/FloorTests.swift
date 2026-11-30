import CoreGraphics
import Testing
@testable import EVCSCore

@Suite struct FloorTests {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let second = CGRect(x: 1440, y: 100, width: 1920, height: 1080)

    @Test func floorClampsToContainingScreen() {
        let p = Floor.clamp(feet: CGPoint(x: 2000, y: 600), screens: [main, second])
        #expect(p == CGPoint(x: 2000, y: 100))
        #expect(Floor.screen(containing: CGPoint(x: 2000, y: 600), in: [main, second]) == second)
    }

    @Test func floorClampsXToMargin() {
        #expect(Floor.clamp(feet: CGPoint(x: 5, y: 300), screens: [main]) == CGPoint(x: 40, y: 0))
    }

    @Test func floorClampsOffscreenToNearest() {
        #expect(Floor.clamp(feet: CGPoint(x: 5000, y: 500), screens: [main]) == CGPoint(x: 1400, y: 0))
    }

    @Test func floorWithUnpluggedScreen() {
        // Robot was on the second screen, which is now gone.
        #expect(Floor.clamp(feet: CGPoint(x: 2500, y: 100), screens: [main]) == CGPoint(x: 1400, y: 0))
        #expect(Floor.screen(containing: CGPoint(x: 2500, y: 100), in: [main]) == nil)
    }

    @Test func noScreensLeavesPointAlone() {
        #expect(Floor.clamp(feet: CGPoint(x: 7, y: 8), screens: []) == CGPoint(x: 7, y: 8))
    }

    @Test func exitAvoidsEdgeSharedWithAnotherScreen() {
        // On the second screen, near its left edge, which touches the main screen: leave to the right.
        #expect(Floor.exitDirection(feet: CGPoint(x: 1500, y: 100), screens: [main, second]) == 1)
        // On the main screen, near its right edge, which touches the second screen: leave to the left.
        #expect(Floor.exitDirection(feet: CGPoint(x: 1400, y: 0), screens: [main, second]) == -1)
    }

    @Test func exitPicksNearerOpenEdge() {
        #expect(Floor.exitDirection(feet: CGPoint(x: 100, y: 0), screens: [main]) == -1)
        #expect(Floor.exitDirection(feet: CGPoint(x: 1300, y: 0), screens: [main]) == 1)
    }
}
