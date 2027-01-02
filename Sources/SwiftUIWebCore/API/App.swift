import Observation
import WebCombine
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
/// A part of an app's user interface with a life cycle managed by the system.
@MainActor @preconcurrency
public protocol Scene {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }

    /// Hidden hook: the scene's root views, for hosts that mount them.
    @MainActor static func _windows(of scene: Self) -> [_WindowDescriptor]
}

extension Scene {
    public static func _windows(of scene: Self) -> [_WindowDescriptor] {
        Body._windows(of: scene.body)
    }

    @MainActor public static func _rootViews(of scene: Self) -> [AnyView] {
        _windows(of: scene).map { $0.make(nil) }
    }
}

/// `Never` as a scene reuses its `View` body; the default `_rootViews` is unreachable.
extension Never: Scene {}

/// A result builder for composing a collection of scenes into a single composite scene.
@resultBuilder
public enum SceneBuilder {
    public static func buildBlock<Content: Scene>(_ content: Content) -> Content { content }
    public static func buildBlock<each Content: Scene>(_ content: repeat each Content) -> _TupleScene<(repeat each Content)> {
        _TupleScene(value: (repeat each content), roots: { value in
            var roots: [_WindowDescriptor] = []
            for scene in repeat each value { roots += _sceneWindows(scene) }
            return roots
        })
    }
    public static func buildExpression<Content: Scene>(_ content: Content) -> Content { content }
    /// An `if #available` scene: kept behind the marker so `buildOptional` can take it.
    public static func buildLimitedAvailability(_ scene: some Scene) -> any Scene & _LimitedAvailabilitySceneMarker {
        _LimitedAvailabilityScene(content: scene)
    }
    /// The scene of an `if #available` block, or no windows when the block didn't run.
    public static func buildOptional(_ scene: (any Scene & _LimitedAvailabilitySceneMarker)?) -> some Scene {
        _OptionalScene(content: scene)
    }
}

/// A scene that came from an `if #available` block in a `SceneBuilder`.
@MainActor @preconcurrency
public protocol _LimitedAvailabilitySceneMarker {
    /// The windows of the scene behind the marker.
    func _markedWindows() -> [_WindowDescriptor]
}

/// The scene of an `if #available` block.
public struct _LimitedAvailabilityScene<Content: Scene> {
    let content: Content
}

// The conformances sit in extensions so the builder (not main-actor isolated) can make one.
extension _LimitedAvailabilityScene: Scene, _LimitedAvailabilitySceneMarker {
    public typealias Body = Never
    public var body: Never { fatalError("_LimitedAvailabilityScene has no body") }
    public static func _windows(of scene: _LimitedAvailabilityScene<Content>) -> [_WindowDescriptor] { Content._windows(of: scene.content) }
    public func _markedWindows() -> [_WindowDescriptor] { Content._windows(of: content) }
}

/// An optional `if #available` scene: its windows, or none.
public struct _OptionalScene {
    let content: (any Scene & _LimitedAvailabilitySceneMarker)?
}

extension _OptionalScene: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("_OptionalScene has no body") }
    public static func _windows(of scene: _OptionalScene) -> [_WindowDescriptor] { scene.content?._markedWindows() ?? [] }
}

/// Two or more scenes in a `SceneBuilder` block.
public struct _TupleScene<T> {
    public var value: T
    package let roots: @MainActor (T) -> [_WindowDescriptor]
}

extension _TupleScene: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("_TupleScene has no body") }
    public static func _windows(of scene: _TupleScene<T>) -> [_WindowDescriptor] { scene.roots(scene.value) }
}

@MainActor
private func _sceneWindows<S: Scene>(_ scene: S) -> [_WindowDescriptor] { S._windows(of: scene) }

