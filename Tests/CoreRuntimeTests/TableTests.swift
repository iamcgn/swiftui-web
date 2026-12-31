// Table: the column width regimes (grow, shrink, overflow; fixed and flexible columns), the
// header and row painting (dividers, bands), selection by press and keys, and sorting by header
// presses. Layout against goldens is in GoldenFrameTests.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TableTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    static let bold13 = ResolvedFont(family: "system", size: 13, weight: .bold, italic: false, textStyle: nil)
    static let system11 = ResolvedFont(family: "system", size: 11, weight: .regular, italic: false, textStyle: nil)
    static let bold11 = ResolvedFont(family: "system", size: 11, weight: .bold, italic: false, textStyle: nil)

    struct Fruit: Identifiable, Sendable { let id: Int; let name: String; let color: String; let count: Int }
    static let fruits = [Fruit(id: 1, name: "Apple", color: "Red", count: 3), Fruit(id: 2, name: "Banana", color: "Yellow", count: 12),
                         Fruit(id: 3, name: "Cherry", color: "Red", count: 40)]

    private func runtime<V: View>(_ view: V, size: CGSize = CGSize(width: 360, height: 220)) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("Apple", 35.0), ("Banana", 45.0), ("Cherry", 41.5), ("Red", 23.5), ("Yellow", 38.5), ("3", 8.5), ("12", 14.0), ("40", 16.5),
                              ("Name", 35.5), ("Color", 33.0), ("Count", 36.0), ("Fruit", 30.0), ("1", 8.0), ("2", 8.0), ("11", 14.0), ("12", 14.0)] {
            entries[RecordedTextEngine.key(font: Self.system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
            entries[RecordedTextEngine.key(font: Self.bold13, width: nil, string: word)] = .init(width: width + 2, height: 16, firstBaseline: 13, lastBaseline: 13)
            entries[RecordedTextEngine.key(font: Self.system11, width: nil, string: word)] = .init(width: width - 4, height: 13, firstBaseline: 10.5, lastBaseline: 10.5)
            entries[RecordedTextEngine.key(font: Self.bold11, width: nil, string: word)] = .init(width: width - 2, height: 13, firstBaseline: 10.5, lastBaseline: 10.5)
        }
        // A section's title: the subheadline style, semibold, measured across the table.
        for (word, width) in [("Fruit", 28.0), ("More", 27.0)] {
            for proposed in ["328.0", "0.0", ""] {
                entries["style:subheadline:w600|\(proposed)|\(word)"] = .init(width: width, height: 13, firstBaseline: 10.5, lastBaseline: 10.5)
            }
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func relayout(_ r: Runtime, height: CGFloat = 220) { r.layout(in: CGSize(width: 360, height: height)) }
    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }
    private func press(_ r: Runtime, _ point: CGPoint) { r.pointerDown(at: point); r.pointerUp(at: point) }

    private func column(_ width: _TableColumnWidth = .automatic, sortable: Bool = false, index: Int = 0) -> _TableColumnDescriptor {
        _TableColumnDescriptor(title: "C", width: width, sortable: sortable, sortOrder: nil, index: index)
    }

    /// NSTableView's column rects under the bordered style (macOS 27.0.1): a, an automatic column;
    /// f, `width(80)`; m, `width(min: 40, ideal: 60, max: 100)`.
    @Test func borderedColumnPitches() {
        let measured: [(String, CGFloat, [CGFloat])] = [
            ("a", 200, [198.0]),
            ("a", 240, [238.0]),
            ("a", 300, [298.0]),
            ("a", 360, [358.0]),
            ("a", 361, [359.0]),
            ("a", 362, [360.0]),
            ("a", 363, [361.0]),
            ("a", 480, [478.0]),
            ("a", 600, [598.0]),
            ("aa", 200, [101.0, 97.0]),
            ("aa", 240, [121.0, 117.0]),
            ("aa", 300, [151.0, 147.0]),
            ("aa", 360, [181.0, 177.0]),
            ("aa", 361, [181.5, 177.5]),
            ("aa", 362, [182.0, 178.0]),
            ("aa", 363, [182.5, 178.5]),
            ("aa", 480, [241.0, 237.0]),
            ("aa", 600, [301.0, 297.0]),
            ("aaa", 200, [68.0, 67.0, 63.0]),
            ("aaa", 240, [81.0, 80.0, 77.0]),
            ("aaa", 300, [101.0, 100.0, 97.0]),
            ("aaa", 360, [121.0, 120.0, 117.0]),
            ("aaa", 361, [121.5, 120.5, 117.0]),
            ("aaa", 362, [122.0, 121.0, 117.0]),
            ("aaa", 363, [122.0, 121.0, 118.0]),
            ("aaa", 480, [161.0, 160.0, 157.0]),
            ("aaa", 600, [201.0, 200.0, 197.0]),
            ("aaaa", 200, [51.5, 50.5, 50.0, 46.0]),
            ("aaaa", 240, [61.5, 60.5, 60.0, 56.0]),
            ("aaaa", 300, [76.5, 75.5, 75.0, 71.0]),
            ("aaaa", 360, [91.5, 90.5, 90.0, 86.0]),
            ("aaaa", 361, [91.5, 90.5, 90.0, 87.0]),
            ("aaaa", 362, [92.0, 91.0, 90.5, 86.5]),
            ("aaaa", 363, [92.0, 91.0, 90.5, 87.5]),
            ("aaaa", 480, [121.5, 120.5, 120.0, 116.0]),
            ("aaaa", 600, [151.5, 150.5, 150.0, 146.0]),
            ("fa", 200, [95.0, 103.0]),
            ("fa", 240, [95.0, 143.0]),
            ("fa", 300, [95.0, 203.0]),
            ("fa", 360, [95.0, 263.0]),
            ("fa", 361, [95.0, 264.0]),
            ("fa", 362, [95.0, 265.0]),
            ("fa", 363, [95.0, 266.0]),
            ("fa", 480, [95.0, 383.0]),
            ("fa", 600, [95.0, 503.0]),
            ("af", 200, [104.0, 94.0]),
            ("af", 240, [144.0, 94.0]),
            ("af", 300, [204.0, 94.0]),
            ("af", 360, [264.0, 94.0]),
            ("af", 361, [265.0, 94.0]),
            ("af", 362, [266.0, 94.0]),
            ("af", 363, [267.0, 94.0]),
            ("af", 480, [384.0, 94.0]),
            ("af", 600, [504.0, 94.0]),
            ("aaaaa", 300, [61.5, 60.5, 60.0, 60.0, 56.0]),
            ("aaaaa", 360, [73.5, 72.5, 72.0, 72.0, 68.0]),
            ("aaaaa", 361, [73.5, 72.5, 72.0, 72.0, 69.0]),
            ("aaaaa", 362, [74.0, 73.0, 72.0, 72.0, 69.0]),
            ("aaaaa", 480, [97.5, 96.5, 96.0, 96.0, 92.0]),
            ("aaaaa", 600, [121.5, 120.5, 120.0, 120.0, 116.0]),
            ("aaaaaa", 300, [51.5, 50.5, 50.0, 50.0, 50.0, 46.0]),
            ("aaaaaa", 360, [61.5, 60.5, 60.0, 60.0, 60.0, 56.0]),
            ("aaaaaa", 361, [61.5, 60.5, 60.0, 60.0, 60.0, 57.0]),
            ("aaaaaa", 362, [62.0, 61.0, 60.0, 60.0, 60.0, 57.0]),
            ("aaaaaa", 480, [81.5, 80.5, 80.0, 80.0, 80.0, 76.0]),
            ("aaaaaa", 600, [101.5, 100.5, 100.0, 100.0, 100.0, 96.0]),
            ("faa", 300, [95.0, 103.0, 100.0]),
            ("faa", 360, [95.0, 133.0, 130.0]),
            ("faa", 361, [95.0, 133.5, 130.5]),
            ("faa", 362, [95.0, 134.0, 131.0]),
            ("faa", 480, [95.0, 193.0, 190.0]),
            ("faa", 600, [95.0, 253.0, 250.0]),
            ("aaf", 300, [102.5, 101.5, 94.0]),
            ("aaf", 360, [132.5, 131.5, 94.0]),
            ("aaf", 361, [133.0, 132.0, 94.0]),
            ("aaf", 362, [133.5, 132.5, 94.0]),
            ("aaf", 480, [192.5, 191.5, 94.0]),
            ("aaf", 600, [252.5, 251.5, 94.0]),
            ("afa", 300, [102.5, 97.0, 98.5]),
            ("afa", 360, [132.5, 97.0, 128.5]),
            ("afa", 361, [133.0, 97.0, 129.0]),
            ("afa", 362, [133.5, 97.0, 129.5]),
            ("afa", 480, [192.5, 97.0, 188.5]),
            ("afa", 600, [252.5, 97.0, 248.5]),
            ("faaa", 300, [95.0, 69.0, 69.0, 65.0]),
            ("faaa", 360, [95.0, 89.0, 89.0, 85.0]),
            ("faaa", 361, [95.0, 89.0, 89.0, 86.0]),
            ("faaa", 362, [95.0, 89.5, 89.5, 86.0]),
            ("faaa", 480, [95.0, 129.0, 129.0, 125.0]),
            ("faaa", 600, [95.0, 169.0, 169.0, 165.0]),
            ("maa", 300, [115.0, 93.0, 90.0]),
            ("maa", 360, [115.0, 123.0, 120.0]),
            ("maa", 361, [115.0, 123.5, 120.5]),
            ("maa", 362, [115.0, 124.0, 121.0]),
            ("maa", 480, [115.0, 183.0, 180.0]),
            ("maa", 600, [115.0, 243.0, 240.0]),
        ]
        for (kinds, width, pitches) in measured {
            let columns = kinds.map { kind in
                kind == "a" ? column() : kind == "f" ? column(.fixed(80)) : column(.flexible(min: 40, ideal: 60, max: 100))
            }
            let frames = TableNode.columnFrames(columns, width: width, options: _TableOptions(bordered: true))
            #expect(frames.map { $0.width + 3 } == pitches, "\(kinds) across \(width)")
        }
    }

    @Test func columnRegimes() {
        let auto = column()
        // Grow: the pitches fill the width less 15 and share the surplus, in half points.
        #expect(TableNode.columnFrames([auto, auto], width: 360).map(\.minX) == [8, 180.5])
        #expect(TableNode.columnFrames([auto, auto], width: 360).map(\.width) == [169.5, 169.5])
        #expect(TableNode.columnFrames([auto, auto, auto], width: 380).map(\.minX) == [8, 129.5, 251])
        #expect(TableNode.columnFrames([auto, auto, auto, auto], width: 600).map(\.minX) == [8, 154.5, 301, 447.5])
        // Shrink: ideals that do not fit lose 15 pt in all, while they fit the width alone.
        #expect(TableNode.columnFrames([auto, auto, auto], width: 360).map(\.minX) == [8, 120, 232])
        #expect(TableNode.columnFrames([auto, auto, auto], width: 360).map(\.width) == [109, 109, 109])
        #expect(TableNode.columnFrames([auto, auto], width: 240).map(\.minX) == [8, 117.5])
        #expect(TableNode.columnFrames([auto, auto, auto, auto], width: 480).map(\.minX) == [8, 121, 234, 347])
        // Overflow: the columns keep their 117 pt pitch.
        #expect(TableNode.columnFrames([auto, auto], width: 200).map(\.minX) == [8, 125])
        #expect(TableNode.columnFrames([auto, auto, auto], width: 350).map(\.minX) == [8, 125, 242])
        // Fixed columns are their width plus the 14 pt insets and never grow; flexible ones grow
        // to their maximum, the surplus passing to the rest.
        let fixed = column(.fixed(80)), flexible = column(.flexible(min: 40, ideal: 60, max: 100))
        #expect(TableNode.columnFrames([fixed, flexible, auto], width: 360).map(\.minX) == [8, 105, 209])
        #expect(TableNode.columnFrames([fixed, flexible, auto], width: 360).map(\.width) == [94, 101, 141])
        #expect(TableNode.columnFrames([flexible, auto], width: 360).map(\.minX) == [8, 125])
        #expect(TableNode.columnFrames([flexible, auto], width: 360).map(\.width) == [114, 225])
        #expect(TableNode.columnFrames([column(.flexible(min: 150, ideal: 200, max: nil)), auto], width: 360).map(\.minX) == [8, 230.5])
        #expect(TableNode.columnFrames([column(.flexible(min: nil, ideal: 60, max: nil)), auto], width: 360).map(\.minX) == [8, 160.5])
        #expect(TableNode.columnFrames([fixed, auto], width: 230).map(\.minX) == [8, 105])
        // Shrinking spares fixed columns and respects minimums.
        #expect(TableNode.columnFrames([flexible, auto], width: 200).map(\.minX) == [8, 77.5])
        #expect(TableNode.columnFrames([fixed, fixed], width: 200).map(\.minX) == [8, 105])
    }

    @Test func layoutAndPainting() {
        let r = runtime(Table(Self.fruits) {
            TableColumn("Name", value: \.name)
            TableColumn("Color") { Text($0.color)._probe("color\($0.id)") }
            TableColumn("Count") { Text("\($0.count)")._probe("count\($0.id)") }
        }._probe("table"))
        // The table fills its proposal; cells sit 8 pt into their columns, 4 pt into 24 pt rows from 33.
        #expect(r.probeFrames["table"] == CGRect(x: 0, y: 0, width: 360, height: 220))
        #expect(r.probeFrames["color1"] == CGRect(x: 128, y: 37, width: 23.5, height: 16))
        #expect(r.probeFrames["count3"] == CGRect(x: 240, y: 85, width: 16.5, height: 16))
        let painted = commands(r)
        // White ground, the header's bottom line at 27, dividers at the end of each 3 pt gap
        // (the last column's too: the shrunk columns leave room), alternating bands 10 pt in.
        #expect(painted.contains { $0.hasPrefix("fillRect(0, 0, 360, 220) #FFFFFF") })
        #expect(painted.contains { $0.hasPrefix("fillRect(0, 27, 360, 1.5) #000000") })
        for x in [119, 231, 340] {
            #expect(painted.contains { $0.hasPrefix("fillRect(\(x), 6, 1, 16) #000000") }, "divider at \(x)")
        }
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 57, width: 340, height: 24) })
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 201, width: 340, height: 24) })
        #expect(!_bands(r).contains { $0.rect == CGRect(x: 10, y: 33, width: 340, height: 24) })
        // Titles 10 pt into their columns; the sort-less header is regular weight.
        #expect(painted.contains { $0.hasPrefix("drawText(\"Name\"") && $0.contains(" at 18,") })
        #expect(painted.contains { $0.hasPrefix("drawText(\"Color\"") && $0.contains(" at 130,") })
        // A table without a selection is a plain group in the accessibility tree.
        #expect(r.semanticsTree().contains { $0.role == .group && $0.label == "Name, Color, Count" })
    }

    @Test func selectionByPressAndKeys() {
        let model = _TableSelectionBox()
        let r = runtime(Table(Self.fruits, selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            TableColumn("Name", value: \.name)
            TableColumn("Color", value: \.color)
        })
        let table = r.semanticsTree().first { $0.role == .list }!
        #expect(table.isFocusable)
        // A press on the second row selects it and focuses the table; the band is painted.
        press(r, CGPoint(x: 100, y: 70))
        #expect(model.selection == 2 && r.focusedIdentifier == table.identifier)
        relayout(r)
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 57, width: 340, height: 24) && $0.color == RGBA(r: 0, g: 100, b: 225) }, "the focused selection")
        // Header presses do not select; a press on the selected row toggles it off.
        press(r, CGPoint(x: 100, y: 10))
        #expect(model.selection == 2)
        press(r, CGPoint(x: 100, y: 70))
        #expect(model.selection == nil)
        // Arrow keys move the selection, Home/End jump.
        #expect(r.keyDown(KeyEvent(key: .downArrow)) && model.selection == 1)
        #expect(r.keyDown(KeyEvent(key: .downArrow)) && model.selection == 2)
        #expect(r.keyDown(KeyEvent(key: .end)) && model.selection == 3)
        #expect(r.keyDown(KeyEvent(key: .downArrow)) && model.selection == 3)
        #expect(r.keyDown(KeyEvent(key: .upArrow)) && model.selection == 2)
        #expect(r.keyDown(KeyEvent(key: .home)) && model.selection == 1)
        #expect(!r.keyDown(KeyEvent(key: .leftArrow)))

        // Shift extends a multiple selection from the anchor.
        let set = _TableSetBox()
        let m = runtime(Table(Self.fruits, selection: Binding(get: { set.selection }, set: { set.selection = $0 })) {
            TableColumn("Name", value: \.name)
        })
        press(m, CGPoint(x: 100, y: 40))
        #expect(set.selection == [1])
        #expect(m.keyDown(KeyEvent(key: .downArrow, modifiers: .shift)) && set.selection == [1, 2])
        #expect(m.keyDown(KeyEvent(key: .end, modifiers: .shift)) && set.selection == [1, 2, 3])
        #expect(m.keyDown(KeyEvent(key: .upArrow)) && set.selection == [2])
    }

    /// The corners: hidden headers start the rows 5 down; the bordered style runs its columns
    /// between 1 pt margins (the surplus to all but the last column), draws its border, a 1.5 pt
    /// line under the header and row separators, and no bands; `Table(of:rows:)` shows the rows
    /// it is given.
    @Test func hiddenHeadersBorderedAndRows() {
        let r = runtime(VStack(spacing: 8) {
            Table(Self.fruits) {
                TableColumn("Name") { Text($0.name)._probe("hiddenName\($0.id)") }
                TableColumn("Count") { Text("\($0.count)") }
            }
            .tableColumnHeaders(.hidden)
            .frame(height: 100)
            Table(Self.fruits) {
                TableColumn("Name", value: \.name)
                Group {
                    TableColumn("Color", value: \Fruit.color)
                    TableColumn("Count") { (fruit: Fruit) in Text("\(fruit.count)")._probe("count\(fruit.id)") }
                }
            }
            .alternatingRowBackgrounds(.disabled)
            .tableStyle(.bordered)
            .frame(height: 100)
            ._probe("bordered")
            Table(of: Fruit.self) {
                TableColumn("Name") { Text($0.name)._probe("rowName\($0.id)") }
            } rows: {
                TableRow(Self.fruits[0])
                TableRow(Self.fruits[2])
            }
            ._probe("rows")
        }, size: CGSize(width: 360, height: 316))
        #expect(r.probeFrames["hiddenName1"] == CGRect(x: 16, y: 9, width: 35, height: 16))
        #expect(r.probeFrames["count1"]?.minX == 250 && r.probeFrames["count1"]?.minY == 108 + 29 + 4)
        #expect(r.probeFrames["rowName1"]?.minY == 216 + 37 && r.probeFrames["rowName3"]?.minY == 216 + 61)
        #expect(r.probeFrames["rowName2"] == nil)
        let bordered = TableNode.columnFrames([column(), column(), column()], width: 360, options: _TableOptions(bordered: true))
        #expect(bordered.map(\.minX) == [1, 122, 242] && bordered.map(\.width) == [118, 117, 114])
        let painted = commands(r)
        #expect(painted.contains { $0.hasPrefix("fillRect(0, 108, 360, 1) #000000") }, "the top border")
        #expect(painted.contains { $0.hasPrefix("fillRect(359, 108, 1, 100) #000000") }, "the trailing border")
        #expect(painted.contains { $0.hasPrefix("fillRect(0, 136, 360, 1.5) #000000") }, "the header line under the bordered header")
        #expect(painted.contains { $0.hasPrefix("fillRect(0, 160, 360, 1) #000000") }, "the first row's separator")
        #expect(!_bands(r).contains { $0.rect == CGRect(x: 10, y: 161, width: 340, height: 24) }, "no bands in the bordered table")
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 29, width: 340, height: 24) }, "the hidden-header table's second band")
    }

    /// An outline table indents its first column, draws a chevron on rows with children, and
    /// expands them by a press on the chevron or the right arrow; its rows scroll by the wheel
    /// and follow the keyboard selection; header dividers drag the columns; a secondary press
    /// names the row for a context menu.
    @Test func outlineScrollingDragsAndContextRows() {
        let model = _TableSelectionBox()
        let r = runtime(_OutlineTable(model: model), size: CGSize(width: 360, height: 100))
        #expect(r.probeFrames["name1"]?.minX == 25 && r.probeFrames["name2"]?.minY == 61)
        var painted = commands(r)
        #expect(painted.filter { $0.hasPrefix("strokePath") }.count == 1, "one chevron: the group")
        // The chevron's press expands the group: the children follow at a level's indent.
        press(r, CGPoint(x: 19, y: 45))
        relayout(r, height: 100)
        #expect(r.probeFrames["name11"]?.minX == 41 && r.probeFrames["name11"]?.minY == 61 && r.probeFrames["name2"]?.minY == 109)
        let table = r.root.descendants(where: { $0 is TableNode }).first as! TableNode
        // Four rows do not fit 100 pt: the wheel scrolls them, bounded by the content.
        #expect(r.root.descendants(where: { $0 is TableNode }).first.map { ($0 as! TableNode).contentOffset } == .zero)
        r.scrollWheel(by: CGSize(width: 0, height: 20), at: CGPoint(x: 100, y: 60))
        relayout(r, height: 100)
        #expect(table.contentOffset.y == 20 && r.probeFrames["name2"]?.minY == 89)
        r.scrollWheel(by: CGSize(width: 0, height: 500), at: CGPoint(x: 100, y: 60))
        relayout(r, height: 100)
        #expect(table.contentOffset.y == 29, "33 + 4 rows of 24, less the 100 pt frame")
        // The keyboard selection scrolls back to the top; the left arrow collapses the group.
        press(r, CGPoint(x: 100, y: 90))
        #expect(model.selection == 2)
        for _ in 0..<4 { _ = r.keyDown(KeyEvent(key: .upArrow)) }
        relayout(r, height: 100)
        #expect(model.selection == 1 && table.contentOffset.y == 0)
        _ = r.keyDown(KeyEvent(key: .leftArrow))
        relayout(r, height: 100)
        #expect(r.probeFrames["name11"] == nil && r.probeFrames["name2"]?.minY == 61)
        // Dragging the first header divider (at 180 + 2 = 182 - 1) widens the column by 30.
        r.pointerDown(at: CGPoint(x: 181, y: 14))
        r.pointerMoved(to: CGPoint(x: 211, y: 14))
        r.pointerUp(at: CGPoint(x: 211, y: 14))
        relayout(r, height: 100)
        #expect(table.columnFrames.map(\.minX) == [8, 211], "the pitch 172.5 + 30, rounded")
        #expect(model.selection == 1, "a drag does not change the selection")
        // A context press names the row under it, or the selection when the row is selected.
        #expect(table.contextSelection(at: CGPoint(x: 100, y: 70)) == [2])
        #expect(table.contextSelection(at: CGPoint(x: 100, y: 45)) == [1])
        painted = commands(r)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Name\"") && $0.contains(" at 27,") }, "the title is indented too")
    }

    @Test func sortingByHeaderPresses() {
        let model = _TableSortBox()
        let r = runtime(_SortedFruits(model: model))
        // The sorted column's title is bold and carries the chevron; the sorted first column
        // draws a divider inside its leading edge.
        var painted = commands(r)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Name\"") && $0.contains("w700") })
        #expect(painted.contains { $0.hasPrefix("strokePath") })
        #expect(painted.contains { $0.hasPrefix("fillRect(9, 6, 1, 16) #000000") })
        // Pressing another sortable header sorts by it forward; again reverses; an unsortable
        // header does nothing. The rows follow the data the app re-sorts.
        press(r, CGPoint(x: 150, y: 10))
        #expect(model.order.count == 1 && model.order.first?.keyPath == \Fruit.count && model.order.first?.order == .forward)
        relayout(r)
        #expect(r.probeFrames["count1"]?.minY == 37 && r.probeFrames["count3"]?.minY == 85)
        press(r, CGPoint(x: 150, y: 10))
        #expect(model.order.first?.order == .reverse)
        relayout(r)
        #expect(r.probeFrames["count3"]?.minY == 37 && r.probeFrames["count1"]?.minY == 85)
        painted = commands(r)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Count\"") && $0.contains("w700") })
        #expect(!painted.contains { $0.hasPrefix("fillRect(9, 6, 1, 16)") })
        press(r, CGPoint(x: 300, y: 10))
        #expect(model.order.first?.keyPath == \Fruit.count && model.order.first?.order == .reverse)
    }

    /// A table of declared rows takes a selection and a sort order with no `of:` (FoodTruck's
    /// `Table(selection:sortOrder:) { ... } rows: { Section { ForEach(orders) { TableRow($0) } } }`):
    /// the rows show in the order given, and a header press sets the binding.
    @Test func declaredRowsTakeASelectionAndASortOrder() {
        let model = _TableSortBox()
        let r = runtime(_DeclaredSortedFruits(model: model))
        #expect(r.probeFrames["row1"]?.minY == 37 && r.probeFrames["row2"]?.minY == 61 && r.probeFrames["row3"]?.minY == 85)
        press(r, CGPoint(x: 150, y: 10))
        #expect(model.order.first?.keyPath == \Fruit.count && model.order.first?.order == .forward)
        press(r, CGPoint(x: 150, y: 10))
        #expect(model.order.first?.order == .reverse)
        relayout(r)
        #expect(r.probeFrames["row3"]?.minY == 37 && r.probeFrames["row1"]?.minY == 85)
    }

    /// Titled sections of rows pick their initializers from a string literal or a string, and
    /// a list's own titled section still picks the view one.
    @Test func titledSectionsOfRows() {
        let r = runtime(_TitledSectionFruits())
        #expect(r.probeFrames["name1"] != nil && r.probeFrames["name2"] != nil && r.probeFrames["name3"] != nil)
        // table/sections (macOS 27.0.1): a header row is 28 tall, the first from the rows' top
        // (33), a later one 20 below the rows before it; the rows under the top header band
        // from the second, those under a later header from the first.
        guard let table = r.root.descendants(where: { $0 is TableNode }).first as? TableNode else { Issue.record("no table"); return }
        #expect(table.view.rows.map(\.isHeader) == [true, false, false, false, true, false, false, false])
        #expect(table.rowFrame(0).minY == 33 && table.rowFrame(0).height == 28)
        #expect(table.rowFrame(1).minY == 61 && table.rowFrame(3).maxY == 133)
        #expect(table.rowFrame(4).minY == 153 && table.rowFrame(5).minY == 181)
        let painted = commands(r)
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 85, width: 340, height: 24) })
        #expect(!_bands(r).contains { $0.rect == CGRect(x: 10, y: 61, width: 340, height: 24) } && !_bands(r).contains { $0.rect.minX == 10 && $0.rect.minY == 33 })
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 181, width: 340, height: 24) } && !_bands(r).contains { $0.rect.minX == 10 && $0.rect.minY == 153 })
        // The title: where the first column's text starts, its baseline 18 below the row's top.
        #expect(painted.contains { $0.hasPrefix("drawText(\"Fruit\"") && $0.contains(" at 16,51 ") }, "\(painted.filter { $0.hasPrefix("drawText(") })")
        // A press on a header row selects nothing.
        let list = List { Section("Fruit") { Text("Apple") } }
        _ = list
    }

    /// A section without rows keeps its header, wherever it stands and when no section has rows
    /// (table/section-empty, macOS 27.0.1).
    @Test func sectionsWithoutRowsShowTheirHeaders() {
        func table(_ first: [Fruit], _ second: [Fruit], _ third: [Fruit]) -> (Runtime, TableNode)? {
            let r = runtime(Table(of: Fruit.self) {
                TableColumn("Name", value: \.name)
            } rows: {
                Section("Fruit") { ForEach(first) { TableRow($0) } }
                Section("More") { ForEach(second) { TableRow($0) } }
                Section("Fruit") { ForEach(third) { TableRow($0) } }
            }, size: CGSize(width: 360, height: 300))
            return (r.root.descendants(where: { $0 is TableNode }).first as? TableNode).map { (r, $0) }
        }
        guard let (r, mixed) = table([], [Self.fruits[0]], []), let (_, empty) = table([], [], []) else { Issue.record("no table"); return }
        #expect(mixed.view.rows.map(\.isHeader) == [true, true, false, true])
        #expect(mixed.rowFrame(0).minY == 33 && mixed.rowFrame(1).minY == 81 && mixed.rowFrame(2).minY == 109 && mixed.rowFrame(3).minY == 153)
        // The row under the second header is banded, and so is the first empty slot under the last.
        #expect(_bands(r).contains { $0.rect == CGRect(x: 10, y: 109, width: 340, height: 24) } && _bands(r).contains { $0.rect == CGRect(x: 10, y: 181, width: 340, height: 24) })
        #expect(empty.view.rows.map(\.isHeader) == [true, true, true])
        #expect(empty.rowFrame(0).minY == 33 && empty.rowFrame(1).minY == 81 && empty.rowFrame(2).minY == 129)
        #expect(Set(empty.view.rows.map(\.id)).count == 3)
    }

    /// Columns are typed by their row value, sort comparator, content and label, as SwiftUI's
    /// are, so an app can name a column's type (Hipstapaper's `TableColumn<Row, Never, V, Text>`).
    @Test func columnsAreTypedBySortContentAndLabel() {
        let name: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn("Name", value: \.name)
        let count: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn(Text("Count"), value: \.count) { Text("\($0.count)") }
        let color: TableColumn<Fruit, Never, Text, Text> = TableColumn("Color") { Text($0.color) }
        #expect(name._column.keyPath == (\Fruit.name as PartialKeyPath<Fruit>))
        #expect(count._column.title == "Count" && count._column.keyPath == (\Fruit.count as PartialKeyPath<Fruit>))
        #expect(color._column.keyPath == nil && color._column.makeComparator == nil)
        #expect(name.width(80)._column.width == .fixed(80))
        #expect(color.width(min: 40, ideal: 60, max: 100)._column.width == .flexible(min: 40, ideal: 60, max: 100))
        // A column kept in a property of an opaque content type lays out like an inline one.
        let r = runtime(_TypedColumnFruits())
        #expect(r.probeFrames["typed1"]?.minY == 37 && r.probeFrames["typed3"]?.minY == 85)
    }

    /// A column sorted by a comparator the app keeps (Hipstapaper's `TableColumn(title,
    /// sortUsing: .title)` with a `static var` of `KeyPathComparator`): it sorts by the
    /// comparator's key path, and the header sets the comparator's order.
    @Test func columnsSortedByAComparator() {
        let byCount = KeyPathComparator(\Fruit.count, order: .reverse)
        let count: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn("Count", sortUsing: byCount) { Text("\($0.count)") }
        #expect(count._column.title == "Count" && count._column.keyPath == (\Fruit.count as PartialKeyPath<Fruit>))
        let forward = count._column.makeComparator?(.forward)
        #expect(forward?.keyPath == (\Fruit.count as PartialKeyPath<Fruit>) && forward?.order == .forward)
        #expect(Self.fruits.sorted(using: count._column.makeComparator!(.reverse)).map(\.id) == [3, 2, 1])
        let name: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn(Text("Name"), sortUsing: KeyPathComparator(\Fruit.name)) { Text($0.name) }
        let title = String("Color")
        let color: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn(title, sortUsing: KeyPathComparator(\Fruit.color)) { Text($0.color) }
        #expect(name._column.title == "Name" && color._column.title == "Color")
    }

    /// A column is `TableColumnContent` of its row and comparator, so it can be passed to a
    /// generic function and kept in a property of opaque column content used in a table.
    @Test func columnsAreTableColumnContent() {
        func sortType<C: TableColumnContent>(_ column: C) -> Any.Type { C.TableColumnSortComparator.self }
        func rowType<C: TableColumnContent>(_ column: C) -> Any.Type { C.TableRowValue.self }
        let color: TableColumn<Fruit, Never, Text, Text> = TableColumn("Color") { Text($0.color) }
        #expect(ObjectIdentifier(sortType(color)) == ObjectIdentifier(Never.self))
        #expect(ObjectIdentifier(rowType(color)) == ObjectIdentifier(Fruit.self))
        let name: TableColumn<Fruit, KeyPathComparator<Fruit>, Text, Text> = TableColumn("Name", value: \.name)
        #expect(ObjectIdentifier(sortType(name)) == ObjectIdentifier(KeyPathComparator<Fruit>.self))
        let r = runtime(_OpaqueColumnFruits())
        #expect(r.probeFrames["opaque1"]?.minY == 37 && r.probeFrames["opaque3"]?.minY == 85)
        #expect(r.semanticsTree().contains { $0.role == .group && $0.label == "Name, Color" })
    }
}

