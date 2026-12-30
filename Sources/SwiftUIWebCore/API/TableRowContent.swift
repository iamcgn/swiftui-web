// Table row content (Docs/elements/Table.md): the rows a table declares (`Table(of:columns:rows:)`)
// as typed content, as SwiftUI's are. `TableRowBuilder` makes `TableRow`s, `ForEach`es,
// `Section`s, `Group`s, `if`s and up to ten pieces into a `TupleTableRowContent`; a disclosure
// row nests its children under it; row modifiers wrap their content in `ModifiedContent`.
// Primitive content makes its rows in `_makeRows`, other content describes them in
// `tableRowBody`, and the table lays out the rows the whole content makes.
import WebFoundation   // NSItemProvider
#if !os(WASI)
import Foundation   // on wasm WebFoundation stands in for it
#endif

// MARK: - Making rows

/// What row content is made with (nothing yet: the table's row type is in the content's).
public struct _TableRowInputs {
    package init() {}
}

/// The rows row content made, as `_DeclaredTableRow` values of the row type.
public struct _TableRowOutputs {
    package var rows: [Any] = []
    /// A section header's view, which the section gives to its first row.
    package var header: AnyView?
    package init(rows: [Any] = []) { self.rows = rows }
}

/// One declared row: its value, the rows a disclosure row nests under it, the binding that
/// expands it, and what its modifiers did to it.
package struct _DeclaredTableRow<Value>: _AnyDeclaredTableRow {
    package var value: Value
    package var children: [_DeclaredTableRow<Value>]?
    package var isExpanded: Binding<Bool>?
    package var _decoration = _TableRowDecoration()

    package init(value: Value, children: [_DeclaredTableRow<Value>]? = nil, isExpanded: Binding<Bool>? = nil) {
        self.value = value
        self.children = children
        self.isExpanded = isExpanded
    }
}

/// What row modifiers change: the views a row's cells are wrapped in, in order, and whether the
/// row can be selected.
package struct _TableRowDecoration {
    package var cells: [(AnyView) -> AnyView] = []
    package var selectable = true
    /// The headers of the sections before this row that have no rows, then the header of the
    /// section it opens (each is drawn as a header row above it).
    package var sectionHeaders: [AnyView] = []
    package init() {}
}

/// A declared row of any row type, so a modifier changes its decoration without its type.
package protocol _AnyDeclaredTableRow {
    var _decoration: _TableRowDecoration { get set }
}

/// The header of a section without rows, in its place among the rows.
package struct _EmptyTableSectionHeader {
    package var view: AnyView
}

/// The rows a table declares and the headers of the sections without rows after the last one.
package struct _DeclaredTableRows<Value> {
    package var rows: [_DeclaredTableRow<Value>] = []
    package var trailingHeaders: [AnyView] = []
}

/// A row modifier that changes the rows it wraps.
package protocol _TableRowDecorating {
    func _decorate(_ decoration: inout _TableRowDecoration)
}

/// The rows `content` makes, in order.
package nonisolated func _tableRows<Content: TableRowContent>(_ content: Content) -> [_DeclaredTableRow<Content.TableRowValue>] {
    Content._makeRows(content: _GraphValue { content }, inputs: _TableRowInputs()).rows.compactMap { $0 as? _DeclaredTableRow<Content.TableRowValue> }
}

/// The rows `content` makes with every section's header, those of sections without rows too.
package nonisolated func _tableContent<Content: TableRowContent>(_ content: Content) -> _DeclaredTableRows<Content.TableRowValue> {
    var result = _DeclaredTableRows<Content.TableRowValue>()
    for made in Content._makeRows(content: _GraphValue { content }, inputs: _TableRowInputs()).rows {
        if let empty = made as? _EmptyTableSectionHeader {
            result.trailingHeaders.append(empty.view)
        } else if var row = made as? _DeclaredTableRow<Content.TableRowValue> {
            row._decoration.sectionHeaders = result.trailingHeaders + row._decoration.sectionHeaders
            result.trailingHeaders = []
            result.rows.append(row)
        }
    }
    return result
}

/// The rows of content whose type is not known here (a piece of a tuple).
private nonisolated func _madeRows(_ content: any TableRowContent, _ inputs: _TableRowInputs) -> [Any] {
    func make<Content: TableRowContent>(_ content: Content) -> [Any] {
        Content._makeRows(content: _GraphValue { content }, inputs: inputs).rows
    }
    return make(content)
}