/// A scene that presents a group of identically structured windows.
/// A window scene the app declares: what to show, under which id, for which value type.
public struct _WindowDescriptor {
    public enum Kind: Equatable, Sendable { case windowGroup, window, settings, menuBarExtra }
    package var kind: Kind
    package var id: String?
    package var title: String?
    package var valueType: Any.Type?
    package var defaultSize: CGSize?
    /// `defaultPosition`: where the window opens in the host (centred when nil).
    package var defaultPosition: UnitPoint?
    /// `windowResizability(.contentSize)`: the window keeps its content's size (no resize grip).
    package var resizable = true
    /// `windowStyle(.hiddenTitleBar)` / `.plain`: no title bar (the traffic lights stay).
    package var hidesTitleBar = false
    /// `commands` on the scene: the app's menus (`Commands`).
    package var commands: [_CommandMenuData] = []
    /// A `DocumentGroup`'s document operations (the runtime's New, Open and Save).
    package var documentType: _DocumentTypeBox?
    /// Builds the root for a window; a window group over a value gets the box its binding writes
    /// to. A scene modifier that wraps the roots (`environment`, `environmentObject`) replaces it.
    package var make: @MainActor (_WindowValueBox?) -> AnyView

    package init(kind: Kind, id: String?, title: String?, valueType: Any.Type? = nil, make: @escaping @MainActor (_WindowValueBox?) -> AnyView) {
        self.kind = kind
        self.id = id
        self.title = title
        self.valueType = valueType
        self.make = make
    }
}

/// The value a window group window shows, shared with its content's binding.
@MainActor
public final class _WindowValueBox {
    public var value: Any?
    package var onChange: (() -> Void)?
    /// Called when the binding stores a value, so the window's restoration record follows it.
    package var onStore: (() -> Void)?
    package init(_ value: Any?) { self.value = value }
}

public struct WindowGroup<Content: View> {
    package let descriptor: _WindowDescriptor

    public init(@ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: nil) { _ in AnyView(view) }
    }

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: title) { _ in AnyView(view) }
    }

    public init(id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: nil) { _ in AnyView(view) }
    }

    public init(_ title: String, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: title) { _ in AnyView(view) }
    }

    /// A group whose windows show a value; `openWindow(value:)` opens one per distinct value.
    public init<D: Hashable & Codable, C: View>(for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: nil, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(id: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: nil, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ title: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: title, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ title: String, id: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: title, type: type, content: content)
    }

    /// A group whose windows show a value, `defaultValue` while a window opens with none.
    public init<D: Hashable & Codable, C: View>(for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: nil, type: type, content: content, defaultValue: defaultValue)
    }

    public init<D: Hashable & Codable, C: View>(id: String, for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: nil, type: type, content: content, defaultValue: defaultValue)
    }

    public init<D: Hashable & Codable, C: View>(_ title: String, for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: title, type: type, content: content, defaultValue: defaultValue)
    }

    public init<D: Hashable & Codable, C: View>(_ title: String, id: String, for type: D.Type = D.self,
                                                @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C, defaultValue: @escaping @MainActor () -> D)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: title, type: type, content: content, defaultValue: defaultValue)
    }

    /// A group that makes its content afresh for each window it opens.
    @_disfavoredOverload
    public init(@ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: nil) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init(id: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: nil) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init(_ title: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: title) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init(_ title: String, id: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: title) { _ in AnyView(makeContent()) }
    }

    private static func valued<D: Hashable & Codable, C: View>(id: String?, title: String?, type: D.Type,
                                                       content: @escaping @MainActor (Binding<D>) -> C,
                                                       defaultValue: @escaping @MainActor () -> D) -> _WindowDescriptor {
        _WindowDescriptor(kind: .windowGroup, id: id, title: title, valueType: type) { box in
            let box = box ?? _WindowValueBox(nil)
            let binding = Binding<D>(get: {
                if let value = box.value as? D { return value }
                // The window keeps the value it was made with, so the factory runs once per window.
                let made = defaultValue()
                box.value = made
                box.onStore?()
                return made
            }, set: { box.value = $0; box.onStore?(); box.onChange?() })
            return AnyView(PresentedWindowContent<D, C> { content(binding) })
        }
    }

    private static func valued<D: Hashable & Codable, C: View>(id: String?, title: String?, type: D.Type,
                                                       content: @escaping @MainActor (Binding<D?>) -> C) -> _WindowDescriptor {
        _WindowDescriptor(kind: .windowGroup, id: id, title: title, valueType: type) { box in
            let box = box ?? _WindowValueBox(nil)
            let binding = Binding<D?>(get: { box.value as? D }, set: { box.value = $0; box.onStore?(); box.onChange?() })
            return AnyView(PresentedWindowContent<D, C> { content(binding) })
        }
    }
}

