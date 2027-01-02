// Self-sizing invalidation (Containers/UITableView.swift): a visible cell's row follows its
// content when the content asks. With `.enabled` (the default) an invalidation on the cell or
// its content view resizes the row; a constraint changed inside it does so only with
// `.enabledIncludingConstraints`; `.disabled` keeps the row; rows below move, animated unless
// the change is made without animations.
import Testing
import UIKit

@Suite @MainActor struct TableSelfSizingInvalidationTests {
    /// Rows whose content is a box of a constrained height, pinned to the content view.
    final class Source: NSObject, UITableViewDataSource {
        var heights: [CGFloat] = [60, 80]
        var boxes: [Int: NSLayoutConstraint] = [:]
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { heights.count }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            let box = UIView()
            box.translatesAutoresizingMaskIntoConstraints = false
            cell.contentView.addSubview(box)
            let height = box.heightAnchor.constraint(equalToConstant: heights[indexPath.row])
            NSLayoutConstraint.activate([
                box.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                box.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor),
                box.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                box.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
                height,
            ])
            boxes[indexPath.row] = height
            return cell
        }
    }

    private func table(_ invalidation: UITableView.SelfSizingInvalidation = .enabled) -> (UITableView, Source) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let table = UITableView(frame: window.bounds, style: .plain)
        table.selfSizingInvalidation = invalidation
        let source = Source()
        table.dataSource = source
        window.addSubview(table)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        return (table, source)
    }

    private func frames(_ table: UITableView) -> [CGRect] {
        (0..<2).map { table.cellForRow(at: IndexPath(row: $0, section: 0))?.frame ?? .null }
    }

    private func relayout() { UIKitScene.shared.layout(in: CGSize(width: 320, height: 400)) }

    @Test func theDefaultIsEnabled() {
        #expect(UITableView(frame: .zero, style: .plain).selfSizingInvalidation == .enabled)
    }

    /// With `.enabled`, a new constant alone keeps the row; invalidating the content view's
    /// size then resizes it, and the row below moves down.
    @Test func anInvalidationOnTheContentViewResizesTheRow() {
        let (table, source) = table()
        #expect(frames(table).map(\.height) == [60, 80])
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        UIView.performWithoutAnimation { source.boxes[0]?.constant = 100 }
        relayout()
        #expect(frames(table).map(\.height) == [60, 80], "a constraint alone is not enough with .enabled")
        UIView.performWithoutAnimation { cell.contentView.invalidateIntrinsicContentSize() }
        relayout()
        #expect(frames(table).map(\.height) == [100, 80])
        #expect(frames(table)[1].minY == 100)
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0)) === cell, "the cell on show is kept")
        #expect(table.contentSize.height == 180)
    }

    /// With `.enabledIncludingConstraints` the constraint's change resizes the row by itself.
    @Test func aConstraintResizesTheRowWhenIncluded() {
        let (table, source) = table(.enabledIncludingConstraints)
        UIView.performWithoutAnimation { source.boxes[1]?.constant = 30 }
        relayout()
        #expect(frames(table).map(\.height) == [60, 30])
    }

    /// `.disabled` keeps the rows as laid out until the table reloads.
    @Test func disabledKeepsTheRows() {
        let (table, source) = table(.disabled)
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        source.boxes[0]?.constant = 100
        cell.invalidateIntrinsicContentSize()
        relayout()
        #expect(frames(table).map(\.height) == [60, 80])
    }

    /// A row given a fixed height by rowHeight does not follow its content.
    @Test func aFixedRowHeightIsKept() {
        let (table, source) = table()
        table.rowHeight = 70
        relayout()
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        source.boxes[0]?.constant = 100
        cell.invalidateIntrinsicContentSize()
        relayout()
        #expect(frames(table).map(\.height) == [70, 70])
    }

    /// With animations on, the resized row and the one below animate to their new frames.
    @Test func theResizeAnimates() {
        let (table, source) = table()
        let cell = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        source.boxes[0]?.constant = 100
        cell.invalidateIntrinsicContentSize()
        relayout()
        #expect(UIKitScene.shared.isAnimating)
        #expect(frames(table).map(\.height) == [100, 80], "the model frames are the new ones")
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(!UIKitScene.shared.isAnimating)
    }
}
