// Table editing (Containers/SwipeActions.swift): a leftward pan on a row reveals its trailing
// actions and settles open past half their width; a tap on an action runs its handler; a full
// swipe performs the first action; vertical pans scroll instead; editing mode's controls
// reveal the Delete button or commit an insert.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct EditingTests {
    final class Source: NSObject, UITableViewDataSource, UITableViewDelegate {
        var rows = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"]
        var committed: [(UITableViewCell.EditingStyle, IndexPath)] = []
        var flagged: [IndexPath] = []
        var offersActions = true
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = tableView.dequeueReusableCell(withIdentifier: "cell") ?? UITableViewCell(style: .default, reuseIdentifier: "cell")
            cell.textLabel?.text = rows[indexPath.row]
            cell.showsReorderControl = true
            return cell
        }
        func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle { indexPath.row == 2 ? .insert : .delete }
        var moved: [(IndexPath, IndexPath)] = []
        func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { true }
        func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
            moved.append((sourceIndexPath, destinationIndexPath))
            rows.insert(rows.remove(at: sourceIndexPath.row), at: destinationIndexPath.row)
        }
        func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
            committed.append((editingStyle, indexPath))
            if editingStyle == .delete { rows.remove(at: indexPath.row); tableView.deleteRows(at: [indexPath], with: .fade) }
        }
        func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
            guard offersActions else { return nil }
            let flag = UIContextualAction(style: .normal, title: "Flag") { [weak self] _, _, done in self?.flagged.append(indexPath); done(true) }
            let configuration = UISwipeActionsConfiguration(actions: [flag])
            configuration.performsFirstActionWithFullSwipe = true
            return configuration
        }
    }

    private func table() -> (UITableView, Source) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        let table = UITableView(frame: window.bounds, style: .plain)
        table.rowHeight = 44
        let source = Source()
        table.dataSource = source
        table.delegate = source
        window.addSubview(table)
        window.makeKeyAndVisible()
        scene.layout(in: window.bounds.size)
        return (table, source)
    }

    private func drag(from: CGPoint, to: CGPoint, steps: Int = 4) {
        let scene = UIKitScene.shared
        scene.pointerDown(at: from, type: .touch, time: 0)
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            scene.pointerMoved(to: CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t), time: 0.05 * Double(step))
        }
        scene.pointerUp(at: to, time: 0.05 * Double(steps) + 0.2)
        _ = scene.advanceFrame(elapsed: 0.5)
    }

    @Test func swipeRevealsAndSettlesOpen() {
        let (table, source) = table()
        defer { withExtendedLifetime(source) {} }
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        drag(from: CGPoint(x: 250, y: 66), to: CGPoint(x: 150, y: 66))
        #expect(table.swipedRow == IndexPath(row: 1, section: 0))
        #expect(cell.isSwipeOpen)
        #expect(cell.swipeOffset == -cell.swipeActionsWidth)
        #expect(cell.swipeActionsWidth == cell.subviews.compactMap { $0 as? SwipeActionButton }.map(\.frame.width).reduce(20, +))
        #expect(cell.contentView.frame.minX == cell.swipeOffset)
        #expect(table.contentOffset.y == 0)
        // A tap elsewhere closes it.
        UIKitScene.shared.pointerDown(at: CGPoint(x: 100, y: 200), type: .touch, time: 2)
        UIKitScene.shared.pointerUp(at: CGPoint(x: 100, y: 200), time: 2.05)
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(table.swipedRow == nil)
        #expect(cell.swipeOffset == 0)
    }

    /// The strips of iOS 27.2's `UITableView` (Docs/elements/UIKit/TableView.md): 11 rows of
    /// 44, 80 and 100 pt, first action first. `+` is a symbol with a title, `*` a symbol, `#n` an
    /// n pt bitmap (`#n/title` with one).
    @Test func pillsFollowTheMeasuredRules() {
        func actions(_ titles: [String]) -> [UIContextualAction] {
            titles.map { raw in
                var title: String? = raw, image: UIImage?
                if raw.hasPrefix("+") { title = String(raw.dropFirst()); image = UIImage(systemName: "flag") }
                if raw == "*" { title = nil; image = UIImage(systemName: "flag") }
                if raw.hasPrefix("#") {
                    let parts = raw.dropFirst().split(separator: "/"), side = CGFloat(Double(String(parts[0]))!)
                    title = parts.count > 1 ? String(parts[1]) : nil
                    image = UIImage(name: "x", isSystemSymbol: false, size: CGSize(width: side, height: side))
                }
                let action = UIContextualAction(style: .normal, title: title) { _, _, done in done(true) }
                action.image = image
                return action
            }
        }
        func text(_ title: String) -> CGFloat { UILabel.measuredWidth(of: title, font: .systemFont(ofSize: 13)) }
        func check(_ height: CGFloat, _ titles: [String], pill: CGFloat, radius: CGFloat, widths: [CGFloat], stacked: Bool = false) {
            let look = SwipeStripLook(actions: actions(titles), rowHeight: height)
            #expect(look.pillHeight == pill && look.cornerRadius == radius && look.isStacked == stacked, "\(titles) in \(height): \(look)")
            #expect(zip(look.widths, widths).allSatisfy { abs($0 - $1) < 0.01 } && look.widths.count == widths.count, "\(titles) in \(height): \(look.widths)")
        }
        let delete = text("Delete"), wide = text("Mark as unread")
        check(44, ["Delete", "More"], pill: 35, radius: 16, widths: [delete + 24, delete + 24])
        check(100, ["Delete", "More"], pill: 80, radius: 16, widths: [delete + 24, delete + 24])
        check(80, ["Delete"], pill: 71, radius: 16, widths: [delete + 24])
        if wide + 24 > 100 { check(44, ["Delete", "Mark as unread"], pill: 35, radius: 16, widths: [delete + 24, wide + 24]) }
        check(44, ["*"], pill: 35, radius: 17.5, widths: [60])
        check(80, ["+Delete", "+Flag"], pill: 48, radius: 24, widths: [60, 60], stacked: true)
        check(44, ["#60"], pill: 35, radius: 17.5, widths: [60])
        check(80, ["#60"], pill: 50, radius: 25, widths: [50])
        check(44, ["#12/Delete"], pill: 35, radius: 17.5, widths: [12 + 4 + delete + 24])
        check(44, ["#60/Delete"], pill: 35, radius: 17.5, widths: [60 + 4 + delete + 24])
        // A symbol counts at its full size (Apple's flag 20.5, ours 21) when the pills share a width.
        let flag = UIImage(systemName: "flag")!.size.width
        check(44, ["+Delete", "+Flag"], pill: 35, radius: 17.5, widths: [flag + 4 + delete + 24, flag + 4 + delete + 24])
    }

    /// Grouped rows paint their card (the pixel tier cannot see white against (242, 242, 247)), a
    /// plain grouped section has a line across at both ends, and a swiped row turns grey.
    @Test func groupedRowsPaintTheirCard() {
        func painted(_ style: UITableView.Style, swiped: Bool = false) -> [DisplayCommand] {
            let scene = UIKitScene.shared
            scene.removeAllWindows()
            scene.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
            window.overrideUserInterfaceStyle = .light   // a dark fixture test may run in between
            let table = UITableView(frame: window.bounds, style: style)
            table.rowHeight = 44
            let source = Source()
            source.rows = Array(source.rows.prefix(3))
            table.dataSource = source
            table.delegate = source
            window.addSubview(table)
            window.makeKeyAndVisible()
            scene.layout(in: window.bounds.size)
            if swiped { drag(from: CGPoint(x: 250, y: 57), to: CGPoint(x: 150, y: 57)) }
            return withExtendedLifetime(source) { scene.render(scale: 2).commands }
        }
        func paths(_ commands: [DisplayCommand], _ color: RGBA) -> [CGRect] {
            commands.compactMap { if case .fillPath(let path, let fill, _) = $0, fill == color { path.boundingRect } else { nil } }
        }
        let white = RGBA(r: 255, g: 255, b: 255), grey = RGBA(r: 229, g: 229, b: 234), line = UIColor.separator.rgba(for: .light)
        let cards = paths(painted(.insetGrouped), white)
        #expect(cards.count == 3 && cards.first == CGRect(x: 16, y: 35, width: 288, height: 44), "\(cards)")
        var lines: [CGFloat] = []
        for case .fillRect(let rect, let fill) in painted(.grouped) where fill == line && rect.width == 320 { lines.append(rect.minY) }
        #expect(lines == [35, 166], "\(lines)")
        let swiped = painted(.insetGrouped, swiped: true)
        #expect(paths(swiped, white).count == 2)
        #expect(paths(swiped, grey).count == 1)
    }

    @Test func shortSwipeClosesAndVerticalPanScrolls() {
        let (table, source) = table()
        defer { withExtendedLifetime(source) {} }
        drag(from: CGPoint(x: 250, y: 66), to: CGPoint(x: 230, y: 66))
        #expect(table.swipedRow == nil)
        drag(from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 100))
        #expect(table.swipedRow == nil)
        #expect(table.contentOffset.y > 0)
    }

    @Test func actionTapAndFullSwipeRunHandlers() {
        let (table, source) = table()
        defer { withExtendedLifetime(source) {} }
        drag(from: CGPoint(x: 250, y: 66), to: CGPoint(x: 150, y: 66))
        let cell = table.cellForRow(at: IndexPath(row: 1, section: 0))!
        let button = cell.subviews.compactMap { $0 as? SwipeActionButton }.first
        #expect(button != nil)
        let centre = button!.convert(CGPoint(x: button!.bounds.midX, y: button!.bounds.midY), to: nil)
        UIKitScene.shared.pointerDown(at: centre, type: .touch, time: 3)
        UIKitScene.shared.pointerUp(at: centre, time: 3.05)
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(source.flagged == [IndexPath(row: 1, section: 0)])
        #expect(table.swipedRow == nil)
        // A full swipe past the middle performs the first action at once.
        drag(from: CGPoint(x: 300, y: 110), to: CGPoint(x: 40, y: 110))
        #expect(source.flagged.count == 2 && source.flagged.last == IndexPath(row: 2, section: 0))
    }

    @Test func editingControlsDeleteAndInsert() {
        let (table, source) = table()
        defer { withExtendedLifetime(source) {} }
        source.offersActions = false
        table.setEditing(true, animated: false)
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 300))
        let first = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        #expect(first.isEditing && first.contentView.frame.minX == 40)
        // The insert control commits an insert.
        UIKitScene.shared.pointerDown(at: CGPoint(x: 28, y: 110), type: .touch, time: 4)
        UIKitScene.shared.pointerUp(at: CGPoint(x: 28, y: 110), time: 4.05)
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(source.committed.map(\.0) == [.insert])
        // The delete control reveals Delete; tapping it commits the delete and the row goes.
        UIKitScene.shared.pointerDown(at: CGPoint(x: 28, y: 22), type: .touch, time: 5)
        UIKitScene.shared.pointerUp(at: CGPoint(x: 28, y: 22), time: 5.05)
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(table.swipedRow == IndexPath(row: 0, section: 0))
        let button = first.subviews.compactMap { $0 as? SwipeActionButton }.first
        #expect(button?.action.title == "Delete")
        let centre = button.map { $0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: nil) } ?? .zero
        UIKitScene.shared.pointerDown(at: centre, type: .touch, time: 6)
        UIKitScene.shared.pointerUp(at: centre, time: 6.05)
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.5)
        #expect(source.committed.map(\.0) == [.insert, .delete])
        #expect(source.rows.first == "b")
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.textLabel?.text == "b")
    }

    @Test func draggingTheGripReordersRows() {
        let (table, source) = table()
        defer { withExtendedLifetime(source) {} }
        table.setEditing(true, animated: false)
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 300))
        let first = table.cellForRow(at: IndexPath(row: 0, section: 0))!
        // Drag row 0's grip (at the right edge) down past the third row's middle.
        let scene = UIKitScene.shared
        scene.pointerDown(at: CGPoint(x: 300, y: 22), type: .touch, time: 10)
        scene.pointerMoved(to: CGPoint(x: 300, y: 60), time: 10.05)
        #expect(table.reorderingRow == IndexPath(row: 0, section: 0))
        scene.pointerMoved(to: CGPoint(x: 300, y: 120), time: 10.1)
        #expect(first.frame.minY == 98)
        _ = scene.advanceFrame(elapsed: 0.3)
        // The second and third rows have moved up to make way.
        #expect(table.cellForRow(at: IndexPath(row: 1, section: 0))?.frame.minY == 0)
        scene.pointerUp(at: CGPoint(x: 300, y: 120), time: 10.3)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(source.moved.map { $0.0.row } == [0] && source.moved.map { $0.1.row } == [2])
        #expect(source.rows.prefix(3) == ["b", "c", "a"])
        #expect(table.reorderingRow == nil)
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0)) === first)
        #expect(first.frame.minY == 88)
        #expect(table.cellForRow(at: IndexPath(row: 2, section: 0))?.textLabel?.text == "a")
    }

    /// The section index (Containers/SectionIndex.swift): a touch on a title scrolls its section
    /// to the top; dragging along the strip follows.
    @Test func sectionIndexJumpsToSections() {
        final class Indexed: NSObject, UITableViewDataSource {
            let titles = ["A", "B", "C", "D", "E", "F", "G", "H"]
            func numberOfSections(in tableView: UITableView) -> Int { titles.count }
            func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
            func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { titles[section] }
            func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
                tableView.dequeueReusableCell(withIdentifier: "cell") ?? UITableViewCell(style: .default, reuseIdentifier: "cell")
            }
            func sectionIndexTitles(for tableView: UITableView) -> [String]? { titles }
        }
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        let table = UITableView(frame: window.bounds, style: .plain)
        table.rowHeight = 44
        let source = Indexed()
        defer { withExtendedLifetime(source) {} }
        table.dataSource = source
        window.addSubview(table)
        window.makeKeyAndVisible()
        scene.layout(in: window.bounds.size)
        #expect(!table.sectionIndex.isHidden && table.sectionIndex.frame == CGRect(x: 305, y: 0, width: 15, height: 300))
        #expect(table.cellForRow(at: IndexPath(row: 0, section: 0))?.contentView.frame.width == 305)
        // The strip's column of 8 titles is centred: 112 tall from 94; the fourth title at 136..150.
        scene.pointerDown(at: CGPoint(x: 312, y: 143), type: .touch, time: 1)
        #expect(table.contentOffset.y == table.rectForRow(at: IndexPath(row: 0, section: 3)).minY - 28)
        scene.pointerMoved(to: CGPoint(x: 312, y: 200), time: 1.1)
        scene.pointerUp(at: CGPoint(x: 312, y: 200), time: 1.2)
        let last = table.contentOffset.y
        #expect(last > table.rectForRow(at: IndexPath(row: 0, section: 3)).minY - 28)
        #expect(last <= max(0, table.contentSize.height - 300))
    }
}
