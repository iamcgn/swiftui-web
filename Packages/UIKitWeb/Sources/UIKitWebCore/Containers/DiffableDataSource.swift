// Diffable data sources and cell registrations (Docs/elements/UIKit/CollectionView.md): a
// snapshot of section and item identifiers applied to a table or collection view, which
// reloads to match (differences are not animated yet), and registrations that configure cells
// and supplementary views by item.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A representation of the state of the data in a view at a specific point in time.
public struct NSDiffableDataSourceSnapshot<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable>: Sendable {
    public private(set) var sectionIdentifiers: [SectionIdentifierType] = []
    private var items: [SectionIdentifierType: [ItemIdentifierType]] = [:]
    private var reloaded: Set<ItemIdentifierType> = []
    private var reconfigured: Set<ItemIdentifierType> = []
    private var reloadedSections: Set<SectionIdentifierType> = []

    public init() {}

    public var numberOfSections: Int { sectionIdentifiers.count }
    public var numberOfItems: Int { sectionIdentifiers.reduce(0) { $0 + (items[$1]?.count ?? 0) } }
    public var itemIdentifiers: [ItemIdentifierType] { sectionIdentifiers.flatMap { items[$0] ?? [] } }
    public var reloadedItemIdentifiers: [ItemIdentifierType] { Array(reloaded) }
    public var reconfiguredItemIdentifiers: [ItemIdentifierType] { Array(reconfigured) }
    public var reloadedSectionIdentifiers: [SectionIdentifierType] { Array(reloadedSections) }

    public func numberOfItems(inSection identifier: SectionIdentifierType) -> Int { items[identifier]?.count ?? 0 }
    public func itemIdentifiers(inSection identifier: SectionIdentifierType) -> [ItemIdentifierType] { items[identifier] ?? [] }
    public func sectionIdentifier(containingItem identifier: ItemIdentifierType) -> SectionIdentifierType? {
        sectionIdentifiers.first { items[$0]?.contains(identifier) == true }
    }
    public func indexOfItem(_ identifier: ItemIdentifierType) -> Int? {
        var index = 0
        for section in sectionIdentifiers {
            if let position = items[section]?.firstIndex(of: identifier) { return index + position }
            index += items[section]?.count ?? 0
        }
        return nil
    }
    public func indexOfSection(_ identifier: SectionIdentifierType) -> Int? { sectionIdentifiers.firstIndex(of: identifier) }

    public mutating func appendSections(_ identifiers: [SectionIdentifierType]) {
        for identifier in identifiers where !sectionIdentifiers.contains(identifier) {
            sectionIdentifiers.append(identifier)
            items[identifier] = []
        }
    }

    public mutating func insertSections(_ identifiers: [SectionIdentifierType], beforeSection toIdentifier: SectionIdentifierType) {
        guard let index = sectionIdentifiers.firstIndex(of: toIdentifier) else { return appendSections(identifiers) }
        deleteSections(identifiers)
        let at = min(index, sectionIdentifiers.count)
        sectionIdentifiers.insert(contentsOf: identifiers, at: at)
        for identifier in identifiers where items[identifier] == nil { items[identifier] = [] }
    }

    public mutating func insertSections(_ identifiers: [SectionIdentifierType], afterSection toIdentifier: SectionIdentifierType) {
        guard let index = sectionIdentifiers.firstIndex(of: toIdentifier) else { return appendSections(identifiers) }
        deleteSections(identifiers)
        let at = min(index + 1, sectionIdentifiers.count)
        sectionIdentifiers.insert(contentsOf: identifiers, at: at)
        for identifier in identifiers where items[identifier] == nil { items[identifier] = [] }
    }

    public mutating func deleteSections(_ identifiers: [SectionIdentifierType]) {
        sectionIdentifiers.removeAll { identifiers.contains($0) }
        for identifier in identifiers { items.removeValue(forKey: identifier) }
    }

    public mutating func moveSection(_ identifier: SectionIdentifierType, beforeSection toIdentifier: SectionIdentifierType) {
        guard let from = sectionIdentifiers.firstIndex(of: identifier) else { return }
        sectionIdentifiers.remove(at: from)
        guard let to = sectionIdentifiers.firstIndex(of: toIdentifier) else { sectionIdentifiers.append(identifier); return }
        sectionIdentifiers.insert(identifier, at: to)
    }

