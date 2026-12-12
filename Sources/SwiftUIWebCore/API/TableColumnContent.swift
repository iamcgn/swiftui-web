// Table column content (Docs/elements/Table.md): the columns a table declares as typed content,
// as SwiftUI's are. `TableColumnBuilder` makes columns, `TableColumnForEach`es, `Group`s, `if`s
// and up to ten pieces into a `TupleTableColumnContent`, all typed by the row value and the
// comparator the table sorts with; an unsortable column takes the table's comparator type.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// The columns `content` makes, in order.
package nonisolated func _tableColumns<Content: TableColumnContent>(_ content: Content) -> [_AnyTableColumn<Content.TableRowValue>] {
    Content._makeContent(content: _GraphValue { content }, inputs: _TableColumnInputs()).columns.compactMap { $0 as? _AnyTableColumn<Content.TableRowValue> }
}

/// The columns of content whose type is not known here (a piece of a tuple).
private nonisolated func _madeColumns(_ content: any TableColumnContent, _ inputs: _TableColumnInputs) -> [Any] {
    func make<Content: TableColumnContent>(_ content: Content) -> [Any] {
        Content._makeContent(content: _GraphValue { content }, inputs: inputs).columns
    }
    return make(content)
}

/// Up to ten pieces of column content in a row (what `TableColumnBuilder` makes of a block).
public struct TupleTableColumnContent<RowValue: Identifiable, Sort, T> {
    /// The pieces, as a tuple.
    public var value: T
    /// The same pieces, in order, for making their columns.
    package let _pieces: [any TableColumnContent]

    package init(value: T, pieces: [any TableColumnContent]) {
        self.value = value
        self._pieces = pieces
    }
}

extension TupleTableColumnContent: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<TupleTableColumnContent<RowValue, Sort, T>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        var outputs = _TableColumnOutputs()
        for piece in content.value()._pieces { outputs.columns += _madeColumns(piece, inputs) }
        return outputs
    }
}

/// Column content of any type, as made (what `buildLimitedAvailability` hands back).
public struct _AnyTableColumnContent<RowValue: Identifiable, Sort> {
    package let outputs: _TableColumnOutputs
}

extension _AnyTableColumnContent: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<_AnyTableColumnContent<RowValue, Sort>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        content.value().outputs
    }
}

// MARK: - Builder

/// A result builder that creates table column content from closures.
@resultBuilder
public struct TableColumnBuilder<RowValue: Identifiable, Sort> {
    /// Column content of the table's row value and comparator, as itself.
    public static func buildExpression<Column: TableColumnContent>(_ column: Column) -> Column
    where Column.TableRowValue == RowValue, Column.TableColumnSortComparator == Sort {
        column
    }

    /// An unsortable column in a table that sorts: it takes the table's comparator type.
    @_disfavoredOverload
    public static func buildExpression<Content, Label>(_ column: TableColumn<RowValue, Never, Content, Label>) -> TableColumn<RowValue, Sort, Content, Label> {
        TableColumn(_column: column._column)
    }

    public static func buildBlock<Content: TableColumnContent>(_ content: Content) -> Content where Content.TableRowValue == RowValue, Content.TableColumnSortComparator == Sort { content }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent>(_ c0: C0, _ c1: C1) -> TupleTableColumnContent<RowValue, Sort, (C0, C1)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1), pieces: [c0, c1])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2), pieces: [c0, c1, c2])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3), pieces: [c0, c1, c2, c3])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4), pieces: [c0, c1, c2, c3, c4])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort, C5.TableRowValue == RowValue, C5.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5), pieces: [c0, c1, c2, c3, c4, c5])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort, C5.TableRowValue == RowValue, C5.TableColumnSortComparator == Sort,
          C6.TableRowValue == RowValue, C6.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6), pieces: [c0, c1, c2, c3, c4, c5, c6])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort, C5.TableRowValue == RowValue, C5.TableColumnSortComparator == Sort,
          C6.TableRowValue == RowValue, C6.TableColumnSortComparator == Sort, C7.TableRowValue == RowValue, C7.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7), pieces: [c0, c1, c2, c3, c4, c5, c6, c7])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort, C5.TableRowValue == RowValue, C5.TableColumnSortComparator == Sort,
          C6.TableRowValue == RowValue, C6.TableColumnSortComparator == Sort, C7.TableRowValue == RowValue, C7.TableColumnSortComparator == Sort,
          C8.TableRowValue == RowValue, C8.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8), pieces: [c0, c1, c2, c3, c4, c5, c6, c7, c8])
    }

    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent, C9: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where C0.TableRowValue == RowValue, C0.TableColumnSortComparator == Sort, C1.TableRowValue == RowValue, C1.TableColumnSortComparator == Sort,
          C2.TableRowValue == RowValue, C2.TableColumnSortComparator == Sort, C3.TableRowValue == RowValue, C3.TableColumnSortComparator == Sort,
          C4.TableRowValue == RowValue, C4.TableColumnSortComparator == Sort, C5.TableRowValue == RowValue, C5.TableColumnSortComparator == Sort,
          C6.TableRowValue == RowValue, C6.TableColumnSortComparator == Sort, C7.TableRowValue == RowValue, C7.TableColumnSortComparator == Sort,
          C8.TableRowValue == RowValue, C8.TableColumnSortComparator == Sort, C9.TableRowValue == RowValue, C9.TableColumnSortComparator == Sort {
        TupleTableColumnContent(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9), pieces: [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9])
    }

    /// An `if` without `else`: its content's columns when the condition holds.
    public static func buildIf<C: TableColumnContent>(_ content: C?) -> C? where C.TableRowValue == RowValue, C.TableColumnSortComparator == Sort { content }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(first: T) -> _ConditionalContent<T, F>
    where T.TableRowValue == RowValue, T.TableColumnSortComparator == Sort, F.TableRowValue == RowValue, F.TableColumnSortComparator == Sort {
        _ConditionalContent(storage: .trueContent(first))
    }

    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(second: F) -> _ConditionalContent<T, F>
    where T.TableRowValue == RowValue, T.TableColumnSortComparator == Sort, F.TableRowValue == RowValue, F.TableColumnSortComparator == Sort {
        _ConditionalContent(storage: .falseContent(second))
    }

    /// Content behind an availability check, as the columns it makes.
    public static func buildLimitedAvailability(_ content: any TableColumnContent<RowValue, Sort>) -> some TableColumnContent<RowValue, Sort> {
        _AnyTableColumnContent<RowValue, Sort>(outputs: _TableColumnOutputs(columns: _madeColumns(content, _TableColumnInputs())))
    }
}