/// A table whose columns are properties typed the way Hipstapaper names them.
struct _TypedColumnFruits: View {
    typealias Unsorted<V: View> = TableColumn<TableTests.Fruit, Never, V, Text>
    private var nameColumn: Unsorted<some View> {
        TableColumn("Name") { fruit in
            if fruit.count > 10 { Text(fruit.name).bold()._probe("typed\(fruit.id)") } else { Text(fruit.name)._probe("typed\(fruit.id)") }
        }
    }
    var body: some View {
        Table(TableTests.fruits) {
            nameColumn
            TableColumn("Color", value: \.color)
        }
    }
}

/// A table whose first column is a property of opaque column content, as SwiftUI documents
/// factoring columns out.
struct _OpaqueColumnFruits: View {
    private var nameColumn: some TableColumnContent<TableTests.Fruit, Never> {
        TableColumn("Name") { (fruit: TableTests.Fruit) in Text(fruit.name)._probe("opaque\(fruit.id)") }
    }
    var body: some View {
        Table(TableTests.fruits) {
            nameColumn
            TableColumn("Color", value: \.color)
        }
    }
}

/// Sorts its rows in its body, as an app does, so the table re-sorts when the order changes.
struct _SortedFruits: View {
    let model: _TableSortBox
    var body: some View {
        Table(TableTests.fruits.sorted(using: model.order), sortOrder: Binding(get: { model.order }, set: { model.order = $0 })) {
            TableColumn("Name", value: \.name) { Text($0.name)._probe("name\($0.id)") }
            TableColumn("Count", value: \.count) { Text("\($0.count)")._probe("count\($0.id)") }
            TableColumn("Color") { Text($0.color) }
        }._probe("table")
    }
}