    public mutating func reloadSections(_ identifiers: [SectionIdentifierType]) { reloadedSections.formUnion(identifiers) }

    /// Appends to `section`, or to the last section when nil (the items already present move).
    public mutating func appendItems(_ identifiers: [ItemIdentifierType], toSection sectionIdentifier: SectionIdentifierType? = nil) {
        guard let section = sectionIdentifier ?? sectionIdentifiers.last else { return }
        if items[section] == nil { appendSections([section]) }
        deleteItems(identifiers)
        items[section, default: []].append(contentsOf: identifiers)
    }

    public mutating func insertItems(_ identifiers: [ItemIdentifierType], beforeItem beforeIdentifier: ItemIdentifierType) {
        insert(identifiers, relativeTo: beforeIdentifier, after: false)
    }

    public mutating func insertItems(_ identifiers: [ItemIdentifierType], afterItem afterIdentifier: ItemIdentifierType) {
        insert(identifiers, relativeTo: afterIdentifier, after: true)
    }

    private mutating func insert(_ identifiers: [ItemIdentifierType], relativeTo anchor: ItemIdentifierType, after: Bool) {
        deleteItems(identifiers)
        guard let section = sectionIdentifier(containingItem: anchor), let index = items[section]?.firstIndex(of: anchor) else { return }
        items[section]?.insert(contentsOf: identifiers, at: after ? index + 1 : index)
    }

    public mutating func deleteItems(_ identifiers: [ItemIdentifierType]) {
        for section in sectionIdentifiers { items[section]?.removeAll { identifiers.contains($0) } }
    }

    public mutating func deleteAllItems() {
        sectionIdentifiers.removeAll()
        items.removeAll()
    }

    public mutating func moveItem(_ identifier: ItemIdentifierType, beforeItem toIdentifier: ItemIdentifierType) {
        deleteItems([identifier])
        insertItems([identifier], beforeItem: toIdentifier)
    }

    public mutating func moveItem(_ identifier: ItemIdentifierType, afterItem toIdentifier: ItemIdentifierType) {
        deleteItems([identifier])
        insertItems([identifier], afterItem: toIdentifier)
    }

    public mutating func reloadItems(_ identifiers: [ItemIdentifierType]) { reloaded.formUnion(identifiers) }
    public mutating func reconfigureItems(_ identifiers: [ItemIdentifierType]) { reconfigured.formUnion(identifiers) }

    /// The items of this snapshot that `new` still holds, old index path to new, and the new
    /// paths whose cells are replaced (reloaded, reconfigured, or in a reloaded section).
    func retained(in new: NSDiffableDataSourceSnapshot) -> (mapping: [IndexPath: IndexPath], replaced: Set<IndexPath>) {
        var newPaths: [ItemIdentifierType: IndexPath] = [:]
        for (section, identifier) in new.sectionIdentifiers.enumerated() {
            for (item, itemIdentifier) in (new.items[identifier] ?? []).enumerated() { newPaths[itemIdentifier] = IndexPath(item: item, section: section) }
        }
        var mapping: [IndexPath: IndexPath] = [:]
        var replaced: Set<IndexPath> = []
        for (section, identifier) in sectionIdentifiers.enumerated() {
            for (item, itemIdentifier) in (items[identifier] ?? []).enumerated() {
                guard let newPath = newPaths[itemIdentifier] else { continue }
                mapping[IndexPath(item: item, section: section)] = newPath
                if new.reloaded.contains(itemIdentifier) || new.reconfigured.contains(itemIdentifier) || new.reloadedSections.contains(identifier) { replaced.insert(newPath) }
            }
        }
        return (mapping, replaced)
    }
}

/// A reorder as the handlers see it: the snapshots before and after, the items' difference
/// (applied to the initial items it gives the final ones) and one section transaction for
/// each section the move touched.
public struct NSDiffableDataSourceTransaction<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable>: Sendable {
    public let initialSnapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>
    public let finalSnapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>
    public let difference: CollectionDifference<ItemIdentifierType>
    public let sectionTransactions: [NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType>]
}

/// One section's part of a reorder: its outline before and after, and the difference of its
/// items in outline order.
public struct NSDiffableDataSourceSectionTransaction<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable>: Sendable {
    public let sectionIdentifier: SectionIdentifierType
    public let initialSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>
    public let finalSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>
    public let difference: CollectionDifference<ItemIdentifierType>
}

