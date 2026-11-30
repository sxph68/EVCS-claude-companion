import CoreGraphics
import Testing
@testable import EVCSCore

@Suite struct PointerTrackerTests {
    @Test func pointerClickUnderThreshold() {
        var p = PointerTracker()
        p.down(at: CGPoint(x: 10, y: 10))
        p.moved(to: CGPoint(x: 13, y: 10))
        #expect(!p.isDragging)
        #expect(p.up(at: CGPoint(x: 13, y: 10)) == .click)
    }

    @Test func pointerDragOverThreshold() {
        var p = PointerTracker()
        p.down(at: CGPoint(x: 10, y: 10))
        p.moved(to: CGPoint(x: 15, y: 10))
        #expect(p.isDragging)
        #expect(p.up(at: CGPoint(x: 15, y: 10)) == .dragEnd)
        #expect(!p.isDragging)
    }

    @Test func dragStaysDragEvenIfReturnedToStart() {
        var p = PointerTracker()
        p.down(at: .zero)
        p.moved(to: CGPoint(x: 0, y: 20))
        p.moved(to: .zero)
        #expect(p.up(at: .zero) == .dragEnd)
    }
}
