// The iOS 26 drag and drop values: the sessions a source and a destination see, the
// operations each side allows, and a destination's set of suggested operations. A page is one
// app with one pointer, so a session describes the runtime's own drag: copy is always allowed,
// aliases and deletes are carried but never performed, and an AppKit drag never matches.

extension DropOperation {
    /// A set of drop operations, as a drag source suggests them.
    public struct Set: OptionSet, Hashable, Sendable, CustomStringConvertible {
        public typealias RawValue = Int
        public typealias Element = DropOperation.Set
        public typealias ArrayLiteralElement = DropOperation.Set

        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// Copy the data to the destination.
        public static let copy = Set(rawValue: 1 << 0)
        /// Move the data instead of copying it.
        public static let move = Set(rawValue: 1 << 1)
        /// Delete the data.
        public static let delete = Set(rawValue: 1 << 2)
        /// Make an alias to the data.
        public static let alias = Set(rawValue: 1 << 3)
        /// Cancel the operation.
        public static let cancel = Set(rawValue: 1 << 4)
        /// The operation is forbidden.
        public static let forbidden = Set(rawValue: 1 << 5)

        public var description: String {
            var names: [String] = []
            if contains(.copy) { names.append("copy") }
            if contains(.move) { names.append("move") }
            if contains(.delete) { names.append("delete") }
            if contains(.alias) { names.append("alias") }
            if contains(.cancel) { names.append("cancel") }
            if contains(.forbidden) { names.append("forbidden") }
            return "[" + names.joined(separator: ", ") + "]"
        }
    }
}

/// A drag in progress, as its source sees it.
public struct DragSession: Identifiable {
    /// Identifies one drag session.
    public struct ID: Hashable, Sendable, CustomDebugStringConvertible {
        package let rawValue: Int
        package init(rawValue: Int) { self.rawValue = rawValue }

        /// Whether this is the session of an AppKit drag object. A page has no AppKit drags, so
        /// none matches.
        public func matches(_ session: AnyObject) -> Bool { false }

        public var debugDescription: String { "DragSession.ID(\(rawValue))" }
    }

    /// Where a drag session is in its life.
    public enum Phase: Hashable, Sendable, CustomStringConvertible {
        /// The drag is about to begin.
        case initial
        /// The drag moved to a new location.
        case active
        /// The drag is about to finish with the operation.
        case ending(DropOperation)
        /// The drag finished with the operation.
        case ended(DropOperation)
        /// The dragged items were transferred.
        case dataTransferCompleted

        public var description: String {
            switch self {
            case .initial: "initial"
            case .active: "active"
            case .ending(let operation): "ending(\(operation))"
            case .ended(let operation): "ended(\(operation))"
            case .dataTransferCompleted: "dataTransferCompleted"
            }
        }
    }

    public var id: ID
    /// The index of the dragged item under the pointer.
    public var draggedItemIndex: Int
    /// The drag's location in the source's coordinates.
    public var location: CGPoint
    public var phase: Phase
    package var itemIDs: [AnyHashable]

    package init(id: ID = ID(rawValue: 0), draggedItemIndex: Int = 0, location: CGPoint = .zero, phase: Phase = .initial, itemIDs: [AnyHashable] = []) {
        self.id = id
        self.draggedItemIndex = draggedItemIndex
        self.location = location
        self.phase = phase
        self.itemIDs = itemIDs
    }

    /// The identifiers of the dragged items, when they are of `type`.
    public func draggedItemIDs<ItemID>(for type: ItemID.Type) -> [ItemID] {
        itemIDs.compactMap { $0.base as? ItemID }
    }
}

/// A drag over a drop destination, as the destination sees it.
public struct DropSession: Identifiable, CustomDebugStringConvertible {
    /// Identifies one drop session.
    public struct ID: Hashable, Sendable, CustomStringConvertible {
        package let rawValue: Int
        package init(rawValue: Int) { self.rawValue = rawValue }

        /// Whether this is the session of an AppKit drag object. A page has no AppKit drags, so
        /// none matches.
        public func matches(_ session: AnyObject) -> Bool { false }

        public var description: String { "DropSession.ID(\(rawValue))" }
    }

    /// What a drop session knows of a drag that started in this app.
    public struct LocalSession {
        package var itemIDs: [AnyHashable]
        package init(itemIDs: [AnyHashable]) { self.itemIDs = itemIDs }

        /// The identifiers of the dragged items, when they are of `type`.
        public func draggedItemIDs<ItemID>(for type: ItemID.Type) -> [ItemID] {
            itemIDs.compactMap { $0.base as? ItemID }
        }
    }

    /// Where a drop session is in its life.
    public enum Phase: Hashable, Sendable, CustomStringConvertible {
        /// The drag is entering the destination.
        case entering
        /// The drag is inside the destination.
        case active
        /// The drag left the destination.
        case exiting
        /// The drop finished with the operation.
        case ended(DropOperation)
        /// The dropped items were transferred.
        case dataTransferCompleted

        public var description: String {
            switch self {
            case .entering: "entering"
            case .active: "active"
            case .exiting: "exiting"
            case .ended(let operation): "ended(\(operation))"
            case .dataTransferCompleted: "dataTransferCompleted"
            }
        }
    }