/// Declared rows in a section, sorted by the app as FoodTruck's orders table sorts them.
struct _DeclaredSortedFruits: View {
    let model: _TableSortBox
    @State private var selection: Set<Int> = []
    var body: some View {
        Table(selection: $selection, sortOrder: Binding(get: { model.order }, set: { model.order = $0 })) {
            TableColumn("Name", value: \.name) { Text($0.name)._probe("row\($0.id)") }
            TableColumn("Count", value: \.count) { Text("\($0.count)") }
            TableColumn("Color") { Text($0.color) }
        } rows: {
            Section {
                ForEach(TableTests.fruits.sorted(using: model.order)) { fruit in
                    TableRow(fruit)
                }
            }
        }
    }
}

/// Titled sections of rows, keyed by a key path, next to a list's own titled section: both
/// pick their initializers from a string literal.
struct _TitledSectionFruits: View {
    var body: some View {
        Table(of: TableTests.Fruit.self) {
            TableColumn("Name") { Text($0.name)._probe("name\($0.id)") }
        } rows: {
            Section("Fruit") {
                ForEach(TableTests.fruits, id: \.id) { TableRow($0) }
            }
            Section(String("More")) {
                ForEach(TableTests.fruits) { TableRow($0) }
            }
        }
    }
}

@Observable @MainActor final class _TableSelectionBox { var selection: Int? }
@Observable @MainActor final class _TableSetBox { var selection: Set<Int> = [] }
@Observable @MainActor final class _TableSortBox { var order = [KeyPathComparator(\TableTests.Fruit.name)] }

/// An outline table over a tree with a selection.
struct _OutlineTable: View {
    struct Node: Identifiable { let id: Int; let name: String; let children: [Node]? }
    static let tree = [Node(id: 1, name: "Fruit", children: [Node(id: 11, name: "Apple", children: nil), Node(id: 12, name: "Banana", children: nil)]),
                       Node(id: 2, name: "Cherry", children: nil)]
    let model: _TableSelectionBox
    var body: some View {
        Table(Self.tree, children: \.children, selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            TableColumn("Name") { Text($0.name)._probe("name\($0.id)") }
            TableColumn("ID") { Text("\($0.id)") }
        }
    }
}
#endif