// SwiftUI's other title forms: a `Text`, a localized key and any string. Each keeps its title's
// text as the `String` form does (a key as its table gives it). The `String` overloads above
// stay, so a literal or a `String` resolves to them exactly as before; the `StringProtocol` form
// takes the rest (a `Substring`). The `makeContent` forms stay disfavored against `content`, as
// the `String` ones are, so a trailing closure keeps picking `content`.
extension WindowGroup {
    public init(_ title: Text, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: title.resolvedString) { _ in AnyView(view) }
    }

    public init(_ title: Text, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: title.resolvedString) { _ in AnyView(view) }
    }

    public init<D: Hashable & Codable, C: View>(_ title: Text, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: title.resolvedString, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ title: Text, id: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: title.resolvedString, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ title: Text, for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: title.resolvedString, type: type, content: content, defaultValue: defaultValue)
    }

    public init<D: Hashable & Codable, C: View>(_ title: Text, id: String, for type: D.Type = D.self,
                                                @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C, defaultValue: @escaping @MainActor () -> D)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: title.resolvedString, type: type, content: content, defaultValue: defaultValue)
    }

    @_disfavoredOverload
    public init(_ title: Text, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: title.resolvedString) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init(_ title: Text, id: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: title.resolvedString) { _ in AnyView(makeContent()) }
    }

    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: Text(titleKey).resolvedString) { _ in AnyView(view) }
    }

    public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: Text(titleKey).resolvedString) { _ in AnyView(view) }
    }

    public init<D: Hashable & Codable, C: View>(_ titleKey: LocalizedStringKey, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: Text(titleKey).resolvedString, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: Text(titleKey).resolvedString, type: type, content: content)
    }

    public init<D: Hashable & Codable, C: View>(_ titleKey: LocalizedStringKey, for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: Text(titleKey).resolvedString, type: type, content: content, defaultValue: defaultValue)
    }

    public init<D: Hashable & Codable, C: View>(_ titleKey: LocalizedStringKey, id: String, for type: D.Type = D.self,
                                                @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C, defaultValue: @escaping @MainActor () -> D)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: Text(titleKey).resolvedString, type: type, content: content, defaultValue: defaultValue)
    }

    @_disfavoredOverload
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: Text(titleKey).resolvedString) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: Text(titleKey).resolvedString) { _ in AnyView(makeContent()) }
    }

    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: String(title)) { _ in AnyView(view) }
    }

    public init<S: StringProtocol>(_ title: S, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: String(title)) { _ in AnyView(view) }
    }

    public init<S: StringProtocol, D: Hashable & Codable, C: View>(_ title: S, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: String(title), type: type, content: content)
    }

    public init<S: StringProtocol, D: Hashable & Codable, C: View>(_ title: S, id: String, for type: D.Type, @ViewBuilder content: @escaping @MainActor (Binding<D?>) -> C)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: String(title), type: type, content: content)
    }

    public init<S: StringProtocol, D: Hashable & Codable, C: View>(_ title: S, for type: D.Type = D.self, @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C,
                                                defaultValue: @escaping @MainActor () -> D) where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: nil, title: String(title), type: type, content: content, defaultValue: defaultValue)
    }

    public init<S: StringProtocol, D: Hashable & Codable, C: View>(_ title: S, id: String, for type: D.Type = D.self,
                                                @ViewBuilder content: @escaping @MainActor (Binding<D>) -> C, defaultValue: @escaping @MainActor () -> D)
    where Content == PresentedWindowContent<D, C> {
        descriptor = Self.valued(id: id, title: String(title), type: type, content: content, defaultValue: defaultValue)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: nil, title: String(title)) { _ in AnyView(makeContent()) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, id: String, @ViewBuilder makeContent: @escaping @MainActor () -> Content) {
        descriptor = _WindowDescriptor(kind: .windowGroup, id: id, title: String(title)) { _ in AnyView(makeContent()) }
    }
}