// MARK: - Rows

extension TableRow: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<TableRow<Value>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        _TableRowOutputs(rows: [_DeclaredTableRow(value: content.value().value)])
    }
}

/// Row content that makes no rows (a section's missing header or footer).
public struct EmptyTableRowContent<Value: Identifiable> {
    package init() {}
}

extension EmptyTableRowContent: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<EmptyTableRowContent<Value>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        _TableRowOutputs()
    }
}

/// Up to ten pieces of row content in a row (what `TableRowBuilder` makes of a block).
public struct TupleTableRowContent<Value: Identifiable, T> {
    /// The pieces, as a tuple.
    public var value: T
    /// The same pieces, in order, for making their rows.
    package let _pieces: [any TableRowContent]

    package init(value: T, pieces: [any TableRowContent]) {
        self.value = value
        self._pieces = pieces
    }
}

extension TupleTableRowContent: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<TupleTableRowContent<Value, T>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        var outputs = _TableRowOutputs()
        for piece in content.value()._pieces { outputs.rows += _madeRows(piece, inputs) }
        return outputs
    }
}

/// Row content whose rows come from a collection (a table's rows from its data).
public struct TableForEachContent<Data: RandomAccessCollection> where Data.Element: Identifiable {
    public var data: Data
    package init(data: Data) { self.data = data }
}

extension TableForEachContent: TableRowContent {
    public typealias TableRowValue = Data.Element
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<TableForEachContent<Data>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        _TableRowOutputs(rows: content.value().data.map { _DeclaredTableRow(value: $0) })
    }
}

extension TableForEachContent: DynamicTableRowContent {}

/// Row content whose rows come from a tree: each element's children, from a key path, nest
/// under it (an outline table's rows).
public struct TableOutlineGroupContent<Data: RandomAccessCollection> where Data.Element: Identifiable {
    package let data: Data
    package let children: KeyPath<Data.Element, Data?>

    package init(data: Data, children: KeyPath<Data.Element, Data?>) {
        self.data = data
        self.children = children
    }

    package func rows(_ data: Data) -> [_DeclaredTableRow<Data.Element>] {
        data.map { element in _DeclaredTableRow(value: element, children: element[keyPath: children].map(rows)) }
    }
}

extension TableOutlineGroupContent: TableRowContent {
    public typealias TableRowValue = Data.Element
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<TableOutlineGroupContent<Data>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        let content = content.value()
        return _TableRowOutputs(rows: content.rows(content.data))
    }
}

/// A row that discloses the rows of its content under it: a chevron in its first cell expands
/// and collapses them, as `isExpanded` says when given (else the table keeps it).
public struct DisclosureTableRow<Label: TableRowContent, Content: TableRowContent> where Label.TableRowValue == Content.TableRowValue {
    package let label: Label
    package let content: () -> Content
    package let isExpanded: Binding<Bool>?

    public init<Value>(_ value: Value, isExpanded: Binding<Bool>? = nil, @TableRowBuilder<Value> content: @escaping () -> Content) where Label == TableRow<Value>, Value == Content.TableRowValue {
        label = TableRow(value)
        self.content = content
        self.isExpanded = isExpanded
    }
}

extension DisclosureTableRow: TableRowContent {
    public typealias TableRowValue = Label.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<DisclosureTableRow<Label, Content>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        let row = content.value()
        var rows = _tableRows(row.label)
        guard !rows.isEmpty else { return _TableRowOutputs() }
        // The content's rows nest under the label's (its last, when it makes more than one).
        rows[rows.count - 1].children = _tableRows(row.content())
        rows[rows.count - 1].isExpanded = row.isExpanded
        return _TableRowOutputs(rows: rows)
    }
}

/// A section's header row in a table: its view, which the section gives to its rows. (It makes
/// no row of its own.)
public struct TableHeaderRowContent<Value: Identifiable, Content: View> {
    package let content: Content
    package init(content: Content) { self.content = content }
}

extension TableHeaderRowContent: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<TableHeaderRowContent<Value, Content>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        var outputs = _TableRowOutputs()
        outputs.header = AnyView(content.value().content)
        return outputs
    }
}

// MARK: - Builder