/// A hierarchical snapshot of one section: items under parents, expanded or collapsed
/// (`UICollectionViewDiffableDataSource.apply(_:to:)`, uikit/collection/outline).
public struct NSDiffableDataSourceSectionSnapshot<ItemIdentifierType: Hashable & Sendable>: Sendable {
    public private(set) var rootItems: [ItemIdentifierType] = []
    private var children: [ItemIdentifierType: [ItemIdentifierType]] = [:]
    private var parents: [ItemIdentifierType: ItemIdentifierType] = [:]
    private var expanded: Set<ItemIdentifierType> = []

    public init() {}

    /// Every item, parents before their children, in outline order.
    public var items: [ItemIdentifierType] { rootItems.flatMap { descendants(of: $0, onlyVisible: false) } }
    /// The items an outline shows: children only under expanded parents.
    public var visibleItems: [ItemIdentifierType] { rootItems.flatMap { descendants(of: $0, onlyVisible: true) } }

    private func descendants(of item: ItemIdentifierType, onlyVisible: Bool) -> [ItemIdentifierType] {
        var result = [item]
        if !onlyVisible || expanded.contains(item) {
            for child in children[item] ?? [] { result += descendants(of: child, onlyVisible: onlyVisible) }
        }
        return result
    }

    public mutating func append(_ items: [ItemIdentifierType], to parent: ItemIdentifierType? = nil) {
        if let parent {
            children[parent, default: []] += items
            for item in items { parents[item] = parent }
        } else {
            rootItems += items
        }
    }

    public mutating func insert(_ items: [ItemIdentifierType], before item: ItemIdentifierType) { insert(items, relativeTo: item, after: false) }
    public mutating func insert(_ items: [ItemIdentifierType], after item: ItemIdentifierType) { insert(items, relativeTo: item, after: true) }

    private mutating func insert(_ items: [ItemIdentifierType], relativeTo anchor: ItemIdentifierType, after: Bool) {
        if let parent = parents[anchor], var siblings = children[parent], let index = siblings.firstIndex(of: anchor) {
            siblings.insert(contentsOf: items, at: after ? index + 1 : index)
            children[parent] = siblings
            for item in items { parents[item] = parent }
        } else if let index = rootItems.firstIndex(of: anchor) {
            rootItems.insert(contentsOf: items, at: after ? index + 1 : index)
        }
    }

    /// Inserts another snapshot's tree beside `item` (an outline item moved with its children).
    /// Adds another snapshot's tree at the end of `parent`'s children, or at the end of the
    /// roots.
    public mutating func append(_ snapshot: NSDiffableDataSourceSectionSnapshot, to parent: ItemIdentifierType? = nil) {
        append(snapshot.rootItems, to: parent)
        graft(snapshot)
    }

    public mutating func insert(_ snapshot: NSDiffableDataSourceSectionSnapshot, before item: ItemIdentifierType) { insert(snapshot, relativeTo: item, after: false) }
    public mutating func insert(_ snapshot: NSDiffableDataSourceSectionSnapshot, after item: ItemIdentifierType) { insert(snapshot, relativeTo: item, after: true) }

    private mutating func insert(_ snapshot: NSDiffableDataSourceSectionSnapshot, relativeTo anchor: ItemIdentifierType, after: Bool) {
        insert(snapshot.rootItems, relativeTo: anchor, after: after)
        graft(snapshot)
    }

    /// Copies the children and expansion under `snapshot`'s roots, already placed here.
    private mutating func graft(_ snapshot: NSDiffableDataSourceSectionSnapshot) {
        func graft(_ parent: ItemIdentifierType) {
            let kids = snapshot.children[parent] ?? []
            if !kids.isEmpty { append(kids, to: parent) }
            for child in kids { graft(child) }
        }
        for root in snapshot.rootItems { graft(root) }
        expanded.formUnion(snapshot.expanded)
    }

    /// Puts a dragged tree where it was dropped in the shown rows: after `previous` (the row
    /// above the drop) as its first child when that row is an expanded parent, otherwise as
    /// its sibling; with no row above, first among the roots.
    mutating func place(_ snapshot: NSDiffableDataSourceSectionSnapshot, below previous: ItemIdentifierType?) {
        if let previous, expanded.contains(previous), let first = children[previous]?.first {
            insert(snapshot, before: first)
        } else if let previous, contains(previous) {
            insert(snapshot, after: previous)
        } else if let first = rootItems.first {
            insert(snapshot, before: first)
        } else {
            append(snapshot)
        }
    }