/// What a window of a value's group shows: its content for the value it was opened with
/// (`WindowGroup(for:)` makes it, as SwiftUI's does).
public struct PresentedWindowContent<Data: Decodable & Encodable & Hashable, Content: View>: View {
    let make: @MainActor () -> Content

    package init(_ make: @escaping @MainActor () -> Content) {
        self.make = make
    }

    public var body: Content { make() }
}

extension WindowGroup: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("WindowGroup has no body") }
    public static func _windows(of scene: WindowGroup<Content>) -> [_WindowDescriptor] { [scene.descriptor] }
}

/// A single window, opened by id.
public struct Window<Content: View> {
    package let descriptor: _WindowDescriptor

    public init(_ title: String, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .window, id: id, title: title) { _ in AnyView(view) }
    }
}

extension Window {
    /// A window titled by a `Text`, a localized key or any string (its title kept as text).
    public init(_ title: Text, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .window, id: id, title: title.resolvedString) { _ in AnyView(view) }
    }

    public init(_ titleKey: LocalizedStringKey, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .window, id: id, title: Text(titleKey).resolvedString) { _ in AnyView(view) }
    }

    public init<S: StringProtocol>(_ title: S, id: String, @ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .window, id: id, title: String(title)) { _ in AnyView(view) }
    }
}

extension Window: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("Window has no body") }
    public static func _windows(of scene: Window<Content>) -> [_WindowDescriptor] { [scene.descriptor] }
}

/// The settings window, opened by `openSettings`.
public struct Settings<Content: View> {
    package let descriptor: _WindowDescriptor

    public init(@ViewBuilder content: () -> Content) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .settings, id: "com.apple.SwiftUI.Settings", title: "Settings") { _ in AnyView(view) }
    }
}

extension Settings: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("Settings has no body") }
    public static func _windows(of scene: Settings<Content>) -> [_WindowDescriptor] { [scene.descriptor] }
}

/// A menu bar item; recorded but not shown (browsers have no menu bar).
public struct MenuBarExtra<Label: View, Content: View> {
    package let descriptor: _WindowDescriptor

    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        let view = content()
        descriptor = _WindowDescriptor(kind: .menuBarExtra, id: nil, title: nil) { _ in AnyView(view) }
    }
}

extension MenuBarExtra where Label == Text {
    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, label: { Text(title) })
    }

    public init(_ title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, label: { Text(title) })
    }
}

extension MenuBarExtra: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("MenuBarExtra has no body") }
    public static func _windows(of scene: MenuBarExtra<Label, Content>) -> [_WindowDescriptor] {
        // Stub only (SwiftUI Web): a page has no menu bar to put the item in; the desktop app could show it in the system's menu bar.
        _WebStub.pageOnly("MenuBarExtra", "the item is not shown and its content is never drawn")
        return [scene.descriptor]
    }
}

/// A scene with a modifier applied (default size; the others are accepted and ignored).
public struct _ModifiedScene<Base: Scene> {
    package let base: Base
    package let transform: (inout _WindowDescriptor) -> Void
}

extension _ModifiedScene: Scene {
    public typealias Body = Never
    public var body: Never { fatalError("_ModifiedScene has no body") }
    public static func _windows(of scene: _ModifiedScene<Base>) -> [_WindowDescriptor] {
        Base._windows(of: scene.base).map { var d = $0; scene.transform(&d); return d }
    }
}

