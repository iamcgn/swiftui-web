// Grid runtime: rows of cells laid out on shared columns (Docs/elements/Grid.md).

/// A grid row: transparent for layout, its cells are its content's layout children.
@MainActor
package protocol _GridRowProviding: AnyObject {
    var _rowAlignment: VerticalAlignment? { get }
    var _cellNodes: [ViewNode] { get }
}

@MainActor
package final class GridRowNode<Content: View>: TypedNode<GridRow<Content>>, _GridRowProviding {
    package private(set) var child: TypedNode<Content>!

    init(_ context: _NodeContext<GridRow<Content>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: GridRow<Content>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: view.content, environment: environment, force: force)
    }

    package var _rowAlignment: VerticalAlignment? { view.alignment }
    package var _cellNodes: [ViewNode] { child.layoutChildren }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "GridRow" }
}

@MainActor
package final class GridNode<Content: View>: LayoutNode<Grid<Content>> {
    package private(set) var child: TypedNode<Content>!

    package typealias Cell = _GridPlanner.Cell
    package typealias Row = _GridPlanner.Row

    package private(set) var rows: [Row] = []

    package init(_ context: _NodeContext<Grid<Content>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: Grid<Content>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: view.content, environment: environment, force: force)
    }

    // MARK: Collecting

    /// Rows of cells: a `GridRow`'s cells, or a lone layout child as a row spanning every column.
    private func collect() -> ([Row], columns: Int) {
        var rows: [Row] = []
        func makeCell(_ node: ViewNode, column: Int, span: Int) -> Cell { _GridPlanner.makeCell(node, column: column, span: span) }
        func walk(_ node: ViewNode, wrap: @MainActor (ViewNode) -> ViewNode) {
            if let row = node as? any _GridRowProviding {
                var cells: [Cell] = []
                var column = 0
                for cellNode in row._cellNodes.map(wrap) {
                    let span = cellNode.layoutValue(for: GridCellColumnsKey.self)
                    cells.append(makeCell(cellNode, column: column, span: span))
                    column += span
                }
                rows.append(Row(cells: cells, alignment: row._rowAlignment))
                return
            }
            // A modifier on a row applies to each of its cells through the modifier's proxies.
            if let modifier = node as? any _UnaryLayoutModifier {
                let content = modifier.modifiedContent
                let hasRows = !content.descendants(where: { $0 is any _GridRowProviding }).isEmpty
                let children = content.layoutChildren
                let transparent = children.count == 1 ? children[0] === content : false
                if hasRows, !transparent {
                    var proxies: [ObjectIdentifier: ViewNode] = [:]
                    for (target, proxy) in zip(modifier.targets, node.layoutChildren) { proxies[ObjectIdentifier(target)] = proxy }
                    walk(content) { wrap(proxies[ObjectIdentifier($0)] ?? $0) }
                    return
                }
            }
            if node.isLayoutNode {
                rows.append(Row(cells: [makeCell(wrap(node), column: 0, span: 0)], alignment: nil))   // span 0: every column
                return
            }
            for structural in node.structuralChildren { walk(structural, wrap: wrap) }
        }
        walk(child) { $0 }
        let columns = _GridPlanner.resolveColumns(&rows)
        return (rows, columns)
    }

    // MARK: Planning

    private var planner: _GridPlanner { _GridPlanner(alignment: view.alignment, horizontalSpacing: view.horizontalSpacing, verticalSpacing: view.verticalSpacing) }

    private func plan(proposal: ProposedViewSize) -> _GridPlanner.Plan {
        let (rows, columns) = collect()
        return planner.plan(rows: rows, columns: columns, proposal: proposal)
    }
    // MARK: Layout

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize { plan(proposal: proposal).size }

    override package func layoutContents(proposal: ProposedViewSize) {
        // The plan for what was offered when it gave this size (a grid can come out wider
        // than its offer, and is laid out for the offer); else the plan for the size.
        var plan = plan(proposal: proposal)
        if abs(plan.size.width - frame.width) > 0.5 || abs(plan.size.height - frame.height) > 0.5 {
            plan = self.plan(proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
        rows = plan.rows
        for row in rows {
            for cell in row.cells {
                cell.node.place(at: cell.frame.origin, anchor: .topLeading, proposal: ProposedViewSize(cell.frame.size), by: self)
            }
        }
    }

    /// A grid asks for what its cells ask for, as a stack does: the first row's above, the last
    /// row's below, the outer columns' at the sides (`layout/spacing-reach`).
    override package var layoutSpacing: ViewSpacing {
        let (rows, columns) = collect()
        return _GridPlanner.spacing(rows: rows, columns: columns)
    }

    override package var paintedChildren: [ViewNode] { rows.flatMap { $0.cells.map(\.node) } }
    override package var structuralChildren: [ViewNode] { [child] }
    override package var nodeDescription: String { "Grid" }
}

/// The grid arithmetic shared by `Grid` and `GridLayout` (Docs/elements/Grid.md): rows of cells
/// over nodes, column widths from rigid and flexible cells, spans, gaps, alignment guides.
@MainActor
package struct _GridPlanner {
    package let alignment: Alignment
    package let horizontalSpacing: CGFloat?
    package let verticalSpacing: CGFloat?

    package init(alignment: Alignment, horizontalSpacing: CGFloat?, verticalSpacing: CGFloat?) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    package struct Cell {
        package let node: ViewNode
        package let column: Int
        package let span: Int
        package let ideal: CGSize
        package let flexibleWidth: Bool
        package let sizedHorizontally: Bool
        package let sizedVertically: Bool
        /// The narrowest the cell goes (its width offered none), for a grid offered less than
        /// its ideal width.
        package let minWidth: CGFloat
        /// The widest the cell goes (its width offered everything).
        package let maxWidth: CGFloat
        /// A `Spacer` (its ideal size is its minimum length): it takes what the grid has left
        /// over, not a share of the offer as other flexible cells do.
        package let isSpacer: Bool
        package var frame: CGRect = .zero

        package init(node: ViewNode, column: Int, span: Int, ideal: CGSize, flexibleWidth: Bool, sizedHorizontally: Bool, sizedVertically: Bool, minWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, isSpacer: Bool = false) {
            self.node = node; self.column = column; self.span = span; self.ideal = ideal; self.isSpacer = isSpacer
            self.flexibleWidth = flexibleWidth; self.sizedHorizontally = sizedHorizontally; self.sizedVertically = sizedVertically
            self.minWidth = minWidth ?? ideal.width
            self.maxWidth = maxWidth ?? ideal.width
        }
    }

    package struct Row {
        package var cells: [Cell]
        package let alignment: VerticalAlignment?
        package var y: CGFloat = 0
        package var height: CGFloat = 0
        package init(cells: [Cell], alignment: VerticalAlignment?) { self.cells = cells; self.alignment = alignment }
    }

    package struct Plan {
        package var rows: [Row]
        package var columnWidths: [CGFloat]
        package var columnGaps: [CGFloat]
        package var size: CGSize
    }

    /// A cell for a node: its ideal size, whether it stretches, which axes size it.
    package static func makeCell(_ node: ViewNode, column: Int, span: Int) -> Cell {
        let unsized = node.layoutValue(for: GridCellUnsizedAxesKey.self)
        let ideal = node.sizeThatFits(.unspecified)
        let wide = node.sizeThatFits(ProposedViewSize(width: ideal.width + 1000, height: nil)).width
        let narrow = min(ideal.width, node.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width)
        // Only a cell that does not size its column is asked what it takes of everything.
        let widest = unsized.contains(.horizontal) ? node.sizeThatFits(ProposedViewSize(width: .infinity, height: nil)).width : wide
        return Cell(node: node, column: column, span: span, ideal: ideal, flexibleWidth: wide > ideal.width + 0.5,
                    sizedHorizontally: !unsized.contains(.horizontal), sizedVertically: !unsized.contains(.vertical), minWidth: narrow, maxWidth: widest, isSpacer: node.isSpacer)
    }

    /// The distances a grid of these rows keeps from its neighbours.
    package static func spacing(rows: [Row], columns: Int) -> ViewSpacing {
        var spacing = ViewSpacing(minima: [:])
        for (index, row) in rows.enumerated() {
            for cell in row.cells {
                var edges: Edge.Set = []
                if index == 0 { edges.insert(.top) }
                if index == rows.count - 1 { edges.insert(.bottom) }
                if cell.column == 0 { edges.insert(.leading) }
                if cell.column + cell.span >= columns { edges.insert(.trailing) }
                spacing.formUnion(cell.node.layoutSpacing, edges: edges)
            }
        }
        return spacing
    }

    /// The column count of rows whose span-0 cells (a lone view as a row) are then widened to it.
    package static func resolveColumns(_ rows: inout [Row]) -> Int {
        let columns = max(1, rows.map { $0.cells.reduce(0) { $0 + max($1.span, 1) } }.max() ?? 1)
        for index in rows.indices {
            for cellIndex in rows[index].cells.indices where rows[index].cells[cellIndex].span == 0 {
                let cell = rows[index].cells[cellIndex]
                rows[index].cells[cellIndex] = Cell(node: cell.node, column: 0, span: columns, ideal: cell.ideal, flexibleWidth: cell.flexibleWidth,
                                                    sizedHorizontally: cell.sizedHorizontally, sizedVertically: cell.sizedVertically, minWidth: cell.minWidth, maxWidth: cell.maxWidth, isSpacer: cell.isSpacer)
            }
        }
        return columns
    }

    /// What the lines (columns or rows) of spacers come to, as measured on macOS 27
    /// (`grid/spacers`, `grid/spacer-priorities`): they share the leftover equally, the one
    /// with the largest floor (its minimum length, its other cells) first, each at least its
    /// floor: of 86 pt a spacer of 70 at least takes 70 and one of 10 the 16 left; of 72 they
    /// are 70 and 10 and the grid is over. Spacers of a layout priority above the default are
    /// served first with everything but the gaps (182 of 200 beside two 30 pt cells, which
    /// keep their widths, so the grid overflows), and the other spacers keep their floors.
    package static func spacerShares(_ lines: [Int], floors: [CGFloat], priorities: [Double], leftover: CGFloat, available: CGFloat) -> [CGFloat] {
        var result = floors
        if let top = priorities.max(), top > 0 {
            let first = lines.indices.filter { priorities[$0] == top }
            for i in first { result[i] = max(floors[i], available / CGFloat(first.count)) }
            return result
        }
        var left = leftover
        var count = lines.count
        for i in lines.indices.sorted(by: { floors[$0] != floors[$1] ? floors[$0] > floors[$1] : $0 < $1 }) {
            result[i] = max(floors[i], left / CGFloat(count))
            left -= result[i]
            count -= 1
        }
        return result
    }

    package func plan(rows: [Row], columns: Int, proposal: ProposedViewSize) -> Plan {
        var rows = rows
        guard !rows.isEmpty else { return Plan(rows: [], columnWidths: [], columnGaps: [], size: .zero) }

        // Column gaps: explicit, else the widest horizontal spacing distance between neighbours.
        // Neighbours that ask for none get none (a spacer beside a colour); the default is only
        // for a gap no two cells meet at.
        var gaps = Array(repeating: horizontalSpacing ?? PlatformMetrics.defaultSpacing, count: max(columns - 1, 0))
        var met = Array(repeating: false, count: gaps.count)
        if horizontalSpacing == nil {
            for row in rows {
                for (a, b) in zip(row.cells, row.cells.dropFirst()) where a.column + a.span - 1 < columns - 1 {
                    let gap = a.column + a.span - 1
                    gaps[gap] = max(met[gap] ? gaps[gap] : 0, a.node.layoutSpacing.distance(to: b.node.layoutSpacing, along: .horizontal))
                    met[gap] = true
                }
            }
        }

        // Rigid column widths from single-column sized cells; flexibility from flexible ones.
        var rigid = Array(repeating: CGFloat(0), count: columns)
        var flexible = Array(repeating: false, count: columns)
        var flexibleSpans: [(column: Int, span: Int, priority: Double)] = []
        var rigidSpans: [(column: Int, span: Int, width: CGFloat)] = []
        // Spacers, as measured on macOS 27 (`grid/spacers`): a spacer's column is as wide as
        // its other cells and the spacer's minimum length, and takes what the grid has left
        // over once every column has its width.
        var spacerColumn = Array(repeating: false, count: columns)
        var spacerMinimum = Array(repeating: CGFloat(0), count: columns)
        var spacerSpans: [(column: Int, span: Int, minimum: CGFloat)] = []
        var spacerPriority = Array(repeating: -Double.infinity, count: columns)
        for row in rows {
            for cell in row.cells where cell.isSpacer {
                if cell.span != 1 {
                    spacerSpans.append((cell.column, cell.span, cell.ideal.width))
                } else {
                    // One that does not size its column still gives it its minimum length.
                    spacerMinimum[cell.column] = max(spacerMinimum[cell.column], cell.ideal.width)
                    if cell.sizedHorizontally {
                        spacerColumn[cell.column] = true
                        spacerPriority[cell.column] = max(spacerPriority[cell.column], cell.node.layoutPriority)
                    }
                }
            }
        }
        for row in rows {
            for cell in row.cells where cell.sizedHorizontally && !cell.isSpacer {
                if cell.span == 1 {
                    if cell.flexibleWidth { flexible[cell.column] = true } else { rigid[cell.column] = max(rigid[cell.column], cell.ideal.width) }
                } else if cell.flexibleWidth {
                    flexibleSpans.append((cell.column, cell.span, cell.node.layoutPriority))
                } else {
                    rigidSpans.append((cell.column, cell.span, cell.ideal.width))
                }
            }
        }
        // A cell that does not size its column (`gridCellUnsizedAxes`) is not given a share of
        // the offer, but the column holds what the cell cannot do without: its least width when
        // the grid is offered one, its ideal when it is offered none and all it takes when it is
        // offered everything (measured on macOS 27.0.1, `grid/unsized`: a 70 pt box makes its
        // column 70, a view of 40 to 90 with an ideal of 50 makes it 40, 50 and 90).
        var growsWide = false
        func unsizedWidth(_ cell: Cell) -> CGFloat {
            guard let offered = proposal.width else { return cell.ideal.width }
            guard offered == .infinity else { return cell.minWidth }
            if cell.maxWidth == .infinity { growsWide = true; return cell.minWidth }
            return cell.maxWidth
        }
        for row in rows {
            for cell in row.cells where !cell.sizedHorizontally {
                let width = unsizedWidth(cell)
                if cell.isSpacer { continue }
                if cell.span == 1 { rigid[cell.column] = max(rigid[cell.column], width) } else { rigidSpans.append((cell.column, cell.span, width)) }
            }
        }
        for row in rows {
            // A growing cell across columns holds them apart too, to its least width, or its ideal
            // when the grid is offered none.
            for cell in row.cells where cell.sizedHorizontally && cell.flexibleWidth && cell.span > 1 && !cell.isSpacer {
                rigidSpans.append((cell.column, cell.span, proposal.width == nil ? cell.ideal.width : cell.minWidth))
            }
        }
        func gapsWithin(_ column: Int, _ span: Int) -> CGFloat { (column..<(column + span - 1)).reduce(0) { $0 + gaps[$1] } }
        var widths = rigid
        // A rigid spanning cell wider than its columns spreads the extra equally over them; over
        // the ones no one-column cell sits in when there are such (measured, `grid/forms`: a
        // span past the last column leaves the columns with cells at their widths).
        var occupied = Array(repeating: false, count: columns)
        for row in rows { for cell in row.cells where cell.span == 1 { occupied[cell.column] = true } }
        func hold(_ needed: CGFloat, column: Int, span: Int, in widths: inout [CGFloat]) {
            let all = Array(column..<(column + span))
            let have = all.reduce(0) { $0 + widths[$1] } + gapsWithin(column, span)
            guard needed > have else { return }
            let empty = all.filter { !occupied[$0] }
            let takers = empty.isEmpty ? all : empty
            let extra = (needed - have) / CGFloat(takers.count)
            for c in takers { widths[c] += extra }
        }
        for span in rigidSpans { hold(span.width, column: span.column, span: span.span, in: &widths) }
        let totalGaps = gaps.reduce(0, +)
        // The widths without the spacers: what the leftover is counted from.
        var withoutSpacers = widths
        for c in widths.indices { widths[c] = max(widths[c], spacerMinimum[c]) }
        // What each column can give up, and its priority: the narrowest and the highest of its
        // one-column cells.
        var narrowest = Array(repeating: CGFloat(0), count: columns)
        var priority = Array(repeating: -Double.infinity, count: columns)
        for row in rows {
            for cell in row.cells where cell.sizedHorizontally && cell.span == 1 {
                narrowest[cell.column] = max(narrowest[cell.column], cell.minWidth)
                priority[cell.column] = max(priority[cell.column], cell.node.layoutPriority)
            }
            for cell in row.cells where !cell.sizedHorizontally && cell.span == 1 { narrowest[cell.column] = max(narrowest[cell.column], cell.isSpacer ? cell.ideal.width : cell.minWidth) }
        }
        // A column of cells that do not size it is shared out with those of the default priority.
        for c in priority.indices where priority[c] == -.infinity && occupied[c] { priority[c] = 0 }
        // What a column's growing cells need at the least (a `frame(minWidth:)`).
        var growingMinimum = Array(repeating: CGFloat(0), count: columns)
        for row in rows {
            for cell in row.cells where cell.sizedHorizontally && cell.span == 1 && cell.flexibleWidth { growingMinimum[cell.column] = max(growingMinimum[cell.column], cell.minWidth) }
        }
        // A cell across columns holds them apart to its least width, however little is offered.
        for row in rows {
            for cell in row.cells where cell.span > 1 && !cell.isSpacer {
                hold(cell.minWidth, column: cell.column, span: cell.span, in: &narrowest)
            }
        }
        // A column counts as flexible in the sharing when a cell that does not size it
        // (`gridCellUnsizedAxes`) is flexible, though it keeps its width (measured,
        // `grid/forms`: beside such a column a flexible one takes half, not the rest).
        // It is served with what the cell could take beyond its least: one that stops growing
        // goes before the flexible columns, which share what it leaves (`grid/unsized`).
        var seemsFlexible = Array(repeating: false, count: columns)
        var unsizedStretch = Array(repeating: CGFloat(0), count: columns)
        for row in rows {
            for cell in row.cells where !cell.sizedHorizontally && cell.span == 1 && cell.flexibleWidth && !flexible[cell.column] && !cell.isSpacer {
                seemsFlexible[cell.column] = true
                unsizedStretch[cell.column] = max(unsizedStretch[cell.column], cell.maxWidth - cell.minWidth)
            }
        }
        let topSpacerPriority = widths.indices.filter { spacerColumn[$0] && !flexible[$0] }.map { spacerPriority[$0] }.max() ?? -Double.infinity
        var topSpacers: [Int] = []
        var spacerShare: CGFloat?
        if let available = proposal.width.flatMap({ $0.isFinite ? $0 - totalGaps : nil }) {
            let flexibleColumns = flexible.indices.filter { flexible[$0] }
            let squeezed = available < widths.reduce(0, +) - 0.0001 && widths.indices.contains { narrowest[$0] < widths[$0] }
            if !flexibleColumns.isEmpty || squeezed {
                // As measured on macOS 27 (`grid/forms`): the columns of the highest layout
                // priority are served first with everything there is, the next with what is
                // left. Among them the columns that cannot change keep their widths and the
                // others share the rest, the least flexible first, each taking its share
                // within its bounds: a flexible column at least its cells' least width, a
                // column of cells that only shrink (a frame with a minimum, a text) between
                // its narrowest and its ideal.
                var remaining = available
                // A flexible cell across columns whose priority no column shares is served at
                // its turn with what is left, the extra spread equally over its columns, which
                // then keep their widths (measured, `grid/spacer-priorities`: a span of
                // priority 1 over 20 and 30 pt columns in 168 makes them 79 and 89, and the
                // flexible column beside it is left its cells' 20).
                var claimed = Array(repeating: false, count: columns)
                topSpacers = widths.indices.filter { spacerColumn[$0] && !flexible[$0] && spacerPriority[$0] == topSpacerPriority }
                for level in Set(priority + flexibleSpans.map(\.priority)).sorted(by: >) {
                    if !widths.indices.contains(where: { priority[$0] == level }) {
                        for span in flexibleSpans where span.priority == level {
                            let covered = Array(span.column..<(span.column + span.span)).filter { !claimed[$0] }
                            guard !covered.isEmpty else { continue }
                            let extra = (remaining - covered.reduce(0) { $0 + widths[$1] }) / CGFloat(covered.count)
                            for c in covered {
                                if extra > 0 { widths[c] += extra }
                                claimed[c] = true
                                remaining -= widths[c]
                            }
                        }
                        remaining = max(0, remaining)
                        continue
                    }
                    let group = widths.indices.filter { priority[$0] == level && !claimed[$0] }
                    let peers = level > 0 && level == topSpacerPriority ? topSpacers : []
                    let elastic = group.filter { flexible[$0] || seemsFlexible[$0] || narrowest[$0] < widths[$0] }
                    var left = remaining - group.filter { !elastic.contains($0) && !peers.contains($0) }
                        .reduce(0) { $0 + (spacerColumn[$1] ? withoutSpacers[$1] : widths[$1]) }   // a spacer's least length is not taken from what is shared
                    var count = elastic.count
                    // Others of the same priority count in the sharing (measured,
                    // `grid/priority-pairs`): each column a flexible cell of this priority
                    // spans, which then takes what the columns leave (in 168 a flexible
                    // column is 56 and a span over 20 and 30 pt columns makes them 51 and
                    // 61), and each column of spacers of this priority when it is the
                    // highest above the default (a spacer and a flexible column of priority
                    // 1 in 188 are 94 each, beside a 30 pt cell that keeps its width).
                    let spanned = Set(flexibleSpans.filter { $0.priority == level }.flatMap { Array($0.column..<($0.column + $0.span)) })
                        .filter { !claimed[$0] && !group.contains($0) }
                    if !elastic.isEmpty {
                        count += spanned.count + peers.count
                        if !peers.isEmpty { spacerShare = max(0, left / CGFloat(count)) }
                    }
                    func stretch(_ c: Int) -> CGFloat { flexible[c] ? .infinity : seemsFlexible[c] ? unsizedStretch[c] : widths[c] - narrowest[c] }
                    func least(_ c: Int) -> CGFloat { seemsFlexible[c] ? .infinity : narrowest[c] }
                    // Of those that grow without end the one whose growing cells need most goes
                    // first, as in a stack (`grid/minimums`).
                    func before(_ a: Int, _ b: Int) -> Bool {
                        if stretch(a) != stretch(b) { return stretch(a) < stretch(b) }
                        if growingMinimum[a] != growingMinimum[b] { return growingMinimum[a] > growingMinimum[b] }
                        return least(a) != least(b) ? least(a) < least(b) : a < b
                    }
                    for c in elastic.sorted(by: before) {
                        let share = max(0, left / CGFloat(count))
                        let width = seemsFlexible[c] ? widths[c] : flexible[c] ? max(narrowest[c], share) : min(widths[c], max(narrowest[c], share))
                        widths[c] = width
                        left -= width
                        count -= 1
                    }
                    remaining = max(0, remaining - group.reduce(0) { $0 + widths[$1] })
                    for span in flexibleSpans where span.priority == level && !elastic.isEmpty {
                        let covered = Array(span.column..<(span.column + span.span)).filter { !claimed[$0] && !group.contains($0) }
                        guard !covered.isEmpty else { continue }
                        let extra = (remaining - covered.reduce(0) { $0 + widths[$1] }) / CGFloat(covered.count)
                        for c in covered {
                            if extra > 0 { widths[c] += extra }
                            claimed[c] = true
                            remaining -= widths[c]
                        }
                        remaining = max(0, remaining)
                    }
                }
            } else if let span = flexibleSpans.first {
                // A flexible spanning cell fills the proposal; the extra spreads equally over its columns.
                let used = widths.reduce(0, +)
                if available > used {
                    let extra = (available - used) / CGFloat(span.span)
                    for c in span.column..<(span.column + span.span) { widths[c] += extra }
                }
            }
        } else if proposal.width == .infinity {
            // Offered all the width there is, a grid with something flexible across takes it
            // (so a stack gives it the room its siblings leave: a `Divider` between rows).
            growsWide = growsWide || flexible.contains(true) || !flexibleSpans.isEmpty || spacerColumn.contains(true) || !spacerSpans.isEmpty
        }
        // Offered no width, a flexible column is as wide as its widest cell's ideal (measured,
        // `grid/flexible-rows`: two columns of colours under `fixedSize()` are 10 each).
        if proposal.width == nil {
            for row in rows {
                for cell in row.cells where cell.sizedHorizontally && cell.span == 1 && cell.flexibleWidth && !cell.isSpacer {
                    widths[cell.column] = max(widths[cell.column], cell.ideal.width)
                }
            }
        }
        // The spacers' turn: the columns of spacers share what the offer leaves once every
        // column has its width without them (a spacer under a 50 pt cell between two 30 pt
        // columns in 200 is 78 wide, not 128, and the grid 150), and a column is the wider of
        // that and its cells. Beside a flexible column nothing is left.
        let finiteAvailable = proposal.width.flatMap { $0.isFinite ? $0 - totalGaps : nil }
        for c in widths.indices where !(spacerColumn[c] && !flexible[c]) || widths[c] < withoutSpacers[c] { withoutSpacers[c] = widths[c] }
        let spacerColumns = widths.indices.filter { spacerColumn[$0] && !flexible[$0] }
        if let available = finiteAvailable, !spacerColumns.isEmpty {
            let shared = Self.spacerShares(spacerColumns, floors: spacerColumns.map { widths[$0] }, priorities: spacerColumns.map { spacerPriority[$0] },
                                           leftover: available - withoutSpacers.reduce(0, +), available: spacerShare.map { $0 * CGFloat(topSpacers.count) } ?? available)
            for (c, width) in zip(spacerColumns, shared) { widths[c] = width }
        }
        // A spacer across columns (one between rows) is offered the leftover and the gaps it
        // covers, and widens its columns equally when it comes out wider than they are
        // (measured: one of 100 pt at least under 30 and 50 pt columns in 200 is 120).
        for span in spacerSpans {
            let covered = Array(span.column..<(span.column + span.span))
            let inner = gapsWithin(span.column, span.span)
            let have = covered.reduce(0) { $0 + widths[$1] } + inner
            let offered = finiteAvailable.map { $0 - withoutSpacers.reduce(0, +) + inner } ?? 0
            let want = max(span.minimum, offered)
            if want > have {
                let extra = (want - have) / CGFloat(covered.count)
                for c in covered { widths[c] += extra; withoutSpacers[c] += extra }
            }
        }
        let columnX: [CGFloat] = widths.indices.map { c in (0..<c).reduce(0) { $0 + widths[$1] + gaps[$1] } }
        let totalWidth = widths.reduce(0, +) + totalGaps

        // Rows: cell sizes for their column widths, heights and vertical guides.
        func width(of cell: Cell) -> CGFloat { (cell.column..<(cell.column + cell.span)).reduce(0) { $0 + widths[$1] } + gapsWithin(cell.column, cell.span) }
        var rowGaps = Array(repeating: CGFloat(0), count: rows.count)
        // A row is flexible when a cell that sizes it grows with the height it is offered; its
        // rigid height is what its other cells need.
        var rowFlexible = Array(repeating: false, count: rows.count)
        var rowSeemsFlexible = Array(repeating: false, count: rows.count)
        var rowRigid = Array(repeating: CGFloat(0), count: rows.count)
        // The tallest a flexible row gets: that of its tallest growing cell, where every one of
        // them stops growing (a `frame(maxHeight:)`).
        var rowMost = Array(repeating: CGFloat.infinity, count: rows.count)
        var rowHeights = Array(repeating: CGFloat(0), count: rows.count)
        var rowPriority = Array(repeating: -Double.infinity, count: rows.count)
        // What the growing cells need at the least, and how much the cells that do not size the
        // row could take beyond theirs.
        var rowGrowingMinimum = Array(repeating: CGFloat(0), count: rows.count)
        var rowUnsizedStretch = Array(repeating: CGFloat(0), count: rows.count)
        var rowHasSpacer = Array(repeating: false, count: rows.count)
        var rowSpacerPriority = Array(repeating: -Double.infinity, count: rows.count)
        var rowWithoutSpacers = Array(repeating: CGFloat(0), count: rows.count)
        var unsizedGrowsTall = false
        for index in rows.indices {
            let guide = (rows[index].alignment ?? alignment.vertical).key
            var rowGuide: CGFloat = 0
            var dims: [ViewDimensions] = []
            var grows: [Bool] = []
            for cell in rows[index].cells {
                let cellWidth = width(of: cell)
                var d = cell.node.dimensions(in: ProposedViewSize(width: cellWidth, height: nil))
                // A cell that does not size its row holds it as its column: at its least height
                // when the grid is offered one, at all it takes when it is offered everything.
                if !cell.sizedVertically, !cell.isSpacer, let offered = proposal.height {
                    let held = cell.node.dimensions(in: ProposedViewSize(width: cellWidth, height: offered == .infinity ? .infinity : 0))
                    if held.height.isFinite { d = held } else { unsizedGrowsTall = true }
                }
                dims.append(d)
                let tall = cell.node.sizeThatFits(ProposedViewSize(width: cellWidth, height: d.height + 1000)).height
                let grow = tall > d.height + 0.5
                grows.append(cell.sizedVertically && grow && !cell.isSpacer)
                if cell.sizedVertically && grow && !cell.isSpacer {
                    if proposal.height != nil { rowGrowingMinimum[index] = max(rowGrowingMinimum[index], cell.node.sizeThatFits(ProposedViewSize(width: cellWidth, height: 0)).height) }
                    let most = tall < d.height + 999.5 ? tall : .infinity
                    rowMost[index] = rowMost[index] == .infinity && !grows.dropLast().contains(true) ? most : max(rowMost[index], most)
                }
                if grow && !cell.sizedVertically && !cell.isSpacer {
                    rowSeemsFlexible[index] = true
                    rowUnsizedStretch[index] = max(rowUnsizedStretch[index], tall < d.height + 999.5 ? tall - d.height : .infinity)
                }
                if cell.isSpacer && cell.sizedVertically {
                    rowHasSpacer[index] = true
                    rowSpacerPriority[index] = max(rowSpacerPriority[index], cell.node.layoutPriority)
                }
                if cell.sizedVertically { rowPriority[index] = max(rowPriority[index], cell.node.layoutPriority) }
                rowGuide = max(rowGuide, d[guide])
            }
            let plainGuide = zip(rows[index].cells, dims).reduce(CGFloat(0)) { $1.0.isSpacer ? $0 : max($0, $1.1[guide]) }
            var height: CGFloat = 0, rigidHeight: CGFloat = 0, plainHeight: CGFloat = 0
            for ((cell, d), grow) in zip(zip(rows[index].cells, dims), grows) {
                let needed = rowGuide - d[guide] + (cell.sizedVertically || !cell.isSpacer ? d.height : cell.ideal.height)
                height = max(height, needed)
                if !grow { rigidHeight = max(rigidHeight, needed) }
                if !cell.isSpacer { plainHeight = max(plainHeight, plainGuide - d[guide] + (cell.sizedVertically || !cell.isSpacer ? d.height : cell.ideal.height)) }
            }
            rowHeights[index] = height
            rowWithoutSpacers[index] = plainHeight
            rowRigid[index] = max(rigidHeight, rowGrowingMinimum[index])
            rowFlexible[index] = grows.contains(true)
            rowMost[index] = max(rowMost[index], rowRigid[index])
            if index > 0 {
                if let explicit = verticalSpacing {
                    rowGaps[index] = explicit
                } else {
                    // The widest spacing distance between the cells stacked in each column.
                    var widest: CGFloat = 0
                    for below in rows[index].cells {
                        for above in rows[index - 1].cells where above.column < below.column + below.span && below.column < above.column + above.span {
                            widest = max(widest, above.node.layoutSpacing.distance(to: below.node.layoutSpacing, along: .vertical))
                        }
                    }
                    rowGaps[index] = widest
                }
            }
        }
        // Offered a height, the flexible rows share what the others leave, each at least its
        // rigid cells' height (measured, `grid/forms`: two flexible rows over a 10 pt one in
        // 80 pt are 29 each).
        var fixedHeight = Array(repeating: false, count: rows.count)
        let availableHeight = proposal.height.flatMap { $0.isFinite ? $0 - rowGaps.reduce(0, +) : nil }
        if let available = availableHeight, rowFlexible.contains(true) {
            // A row with a flexible cell that does not size it counts in the sharing and keeps
            // its height, as the columns do. The rows of the highest layout priority are served
            // first with everything there is, the next with what is left, as the columns are
            // (measured, `grid/spacers`: a row of priority 1 takes 98 of 110, a flexible row
            // beside it none and a 10 pt row its 10, so the grid is 10 pt over).
            var budget = available
            for level in Set(rowPriority).sorted(by: >) {
                let group = rows.indices.filter { rowPriority[$0] == level }
                let sharing = group.filter { rowFlexible[$0] || rowSeemsFlexible[$0] }
                var remaining = budget - group.filter { !sharing.contains($0) }.reduce(0) { $0 + rowHeights[$1] }
                var left = sharing.count
                // The row that needs least goes first (measured: a flexible row over a 30 pt cell
                // and one over a 10 pt cell in 54 pt are 30 and 27, the grid 3 pt over).
                func least(_ index: Int) -> CGFloat { rowFlexible[index] ? rowRigid[index] : .infinity }
                // One that stops growing goes before those that do not (measured,
                // `grid/flexible-rows`: a colour capped at 15 over a colour in 60 with a 2 pt
                // gap is 15 and leaves the other 43, not 29).
                func stretch(_ index: Int) -> CGFloat { rowFlexible[index] ? rowMost[index] - rowRigid[index] : rowUnsizedStretch[index] }
                func before(_ a: Int, _ b: Int) -> Bool {
                    if stretch(a) != stretch(b) { return stretch(a) < stretch(b) }
                    if rowGrowingMinimum[a] != rowGrowingMinimum[b] { return rowGrowingMinimum[a] > rowGrowingMinimum[b] }
                    return least(a) != least(b) ? least(a) < least(b) : a < b
                }
                for index in sharing.sorted(by: before) {
                    let height = rowFlexible[index] ? min(rowMost[index], max(rowRigid[index], max(0, remaining) / CGFloat(left))) : rowHeights[index]
                    rowHeights[index] = height
                    fixedHeight[index] = true
                    remaining -= height
                    left -= 1
                }
                budget = max(0, budget - group.reduce(0) { $0 + rowHeights[$1] })
            }
        }
        // The spacers' turn, as across: the rows of spacers share what the offer leaves once
        // every row has its height without them.
        let spacerRows = rows.indices.filter { rowHasSpacer[$0] && !rowFlexible[$0] }
        if let available = availableHeight, !spacerRows.isEmpty {
            let used = rows.indices.reduce(CGFloat(0)) { $0 + (spacerRows.contains($1) ? min(rowWithoutSpacers[$1], rowHeights[$1]) : rowHeights[$1]) }
            let shared = Self.spacerShares(spacerRows, floors: spacerRows.map { rowHeights[$0] }, priorities: spacerRows.map { rowSpacerPriority[$0] },
                                           leftover: available - used, available: available)
            for (index, height) in zip(spacerRows, shared) { rowHeights[index] = height }
        }
        var y: CGFloat = 0
        for index in rows.indices {
            let guide = (rows[index].alignment ?? alignment.vertical).key
            let height = rowHeights[index]
            // A flexible row's cells are offered its height, also where the grid was offered none (a
            // cell with an ideal of 9 beside a 20 pt box is 20 tall under `fixedSize`,
            // `grid/unsized`); a cell that does not size its row
            // (`gridCellUnsizedAxes(.vertical)`) is offered the height the others gave it.
            var dims: [ViewDimensions] = []
            var rowGuide: CGFloat = 0
            for cell in rows[index].cells {
                let offered: CGFloat? = fixedHeight[index] || (proposal.height == nil && rowFlexible[index]) || !cell.sizedVertically || cell.isSpacer ? height : nil
                let d = cell.node.dimensions(in: ProposedViewSize(width: width(of: cell), height: offered))
                dims.append(d)
                rowGuide = max(rowGuide, d[guide])
            }
            y += rowGaps[index]
            rows[index].y = y
            rows[index].height = height
            for (cellIndex, cell) in rows[index].cells.enumerated() {
                let d = dims[cellIndex]
                let cellWidth = width(of: cell)
                let size = CGSize(width: d.width, height: d.height)
                let x: CGFloat, cellY: CGFloat
                if let anchor = cell.node.layoutValue(for: GridCellAnchorKey.self) {
                    x = columnX[cell.column] + (cellWidth - size.width) * anchor.x
                    cellY = y + (height - size.height) * anchor.y
                } else {
                    let horizontal = (cell.span == 1 ? columnAlignment(for: cell.column, in: rows) : nil) ?? alignment.horizontal
                    x = columnX[cell.column] + cellWidth * Self.fraction(of: horizontal) - d[horizontal.key]
                    cellY = y + rowGuide - d[guide]
                }
                rows[index].cells[cellIndex].frame = CGRect(x: x, y: cellY, width: size.width, height: size.height)
            }
            y += height
        }
        // Offered all the height there is, a grid with a flexible row takes it.
        let growsTall = proposal.height == .infinity && (rowFlexible.contains(true) || rowHasSpacer.contains(true) || unsizedGrowsTall)
        return Plan(rows: rows, columnWidths: widths, columnGaps: gaps,
                    size: CGSize(width: growsWide ? .infinity : totalWidth, height: growsTall ? .infinity : y))
    }

    /// A `gridColumnAlignment` set on any cell of the column.
    package func columnAlignment(for column: Int, in rows: [Row]) -> HorizontalAlignment? {
        for row in rows {
            for cell in row.cells where cell.column == column && cell.span == 1 {
                if let alignment = cell.node.layoutValue(for: GridColumnAlignmentKey.self) { return alignment }
            }
        }
        return nil
    }

    /// Where a horizontal alignment sits across a width (leading 0, centre ½, trailing 1).
    package static func fraction(of alignment: HorizontalAlignment) -> CGFloat {
        if alignment == .leading { return 0 }
        if alignment == .trailing { return 1 }
        return 0.5
    }

}
