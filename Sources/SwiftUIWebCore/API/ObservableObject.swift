/// SwiftUI's `ObservableObject` wrappers over WebCombine's family (`Docs/elements/ObservableObject.md`):
/// `@StateObject`, `@ObservedObject` and `@EnvironmentObject` subscribe the view's node so a
/// change invalidates it.
import WebCombine

// MARK: - Subscriptions kept by nodes

/// A node's subscription to an object's publisher: invalidates the node on every change.
@MainActor
package final class _ObjectSubscription {
    package private(set) var objectID: ObjectIdentifier?
    private var cancellable: AnyCancellable?
    /// The node told of changes (a representable's creation installs for a node of its own
    /// before the real one takes the storage over).
    private weak var observer: ViewNode?

    package init() {}

    package func observe(_ object: any ObservableObject, from node: ViewNode) {
        let id = ObjectIdentifier(object)
        guard id != objectID || observer !== node else { return }
        cancellable?.cancel()
        objectID = id
        observer = node
        cancellable = object.objectWillChange.subscribe { [weak node] in node?.invalidate() }
    }
}

/// The wrapper `$model` gives for an observed object, by its earlier name.
public typealias _ObservedObjectWrapper<ObjectType: ObservableObject> = ObservedObject<ObjectType>.Wrapper

// MARK: - StateObject

/// A property wrapper that instantiates an observable object once per view identity.
@MainActor @preconcurrency
@propertyWrapper
public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    package let make: () -> ObjectType
    package var box: _StateObjectBox<ObjectType>?

    /// Creates a new state object with an initial wrapped value.
    public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) {
        make = thunk
    }

    /// The underlying value referenced by the state object.
    public var wrappedValue: ObjectType { box?.object ?? make() }

    /// A projection of the state object that creates bindings to its properties.
    public var projectedValue: ObservedObject<ObjectType>.Wrapper { ObservedObject<ObjectType>.Wrapper(object: wrappedValue) }

    @MainActor
    public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        if let existing = slot as? _StateObjectBox<ObjectType> {
            box = existing
        } else {
            let created = _StateObjectBox(object: make())
            slot = created
            box = created
        }
        box?.subscription.observe(box!.object, from: node)
    }
}

package final class _StateObjectBox<ObjectType: ObservableObject> {
    package let object: ObjectType
    package let subscription: _ObjectSubscription
    @MainActor package init(object: ObjectType) {
        self.object = object
        subscription = _ObjectSubscription()
    }
}

// MARK: - ObservedObject

/// A property wrapper that subscribes to an observable object and invalidates a view when the
/// observable object changes. Main-actor isolated, as Apple's is: a Swift 5 type that holds one
/// (swift-perception's back-ported `Bindable`) is inferred main-actor isolated too, so a library's
/// extension of that type can form key paths to main-actor members (the Composable
/// Architecture's `Perception.Bindable.scope`).
@MainActor @preconcurrency
@propertyWrapper
public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {
    /// The underlying value referenced by the observed object.
    public var wrappedValue: ObjectType

    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
    public init(initialValue: ObjectType) { self.wrappedValue = initialValue }

    /// A projection of the observed object that creates bindings to its properties.
    public var projectedValue: ObservedObject<ObjectType>.Wrapper { ObservedObject<ObjectType>.Wrapper(object: wrappedValue) }

    @MainActor
    public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        let subscription = (slot as? _ObjectSubscription) ?? _ObjectSubscription()
        slot = subscription
        subscription.observe(wrappedValue, from: node)
    }
}

extension ObservedObject {
    /// A binding-producing wrapper for an observed object's properties (`$model.property`).
    /// Nested, as Apple's is, so a library can extend it (`extension ObservedObject.Wrapper`,
    /// the Composable Architecture's store bindings).
    @dynamicMemberLookup
    public struct Wrapper {
        package let object: ObjectType

        package init(object: ObjectType) { self.object = object }

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            let object = self.object
            return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }
}

// MARK: - EnvironmentObject

/// A property wrapper that reads an observable object supplied by an ancestor with
/// `environmentObject(_:)` and invalidates the view when it changes.
@MainActor @preconcurrency
@propertyWrapper
public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    package var object: ObjectType?

    public init() {}

    /// The underlying value referenced by the environment object.
    public var wrappedValue: ObjectType {
        guard let object else {
            fatalError("No ObservableObject of type \(ObjectType.self) found. A View.environmentObject(_:) for \(ObjectType.self) may be missing as an ancestor of this view.")
        }
        return object
    }

    /// A projection that creates bindings to the environment object's properties: a wrapper of
    /// its own, `EnvironmentObject<ObjectType>.Wrapper`, as Apple's is.
    public var projectedValue: EnvironmentObject<ObjectType>.Wrapper { EnvironmentObject<ObjectType>.Wrapper(object: wrappedValue) }

    @MainActor
    public mutating func _install(in node: ViewNode, slot: inout AnyObject?) {
        object = node.environment._observableObject(ObjectType.self)
        guard let object else { return }
        let subscription = (slot as? _ObjectSubscription) ?? _ObjectSubscription()
        slot = subscription
        subscription.observe(object, from: node)
    }
}

extension EnvironmentObject {
    /// A binding-producing wrapper for an environment object's properties (`$model.property`),
    /// nested as Apple's is; it makes the same bindings as `ObservedObject.Wrapper`.
    @dynamicMemberLookup
    public struct Wrapper {
        package let object: ObjectType

        package init(object: ObjectType) { self.object = object }

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            let object = self.object
            return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
        }
    }
}

extension EnvironmentValues {
    package func _observableObject<T: ObservableObject>(_ type: T.Type) -> T? {
        values[ObjectIdentifier(type)] as? T
    }

    package mutating func _setObservableObject<T: ObservableObject>(_ object: T) {
        values[ObjectIdentifier(T.self)] = object
        didMutate()
    }
}

/// Stores an observable object in the environment. Produced by `View.environmentObject(_:)`.
public struct _EnvironmentObjectModifier<T: ObservableObject> {
    package let object: T
    package init(object: T) { self.object = object }
}

extension _EnvironmentObjectModifier: ViewModifier, _EnvironmentModifier {
    public typealias Body = Never

    package func modifyEnvironment(_ values: inout EnvironmentValues) {
        values._setObservableObject(object)
    }

    @MainActor
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        EnvironmentModifierNode(context)
    }
}

extension View {
    /// Supplies an observable object to a view's hierarchy.
    nonisolated public func environmentObject<T: ObservableObject>(_ object: T) -> some View {
        modifier(_EnvironmentObjectModifier(object: object))
    }

    /// The same for an object whose type is known only at run time (the app-level objects).
    @MainActor
    package func _environmentObject(erased object: any WebCombine.ObservableObject) -> AnyView {
        func open<T: WebCombine.ObservableObject>(_ object: T) -> AnyView { AnyView(environmentObject(object)) }
        return open(object)
    }
}