public enum WindowResizability: Sendable { case automatic, contentSize, contentMinSize }
public struct MenuBarExtraStyle: Sendable {
    public static var automatic: MenuBarExtraStyle { MenuBarExtraStyle() }
    public static var menu: MenuBarExtraStyle { MenuBarExtraStyle() }
    public static var window: MenuBarExtraStyle { MenuBarExtraStyle() }
}
public struct WindowStyle: Sendable {
    package let hidesTitleBar: Bool
    package init(hidesTitleBar: Bool = false) { self.hidesTitleBar = hidesTitleBar }
    public static var automatic: WindowStyle { WindowStyle() }
    public static var hiddenTitleBar: WindowStyle { WindowStyle(hidesTitleBar: true) }
    public static var titleBar: WindowStyle { WindowStyle() }
    public static var plain: WindowStyle { WindowStyle(hidesTitleBar: true) }
}

extension Scene {
    /// The size a window opens at (its content is laid out in it).
    public func defaultSize(width: CGFloat, height: CGFloat) -> some Scene {
        _ModifiedScene(base: self) { $0.defaultSize = CGSize(width: width, height: height) }
    }
    public func defaultSize(_ size: CGSize) -> some Scene { defaultSize(width: size.width, height: size.height) }
    /// `.contentSize` keeps an in-host window at its content's size (no resize grip); the
    /// others let its corner drag.
    public func windowResizability(_ resizability: WindowResizability) -> some Scene {
        _ModifiedScene(base: self) { $0.resizable = resizability != .contentSize }
    }
    /// `.hiddenTitleBar` and `.plain` open the in-host window without its 28 pt title bar.
    public func windowStyle(_ style: WindowStyle) -> some Scene { _ModifiedScene(base: self) { $0.hidesTitleBar = style.hidesTitleBar } }
    public func menuBarExtraStyle(_ style: MenuBarExtraStyle) -> some Scene { _ModifiedScene(base: self) { _ in } }
    /// Where the in-host window opens (a unit point of the host; centred by default).
    public func defaultPosition(_ position: UnitPoint) -> some Scene { _ModifiedScene(base: self) { $0.defaultPosition = position } }
    /// The app's menu commands (`CommandMenu`, `CommandGroup`): their keyboard shortcuts work in
    /// every host, the native host builds its menu bar from them.
    public func commands<C: Commands>(@CommandsBuilder content: () -> C) -> some Scene {
        let menus = content()._commandMenus
        return _ModifiedScene(base: self) { $0.commands += menus }
    }

    // MARK: Environment on a scene (sw-scene-environment, decision 0021)

    /// Wraps every window's root in `transform`: how the scene modifiers that set the
    /// environment reach the views.
    package func _wrappingRoots(_ transform: @escaping @MainActor (AnyView) -> AnyView) -> some Scene {
        _ModifiedScene(base: self) { descriptor in
            let make = descriptor.make
            descriptor.make = { box in transform(make(box)) }
        }
    }

    /// Places an observable object in the environment of every window's root.
    public func environment<T: AnyObject & Observable>(_ object: T?) -> some Scene {
        nonisolated(unsafe) let object = object
        return _wrappingRoots { AnyView($0.environment(object)) }
    }

    /// Sets the environment value of the specified key path for every window's root.
    public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some Scene {
        nonisolated(unsafe) let value = value
        nonisolated(unsafe) let keyPath = keyPath
        return _wrappingRoots { AnyView($0.environment(keyPath, value)) }
    }

    /// Supplies an observable object to every window's root view hierarchy.
    public func environmentObject<T: WebCombine.ObservableObject>(_ object: T) -> some Scene {
        nonisolated(unsafe) let object = object
        return _wrappingRoots { AnyView($0.environmentObject(object)) }
    }

    /// Sets the default storage of `AppStorage` in every window.
    public func defaultAppStorage(_ store: UserDefaults) -> some Scene { environment(\.defaultAppStorage, store) }