    public mutating func delete(_ items: [ItemIdentifierType]) {
        for item in items {
            for child in children[item] ?? [] { delete([child]) }
            children[item] = nil
            expanded.remove(item)
            if let parent = parents.removeValue(forKey: item) { children[parent]?.removeAll { $0 == item } }
            rootItems.removeAll { $0 == item }
        }
    }

    public mutating func deleteAll() { rootItems = []; children = [:]; parents = [:]; expanded = [] }

    /// Replaces `parent`'s children, and theirs, with `snapshot`'s tree.
    public mutating func replace(childrenOf parent: ItemIdentifierType, using snapshot: NSDiffableDataSourceSectionSnapshot) {
        delete(children[parent] ?? [])
        append(snapshot, to: parent)
    }

    /// The outline as text for debugging: an item a line, indented two spaces a level, a
    /// parent marked with + when collapsed and - when expanded.
    public func visualDescription() -> String {
        var lines: [String] = []
        func describe(_ item: ItemIdentifierType, _ depth: Int) {
            let kids = children[item] ?? []
            let mark = kids.isEmpty ? " " : (expanded.contains(item) ? "-" : "+")
            lines.append(String(repeating: "  ", count: depth) + mark + " " + String(describing: item))
            for child in kids { describe(child, depth + 1) }
        }
        for root in rootItems { describe(root, 0) }
        return lines.joined(separator: "\n")
    }
    public mutating func expand(_ items: [ItemIdentifierType]) { expanded.formUnion(items) }
    public mutating func collapse(_ items: [ItemIdentifierType]) { expanded.subtract(items) }
    public func isExpanded(_ item: ItemIdentifierType) -> Bool { expanded.contains(item) }
    public func isVisible(_ item: ItemIdentifierType) -> Bool { visibleItems.contains(item) }
    public func contains(_ item: ItemIdentifierType) -> Bool { rootItems.contains(item) || parents[item] != nil }
    public func parent(of item: ItemIdentifierType) -> ItemIdentifierType? { parents[item] }
    public func level(of item: ItemIdentifierType) -> Int {
        var level = 0
        var current = item
        while let parent = parents[current] { level += 1; current = parent }
        return level
    }
    public func index(of item: ItemIdentifierType) -> Int? { items.firstIndex(of: item) }
    /// Whether the item has children (an outline shows it with a disclosure).
    public func hasChildren(_ item: ItemIdentifierType) -> Bool { !(children[item] ?? []).isEmpty }

    /// The subtree under `parent`, with or without the parent itself.
    public func snapshot(of parent: ItemIdentifierType, includingParent: Bool = false) -> NSDiffableDataSourceSectionSnapshot {
        var result = NSDiffableDataSourceSectionSnapshot()
        func copy(_ item: ItemIdentifierType, to target: ItemIdentifierType?) {
            result.append([item], to: target)
            if expanded.contains(item) { result.expand([item]) }
            for child in children[item] ?? [] { copy(child, to: item) }
        }
        if includingParent {
            copy(parent, to: nil)
        } else {
            for child in children[parent] ?? [] { copy(child, to: nil) }
        }
        return result
    }
}

final class DiffableState<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable> {
    var snapshot = NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>()

    func itemIdentifier(for indexPath: IndexPath) -> ItemIdentifierType? {
        guard snapshot.sectionIdentifiers.indices.contains(indexPath.section) else { return nil }
        let items = snapshot.itemIdentifiers(inSection: snapshot.sectionIdentifiers[indexPath.section])
        return items.indices.contains(indexPath.item) ? items[indexPath.item] : nil
    }

    func indexPath(for identifier: ItemIdentifierType) -> IndexPath? {
        for (section, sectionIdentifier) in snapshot.sectionIdentifiers.enumerated() {
            if let item = snapshot.itemIdentifiers(inSection: sectionIdentifier).firstIndex(of: identifier) { return IndexPath(item: item, section: section) }
        }
        return nil
    }

    func sectionIdentifier(for index: Int) -> SectionIdentifierType? {
        snapshot.sectionIdentifiers.indices.contains(index) ? snapshot.sectionIdentifiers[index] : nil
    }

