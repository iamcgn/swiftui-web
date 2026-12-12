// The collections SwiftUI's `ForEach` initialisers name as their data: a binding-backed
// collection's indices and identifiers (`IndexedIdentifierCollection`, the `editActions:` forms),
// and a view's subviews and sections (`ForEach(subviews:)`, `ForEach(sections:)`). Also the
// `editActions:` forms of `ForEach` and `List`, whose rows are `EditableCollectionContent`.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

// MARK: - IndexedIdentifierCollection

/// A collection wrapper that iterates over the indices and identifiers of a collection together.
public struct IndexedIdentifierCollection<Base: Collection, ID: Hashable>: Collection {
    /// An index of the base collection with the identifier of its element.
    public typealias Element = (index: Base.Index, id: ID)
    public typealias Index = Base.Index
    public typealias Indices = DefaultIndices<IndexedIdentifierCollection<Base, ID>>
    public typealias Iterator = IndexingIterator<IndexedIdentifierCollection<Base, ID>>
    public typealias SubSequence = Slice<IndexedIdentifierCollection<Base, ID>>

    package let base: Base
    package let idPath: KeyPath<Base.Element, ID>

    package init(base: Base, id: KeyPath<Base.Element, ID>) {
        self.base = base
        self.idPath = id
    }

    public var startIndex: Base.Index { base.startIndex }
    public var endIndex: Base.Index { base.endIndex }
    public func index(after i: Base.Index) -> Base.Index { base.index(after: i) }
    public subscript(position: Base.Index) -> (index: Base.Index, id: ID) {
        (index: position, id: base[position][keyPath: idPath])
    }
}

extension IndexedIdentifierCollection: BidirectionalCollection where Base: BidirectionalCollection {
    public func index(before i: Base.Index) -> Base.Index { base.index(before: i) }
}

extension IndexedIdentifierCollection: RandomAccessCollection where Base: RandomAccessCollection {
    public func index(_ i: Base.Index, offsetBy distance: Int) -> Base.Index { base.index(i, offsetBy: distance) }
    public func distance(from start: Base.Index, to end: Base.Index) -> Int { base.distance(from: start, to: end) }
}

// MARK: - EditableCollectionContent

/// The content of a row of a binding-backed `ForEach` or `List` with edit actions: the view the
/// row's closure made.
public struct EditableCollectionContent<Content, Data> {
    package let content: Content

    package init(content: Content) { self.content = content }
}

extension EditableCollectionContent: View where Content: View {
    public typealias Body = Content

    public var body: Content { content }
}

extension EditableCollectionContent: _StructuralView where Content: View {
    /// Transparent to `Group(subviews:)` and its kin: the row's own subviews.
    package func _structure() -> [_Structural] { _Subviews.structure(of: content) }
}

// MARK: - The edit actions

/// Removes the elements at the offsets from the binding's collection, when it can remove
/// elements (`EditActions.delete` is for range-replaceable collections).
func _removeElements<C: MutableCollection>(atOffsets offsets: IndexSet, from binding: Binding<C>) {
    guard let removable = binding.wrappedValue as? any RangeReplaceableCollection else { return }
    if let updated = _removing(offsets, from: removable) as? C { binding.wrappedValue = updated }
}

private func _removing<R: RangeReplaceableCollection>(_ offsets: IndexSet, from collection: R) -> R {
    var collection = collection
    for offset in offsets.sorted(by: >) where offset >= 0 && offset < collection.count {
        collection.remove(at: collection.index(collection.startIndex, offsetBy: offset))
    }
    return collection
}

/// Moves the elements at the offsets to before `destination` in the binding's collection, in
/// place (any mutable collection keeps its count through a move).
func _moveElements<C: MutableCollection>(in binding: Binding<C>, fromOffsets source: IndexSet, toOffset destination: Int) {
    var elements = Array(binding.wrappedValue)
    elements.move(fromOffsets: source, toOffset: destination)
    var value = binding.wrappedValue
    let indices = Array(value.indices)
    for (index, element) in zip(indices, elements) { value[index] = element }
    binding.wrappedValue = value
}

extension ForEach {
    /// A binding-backed collection whose rows can be deleted and moved through the binding.
    public init<C, R>(_ data: Binding<C>, editActions: EditActions<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> R)
    where Data == IndexedIdentifierCollection<C, ID>, ID == C.Element.ID, Content == EditableCollectionContent<R, C>,
          C: MutableCollection, C: RandomAccessCollection, R: View, C.Element: Identifiable, C.Index: Hashable
    {
        self.init(data, id: \.id, editActions: editActions, content: content)
    }

    /// A binding-backed collection identified by `id`, whose rows can be deleted and moved
    /// through the binding.
    public init<C, R>(_ data: Binding<C>, id: KeyPath<C.Element, ID>, editActions: EditActions<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> R)
    where Data == IndexedIdentifierCollection<C, ID>, Content == EditableCollectionContent<R, C>,
          C: MutableCollection, C: RandomAccessCollection, R: View, C.Index: Hashable
    {
        self.init(data: IndexedIdentifierCollection(base: data.wrappedValue, id: id), id: \.id,
                  content: { element in EditableCollectionContent(content: content(data[element.index])) })
        if editActions.contains(.delete) { _onDelete = { offsets in _removeElements(atOffsets: offsets, from: data) } }
        if editActions.contains(.move) { _onMove = { offsets, destination in _moveElements(in: data, fromOffsets: offsets, toOffset: destination) } }
    }
}