    /// Adds an action to perform when the given value changes. The app's body is read again
    /// when its state changes (an app-level `@State` or `@StateObject`, its
    /// `@Environment(\.scenePhase)` as the page is hidden, shown or focused); the action runs
    /// after a read whose value differs from the read before, and after the first read when
    /// `initial` is true, as SwiftUI's does.
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some Scene {
        _sceneOnChange(of: value, initial: initial) { _, _ in action() }
        return self
    }
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some Scene {
        _sceneOnChange(of: value, initial: initial, action)
        return self
    }
    @available(*, deprecated, message: "Use `onChange` with a two or zero parameter action closure instead.")
    public func onChange<V: Equatable>(of value: V, perform action: @escaping (_ newValue: V) -> Void) -> some Scene {
        _sceneOnChange(of: value, initial: false) { action($1) }
        return self
    }

    /// Specifies the external events this scene handles (accepted: one window takes them all).
    public func handlesExternalEvents(matching conditions: Set<String>) -> some Scene { self }

    /// Sets whether the system restores this scene's windows at launch. A page reopens the
    /// windows the app declares (and a value window's saved value) either way, so it's accepted.
    public func restorationBehavior(_ behavior: SceneRestorationBehavior) -> some Scene { self }

    /// Sets the role the window manager gives this scene's windows (macOS). A page has one
    /// window manager, the runtime's, which treats every window alike; accepted.
    public func windowManagerRole(_ role: WindowManagerRole) -> some Scene { self }

    /// Transforms the environment value of the key path for every window's root.
    public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some Scene {
        nonisolated(unsafe) let keyPath = keyPath
        nonisolated(unsafe) let transform = transform
        return _wrappingRoots { AnyView($0.transformEnvironment(keyPath, transform: transform)) }
    }

    /// Takes out the menus this scene's `commands` added.
    public func commandsRemoved() -> some Scene {
        _ModifiedScene(base: self) { $0.commands = [] }
    }

    /// Replaces the menus this scene's `commands` added with `content`'s.
    public func commandsReplaced<C: Commands>(@CommandsBuilder content: () -> C) -> some Scene {
        let menus = content()._commandMenus
        return _ModifiedScene(base: self) { $0.commands = menus }
    }

    /// The system overlays' visibility for the scene's windows (accepted: a page shows none).
    public func persistentSystemOverlays(_ visibility: Visibility) -> some Scene {
        _ModifiedScene(base: self) { _ in }
    }
}

@MainActor @preconcurrency
public protocol App {
    associatedtype Body: Scene
    @SceneBuilder @MainActor @preconcurrency var body: Self.Body { get }

    init()

    /// Initializes and runs the app. The thin `SwiftUI` module provides the platform launcher.
    static func main()
}

/// The one instance of each app type, with its dynamic properties installed (decision 0021):
/// a `@StateObject` model declared on the `App` lives for the process, as SwiftUI keeps one
/// `App` value. The properties install into a node of their own; when one changes, the host
/// reads the app's body again and updates the main window's root in place (`_appRemount`),
/// then hands the read's scenes to the runtime, which updates the other open windows and the
/// commands in place (`Runtime.updateWindows`), as SwiftUI updates every scene.
@MainActor private var appInstances: [ObjectIdentifier: (app: Any, storage: AnyObject?, made: Any)] = [:]
@MainActor private let appPropertyRuntime = Runtime()
@MainActor private let appPropertyNode = _AppPropertyNode(parent: nil, runtime: appPropertyRuntime, environment: EnvironmentValues())

/// How a host re-reads the app's body after an app-level state change: its runtime (whose
/// scheduler coalesces the changes of one flush) and the re-mount.
@MainActor public var _appRemount: (runtime: Runtime, apply: @MainActor () -> Void)?

/// The scenes the latest read of the app's body described (`_windows()`), so a re-read the
/// host makes through `_appRemount` reaches every window and the commands.
@MainActor private var _appReadWindows: [_WindowDescriptor]?

/// Told by a host once the app's root is mounted in its runtime, before the host runs: the
/// framework registers what the app may reach through UIKit (the scene's window, decision 0021).
@MainActor public var _appDidMount: (@MainActor (Runtime) -> Void)?

