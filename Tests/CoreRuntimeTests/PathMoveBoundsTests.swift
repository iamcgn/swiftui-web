// A move straight after a move takes its place (macOS 27.0.1, shape/paths.json `move-twice`),
// and the replaced move's point leaves the bounding rectangle with it (#1265).
import Testing
import SwiftUI
import SwiftUIWebCore

@Suite @MainActor struct PathMoveBoundsTests {
    @Test func aReplacedMoveLeavesTheBounds() {
        var replaced = Path()
        replaced.move(to: .zero)
        replaced.move(to: CGPoint(x: 10, y: 0))
        replaced.addLine(to: CGPoint(x: 20, y: 0))
        var direct = Path()
        direct.move(to: CGPoint(x: 10, y: 0))
        direct.addLine(to: CGPoint(x: 20, y: 0))
        #expect(replaced.elements == direct.elements)
        #expect(replaced.boundingRect == CGRect(x: 10, y: 0, width: 10, height: 0))
        #expect(replaced.boundingRect == direct.boundingRect)
    }

    @Test func aReplacedMoveAfterDrawnContentKeepsThatContent() {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 5, y: 5))
        path.move(to: CGPoint(x: 100, y: 100))   // replaced: its point leaves the bounds
        path.move(to: CGPoint(x: 20, y: 0))
        path.addLine(to: CGPoint(x: 30, y: 10))
        #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 30, height: 10))
        // Three moves in a row: only the last one counts.
        var three = Path()
        three.move(to: CGPoint(x: -50, y: 0))
        three.move(to: CGPoint(x: 0, y: -50))
        three.move(to: CGPoint(x: 1, y: 1))
        three.addLine(to: CGPoint(x: 2, y: 2))
        #expect(three.boundingRect == CGRect(x: 1, y: 1, width: 1, height: 1))
        // A move that isn't replaced still counts, as before.
        var trailing = Path()
        trailing.move(to: CGPoint(x: 0, y: 0))
        trailing.addLine(to: CGPoint(x: 4, y: 0))
        trailing.move(to: CGPoint(x: 10, y: 3))
        #expect(trailing.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 3))
    }
}