    func index(for section: SectionIdentifierType) -> Int? { snapshot.sectionIdentifiers.firstIndex(of: section) }
}

extension UICollectionView {
    /// A registration for the collection view's cells (`dequeueConfiguredReusableCell`).
    public struct CellRegistration<Cell: UICollectionViewCell, Item> {
        public typealias Handler = (Cell, IndexPath, Item) -> Void
        let identifier: String
        let handler: Handler
        public init(handler: @escaping Handler) {
            identifier = "registration.\(Cell.self).\(Item.self).\(UICollectionView.nextRegistration())"
            self.handler = handler
        }
    }

    /// A registration for the collection view's supplementary views.
    public struct SupplementaryRegistration<Supplementary: UICollectionReusableView> {
        public typealias Handler = (Supplementary, String, IndexPath) -> Void
        let identifier: String
        let elementKind: String
        let handler: Handler
        public init(elementKind: String, handler: @escaping Handler) {
            identifier = "registration.\(Supplementary.self).\(UICollectionView.nextRegistration())"
            self.elementKind = elementKind
            self.handler = handler
        }
    }

    nonisolated(unsafe) private static var registrationCounter = 0
    nonisolated static func nextRegistration() -> Int {
        registrationCounter += 1
        return registrationCounter
    }

    public func dequeueConfiguredReusableCell<Cell: UICollectionViewCell, Item>(using registration: CellRegistration<Cell, Item>, for indexPath: IndexPath, item: Item?) -> Cell {
        if !hasRegisteredCell(withIdentifier: registration.identifier) { register(Cell.self, forCellWithReuseIdentifier: registration.identifier) }
        let cell = dequeueReusableCell(withReuseIdentifier: registration.identifier, for: indexPath) as! Cell
        if let item { registration.handler(cell, indexPath, item) }
        return cell
    }

    public func dequeueConfiguredReusableSupplementary<Supplementary: UICollectionReusableView>(using registration: SupplementaryRegistration<Supplementary>, for indexPath: IndexPath) -> Supplementary {
        register(Supplementary.self, forSupplementaryViewOfKind: registration.elementKind, withReuseIdentifier: registration.identifier)
        let view = dequeueReusableSupplementaryView(ofKind: registration.elementKind, withReuseIdentifier: registration.identifier, for: indexPath) as! Supplementary
        registration.handler(view, registration.elementKind, indexPath)
        return view
    }
}

/// A collection view data source driven by snapshots.
@preconcurrency @MainActor
open class UICollectionViewDiffableDataSource<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable>: NSObject, UICollectionViewDataSource, _OutlineToggling {
    public typealias CellProvider = (UICollectionView, IndexPath, ItemIdentifierType) -> UICollectionViewCell?
    public typealias SupplementaryViewProvider = (UICollectionView, String, IndexPath) -> UICollectionReusableView?

    private weak var collectionView: UICollectionView?
    private let cellProvider: CellProvider
    private let state = DiffableState<SectionIdentifierType, ItemIdentifierType>()
    open var supplementaryViewProvider: SupplementaryViewProvider?
    /// The outlines applied per section (`apply(_:to:)`), kept for levels and expansion.
    private var sectionSnapshots: [SectionIdentifierType: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>] = [:]

    /// Callbacks around expanding and collapsing outline items.
    public struct SectionSnapshotHandlers {
        public var shouldExpandItem: ((ItemIdentifierType) -> Bool)?
        public var willExpandItem: ((ItemIdentifierType) -> Void)?
        public var shouldCollapseItem: ((ItemIdentifierType) -> Bool)?
        public var willCollapseItem: ((ItemIdentifierType) -> Void)?
        public var snapshotForExpandingParent: ((ItemIdentifierType, NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>) -> NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>)?
        public init() {}
    }
    open var sectionSnapshotHandlers = SectionSnapshotHandlers()

    /// Callbacks around an interactive reorder (`beginInteractiveMovementForItem` and the
    /// standard gesture): whether an item may move, and the transaction before and after.
    public struct ReorderingHandlers {
        public var canReorderItem: ((ItemIdentifierType) -> Bool)?
        public var willReorder: ((NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType>) -> Void)?
        public var didReorder: ((NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType>) -> Void)?
        public init() {}
    }
    open var reorderingHandlers = ReorderingHandlers()