/// Observable objects the app puts in every window's environment without a modifier: an
/// `@UIApplicationDelegateAdaptor` delegate that is an `ObservableObject`, as SwiftUI injects
/// it (decision 0021). Read when the windows are described.
@MainActor public var _appEnvironmentObjects: [any WebCombine.ObservableObject] = []

/// Observable (Observation) objects the app puts in every window's environment without a
/// modifier: an `@UIApplicationDelegateAdaptor` delegate, or the scene delegate its
/// `configurationForConnecting` names, that is `@Observable`, which SwiftUI makes readable
/// with `@Environment(Delegate.self)` (Harbour reads its scene delegate so).
@MainActor public var _appEnvironmentObservables: [any AnyObject & Observable] = []

/// The scene `onChange(of:)` modifiers of each app's body, told apart by the order a read meets
/// them (a scene body's structure is fixed apart from its conditionals): the values the last
/// read saw, the values of the read in progress, and the actions that read owes, run once it
/// ends, as SwiftUI runs them after the update and not while the body is being read.
@MainActor private var _sceneChangeValues: [ObjectIdentifier: [Any]] = [:]
@MainActor private var _sceneChangeReading: (app: ObjectIdentifier, values: [Any], actions: [() -> Void])?
@MainActor private func _sceneOnChange<V: Equatable>(of value: V, initial: Bool, _ action: @escaping (V, V) -> Void) {
    guard var reading = _sceneChangeReading else { return }   // a scene built outside an app's body
    let index = reading.values.count
    reading.values.append(value)
    let last = _sceneChangeValues[reading.app] ?? []
    if index < last.count, let old = last[index] as? V {
        if old != value { reading.actions.append { action(old, value) } }
    } else if initial {
        reading.actions.append { action(value, value) }
    }
    _sceneChangeReading = reading
}

/// The apps whose body reads `@Environment(\.scenePhase)`, with how to read it again; one host
/// lifecycle observer keeps the app properties' phase and re-reads them as it changes, so an
/// `onChange(of: scenePhase)` sees the phase through the same path as any other value.
@MainActor private var _scenePhaseReaders: [ObjectIdentifier: @MainActor () -> Void] = [:]
@MainActor private var _observesScenePhase = false
@MainActor private func _observeScenePhase() {
    guard !_observesScenePhase else { return }
    _observesScenePhase = true
    Runtime._hostLifecycleObservers.append { visible, focused in
        let phase: ScenePhase = !visible ? .background : (focused ? .active : .inactive)
        guard appPropertyNode.environment.scenePhase != phase else { return }
        appPropertyNode.environment.scenePhase = phase
        // Each app resolves its environment again and, without a host (tests), reads its body
        // now; a host re-reads its app's body on its scheduler, as for a state change.
        for reread in _scenePhaseReaders.values { reread() }
        if _appRemount != nil { appPropertyNode.invalidate() }
    }
}

@MainActor final class _AppPropertyNode: ViewNode {
    private var pending = false
    override package func invalidate() {
        guard let (runtime, apply) = _appRemount, !pending else { return }
        pending = true
        runtime.scheduler.enqueue { [weak self] in
            self?.pending = false
            _appReadWindows = nil
            apply()
            // The host's re-mount read the body; its scenes update the other windows and the
            // commands (a host whose apply does not read the body leaves them as they are).
            if let windows = _appReadWindows { runtime.updateWindows(windows) }
        }
    }
}

/// Root view of the first window of an app, for hosts.
extension App {
    /// The app's instance: made on the first use, its `@StateObject`, `@State` and
    /// `@Environment` properties installed once.
    @MainActor
    public static var _instance: Self {
        let key = ObjectIdentifier(Self.self)
        if let existing = appInstances[key]?.app as? Self { return existing }
        let made = Self()
        var app = made
        var storage: AnyObject?
        _DynamicPropertyFields<Self>.installAll(into: &app, node: appPropertyNode, slot: &storage)
        appInstances[key] = (app, storage, made)
        if _DynamicPropertyFields<Self>.shared.fields.contains(where: { $0.propertyType == Environment<ScenePhase>.self }) {
            _observeScenePhase()
            _scenePhaseReaders[key] = { Self._reresolveInstance(); if _appRemount == nil { _ = Self._windows() } }
        }
        return app
    }