// MARK: - Lists with edit actions

extension List {
    /// A list of a binding-backed collection whose rows can be deleted and moved through the binding.
    public init<Data, RowContent>(_ data: Binding<Data>, editActions: EditActions<Data>, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> RowContent)
    where Content == ForEach<IndexedIdentifierCollection<Data, Data.Element.ID>, Data.Element.ID, EditableCollectionContent<RowContent, Data>>,
          SelectionValue == Never, Data: MutableCollection, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable, Data.Index: Hashable
    {
        self.init { ForEach(data, editActions: editActions, content: rowContent) }
    }

    /// The same, with a selection: an optional value for one row, a set for several.
    public init<Data, RowContent>(_ data: Binding<Data>, editActions: EditActions<Data>, selection: Binding<SelectionValue>,
                                  @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> RowContent)
    where Content == ForEach<IndexedIdentifierCollection<Data, Data.Element.ID>, Data.Element.ID, EditableCollectionContent<RowContent, Data>>,
          Data: MutableCollection, Data: RandomAccessCollection, RowContent: View, Data.Element: Identifiable, Data.Index: Hashable
    {
        self.content = ForEach(data, editActions: editActions, content: rowContent)
        self.selection = _ListSelection.any(selection)
    }

    /// A list of a binding-backed collection identified by `id`, whose rows can be deleted and
    /// moved through the binding.
    public init<Data, ID, RowContent>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, editActions: EditActions<Data>,
                                      @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> RowContent)
    where Content == ForEach<IndexedIdentifierCollection<Data, ID>, ID, EditableCollectionContent<RowContent, Data>>,
          SelectionValue == Never, Data: MutableCollection, Data: RandomAccessCollection, ID: Hashable, RowContent: View, Data.Index: Hashable
    {
        self.init { ForEach(data, id: id, editActions: editActions, content: rowContent) }
    }

    /// The same, with a selection.
    public init<Data, ID, RowContent>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, editActions: EditActions<Data>, selection: Binding<SelectionValue>,
                                      @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> RowContent)
    where Content == ForEach<IndexedIdentifierCollection<Data, ID>, ID, EditableCollectionContent<RowContent, Data>>,
          Data: MutableCollection, Data: RandomAccessCollection, ID: Hashable, RowContent: View, Data.Index: Hashable
    {
        self.content = ForEach(data, id: id, editActions: editActions, content: rowContent)
        self.selection = _ListSelection.any(selection)
    }
}

/// A selection type a list reads one way or another: an optional selects one row, a set several.
package protocol _ListSelectionValue {
    @MainActor static func _listSelection(_ binding: Any) -> _ListSelection?
}

extension Optional: _ListSelectionValue where Wrapped: Hashable {
    @MainActor package static func _listSelection(_ binding: Any) -> _ListSelection? {
        (binding as? Binding<Wrapped?>).map { _ListSelection(single: $0) }
    }
}

extension Set: _ListSelectionValue {
    @MainActor package static func _listSelection(_ binding: Any) -> _ListSelection? {
        (binding as? Binding<Set<Element>>).map { _ListSelection(multiple: $0) }
    }
}

extension _ListSelection {
    /// A selection binding of the list's own type (`selection: Binding<SelectionValue>`): an
    /// optional or a set as the other forms read them; any other value selects one row, which
    /// stays selected.
    package static func any<S: Hashable>(_ binding: Binding<S>) -> _ListSelection? {
        if let kind = S.self as? any _ListSelectionValue.Type, let selection = kind._listSelection(binding) { return selection }
        return _ListSelection(single: Binding<S?>(get: { binding.wrappedValue }, set: { if let value = $0 { binding.wrappedValue = value } }))
    }
}

// MARK: - The collections of subviews and sections

/// The subviews of a view, as `ForEach(subviews:content:)` iterates them.
public struct ForEachSubviewCollection<Content: View>: RandomAccessCollection {
    public typealias Element = Subview
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<ForEachSubviewCollection<Content>>
    public typealias SubSequence = Slice<ForEachSubviewCollection<Content>>

    package let elements: [Subview]

    package init(_ elements: [Subview]) { self.elements = elements }

    public var startIndex: Int { 0 }
    public var endIndex: Int { elements.count }
    public subscript(position: Int) -> Subview { elements[position] }
}

/// The sections of a view, as `ForEach(sections:content:)` iterates them.
public struct ForEachSectionCollection<Content: View>: RandomAccessCollection {
    public typealias Element = SectionConfiguration
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<ForEachSectionCollection<Content>>
    public typealias SubSequence = Slice<ForEachSectionCollection<Content>>

    package let elements: [SectionConfiguration]

    package init(_ elements: [SectionConfiguration]) { self.elements = elements }

    public var startIndex: Int { 0 }
    public var endIndex: Int { elements.count }
    public subscript(position: Int) -> SectionConfiguration { elements[position] }
}
