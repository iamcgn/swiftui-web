// SwiftUI's 2019 beta names, which apps written that summer still carry (SwiftUITodo): each maps
// onto what replaced it. They are kept apart from the current API and deprecated with the name
// that replaced them, so they change nothing for other apps.
import WebFoundation
import WebCombine

// MARK: BindableObject

/// An object that announces its changes after they happen on `didChange` (beta 1 to 4).
@available(*, deprecated, renamed: "ObservableObject")
public protocol BindableObject: WebCombine.ObservableObject {
    associatedtype PublisherType: WebCombine.Publisher where PublisherType.Failure == Never
    var didChange: PublisherType { get }
}

private struct BindableLink {
    weak var object: AnyObject?
    let publisher: WebCombine.ObservableObjectPublisher
    let link: WebCombine.AnyCancellable
}

@MainActor private var bindablePublishers: [ObjectIdentifier: BindableLink] = [:]

@available(*, deprecated)
extension BindableObject where ObjectWillChangePublisher == WebCombine.ObservableObjectPublisher {
    /// Each `didChange` reaches the views watching the object, as `objectWillChange` does.
    public var objectWillChange: WebCombine.ObservableObjectPublisher {
        nonisolated(unsafe) let object = self
        return MainActor.assumeIsolated {
            let key = ObjectIdentifier(object)
            if let kept = bindablePublishers[key], kept.object === object { return kept.publisher }
            let publisher = WebCombine.ObservableObjectPublisher()
            let link = object.didChange.sink { _ in publisher.send() }
            bindablePublishers[key] = BindableLink(object: object, publisher: publisher, link: link)
            return publisher
        }
    }
}

// MARK: State

extension State {
    /// The binding to the state (beta 1 to 4).
    @available(*, deprecated, renamed: "projectedValue")
    public var binding: Binding<Value> { projectedValue }

    /// The state's value (beta 1 to 4).
    @available(*, deprecated, renamed: "wrappedValue")
    public var value: Value {
        get { wrappedValue }
        nonmutating set { wrappedValue = newValue }
    }
}

// MARK: TextField

extension TextField where Label == Text {
    /// A text field with its placeholder as a `Text` (beta 1 to 4).
    @available(*, deprecated, renamed: "init(_:text:onEditingChanged:onCommit:)")
    public init(_ text: Binding<String>, placeholder: Text? = nil, onEditingChanged: @escaping (Bool) -> Void = { _ in },
                onCommit: @escaping () -> Void = {}) {
        self.init(text: text, prompt: placeholder) { placeholder ?? Text("") }
        self.onEditingChanged = onEditingChanged
        self.onCommit = onCommit
    }
}

// MARK: NavigationButton

/// A button that pushes a destination (beta 1 to 4): `NavigationLink` with its old name.
@available(*, deprecated, renamed: "NavigationLink")
public struct NavigationButton<Label: View, Destination: View>: View {
    private let destination: Destination
    private let label: Label

    public init(destination: Destination, isDetail: Bool = true, onTrigger: @escaping () -> Bool = { true }, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }

    public var body: some View { NavigationLink(destination: destination) { label } }
}

// MARK: Modifiers

extension View {
    /// A border with rounded corners (beta 1 to 4).
    @available(*, deprecated, message: "Use .overlay(RoundedRectangle(cornerRadius:).strokeBorder(_:lineWidth:))")
    nonisolated public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1, cornerRadius: CGFloat) -> some View {
        overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(content, lineWidth: width))
    }

    /// Runs `action` when the view is tapped `count` times (beta 1 to 4).
    @available(*, deprecated, renamed: "onTapGesture(count:perform:)")
    nonisolated public func tapAction(count: Int = 1, _ action: @escaping () -> Void) -> some View {
        onTapGesture(count: count, perform: action)
    }
}
