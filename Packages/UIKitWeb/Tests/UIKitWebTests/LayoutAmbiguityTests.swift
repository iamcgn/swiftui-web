// Auto Layout's ambiguity checks (Layout/LayoutEngine.swift, NSLayoutConstraint.swift):
// `hasAmbiguousLayout` says whether a view's constraints leave its frame open, and
// `exerciseAmbiguityInLayout` moves such a view to another frame they allow.
import Testing
import UIKit

@Suite @MainActor struct LayoutAmbiguityTests {
    private final class Sized: UIView {
        override var intrinsicContentSize: CGSize { CGSize(width: 80, height: 20) }
    }

    private func root() -> UIView {
        UIKitScene.shared.removeAllWindows()
        UIKitScene.shared.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        window.makeKeyAndVisible()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        return root
    }

    private func constrained(in root: UIView, _ view: UIView = UIView()) -> UIView {
        view.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(view)
        return view
    }

    @Test func aFullySpecifiedViewIsNotAmbiguous() {
        let root = root()
        let box = constrained(in: root)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            box.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            box.widthAnchor.constraint(equalToConstant: 100),
            box.heightAnchor.constraint(equalToConstant: 40),
        ])
        root.layoutIfNeeded()
        #expect(box.frame == CGRect(x: 16, y: 20, width: 100, height: 40))
        #expect(!box.hasAmbiguousLayout)
        // A view placed by its frame is never ambiguous, nor is one outside any tree.
        let framed = UIView(frame: CGRect(x: 5, y: 5, width: 10, height: 10))
        root.addSubview(framed)
        #expect(!framed.hasAmbiguousLayout)
        let loose = UIView()
        loose.translatesAutoresizingMaskIntoConstraints = false
        #expect(!loose.hasAmbiguousLayout)
    }

    @Test func aMissingConstraintLeavesTheFrameOpen() {
        let root = root()
        let noTop = constrained(in: root)
        let noWidth = constrained(in: root)
        NSLayoutConstraint.activate([
            noTop.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            noTop.widthAnchor.constraint(equalToConstant: 50),
            noTop.heightAnchor.constraint(equalToConstant: 50),
            noWidth.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            noWidth.topAnchor.constraint(equalTo: root.topAnchor),
            noWidth.heightAnchor.constraint(equalToConstant: 50),
        ])
        root.layoutIfNeeded()
        #expect(noTop.hasAmbiguousLayout)
        #expect(noWidth.hasAmbiguousLayout)
        // A range for the width is still open; pinning it closes it.
        noWidth.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        noWidth.widthAnchor.constraint(lessThanOrEqualToConstant: 90).isActive = true
        #expect(noWidth.hasAmbiguousLayout)
        noWidth.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -250).isActive = true
        #expect(!noWidth.hasAmbiguousLayout)
    }

    @Test func optionalConstraintsAndIntrinsicSizesSettleTheFrame() {
        let root = root()
        // An optional height is a wish the solve meets, so it specifies the height.
        let wished = constrained(in: root)
        let wish = wished.heightAnchor.constraint(equalToConstant: 30)
        wish.priority = .defaultLow
        NSLayoutConstraint.activate([
            wished.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            wished.topAnchor.constraint(equalTo: root.topAnchor),
            wished.widthAnchor.constraint(equalToConstant: 60),
            wish,
        ])
        // The intrinsic size's hugging and compression resistance size the view.
        let sized = constrained(in: root, Sized())
        NSLayoutConstraint.activate([
            sized.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            sized.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
        ])
        root.layoutIfNeeded()
        #expect(wished.frame.height == 30 && !wished.hasAmbiguousLayout)
        #expect(sized.frame == CGRect(x: 10, y: 100, width: 80, height: 20) && !sized.hasAmbiguousLayout)
        // Two equal wishes that disagree leave every height between them as good: ambiguous.
        let torn = constrained(in: root)
        let low = torn.heightAnchor.constraint(equalToConstant: 20)
        let high = torn.heightAnchor.constraint(equalToConstant: 60)
        low.priority = .defaultLow
        high.priority = .defaultLow
        NSLayoutConstraint.activate([
            torn.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            torn.topAnchor.constraint(equalTo: root.topAnchor, constant: 200),
            torn.widthAnchor.constraint(equalToConstant: 60),
            low, high,
        ])
        #expect(torn.hasAmbiguousLayout)
        high.priority = .defaultHigh
        #expect(!torn.hasAmbiguousLayout)
    }

    @Test func aViewPlacedAgainstAnAmbiguousParentIsAmbiguousToo() {
        let root = root()
        let parent = constrained(in: root)
        let child = constrained(in: parent)
        NSLayoutConstraint.activate([
            parent.topAnchor.constraint(equalTo: root.topAnchor),
            parent.widthAnchor.constraint(equalToConstant: 100),
            parent.heightAnchor.constraint(equalToConstant: 100),
            // The child is pinned to the root, so where it sits in its parent follows the parent.
            child.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.widthAnchor.constraint(equalToConstant: 20),
            child.heightAnchor.constraint(equalToConstant: 20),
        ])
        root.layoutIfNeeded()
        #expect(parent.hasAmbiguousLayout)
        #expect(child.hasAmbiguousLayout)
        parent.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
        #expect(!parent.hasAmbiguousLayout)
        #expect(!child.hasAmbiguousLayout)
    }

    @Test func exercisingMovesTheViewBetweenFramesItsConstraintsAllow() {
        let root = root()
        let box = constrained(in: root)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            box.widthAnchor.constraint(equalToConstant: 100),
            box.heightAnchor.constraint(equalToConstant: 40),
        ])
        root.layoutIfNeeded()
        let solved = box.frame
        box.exerciseAmbiguityInLayout()
        let first = box.frame
        // Only the open number moves: the top, one way and then the other.
        #expect(first.minX == 16 && first.size == CGSize(width: 100, height: 40))
        #expect(first.minY != solved.minY)
        box.exerciseAmbiguityInLayout()
        let second = box.frame
        #expect(second.minX == 16 && second.size == CGSize(width: 100, height: 40))
        #expect((first.minY - solved.minY) * (second.minY - solved.minY) < 0)
        // A fully specified view stays where its constraints put it.
        box.topAnchor.constraint(equalTo: root.topAnchor, constant: 8).isActive = true
        root.layoutIfNeeded()
        #expect(box.frame == CGRect(x: 16, y: 8, width: 100, height: 40))
        box.exerciseAmbiguityInLayout()
        #expect(box.frame == CGRect(x: 16, y: 8, width: 100, height: 40))
    }

    /// Issue 1313: views tied to the exercised one move with it, so the required constraints
    /// between them still hold; the frames read at once, before another layout pass.
    @Test func exercisingMovesTiedViewsTogether() {
        let root = root()
        let a = constrained(in: root)
        let b = constrained(in: root)
        NSLayoutConstraint.activate([
            a.leadingAnchor.constraint(equalTo: b.leadingAnchor),
            a.topAnchor.constraint(equalTo: root.topAnchor),
            b.topAnchor.constraint(equalTo: root.topAnchor, constant: 50),
            a.widthAnchor.constraint(equalToConstant: 20),
            b.widthAnchor.constraint(equalToConstant: 20),
            a.heightAnchor.constraint(equalToConstant: 20),
            b.heightAnchor.constraint(equalToConstant: 20),
        ])
        root.layoutIfNeeded()
        #expect(a.hasAmbiguousLayout && b.hasAmbiguousLayout)
        let solved = a.frame.minX
        #expect(a.frame.minX == b.frame.minX)
        a.exerciseAmbiguityInLayout()
        #expect(a.frame.minX != solved)
        #expect(a.frame.minX == b.frame.minX)
        #expect(a.frame.minY == 0 && b.frame.minY == 50 && a.frame.size == CGSize(width: 20, height: 20) && b.frame.size == a.frame.size)
        a.exerciseAmbiguityInLayout()
        #expect(a.frame.minX == b.frame.minX)
    }
}