    /// Installs the app's properties again into the value `init` made, keeping their storage
    /// (its state and state objects), as a view's are each update: its `@Environment`
    /// properties read the app properties' environment as it is now.
    @MainActor
    private static func _reresolveInstance() {
        let key = ObjectIdentifier(Self.self)
        guard let entry = appInstances[key], var app = entry.made as? Self else { return }
        var storage = entry.storage
        _DynamicPropertyFields<Self>.installAll(into: &app, node: appPropertyNode, slot: &storage)
        appInstances[key] = (app, storage, entry.made)
    }

    /// Tests: forgets the instance so the next `_instance` makes a new one.
    @MainActor
    public static func _resetInstance() {
        let key = ObjectIdentifier(Self.self)
        appInstances[key] = nil
        _sceneChangeValues[key] = nil
        _scenePhaseReaders[key] = nil
    }

    /// The app's window scenes, in declaration order; the app-level environment objects wrap
    /// every root.
    @MainActor
    public static func _windows() -> [_WindowDescriptor] {
        // The scene `onChange` modifiers the body meets compare with the last read's values;
        // their actions run once the read is done.
        let outer = _sceneChangeReading
        _sceneChangeReading = (ObjectIdentifier(Self.self), [], [])
        let windows = Body._windows(of: _instance.body)   // the instance first: its adaptor may register an object
        let reading = _sceneChangeReading
        _sceneChangeReading = outer
        if let reading {
            _sceneChangeValues[reading.app] = reading.values
            for action in reading.actions { action() }
        }
        let objects = _appEnvironmentObjects
        let observables = _appEnvironmentObservables
        guard !objects.isEmpty || !observables.isEmpty else { _appReadWindows = windows; return windows }
        let wrapped = windows.map { descriptor in
            var descriptor = descriptor
            let make = descriptor.make
            descriptor.make = { box in
                var view = make(box)
                for object in objects { view = AnyView(view._environmentObject(erased: object)) }
                for object in observables { view = _environment(observable: object, view) }
                return view
            }
            return descriptor
        }
        _appReadWindows = wrapped
        return wrapped
    }

    /// The root of the main window: the first window group (or window). A document group's
    /// main window gets a value box of its own (`Runtime.mainWindowBox`: its document).
    @MainActor
    public static func _rootView() -> AnyView {
        let windows = _windows()
        let main = windows.first { $0.kind == .windowGroup || $0.kind == .window } ?? windows.first
        guard let main else { return AnyView(EmptyView()) }
        if main.documentType != nil {
            let box = _WindowValueBox(nil)
            Runtime.mainWindowBox = box
            return main.make(box)
        }
        return main.make(nil)
    }
}

/// Whether a scene's windows are restored when the app launches again.
public struct SceneRestorationBehavior: Sendable {
    package enum Role: Sendable { case automatic, disabled }
    package let role: Role
    /// The system's default: restore the windows.
    public static let automatic = SceneRestorationBehavior(role: .automatic)
    /// Don't restore the windows.
    public static let disabled = SceneRestorationBehavior(role: .disabled)
}

/// How the window manager treats a scene's windows.
public struct WindowManagerRole: Sendable {
    package enum Role: Sendable { case associated, automatic, principal }
    package let role: Role
    /// Windows that belong to the app's principal windows (an inspector, a palette).
    public static let associated = WindowManagerRole(role: .associated)
    /// The role the scene's kind implies.
    public static let automatic = WindowManagerRole(role: .automatic)
    /// The app's main windows.
    public static let principal = WindowManagerRole(role: .principal)
}

/// `view.environment(object)` for an observable object whose type is known only at run time.
@MainActor func _environment(observable object: any AnyObject & Observable, _ view: AnyView) -> AnyView {
    func place<T: AnyObject & Observable>(_ object: T) -> AnyView { AnyView(view.environment(object)) }
    return place(object)
}
