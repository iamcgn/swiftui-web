// `onReceive` over WebCombine's publishers (decision 0021): the Combine-free `Publisher`,
// `Just`, the subjects, `Timer.publish`, `NotificationCenter.publisher`, `objectWillChange`
// and `$published` live in Packages/WebGraphics' WebCombine, which SwiftUI re-exports (and
// `import Combine` names on wasm).
import WebCombine

// MARK: - onReceive

/// `onReceive`: the action runs with every value the publisher delivers while the view is mounted.
/// Each update hands the node the newest action, so the values reach the closure the view made
/// last, and a different publisher object (another subject) is subscribed in place of the old
/// one (#1030).
public struct _OnReceiveModifier {
    /// Subscribes, delivering each value to the relay's current action (called on the main
    /// actor, where the node mounts).
    package let subscribe: (_OnReceiveRelay) -> AnyCancellable
    /// The action this view made, which the relay calls with a value.
    package let perform: @MainActor (Any) -> Void
    /// The publisher's object, when it is one or holds one (a subject, `$property`), so a
    /// change of publisher can be told; nil for a publisher made of closures.
    package let identity: ObjectIdentifier?
    package init(identity: ObjectIdentifier?, perform: @escaping @MainActor (Any) -> Void,
                 subscribe: @escaping (_OnReceiveRelay) -> AnyCancellable) {
        self.identity = identity
        self.perform = perform
        self.subscribe = subscribe
    }
}

/// What an `onReceive` subscription calls with each value: the newest action of its view.
@MainActor
package final class _OnReceiveRelay {
    package var perform: @MainActor (Any) -> Void
    package init(perform: @escaping @MainActor (Any) -> Void) { self.perform = perform }
}

extension _OnReceiveModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        OnReceiveNode(context)
    }
}

extension View {
    /// Adds an action to perform when this view detects data emitted by the given publisher.
    /// The subscription is made when the view appears and ends when it disappears.
    nonisolated public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping @MainActor (P.Output) -> Void) -> some View where P.Failure == Never {
        // The publisher is used on the main actor only (the node subscribes when it mounts).
        nonisolated(unsafe) let held = publisher
        let identity: ObjectIdentifier?
        if type(of: publisher) is AnyClass {
            identity = ObjectIdentifier(publisher as AnyObject)
        } else {
            identity = (publisher as? any _PublisherObjectIdentity)?._publisherObjectIdentity
        }
        return modifier(_OnReceiveModifier(identity: identity, perform: { value in
            if let value = value as? P.Output { action(value) }
        }, subscribe: { relay in
            MainActor.assumeIsolated { held._subscribe { value in relay.perform(value) } }
        }))
    }
}

/// A view that subscribes to a publisher with an action: `content` with `onReceive`.
@frozen
public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    /// The content view.
    nonisolated(unsafe) public var content: Content
    /// The publisher the view subscribes to.
    nonisolated(unsafe) public var publisher: PublisherType
    /// The action to perform when the publisher produces an output.
    nonisolated(unsafe) public var action: @MainActor (PublisherType.Output) -> Void

    nonisolated public init(content: Content, publisher: PublisherType, action: @escaping @MainActor (PublisherType.Output) -> Void) {
        self.content = content
        self.publisher = publisher
        self.action = action
    }

    public var body: some View { content.onReceive(publisher, perform: action) }
}
