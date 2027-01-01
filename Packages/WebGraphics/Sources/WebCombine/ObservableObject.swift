// The Combine-free `ObservableObject` family (`Docs/elements/ObservableObject.md`, decision
// 0021): objects publish through an `ObservableObjectPublisher`, `@Published` setters send
// before assigning, and SwiftUI's `@StateObject`/`@ObservedObject`/`@EnvironmentObject`
// wrappers subscribe the view's node so a change invalidates it. On wasm `import Combine`
// (Packages/Shadows) is this module.
import WebFoundation

/// A type of object with a publisher that emits before the object has changed. The publisher
/// is any that never fails (a `PassthroughSubject<Void, Never>` an object sends itself); an
/// object that declares none gets an `ObservableObjectPublisher`, as Combine's does.
public protocol ObservableObject: AnyObject {
    /// The type of publisher that emits before the object has changed.
    associatedtype ObjectWillChangePublisher: Publisher = ObservableObjectPublisher where ObjectWillChangePublisher.Failure == Never
    /// A publisher that emits before the object has changed.
    var objectWillChange: ObjectWillChangePublisher { get }
}

extension ObservableObject {
    /// Subscribes `changed` to the object's `objectWillChange`, whatever publisher it is: how
    /// SwiftUI's object wrappers watch an object they know only as `any ObservableObject`.
    @MainActor public func _subscribeToObjectWillChange(_ changed: @escaping @MainActor () -> Void) -> AnyCancellable {
        objectWillChange._subscribe({ _ in changed() }, { _ in })
    }

    /// The object's publisher when it is an `ObservableObjectPublisher`: the one its
    /// `@Published` properties announce their changes on.
    var _observableObjectPublisher: ObservableObjectPublisher? { objectWillChange as? ObservableObjectPublisher }
}

/// A publisher that publishes changes from observable objects: subscribers are closures.
public final class ObservableObjectPublisher: @unchecked Sendable {
    private var subscribers: [Int: @MainActor () -> Void] = [:]
    private var nextID = 0

    public init() {}

    /// Sends a change notification to every subscriber (on the main actor, where state changes).
    /// Combine's may be sent from any thread, SwiftUI warning that changes should be published
    /// from the main thread; one sent from another thread reaches the subscribers on the main
    /// actor, as soon as it runs.
    public func send() {
        guard Thread.isMainThread else {
            Task { @MainActor in self.send() }
            return
        }
        let current = Array(subscribers.values)
        MainActor.assumeIsolated { for subscriber in current { subscriber() } }
    }

    /// Subscribes a closure; the returned cancellable removes it.
    @MainActor public func subscribe(_ subscriber: @escaping @MainActor () -> Void) -> AnyCancellable {
        nextID += 1
        let id = nextID
        subscribers[id] = subscriber
        return AnyCancellable { [weak self] in
            MainActor.assumeIsolated { self?.subscribers[id] = nil }
        }
    }
}

/// A cancellable that runs a closure when cancelled or deallocated.
public final class AnyCancellable: Hashable, @unchecked Sendable {
    private var cancelClosure: (() -> Void)?

    public init(_ cancel: @escaping () -> Void) { cancelClosure = cancel }
    /// Wraps another cancellable: cancelling (or releasing) this one cancels it, as Combine's does.
    public convenience init<C: Cancellable>(_ canceller: C) {
        self.init { canceller.cancel() }
    }
    deinit { cancel() }

    public func cancel() {
        cancelClosure?()
        cancelClosure = nil
    }

    /// Stores this cancellable in a set.
    public func store(in set: inout Set<AnyCancellable>) { set.insert(self) }
    /// Stores this cancellable in a collection of cancellables (an array among them).
    public func store<C: RangeReplaceableCollection>(in collection: inout C) where C.Element == AnyCancellable {
        collection.append(self)
    }