// MARK: - Containers

extension Optional: TableColumnContent where Wrapped: TableColumnContent {
    public typealias TableRowValue = Wrapped.TableRowValue
    public typealias TableColumnSortComparator = Wrapped.TableColumnSortComparator
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<Wrapped?>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        guard let wrapped = content.value() else { return _TableColumnOutputs() }
        return Wrapped._makeContent(content: _GraphValue { wrapped }, inputs: inputs)
    }
}

extension _ConditionalContent: TableColumnContent
where TrueContent: TableColumnContent, FalseContent: TableColumnContent, TrueContent.TableRowValue == FalseContent.TableRowValue,
      TrueContent.TableColumnSortComparator == FalseContent.TableColumnSortComparator {
    public typealias TableRowValue = TrueContent.TableRowValue
    public typealias TableColumnSortComparator = TrueContent.TableColumnSortComparator
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        switch content.value().storage {
        case .trueContent(let columns): return TrueContent._makeContent(content: _GraphValue { columns }, inputs: inputs)
        case .falseContent(let columns): return FalseContent._makeContent(content: _GraphValue { columns }, inputs: inputs)
        }
    }
}

extension Group: TableColumnContent where Content: TableColumnContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableColumnSortComparator = Content.TableColumnSortComparator
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<Group<Content>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        Content._makeContent(content: content._map { $0.content }, inputs: inputs)
    }
}

extension Group {
    /// A group of columns (a `Group` inside `TableColumnBuilder`).
    @_disfavoredOverload
    public init<R, C>(@TableColumnBuilder<R, C> content: () -> Content) where Content: TableColumnContent, R == Content.TableRowValue, C == Content.TableColumnSortComparator {
        self.init(_content: content())
    }

    /// A group of unsortable columns: tried first, so a key-path column in it, which could be
    /// sortable or not, is the unsortable one a table that doesn't sort takes.
    public init<R>(@TableColumnBuilder<R, Never> content: () -> Content) where Content: TableColumnContent, R == Content.TableRowValue, Content.TableColumnSortComparator == Never {
        self.init(_content: content())
    }
}

/// Columns made from a collection (`TableColumnForEach(data) { TableColumn(...) }`).
public struct TableColumnForEach<Data: RandomAccessCollection, ID: Hashable, RowValue, Sort, Content: TableColumnContent>
where RowValue == Content.TableRowValue, Sort == Content.TableColumnSortComparator {
    public var data: Data
    public var content: (Data.Element) -> Content

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @TableColumnBuilder<RowValue, Sort> content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }

    public init(_ data: Data, @TableColumnBuilder<RowValue, Sort> content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, Data.Element: Identifiable {
        self.data = data
        self.content = content
    }
}

extension TableColumnForEach: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated public var tableColumnBody: Never { return fatalError() }

    nonisolated public static func _makeContent(content: _GraphValue<TableColumnForEach<Data, ID, RowValue, Sort, Content>>, inputs: _TableColumnInputs) -> _TableColumnOutputs {
        let columns = content.value()
        var outputs = _TableColumnOutputs()
        for element in columns.data {
            outputs.columns += Content._makeContent(content: _GraphValue { columns.content(element) }, inputs: inputs).columns
        }
        return outputs
    }
}