    public func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool {
        guard let item = state.itemIdentifier(for: indexPath), let can = reorderingHandlers.canReorderItem else { return false }
        return can(item)
    }

    /// A dropped item moves in the snapshot. In a section with an outline it takes its
    /// subtree along and lands by the row above the drop: as the first child of an expanded
    /// parent, otherwise beside that row under the same parent, so a row can move between
    /// parents and levels; a drop inside its own subtree changes nothing. The handlers see the
    /// transaction and the view lays out without animating.
    public func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        guard let item = state.itemIdentifier(for: sourceIndexPath), let target = state.itemIdentifier(for: destinationIndexPath), item != target,
              let source = state.sectionIdentifier(for: sourceIndexPath.section), let destination = state.sectionIdentifier(for: destinationIndexPath.section) else { return }
        let initial = state.snapshot
        var snapshot = initial
        let initialOutlines = [source, destination].map { (section: $0, outline: self.snapshot(for: $0)) }
        if sectionSnapshots[source] == nil && sectionSnapshots[destination] == nil {
            if destinationIndexPath > sourceIndexPath { snapshot.moveItem(item, afterItem: target) } else { snapshot.moveItem(item, beforeItem: target) }
        } else {
            // The rows of the destination as the view shows them once the dragged cell left.
            let rows = initial.itemIdentifiers(inSection: destination).filter { $0 != item }
            let previous = destinationIndexPath.item > 0 ? rows[min(destinationIndexPath.item, rows.count) - 1] : nil
            var moved = NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>()
            if var outline = sectionSnapshots[source] {
                moved = outline.snapshot(of: item, includingParent: true)
                if let previous, source == destination, moved.contains(previous) {
                    collectionView.reloadData()
                    return
                }
                outline.delete([item])
                sectionSnapshots[source] = outline
            } else {
                moved.append([item])
            }
            snapshot.deleteItems(moved.visibleItems)
            if sectionSnapshots[destination] == nil, moved.items.count != moved.visibleItems.count {
                // A collapsed parent's hidden rows can't live in a flat section: it becomes an
                // outline of its rows, so the whole subtree lands there.
                var outline = NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>()
                outline.append(snapshot.itemIdentifiers(inSection: destination))
                sectionSnapshots[destination] = outline
            }
            if var outline = sectionSnapshots[destination] {
                outline.place(moved, below: previous)
                sectionSnapshots[destination] = outline
            } else if let previous {
                snapshot.insertItems(moved.visibleItems, afterItem: previous)
            } else if let first = snapshot.itemIdentifiers(inSection: destination).first {
                snapshot.insertItems(moved.visibleItems, beforeItem: first)
            } else {
                snapshot.appendItems(moved.visibleItems, toSection: destination)
            }
            for section in Set([source, destination]) {
                guard let outline = sectionSnapshots[section] else { continue }
                snapshot.deleteItems(snapshot.itemIdentifiers(inSection: section))
                snapshot.appendItems(outline.visibleItems, toSection: section)
            }
        }
        state.snapshot = snapshot
        var seen = Set<SectionIdentifierType>()
        let sectionTransactions = initialOutlines.compactMap { entry -> NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType>? in
            guard seen.insert(entry.section).inserted else { return nil }
            let final = self.snapshot(for: entry.section)
            return NSDiffableDataSourceSectionTransaction(sectionIdentifier: entry.section, initialSnapshot: entry.outline, finalSnapshot: final, difference: final.items.difference(from: entry.outline.items))
        }
        let transaction = NSDiffableDataSourceTransaction(initialSnapshot: initial, finalSnapshot: snapshot, difference: snapshot.itemIdentifiers.difference(from: initial.itemIdentifiers), sectionTransactions: sectionTransactions)
        state.snapshot = initial
        reorderingHandlers.willReorder?(transaction)
        state.snapshot = snapshot
        collectionView.reloadData()
        reorderingHandlers.didReorder?(transaction)
    }

    public init(collectionView: UICollectionView, cellProvider: @escaping CellProvider) {
        self.collectionView = collectionView
        self.cellProvider = cellProvider
        super.init()
        collectionView.dataSource = self
    }

    /// Applies the snapshot: animating, the items in both snapshots keep their cells and slide
    /// to their new places while removed ones fade out and added ones fade in (reloaded and
    /// reconfigured items get fresh cells); otherwise the view reloads to match.
    open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true, completion: (() -> Void)? = nil) {
        let old = state.snapshot
        state.snapshot = snapshot
        guard animatingDifferences, let collectionView else {
            collectionView?.reloadData()
            if let completion { _ = UIKitScene.shared.schedule(after: 0) { completion() } }
            return
        }
        let diff = old.retained(in: snapshot)
        collectionView.animateUpdate(retained: diff.mapping, replaced: diff.replaced, completion: completion.map { done in { _ in done() } })
    }

    open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, completion: (() -> Void)? = nil) {
        apply(snapshot, animatingDifferences: false, completion: completion)
    }

    /// Applies the snapshot and returns once it is applied (Swift concurrency's form).
    public func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            apply(snapshot, animatingDifferences: animatingDifferences) { done.resume() }
        }
    }

    /// Reloads to the snapshot and returns once it is applied.
    public func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            applySnapshotUsingReloadData(snapshot) { done.resume() }
        }
    }

    /// The index of a section in the current snapshot, nil when it has none.
    open func index(for sectionIdentifier: SectionIdentifierType) -> Int? { state.index(for: sectionIdentifier) }

    /// Applies an outline to a section: the section shows the snapshot's visible items (the
    /// section is appended when the snapshot lacks it).
    open func apply(_ sectionSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, to section: SectionIdentifierType, animatingDifferences: Bool = true, completion: (() -> Void)? = nil) {
        sectionSnapshots[section] = sectionSnapshot
        var snapshot = state.snapshot
        if !snapshot.sectionIdentifiers.contains(section) { snapshot.appendSections([section]) }
        snapshot.deleteItems(snapshot.itemIdentifiers(inSection: section))
        snapshot.appendItems(sectionSnapshot.visibleItems, toSection: section)
        apply(snapshot, animatingDifferences: animatingDifferences, completion: completion)
    }

    /// Applies an outline to a section and returns once it is applied.
    public func apply(_ sectionSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, to section: SectionIdentifierType, animatingDifferences: Bool = true) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            apply(sectionSnapshot, to: section, animatingDifferences: animatingDifferences) { done.resume() }
        }
    }

    open func snapshot(for section: SectionIdentifierType) -> NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> {
        if let kept = sectionSnapshots[section] { return kept }
        var flat = NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>()
        flat.append(state.snapshot.itemIdentifiers(inSection: section))
        return flat
    }

    open func snapshot() -> NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> { state.snapshot }
    open func itemIdentifier(for indexPath: IndexPath) -> ItemIdentifierType? { state.itemIdentifier(for: indexPath) }
    open func indexPath(for itemIdentifier: ItemIdentifierType) -> IndexPath? { state.indexPath(for: itemIdentifier) }
    open func sectionIdentifier(for index: Int) -> SectionIdentifierType? { state.sectionIdentifier(for: index) }

    public func numberOfSections(in collectionView: UICollectionView) -> Int { state.snapshot.numberOfSections }
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        state.sectionIdentifier(for: section).map { state.snapshot.numberOfItems(inSection: $0) } ?? 0
    }
    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let item = state.itemIdentifier(for: indexPath), let cell = cellProvider(collectionView, indexPath, item) else { return UICollectionViewCell(frame: .zero) }
        // An outline's list cell indents by its level and shows its disclosure open or closed.
        if let listCell = cell as? UICollectionViewListCell, let section = state.sectionIdentifier(for: indexPath.section), let outline = sectionSnapshots[section] {
            // A sidebar's children of a header item sit level with it (uikit/collection/sidebar).
            let underHeader = listCell.isSidebarAppearance && (collectionView.collectionViewLayout as? UICollectionViewListLayout)?.listConfiguration.headerMode == .firstItemInSection
            listCell.indentationLevel = max(0, outline.level(of: item) - (underHeader ? 1 : 0))
            listCell.isOutlineExpanded = outline.isExpanded(item)
        }
        return cell
    }

    /// Expands or collapses the item at `indexPath` when it is an outline parent; false when
    /// the tap is not an outline's.
    func toggleOutlineItem(at indexPath: IndexPath) -> Bool {
        guard let item = state.itemIdentifier(for: indexPath), let section = state.sectionIdentifier(for: indexPath.section),
              var outline = sectionSnapshots[section], outline.hasChildren(item) else { return false }
        if outline.isExpanded(item) {
            guard sectionSnapshotHandlers.shouldCollapseItem?(item) ?? true else { return true }
            sectionSnapshotHandlers.willCollapseItem?(item)
            outline.collapse([item])
        } else {
            guard sectionSnapshotHandlers.shouldExpandItem?(item) ?? true else { return true }
            sectionSnapshotHandlers.willExpandItem?(item)
            if let provider = sectionSnapshotHandlers.snapshotForExpandingParent {
                let replacement = provider(item, outline.snapshot(of: item))
                outline.delete(outline.snapshot(of: item).items)
                outline.append(replacement.rootItems, to: item)
                for root in replacement.rootItems {
                    for child in replacement.snapshot(of: root).rootItems { outline.append([child], to: root) }
                }
            }
            outline.expand([item])
        }
        // The parent's cell survives the diff untouched: its disclosure takes the new state here.
        (collectionView?.cellForItem(at: indexPath) as? UICollectionViewListCell)?.isOutlineExpanded = outline.isExpanded(item)
        apply(outline, to: section, animatingDifferences: true)
        return true
    }
    public func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        supplementaryViewProvider?(collectionView, kind, indexPath) ?? UICollectionReusableView(frame: .zero)
    }
}