    public static func == (lhs: AnyCancellable, rhs: AnyCancellable) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Publishers of objects that do not declare their own, kept by object identity.
@MainActor
private var objectPublishers: [ObjectIdentifier: (object: WeakObject, publisher: ObservableObjectPublisher)] = [:]

private struct WeakObject {
    weak var object: AnyObject?
}

/// The publisher kept for an object by identity, created on first access.
private func keptPublisher(for object: AnyObject) -> ObservableObjectPublisher {
    nonisolated(unsafe) let object = object
    return MainActor.assumeIsolated {
        let key = ObjectIdentifier(object)
        if let entry = objectPublishers[key], entry.object.object === object { return entry.publisher }
        if objectPublishers.count > 64 { objectPublishers = objectPublishers.filter { $0.value.object.object != nil } }
        let publisher = ObservableObjectPublisher()
        objectPublishers[key] = (WeakObject(object: object), publisher)
        return publisher
    }
}

/// The publisher a `@Published` property of `object` announces its changes on: the object's
/// `objectWillChange` when it is an `ObservableObject`, otherwise one kept for the object, as
/// Combine lets `@Published` sit in any class (2026-12-03, TCA's `Logger`). An object whose
/// `objectWillChange` is another publisher sends it itself: its `@Published` properties
/// announce nothing on it, as Combine's don't.
func _publishedChanges(of object: AnyObject) -> ObservableObjectPublisher? {
    if let observable = object as? any ObservableObject { return observable._observableObjectPublisher }
    return keptPublisher(for: object)
}

extension ObservableObject where ObjectWillChangePublisher == ObservableObjectPublisher {
    /// The default publisher: one per object, created on first access.
    public var objectWillChange: ObservableObjectPublisher { keptPublisher(for: self) }
}

// MARK: - Published

/// The subscribers of one `@Published` property's `$property` publisher, kept by reference so
/// every copy of the wrapper's storage shares them.
final class _PublishedChanges<Value>: @unchecked Sendable {
    let subscribers = _Subscribers<Value, Never>()
    /// The property's value, kept here so `$property` doesn't hold the object (#1042).
    var current: Value
    /// An upstream republished into the property (`assign(to: &$property)`), kept as long as
    /// the property, as Combine ties that subscription to it.
    var assignment: AnyCancellable?
    init(_ current: Value) { self.current = current }
}

/// A type that publishes a property marked with an attribute: setting the wrapped value sends
/// the enclosing object's `objectWillChange`, then the new value to the property's own
/// publisher, before the assignment, as Combine's does.
@propertyWrapper
public struct Published<Value> {
    private var stored: Value
    private let changes: _PublishedChanges<Value>

    public init(wrappedValue: Value) { stored = wrappedValue; changes = _PublishedChanges(wrappedValue) }
    public init(initialValue: Value) { stored = initialValue; changes = _PublishedChanges(initialValue) }

    /// Only accessible through the enclosing-instance subscript; the property is always inside an object.
    @available(*, unavailable, message: "@Published is only available on properties of classes")
    public var wrappedValue: Value {
        get { fatalError() }
        set { fatalError() }
    }

    /// The property's publisher (`$property`): its current value, then each value assigned to
    /// this property alone, delivered as it is set (before the storage changes).
    public struct Publisher {
        /// Reads the property's current value (set when the object is known).
        let read: (() -> Value)?
        let changes: _PublishedChanges<Value>?
        /// Sets the property through its object, so `objectWillChange` is sent (`assign(to:)`).
        let write: ((Value) -> Void)?
        init(read: (() -> Value)? = nil, changes: _PublishedChanges<Value>? = nil, write: ((Value) -> Void)? = nil) {
            self.read = read
            self.changes = changes
            self.write = write
        }
    }

    public var projectedValue: Publisher {
        get { Publisher() }
        set {}
    }

    public static subscript<EnclosingSelf: AnyObject>(
        _enclosingInstance object: EnclosingSelf,
        wrapped wrappedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Value>,
        storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Published<Value>>
    ) -> Value {
        get { object[keyPath: storageKeyPath].stored }
        set { Self.set(newValue, in: object, storage: storageKeyPath) }
    }

    /// A write: the object's `objectWillChange`, then the property's subscribers, then the storage.
    private static func set<EnclosingSelf: AnyObject>(_ newValue: Value, in object: EnclosingSelf,
                                                      storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Published<Value>>) {
        nonisolated(unsafe) let target = object
        MainActor.assumeIsolated { _publishedChanges(of: target)?.send() }
        object[keyPath: storageKeyPath].changes.subscribers.send(newValue)
        object[keyPath: storageKeyPath].stored = newValue
        object[keyPath: storageKeyPath].changes.current = newValue
    }

    public static subscript<EnclosingSelf: AnyObject>(
        _enclosingInstance object: EnclosingSelf,
        projected projectedKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Publisher>,
        storage storageKeyPath: ReferenceWritableKeyPath<EnclosingSelf, Published<Value>>
    ) -> Publisher {
        get {
            // The projection holds the property's changes, not the object, which it outlives
            // as Combine's does (#1042); its writer holds the object weakly.
            nonisolated(unsafe) let storage = storageKeyPath
            return Publisher(changes: object[keyPath: storageKeyPath].changes) { [weak object] value in
                if let object { Self.set(value, in: object, storage: storage) }
            }
        }
        set {}
    }
}


/// A publisher value that stands for an object, as `$property` stands for its property's
/// changes, so SwiftUI's `onReceive` can tell when a view hands it a different one (#1030).
public protocol _PublisherObjectIdentity {
    var _publisherObjectIdentity: ObjectIdentifier? { get }
}

extension Published.Publisher: _PublisherObjectIdentity {
    public var _publisherObjectIdentity: ObjectIdentifier? { changes.map { ObjectIdentifier($0) } }
}
