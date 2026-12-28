// Review fixes for issues 1235, 1238, 1239, 1243 and 1247: an animated scroll started from the
// end of another keeps running, a scroll whose content shrinks under it lands inside the new
// range, moving a superview's bounds origin reports its subviews' safe-area change, a whole
// constraint constant too large for wasm32's Int still describes, and an inset-grouped row
// measures its content at the width it lays the content out in.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class ChainLog: NSObject, UIScrollViewDelegate {
    var ended = 0
    var onEnd: ((UIScrollView, Int) -> Void)?
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        ended += 1
        onEnd?(scrollView, ended)
    }
}

@MainActor private func scrollScene() -> (UIKitScene, UIScrollView, ChainLog) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
    let root = UIViewController()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
    window.rootViewController = root
    window.makeKeyAndVisible()
    let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
    scroll.contentSize = CGSize(width: 320, height: 2000)
    let log = ChainLog()
    scroll.delegate = log
    root.view.addSubview(scroll)
    scene.layout(in: CGSize(width: 320, height: 400))
    return (scene, scroll, log)
}

@Suite @MainActor struct ScrollAnimationChainTests {
    /// Issue 1238: an animated setContentOffset started from scrollViewDidEndScrollingAnimation
    /// keeps its place in the frames and lands too.
    @Test func aScrollStartedWhenAnotherEndsStillRuns() {
        let (scene, scroll, log) = scrollScene()
        log.onEnd = { view, ended in
            if ended == 1 { view.setContentOffset(CGPoint(x: 0, y: 900), animated: true) }
        }
        scroll.setContentOffset(CGPoint(x: 0, y: 600), animated: true)
        _ = scene.advanceFrame(elapsed: 0.4)
        #expect(scroll.contentOffset.y == 600 && log.ended == 1)
        #expect(scroll.isAnimatingScroll)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(scroll.contentOffset.y > 600 && scroll.contentOffset.y < 900)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(scroll.contentOffset.y == 900 && log.ended == 2)
        #expect(!scroll.isAnimatingScroll)
    }
}

@Suite @MainActor struct ScrollShrinkingContentTests {
    /// Issue 1239: content that shrinks before the glide's first frame moves the target into
    /// the new range (0...400 for 800 pt of content in a 400 pt view).
    @Test func contentShrunkBeforeTheFirstFrameLandsInRange() {
        let (scene, scroll, log) = scrollScene()
        scroll.setContentOffset(CGPoint(x: 0, y: 1600), animated: true)
        scroll.contentSize = CGSize(width: 320, height: 800)
        _ = scene.advanceFrame(elapsed: 0.4)
        #expect(scroll.contentOffset.y == 400 && log.ended == 1)
        #expect(!scroll.isAnimatingScroll)
    }

    /// Shrunk while the glide is under way (still inside the new range): the glide goes on
    /// from where the content is to the new end.
    @Test func contentShrunkMidGlideLandsAtTheNewEnd() {
        let (scene, scroll, log) = scrollScene()
        scroll.setContentOffset(CGPoint(x: 0, y: 1600), animated: true)
        _ = scene.advanceFrame(elapsed: 0.05)
        let partway = scroll.contentOffset.y
        #expect(partway > 0 && partway < 400)
        scroll.contentSize = CGSize(width: 320, height: 800)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(scroll.contentOffset.y > partway && scroll.contentOffset.y < 400)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(scroll.contentOffset.y == 400 && log.ended == 1)
    }

    /// Shrunk once the content is past the new end: it is clamped there and the glide ends
    /// there, never beyond the content.
    @Test func contentShrunkBehindTheOffsetEndsAtTheNewEnd() {
        let (scene, scroll, log) = scrollScene()
        scroll.setContentOffset(CGPoint(x: 0, y: 1600), animated: true)
        _ = scene.advanceFrame(elapsed: 0.15)
        #expect(scroll.contentOffset.y > 600)
        scroll.contentSize = CGSize(width: 320, height: 1000)
        #expect(scroll.contentOffset.y == 600)
        _ = scene.advanceFrame(elapsed: 0.4)
        #expect(scroll.contentOffset.y == 600 && log.ended == 1)
        #expect(!scroll.isAnimatingScroll)
    }
}