/// A table view data source driven by snapshots.
@preconcurrency @MainActor
open class UITableViewDiffableDataSource<SectionIdentifierType: Hashable & Sendable, ItemIdentifierType: Hashable & Sendable>: NSObject, UITableViewDataSource {
    public typealias CellProvider = (UITableView, IndexPath, ItemIdentifierType) -> UITableViewCell?

    private weak var tableView: UITableView?
    private let cellProvider: CellProvider
    private let state = DiffableState<SectionIdentifierType, ItemIdentifierType>()
    open var defaultRowAnimation: UITableView.RowAnimation = .automatic

    public init(tableView: UITableView, cellProvider: @escaping CellProvider) {
        self.tableView = tableView
        self.cellProvider = cellProvider
        super.init()
        tableView.dataSource = self
    }

    open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true, completion: (() -> Void)? = nil) {
        let old = state.snapshot
        state.snapshot = snapshot
        guard animatingDifferences, let tableView else {
            tableView?.reloadData()
            if let completion { _ = UIKitScene.shared.schedule(after: 0) { completion() } }
            return
        }
        let diff = old.retained(in: snapshot)
        tableView.animateUpdate(retained: diff.mapping, replaced: diff.replaced, completion: completion.map { done in { _ in done() } })
    }

    open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, completion: (() -> Void)? = nil) {
        apply(snapshot, animatingDifferences: false, completion: completion)
    }

    /// Applies the snapshot and returns once it is applied (Swift concurrency's form).
    public func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            apply(snapshot, animatingDifferences: animatingDifferences) { done.resume() }
        }
    }

    /// Reloads to the snapshot and returns once it is applied.
    public func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            applySnapshotUsingReloadData(snapshot) { done.resume() }
        }
    }

    /// The index of a section in the current snapshot, nil when it has none.
    open func index(for sectionIdentifier: SectionIdentifierType) -> Int? { state.index(for: sectionIdentifier) }

    open func snapshot() -> NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> { state.snapshot }
    open func itemIdentifier(for indexPath: IndexPath) -> ItemIdentifierType? { state.itemIdentifier(for: indexPath) }
    open func indexPath(for itemIdentifier: ItemIdentifierType) -> IndexPath? { state.indexPath(for: itemIdentifier) }
    open func sectionIdentifier(for index: Int) -> SectionIdentifierType? { state.sectionIdentifier(for: index) }

    /// The section titles a subclass supplies (UIKit's `tableView(_:titleForHeaderInSection:)` override).
    open func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { nil }
    open func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { nil }

    public func numberOfSections(in tableView: UITableView) -> Int { state.snapshot.numberOfSections }
    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        state.sectionIdentifier(for: section).map { state.snapshot.numberOfItems(inSection: $0) } ?? 0
    }
    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let item = state.itemIdentifier(for: indexPath), let cell = cellProvider(tableView, indexPath, item) else { return UITableViewCell(style: .default, reuseIdentifier: nil) }
        return cell
    }
}