/// A result builder that creates table row content from closures.
@resultBuilder
public struct TableRowBuilder<Value: Identifiable> {
    /// Row content of the table's row value, as itself: the value types the rows a builder
    /// closure makes, as a `ForEach` or `Section` of rows infers it.
    public static func buildExpression<Content: TableRowContent>(_ content: Content) -> Content where Content.TableRowValue == Value { content }

    public static func buildBlock<C: TableRowContent>(_ content: C) -> C where C.TableRowValue == Value { content }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent>(_ c0: C0, _ c1: C1) -> TupleTableRowContent<Value, (C0, C1)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue {
        TupleTableRowContent(value: (c0, c1), pieces: [c0, c1])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableRowContent<Value, (C0, C1, C2)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2), pieces: [c0, c1, c2])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleTableRowContent<Value, (C0, C1, C2, C3)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3), pieces: [c0, c1, c2, c3])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4), pieces: [c0, c1, c2, c3, c4])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue,
          C4.TableRowValue == C5.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5), pieces: [c0, c1, c2, c3, c4, c5])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue,
          C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6), pieces: [c0, c1, c2, c3, c4, c5, c6])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue,
          C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue, C6.TableRowValue == C7.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7), pieces: [c0, c1, c2, c3, c4, c5, c6, c7])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue,
          C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue, C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8), pieces: [c0, c1, c2, c3, c4, c5, c6, c7, c8])
    }

    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent, C9: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C1.TableRowValue == C2.TableRowValue, C2.TableRowValue == C3.TableRowValue, C3.TableRowValue == C4.TableRowValue,
          C4.TableRowValue == C5.TableRowValue, C5.TableRowValue == C6.TableRowValue, C6.TableRowValue == C7.TableRowValue, C7.TableRowValue == C8.TableRowValue, C8.TableRowValue == C9.TableRowValue {
        TupleTableRowContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9), pieces: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9])
    }

    /// An `if` without `else`: its content's rows when the condition holds.
    public static func buildIf<C: TableRowContent>(_ content: C?) -> C? where C.TableRowValue == Value { content }

    public static func buildEither<T: TableRowContent, F: TableRowContent>(first: T) -> _ConditionalContent<T, F> where T.TableRowValue == Value, T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TableRowContent, F: TableRowContent>(second: F) -> _ConditionalContent<T, F> where T.TableRowValue == Value, T.TableRowValue == F.TableRowValue {
        _ConditionalContent(storage: .falseContent(second))
    }
}

// MARK: - Containers

extension Optional: TableRowContent where Wrapped: TableRowContent {
    public typealias TableRowValue = Wrapped.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<Wrapped?>, inputs: _TableRowInputs) -> _TableRowOutputs {
        guard let wrapped = content.value() else { return _TableRowOutputs() }
        return Wrapped._makeRows(content: _GraphValue { wrapped }, inputs: inputs)
    }
}

extension _ConditionalContent: TableRowContent where TrueContent: TableRowContent, FalseContent: TableRowContent, TrueContent.TableRowValue == FalseContent.TableRowValue {
    public typealias TableRowValue = TrueContent.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        switch content.value().storage {
        case .trueContent(let rows): return TrueContent._makeRows(content: _GraphValue { rows }, inputs: inputs)
        case .falseContent(let rows): return FalseContent._makeRows(content: _GraphValue { rows }, inputs: inputs)
        }
    }
}

extension Group: TableRowContent where Content: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<Group<Content>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        Content._makeRows(content: content._map { $0.content }, inputs: inputs)
    }
}

extension Group {
    /// A group of table rows.
    public init<R>(@TableRowBuilder<R> content: () -> Content) where Content: TableRowContent, R == Content.TableRowValue {
        self.init(_content: content())
    }
}

extension ForEach: TableRowContent where Content: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<ForEach<Data, ID, Content>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        let rows = content.value()
        var outputs = _TableRowOutputs()
        for element in rows.data { outputs.rows += _madeRows(rows.content(element), inputs) }
        return outputs
    }
}

extension ForEach: DynamicTableRowContent where Content: TableRowContent {}