@Suite @MainActor struct SafeAreaBoundsOriginTests {
    private func insets(_ top: CGFloat, _ left: CGFloat, _ bottom: CGFloat, _ right: CGFloat) -> UIEdgeInsets {
        UIEdgeInsets(top: top, left: left, bottom: bottom, right: right)
    }

    /// Issue 1235: moving only the superview's bounds origin moves the subview through the
    /// bottom inset, and the next layout pass reports the subview's new safe area.
    @Test func aBoundsOriginChangeReportsTheSubviewsSafeArea() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let controller = SafeAreaChangeTests.LoggingController()
        controller.additionalSafeAreaInsets = insets(0, 0, 30, 0)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        let child = SafeAreaChangeTests.LoggingView(frame: CGRect(x: 0, y: 250, width: 320, height: 100))
        controller.view.addSubview(child)
        scene.layout(in: CGSize(width: 320, height: 400))
        // 50 pt above the bottom: clear of the 30 pt inset.
        #expect(child.safeAreaInsets == .zero && child.changes.isEmpty)

        var bounds = controller.view.bounds
        bounds.origin.y = -40
        controller.view.bounds = bounds
        scene.layout(in: CGSize(width: 320, height: 400))
        // Now 10 pt above the visible bottom: 20 pt of the inset covers it.
        #expect(controller.view.bounds.origin.y == -40)
        #expect(child.safeAreaInsets == insets(0, 0, 20, 0))
        #expect(child.changes == [insets(0, 0, 20, 0)])
        // Nothing moved since: nothing is reported again.
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(child.changes.count == 1)
    }
}

@Suite @MainActor struct ConstraintDescriptionNumberTests {
    /// Issue 1243: a whole constant beyond wasm32's Int.max (2,147,483,647) is written as a
    /// whole number rather than trapping in the conversion.
    @Test func largeWholeConstantsDescribe() {
        #expect(layoutNumber(3_000_000_000) == "3000000000")
        #expect(layoutNumber(-3_000_000_000) == "-3000000000")
        #expect(layoutNumber(120) == "120")
        #expect(layoutNumber(0.5) == "0.5")
        let view = UIView()
        let constraint = view.widthAnchor.constraint(equalToConstant: 3_000_000_000)
        #expect(constraint.description.contains("3000000000"))
        let negative = view.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: -3_000_000_000)
        // A negative constant after a second item is written as a subtraction, as UIKit does.
        #expect(negative.description.contains(".trailing - 3000000000"))
    }
}

/// Records the width each fit was asked at.
@MainActor private final class WidthRecordingContentView: UIView, UIContentView {
    var configuration: any UIContentConfiguration
    var askedWidths: [CGFloat] = []
    init(configuration: any UIContentConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        askedWidths.append(size.width)
        return CGSize(width: size.width, height: 70)
    }
}

private struct WidthRecordingConfiguration: UIContentConfiguration {
    func makeContentView() -> UIView & UIContentView { WidthRecordingContentView(configuration: self) }
}

@MainActor private final class RecordingRows: NSObject, UITableViewDataSource {
    var cells: [UITableViewCell] = []
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 2 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.contentConfiguration = WidthRecordingConfiguration()
        cells.append(cell)
        return cell
    }
}

@Suite @MainActor struct InsetGroupedMeasureWidthTests {
    /// Issue 1247: an inset-grouped row's card margin (4 pt each side on the iOS 27 metrics)
    /// narrows the content it lays out, and its automatic height is measured at that width too.
    @Test func automaticHeightsMeasureAtTheLaidOutWidth() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let table = UITableView(frame: window.bounds, style: .insetGrouped)
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 0
        let rows = RecordingRows()
        table.dataSource = rows
        window.addSubview(table)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 480))

        let first = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        let content = first.contentView.subviews.compactMap { $0 as? WidthRecordingContentView }.first!
        #expect(table.cardMargin == 4)
        #expect(first.bounds.width - content.bounds.width == 8)
        #expect(content.askedWidths.first == content.bounds.width)
        #expect(first.bounds.height == 70)
    }
}
