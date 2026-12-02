// The table view's data source with the Objective-C runtime (decision 0023): an `@objc` protocol
// of optional methods, as UIKit's is. Code that reads a table's data source asks whether it
// implements one (SwiftyFORM's `dataSource.numberOfSections?(in: self) ?? 0`), and the table
// answers for a method a source leaves out as UIKit does.
#if canImport(ObjectiveC)
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TableDataSourceOptionalTests {
    /// Only the two required methods.
    final class Minimal: NSObject, UITableViewDataSource {
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            UITableViewCell(style: .default, reuseIdentifier: nil)
        }
    }

    /// Reorders rows without saying which can move.
    final class Mover: NSObject, UITableViewDataSource {
        var moves: [(IndexPath, IndexPath)] = []
        func numberOfSections(in tableView: UITableView) -> Int { 2 }
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            UITableViewCell(style: .default, reuseIdentifier: nil)
        }
        func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
            moves.append((sourceIndexPath, destinationIndexPath))
        }
        func sectionIndexTitles(for tableView: UITableView) -> [String]? { ["A", "B"] }
    }

    @Test func optionalMethodsAreAsked() {
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), style: .plain)
        let minimal = Minimal()
        table.dataSource = minimal
        let source: any UITableViewDataSource = minimal
        // Not implemented: optional chaining finds nothing, and the table answers as UIKit does.
        #expect(source.numberOfSections?(in: table) == nil)
        #expect(source.tableView?(table, titleForHeaderInSection: 0) == nil)
        #expect(!source.responds(to: #selector(UITableViewDataSource.numberOfSections(in:))))
        #expect(table.numberOfSections == 1 && table.numberOfRows(inSection: 0) == 3)
        let path = IndexPath(row: 1, section: 0)
        #expect(source._webCanEdit(table, path))
        #expect(!source._webCanMove(table, path))
        #expect(source._webSection(table, "B", 1) == 1 && source._webIndexTitles(table) == nil)

        let mover = Mover()
        table.dataSource = mover
        let moving: any UITableViewDataSource = mover
        #expect(moving.numberOfSections?(in: table) == 2 && table.numberOfSections == 2)
        #expect(moving.responds(to: #selector(UITableViewDataSource.tableView(_:moveRowAt:to:))))
        // No `canMoveRowAt`: a source that moves rows shows the reorder control, as UIKit's does.
        #expect(moving._webCanMove(table, path))
        moving._webMove(table, path, IndexPath(row: 0, section: 1))
        #expect(mover.moves.count == 1 && mover.moves[0].1 == IndexPath(row: 0, section: 1))
        #expect(moving._webIndexTitles(table) == ["A", "B"])
    }
}
#endif