extension ForEach where Content: TableRowContent {
    /// Table rows made from a collection of identified data.
    public init<V>(_ data: Data, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, Data.Element: Identifiable, V == Content.TableRowValue {
        self.init(data: data, id: \.id, content: content)
    }

    /// Table rows made from a collection, identified by a key path.
    public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TableRowValue {
        self.init(data: data, id: id, content: content)
    }
}

extension ForEach where ID == Data.Element.ID, Data.Element: Identifiable {
    /// A row for each element of a collection (`ForEach(orders)` in a table's rows).
    public init(_ data: Data) where Content == TableRow<Data.Element> {
        self.init(data: data, id: \.id, content: { TableRow($0) })
    }
}

extension Section: TableRowContent where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<Section<Parent, Content, Footer>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        let section = content.value()
        let header = Parent._makeRows(content: _GraphValue { section.header }, inputs: inputs)
        var outputs = _TableRowOutputs(rows: header.rows)
        var rows = Content._makeRows(content: _GraphValue { section.content }, inputs: inputs).rows
        // The header row stands above the section's first row; a section without rows keeps its
        // header on its own (table/section-empty).
        if let view = header.header {
            if !rows.isEmpty, var first = rows[0] as? any _AnyDeclaredTableRow {
                first._decoration.sectionHeaders = [view]
                rows[0] = first
            } else {
                rows.insert(_EmptyTableSectionHeader(view: view), at: 0)
            }
        }
        outputs.rows += rows
        outputs.rows += Footer._makeRows(content: _GraphValue { section.footer }, inputs: inputs).rows
        return outputs
    }
}

extension Section where Content: TableRowContent {
    /// A section of table rows.
    public init<V>(@TableRowBuilder<V> content: () -> Content) where Parent == EmptyTableRowContent<V>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: EmptyTableRowContent(), content: content(), footer: EmptyTableRowContent())
    }

    /// A section of table rows with a header view.
    public init<V, H: View>(@TableRowBuilder<V> content: () -> Content, @ViewBuilder header: () -> H) where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: header()), content: content(), footer: EmptyTableRowContent())
    }

    /// A titled section of table rows.
    public init<V>(_ titleKey: LocalizedStringKey, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(titleKey)), content: content(), footer: EmptyTableRowContent())
    }

    @_disfavoredOverload
    public init<V, S: StringProtocol>(_ title: S, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
        self.init(header: TableHeaderRowContent(content: Text(title)), content: content(), footer: EmptyTableRowContent())
    }
}

// MARK: - Dynamic content

/// Row content made from a collection, which can take insertions.
@MainActor @preconcurrency
public protocol DynamicTableRowContent: TableRowContent {
    associatedtype Data: Collection
    var data: Data { get }
}

extension DynamicTableRowContent {
    /// Sets the action for items of the content types dropped between the rows. (Recorded: the
    /// table takes no drops between its rows yet.)
    public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void) -> ModifiedContent<Self, OnInsertTableRowModifier> {
        ModifiedContent(content: self, modifier: OnInsertTableRowModifier(supportedContentTypes: supportedContentTypes))
    }

    /// Sets the action for values of the type dropped between the rows. (Recorded: the table
    /// takes no drops between its rows yet.)
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping (Int, [T]) -> Void) -> ModifiedContent<Self, OnInsertTableRowModifier> {
        ModifiedContent(content: self, modifier: OnInsertTableRowModifier(supportedContentTypes: []))
    }
}

// MARK: - Row modifiers

/// A modifier of table rows (what `ModifiedContent` takes to be row content).
public protocol _TableRowContentModifier {}

extension ModifiedContent: TableRowContent where Content: TableRowContent, Modifier: _TableRowContentModifier {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    nonisolated public var tableRowBody: Never { return fatalError() }

    nonisolated public static func _makeRows(content: _GraphValue<ModifiedContent<Content, Modifier>>, inputs: _TableRowInputs) -> _TableRowOutputs {
        var outputs = Content._makeRows(content: content[\.content], inputs: inputs)
        guard let decorating = content[\.modifier].value() as? any _TableRowDecorating else { return outputs }
        outputs.rows = outputs.rows.map { made -> Any in
            guard var row = made as? any _AnyDeclaredTableRow else { return made }
            decorating._decorate(&row._decoration)
            return row
        }
        return outputs
    }
}

extension ModifiedContent: DynamicTableRowContent where Content: DynamicTableRowContent, Modifier: _TableRowContentModifier {
    public typealias Data = Content.Data
    public var data: Content.Data { content.data }
}