    public var id: ID
    /// How many items the drop carries.
    public var itemsCount: Int
    /// The drop's location in the destination's coordinates.
    public var location: CGPoint
    /// What the session knows of a drag that started in this app, if it did.
    public var localSession: LocalSession?
    public var phase: Phase
    /// The destination view's size.
    public var size: CGSize
    /// The operations the drag source suggests.
    public var suggestedOperations: DropOperation.Set

    package init(id: ID = ID(rawValue: 0), location: CGPoint, size: CGSize, itemsCount: Int, phase: Phase,
                 localSession: LocalSession? = nil, suggestedOperations: DropOperation.Set = .copy) {
        self.id = id
        self.location = location
        self.size = size
        self.itemsCount = itemsCount
        self.phase = phase
        self.localSession = localSession
        self.suggestedOperations = suggestedOperations
    }

    public var debugDescription: String {
        "DropSession(phase: \(phase), location: \(location), itemsCount: \(itemsCount))"
    }
}

/// The operations a drag source allows.
public struct DragConfiguration: Sendable, CustomDebugStringConvertible {
    /// The operations allowed when the drop lands in this app. Copy is always allowed.
    public struct OperationsWithinApp: Sendable {
        package var allowCopy = true
        package var allowMove = false
        package var allowDelete = false
        /// Whether the destination may make an alias.
        public var allowAlias = false

        public init() {}
        public init(allowMove: Bool) { self.allowMove = allowMove }
        public init(allowCopy: Bool, allowMove: Bool, allowDelete: Bool) {
            self.allowCopy = allowCopy
            self.allowMove = allowMove
            self.allowDelete = allowDelete
        }
    }

    /// The operations allowed when the drop lands in another app.
    public struct OperationsOutsideApp: Sendable {
        package var allowCopy = true
        package var allowMove = false
        package var allowDelete = false
        /// Whether the destination may make an alias.
        public var allowAlias = false

        public init() {}
        public init(allowCopy: Bool) { self.allowCopy = allowCopy }
        public init(allowCopy: Bool, allowMove: Bool, allowDelete: Bool) {
            self.allowCopy = allowCopy
            self.allowMove = allowMove
            self.allowDelete = allowDelete
        }
    }

    public var operationsWithinApp: OperationsWithinApp
    public var operationsOutsideApp: OperationsOutsideApp

    public init(allowMove: Bool) {
        operationsWithinApp = OperationsWithinApp(allowMove: allowMove)
        operationsOutsideApp = OperationsOutsideApp()
    }

    public init(allowMove: Bool, allowDelete: Bool) {
        operationsWithinApp = OperationsWithinApp(allowCopy: true, allowMove: allowMove, allowDelete: allowDelete)
        operationsOutsideApp = OperationsOutsideApp()
    }

    public init(operationsWithinApp: OperationsWithinApp, operationsOutsideApp: OperationsOutsideApp) {
        self.operationsWithinApp = operationsWithinApp
        self.operationsOutsideApp = operationsOutsideApp
    }

    /// The operations allowed within the app, as a set.
    package var allowedWithinApp: DropOperation.Set {
        var set: DropOperation.Set = []
        if operationsWithinApp.allowCopy { set.insert(.copy) }
        if operationsWithinApp.allowMove { set.insert(.move) }
        if operationsWithinApp.allowDelete { set.insert(.delete) }
        if operationsWithinApp.allowAlias { set.insert(.alias) }
        return set
    }

    public var debugDescription: String { "DragConfiguration(withinApp: \(allowedWithinApp))" }
}

/// What a drop destination does with a drag over it.
public struct DropConfiguration: Sendable {
    public var operation: DropOperation
    /// How many of the drag's items the destination takes (nil for all).
    public var acceptedItemCount: Int?

    public init(operation: DropOperation) {
        self.operation = operation
        self.acceptedItemCount = nil
    }
}

extension DropOperation {
    /// The operation as a member of a set.
    package var set: DropOperation.Set {
        switch self {
        case .cancel: .cancel
        case .forbidden: .forbidden
        case .copy: .copy
        case .move: .move
        }
    }
}

private struct _DragConfigurationKey: EnvironmentKey {
    static let defaultValue: DragConfiguration? = nil
}

private struct _DragSessionUpdatedKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: ((DragSession) -> Void)? = nil
}

extension EnvironmentValues {
    package var _dragConfiguration: DragConfiguration? {
        get { self[_DragConfigurationKey.self] }
        set { self[_DragConfigurationKey.self] = newValue }
    }
    package var _dragSessionUpdated: ((DragSession) -> Void)? {
        get { self[_DragSessionUpdatedKey.self] }
        set { self[_DragSessionUpdatedKey.self] = newValue }
    }
}

extension View {
    /// Allows `configuration`'s operations for drags that start in this view: a destination in
    /// the app whose `dropConfiguration` asks for an operation the source does not allow takes no
    /// drop (copy is always allowed), and destinations see the allowed set as their sessions'
    /// suggested operations. A drag that leaves the page always copies.
    nonisolated public func dragConfiguration(_ configuration: DragConfiguration) -> some View {
        environment(\._dragConfiguration, configuration)
    }

    /// Calls `onUpdate` as a drag from this view changes: initial as it lifts, active as it
    /// moves, then ending and ended with the operation the drop took (cancel when nothing took
    /// it) and, after a drop, the data transferred.
    nonisolated public func onDragSessionUpdated(_ onUpdate: @escaping (DragSession) -> Void) -> some View {
        environment(\._dragSessionUpdated, onUpdate)
    }
}