/// A context menu on table rows: each cell of the rows shows it.
public struct _ContextMenuTableRowModifier<M: View>: _TableRowContentModifier, _TableRowDecorating {
    package let menuItems: M

    package func _decorate(_ decoration: inout _TableRowDecoration) {
        let menuItems = menuItems
        decoration.cells.append { cell in AnyView(cell.contextMenu { menuItems }) }
    }
}

/// A context menu with a preview on table rows: each cell of the rows shows it.
public struct _ContextMenuPreviewTableRowModifier<M: View, P: View>: _TableRowContentModifier, _TableRowDecorating {
    package let menuItems: M
    package let preview: P

    package func _decorate(_ decoration: inout _TableRowDecoration) {
        let menuItems = menuItems, preview = preview
        decoration.cells.append { cell in AnyView(cell.contextMenu(menuItems: { menuItems }, preview: { preview })) }
    }
}

/// The item provider table rows drag as. (Recorded: rows drag through `draggable(_:)`.)
@MainActor @preconcurrency
public struct ItemProviderTableRowModifier: _TableRowContentModifier {
    package let action: (() -> NSItemProvider?)?
    public typealias Body = Never
    nonisolated public var body: Never { return fatalError() }
}

/// What dropping between dynamic rows inserts. (Recorded: the table takes no drops between its
/// rows yet.)
@MainActor @preconcurrency
public struct OnInsertTableRowModifier: _TableRowContentModifier {
    package let supportedContentTypes: [UTType]
    public typealias Body = Never
    nonisolated public var body: Never { return fatalError() }
}

/// Table rows whose cells drag a value.
package struct _DraggableTableRowModifier<T: Transferable>: _TableRowContentModifier, _TableRowDecorating {
    package let payload: () -> T

    package func _decorate(_ decoration: inout _TableRowDecoration) {
        let payload = payload
        decoration.cells.append { cell in AnyView(cell.draggable(payload())) }
    }
}

/// Table rows whose cells take dropped values.
package struct _DropDestinationTableRowModifier<T: Transferable>: _TableRowContentModifier, _TableRowDecorating {
    package let action: ([T]) -> Void

    package func _decorate(_ decoration: inout _TableRowDecoration) {
        let action = action
        decoration.cells.append { cell in AnyView(cell.dropDestination(for: T.self, action: { values, _ in action(values); return true })) }
    }
}

/// Table rows that can't be selected.
package struct _SelectionDisabledTableRowModifier: _TableRowContentModifier, _TableRowDecorating {
    package let isDisabled: Bool

    package func _decorate(_ decoration: inout _TableRowDecoration) {
        if isDisabled { decoration.selectable = false }
    }
}

extension TableRowContent {
    /// Adds a context menu to the rows: a secondary press on any of their cells shows it.
    public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> ModifiedContent<Self, _ContextMenuTableRowModifier<M>> {
        ModifiedContent(content: self, modifier: _ContextMenuTableRowModifier(menuItems: menuItems()))
    }

    /// Adds a context menu with a preview to the rows.
    public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> ModifiedContent<Self, _ContextMenuPreviewTableRowModifier<M, P>> {
        ModifiedContent(content: self, modifier: _ContextMenuPreviewTableRowModifier(menuItems: menuItems(), preview: preview()))
    }

    /// Makes the rows drag `payload` from their cells.
    public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some TableRowContent<TableRowValue> {
        ModifiedContent(content: self, modifier: _DraggableTableRowModifier(payload: payload))
    }

    /// Makes the rows take dropped values of the type on their cells.
    public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping ([T]) -> Void) -> some TableRowContent<TableRowValue> {
        ModifiedContent(content: self, modifier: _DropDestinationTableRowModifier(action: action))
    }

    /// Sets the item provider the rows drag as.
    public func itemProvider(_ action: (() -> NSItemProvider?)?) -> ModifiedContent<Self, ItemProviderTableRowModifier> {
        ModifiedContent(content: self, modifier: ItemProviderTableRowModifier(action: action))
    }

    /// Keeps the rows from being selected: a press or the arrow keys leave them out.
    public func selectionDisabled(_ isDisabled: Bool = true) -> some TableRowContent<TableRowValue> {
        ModifiedContent(content: self, modifier: _SelectionDisabledTableRowModifier(isDisabled: isDisabled))
    }
}
