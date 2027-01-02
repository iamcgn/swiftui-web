// `#Preview` (Docs/elements/Preview.md): the macro keeps the preview's body as a `_Preview`
// registration (an enum with a compiler-unique name conforming to `_PreviewRegistration`);
// natively `_PreviewRegistry.all` finds them in the binary's conformance records, the wasm
// gallery lists them from a generated index; `PreviewTrait`s carry layouts and
// `PreviewModifier`s. The older `PreviewProvider` is found the same way, each view its
// `previews` lists at the top becoming a preview, and the `preview*` modifiers record what they
// ask for on the view, where the gallery reads them.
@_spi(Reflection) import Swift
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#if canImport(MachO)
import MachO
#endif

/// Creates a preview of a SwiftUI view, kept as a `_Preview` registration.
@freestanding(declaration)
public macro Preview(_ name: String? = nil, @ViewBuilder body: @escaping @MainActor () -> any View) =
    #externalMacro(module: "SwiftUIWebMacros", type: "PreviewMacro")

/// Creates a preview with traits (a fixed layout, orientations, `PreviewModifier`s).
@freestanding(declaration)
public macro Preview(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>, _ moreTraits: PreviewTrait<Preview.ViewTraits>..., @ViewBuilder body: @escaping @MainActor () -> any View) =
    #externalMacro(module: "SwiftUIWebMacros", type: "PreviewMacro")

/// Marks a variable declared in a `#Preview` body (`@Previewable @State var on = true`) as the
/// preview's own state: the preview's view keeps it as a stored property.
@attached(peer)
public macro Previewable() = #externalMacro(module: "SwiftUIWebMacros", type: "PreviewableMacro")

/// A preview, as the type its traits are for (`PreviewTrait<Preview.ViewTraits>`); `#Preview`
/// is the macro of the same name.
public struct Preview {
    /// The traits of a view's preview.
    public enum ViewTraits {}
}

/// Options a preview declares, for the kind of preview `T` (`Preview.ViewTraits` for a view).
/// Main-actor isolated, as Apple's is: so are the traits an extension declares, which may then
/// make a `PreviewModifier` (main-actor isolated too) from a value that is not Sendable, as
/// swift-dependencies' `.dependencies { }` makes one from its closure.
@MainActor
public struct PreviewTrait<T>: Sendable {
    package enum Kind: Sendable {
        case sizeThatFits
        case fixed(width: Double, height: Double)
        case orientation(String)
        case modifier(_PreviewModifierBox)
        case device(String)
        case context(_PreviewContextBox)
    }
    nonisolated package let kind: Kind
    nonisolated package init(_ kind: Kind) { self.kind = kind }

    /// The fixed layout the traits ask for, if any.
    nonisolated public var fixedSize: CGSize? {
        if case .fixed(let width, let height) = kind { return CGSize(width: width, height: height) }
        return nil
    }
}

/// A preview modifier as a trait keeps it: made on the main actor and only used there.
package struct _PreviewModifierBox: @unchecked Sendable {
    package let modifier: any PreviewModifier
}

/// A `previewContext` value as a trait keeps it (made and read on the main actor).
package struct _PreviewContextBox: @unchecked Sendable {
    package let context: any PreviewContext
}

extension PreviewTrait where T == Preview.ViewTraits {
    public init() { kind = .sizeThatFits }
    /// The preview takes the size its content asks for.
    public static var sizeThatFitsLayout: PreviewTrait { PreviewTrait(.sizeThatFits) }
    public static var landscapeLeft: PreviewTrait { PreviewTrait(.orientation("landscapeLeft")) }
    public static var landscapeRight: PreviewTrait { PreviewTrait(.orientation("landscapeRight")) }
    public static var portrait: PreviewTrait { PreviewTrait(.orientation("portrait")) }
    public static var portraitUpsideDown: PreviewTrait { PreviewTrait(.orientation("portraitUpsideDown")) }
    /// The preview is laid out at the given size.
    public static func fixedLayout(width: Double, height: Double) -> PreviewTrait { PreviewTrait(.fixed(width: width, height: height)) }
    /// A modifier applied around the preview's content, with a shared context made once.
    public static func modifier(_ modifier: some PreviewModifier) -> PreviewTrait { PreviewTrait(.modifier(_PreviewModifierBox(modifier: modifier))) }
}

/// A type that applies the same wrapping (a model, a style) to several previews, with a
/// context made once per process (`makeSharedContext`).
@MainActor @preconcurrency
public protocol PreviewModifier {
    associatedtype Context = Void
    associatedtype Body: View
    /// The content the modifier wraps.
    typealias Content = PreviewModifierContent
    /// Makes the context the previews share (loaded data, a container); nothing by default.
    static func makeSharedContext() async throws -> Context
    /// Wraps a preview's content with the shared context.
    @ViewBuilder func body(content: PreviewModifierContent, context: Context) -> Body
}

extension PreviewModifier where Context == Void {
    public static func makeSharedContext() async throws -> Void { () }
}

/// The content a `PreviewModifier` wraps.
public struct PreviewModifierContent: View {
    package let content: AnyView
    package init(_ content: AnyView) { self.content = content }
    public var body: some View { content }
}

/// A kept preview: its name, traits, source position and body.
public struct _Preview: Sendable {
    public let name: String?
    public let traits: [PreviewTrait<Preview.ViewTraits>]
    public let file: String
    public let line: Int
    public let body: @MainActor @Sendable () -> any View
    /// The platform a `PreviewProvider` asks for (nil for a `#Preview`, and by default).
    public let platform: PreviewPlatform?

    public init(name: String?, traits: [PreviewTrait<Preview.ViewTraits>], file: String, line: Int, platform: PreviewPlatform? = nil,
                @ViewBuilder body: @escaping @MainActor @Sendable () -> any View) {
        self.name = name
        self.traits = traits
        self.file = file
        self.line = line
        self.platform = platform
        self.body = body
    }

    /// The preview's display name: its own, else the file and line.
    public var displayName: String { name ?? "\(file.split(separator: "/").last.map(String.init) ?? file):\(line)" }

    /// The size the traits fix, if any (`sizeThatFitsLayout` and the orientations fix none).
    public var fixedSize: CGSize? { traits.lazy.compactMap(\.fixedSize).first }

    /// Whether the traits ask for the size the content fits (`sizeThatFitsLayout`,
    /// `previewLayout(.sizeThatFits)`).
    public var sizeThatFits: Bool {
        traits.contains { if case .sizeThatFits = $0.kind { return true } else { return false } }
    }

    /// The orientation the traits ask for (`portrait`, `landscapeLeft`, ...), by name.
    public var orientation: String? {
        traits.lazy.compactMap { trait -> String? in if case .orientation(let name) = trait.kind { return name } else { return nil } }.first
    }

    /// The device `previewDevice` names, if any.
    public var device: String? {
        traits.lazy.compactMap { trait -> String? in if case .device(let name) = trait.kind { return name } else { return nil } }.first
    }

    /// The contexts `previewContext` gives the preview (WidgetKit's widget size, say).
    @MainActor public var contexts: [any PreviewContext] {
        traits.compactMap { trait -> (any PreviewContext)? in if case .context(let box) = trait.kind { return box.context } else { return nil } }
    }

    /// The platform to show the preview on: the provider's, else the one its device is for (an
    /// iPhone, iPad or iPod touch is iOS, a Mac macOS, an Apple TV tvOS, an Apple Watch
    /// watchOS), else nil, which leaves it to whoever shows it.
    public var platformHint: PreviewPlatform? {
        if let platform { return platform }
        guard let device else { return nil }
        if device.hasPrefix("iPhone") || device.hasPrefix("iPad") || device.hasPrefix("iPod") { return .iOS }
        if device.hasPrefix("Mac") { return .macOS }
        if device.hasPrefix("Apple TV") { return .tvOS }
        if device.hasPrefix("Apple Watch") { return .watchOS }
        return nil
    }

    /// The preview's content with its modifiers applied (`_PreviewHost` makes the contexts).
    @MainActor public func makeView() -> AnyView {
        let modifiers = traits.compactMap { trait -> (any PreviewModifier)? in
            if case .modifier(let box) = trait.kind { return box.modifier }
            return nil
        }
        return AnyView(_PreviewHost(preview: self, modifiers: modifiers))
    }
}

/// What the macro expands a `#Preview` into: a type (with a compiler-unique name) holding its
/// `_Preview`. `_PreviewRegistry.all` finds the conformers natively.
public protocol _PreviewRegistration {
    @MainActor static var preview: _Preview { get }
}

/// Renders a preview's body under its modifiers, each with the context it makes (awaited on
/// appearance; the content shows once every context is ready).
struct _PreviewHost: View {
    let preview: _Preview
    let modifiers: [any PreviewModifier]
    @State private var contexts: [Any]?

    var body: some View {
        if modifiers.isEmpty {
            AnyView(preview.body())
        } else if let contexts {
            modified(contexts)
        } else {
            Color.clear.task {
                var made: [Any] = []
                for modifier in modifiers { made.append((try? await Self.makeContext(for: modifier)) as Any) }
                contexts = made
            }
        }
    }

    private static func makeContext(for modifier: any PreviewModifier) async throws -> Any {
        func make<M: PreviewModifier>(_: M) async throws -> Any { try await M.makeSharedContext() }
        return try await make(modifier)
    }

    private func modified(_ contexts: [Any]) -> AnyView {
        var content = AnyView(preview.body())
        for (modifier, context) in zip(modifiers, contexts) {
            func apply<M: PreviewModifier>(_ modifier: M) -> AnyView {
                guard let typed = context as? M.Context else { return content }
                return AnyView(modifier.body(content: PreviewModifierContent(content), context: typed))
            }
            content = apply(modifier)
        }
        return content
    }
}

/// A type that produces previews (the older API): found as `#Preview`s are (the binary's
/// conformance records natively, the generated index in the gallery), each view `previews` lists
/// at the top (in a `Group`, a list of views or a `ForEach`) being a preview of its own
/// (`_PreviewRegistry.previews(of:)`).
public protocol PreviewProvider {
    associatedtype Previews: View
    @ViewBuilder @MainActor static var previews: Previews { get }
    /// The platform to preview on (a hint; nil lets the target decide).
    @MainActor static var platform: PreviewPlatform? { get }
}

extension PreviewProvider {
    @MainActor public static var platform: PreviewPlatform? { nil }
}

/// The platforms a preview can run on.
public enum PreviewPlatform: Hashable, Sendable {
    case iOS
    case macOS
    case tvOS
    case watchOS
}

/// A device a preview targets (the gallery shows an iPhone's or iPad's on the iOS profile).
public struct PreviewDevice: RawRepresentable, ExpressibleByStringLiteral, Sendable {
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
}

/// How a `PreviewProvider` preview is laid out.
public enum PreviewLayout: Sendable {
    case device
    case sizeThatFits
    case fixed(width: CGFloat, height: CGFloat)
}

extension View {
    /// Overrides the device for a `PreviewProvider` preview (recorded; the gallery shows an
    /// iPhone's or iPad's on the iOS profile).
    nonisolated public func previewDevice(_ value: PreviewDevice?) -> some View { _PreviewAttributed(content: self, attribute: .device(value)) }
    /// Overrides the layout of a `PreviewProvider` preview: the gallery shows it at the fixed
    /// size, or at the size its content fits.
    nonisolated public func previewLayout(_ value: PreviewLayout) -> some View { _PreviewAttributed(content: self, attribute: .layout(value)) }
    /// Names a `PreviewProvider` preview (the gallery's name for it).
    nonisolated public func previewDisplayName(_ value: String?) -> some View { _PreviewAttributed(content: self, attribute: .displayName(value)) }
    /// Gives a `PreviewProvider` preview a context, such as WidgetKit's widget size (recorded:
    /// `_Preview.contexts`).
    nonisolated public func previewContext<C: PreviewContext>(_ value: C) -> some View { _PreviewAttributed(content: self, attribute: .context(value)) }
    /// Turns a `PreviewProvider` preview to an orientation (recorded; the gallery turns a preview
    /// without a layout of its own to it).
    nonisolated public func previewInterfaceOrientation(_ value: InterfaceOrientation) -> some View { _PreviewAttributed(content: self, attribute: .orientation(value)) }
}

/// What a `preview*` modifier asks of a `PreviewProvider` preview.
public enum _PreviewAttribute {
    case displayName(String?)
    case layout(PreviewLayout)
    case device(PreviewDevice?)
    case orientation(InterfaceOrientation)
    case context(any PreviewContext)
}

/// A view with a `preview*` modifier's request on it; it draws its content unchanged (the
/// request is a class so the runtime's field reflection ignores it).
public struct _PreviewAttributed<Content> {
    package let content: Content
    package let request: _PreviewAttributeBox

    package init(content: Content, attribute: _PreviewAttribute) {
        self.content = content
        request = _PreviewAttributeBox(attribute)
    }
}

extension _PreviewAttributed: View where Content: View {
    public var body: some View { content }
}

/// Holds a `preview*` modifier's request.
public final class _PreviewAttributeBox {
    package let attribute: _PreviewAttribute
    package init(_ attribute: _PreviewAttribute) { self.attribute = attribute }
}

/// What a preview's `preview*` modifiers ask for, read off its view: through other modifiers,
/// as Apple's preview traits pass through them, and the outermost of each kind winning; every
/// context is kept.
public struct _PreviewAttributes {
    public var displayName: String?
    public var layout: PreviewLayout?
    public var device: PreviewDevice?
    public var orientation: InterfaceOrientation?
    public var contexts: [any PreviewContext] = []

    public init() {}

    @MainActor public init(of view: any View) {
        var requests: [_PreviewAttribute] = []
        var current: any View = view
        while true {
            if let attributed = current as? any _PreviewAttributeCarrying {
                requests.append(attributed._previewAttribute)
                current = attributed._previewContent
            } else if let modified = current as? any _PreviewLookThrough {
                current = modified._previewContent
            } else {
                break
            }
        }
        for request in requests.reversed() {
            switch request {
            case .displayName(let name): displayName = name
            case .layout(let value): layout = value
            case .device(let value): device = value
            case .orientation(let value): orientation = value
            case .context(let context): contexts.insert(context, at: 0)
            }
        }
    }

    /// The traits these ask for, as a `#Preview`'s traits would say them.
    @MainActor public var traits: [PreviewTrait<Preview.ViewTraits>] {
        var traits: [PreviewTrait<Preview.ViewTraits>] = []
        switch layout {
        case .fixed(let width, let height)?: traits.append(.fixedLayout(width: Double(width), height: Double(height)))
        case .sizeThatFits?: traits.append(.sizeThatFitsLayout)
        case .device?, nil: break
        }
        if let orientation { traits.append(PreviewTrait(.orientation(orientation.id))) }
        if let device { traits.append(PreviewTrait(.device(device.rawValue))) }
        for context in contexts { traits.append(PreviewTrait(.context(_PreviewContextBox(context: context)))) }
        return traits
    }
}

/// A view carrying a `preview*` modifier's request.
@MainActor
public protocol _PreviewAttributeCarrying {
    var _previewAttribute: _PreviewAttribute { get }
    var _previewContent: any View { get }
}

extension _PreviewAttributed: _PreviewAttributeCarrying where Content: View {
    public var _previewAttribute: _PreviewAttribute { request.attribute }
    public var _previewContent: any View { content }
}

/// A view that preview requests are read through (a modified view).
@MainActor
public protocol _PreviewLookThrough {
    var _previewContent: any View { get }
}

extension ModifiedContent: _PreviewLookThrough where Content: View, Modifier: ViewModifier {
    public var _previewContent: any View { content }
}

/// A view whose children are separate previews when it is a `PreviewProvider`'s `previews`.
@MainActor
public protocol _PreviewList {
    var _previewItems: [any View] { get }
}

extension Group: _PreviewList where Content: View {
    public var _previewItems: [any View] { [content] }
}

extension TupleView: _PreviewList {
    public var _previewItems: [any View] {
        var items: [any View] = []
        let value = self.value
        _ = _forEachFieldWithKeyPath(of: T.self, options: []) { _, keyPath in
            if let view = value[keyPath: keyPath] as? any View { items.append(view) }
            return true
        }
        return items
    }
}

extension ForEach: _PreviewList where Content: View {
    public var _previewItems: [any View] { data.map { content($0) } }
}

/// The orientation of the interface from the user's point of view, as a preview asks for it.
public struct InterfaceOrientation: CaseIterable, Identifiable, Equatable, Sendable {
    /// The orientation's name is its identity.
    public typealias ID = String
    /// The orientation's name.
    public let id: String

    private init(id: String) { self.id = id }

    /// The device upright, with its top up.
    public static let portrait = InterfaceOrientation(id: "portrait")
    /// The device upside down.
    public static let portraitUpsideDown = InterfaceOrientation(id: "portraitUpsideDown")
    /// The device on its side, turned so its top points left.
    public static let landscapeLeft = InterfaceOrientation(id: "landscapeLeft")
    /// The device on its side, turned so its top points right.
    public static let landscapeRight = InterfaceOrientation(id: "landscapeRight")

    public static var allCases: [InterfaceOrientation] { [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight] }
}

/// A key for a value a preview context holds.
public protocol PreviewContextKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

/// What a preview runs in, beyond its device and layout (WidgetKit's `WidgetPreviewContext`).
public protocol PreviewContext {
    subscript<Key: PreviewContextKey>(key: Key.Type) -> Key.Value { get }
}

extension PreviewContext {
    public subscript<Key: PreviewContextKey>(key: Key.Type) -> Key.Value { Key.defaultValue }
}

// MARK: - Discovery

/// The previews an app declared with `#Preview`.
public enum _PreviewRegistry {
    /// Registrations added by hand or by a generated index (`scripts/gen-fixture-sources.py`
    /// emits one for the gallery, where no conformance records can be read).
    @MainActor public static var registered: [_Preview] = []

    /// Every `#Preview` in the process: the registered ones plus, on Apple platforms, the
    /// `_PreviewRegistration` conformers found in the loaded images' Swift protocol conformance
    /// records (`__TEXT,__swift5_proto`; the mechanism Xcode's previews use). Sorted by file
    /// and line.
    @MainActor public static var all: [_Preview] {
        var previews = registered
        var seen = Set(previews.map { "\($0.file):\($0.line)" })
        for type in conformers() {
            let found: [_Preview]
            if let registration = type as? any _PreviewRegistration.Type {
                found = [registration.preview]
            } else if let provider = type as? any PreviewProvider.Type {
                found = Self.previews(of: provider)
            } else {
                continue
            }
            for preview in found where seen.insert("\(preview.file):\(preview.line)").inserted { previews.append(preview) }
        }
        return previews.sorted { ($0.file, $0.line) < ($1.file, $1.line) }
    }

    /// A `PreviewProvider`'s previews, one for each view its `previews` lists at the top: the
    /// views of a `Group` or of a list of views, and the elements of a `ForEach` (a device
    /// each, say), as Xcode's canvas shows them one by one. Each is named by its
    /// `previewDisplayName`, with the layout, device, orientation and contexts its `preview*`
    /// modifiers ask for and the provider's platform; its file is the provider's type and its
    /// line its place in the list, so the generated index and the conformance scan agree.
    @MainActor public static func previews(of provider: any PreviewProvider.Type) -> [_Preview] {
        func open<P: PreviewProvider>(_: P.Type) -> [_Preview] {
            let file = String(reflecting: P.self)
            let platform = P.platform
            return items(of: P.previews).enumerated().map { index, item in
                let attributes = _PreviewAttributes(of: item)
                let box = _PreviewViewBox(item)
                return _Preview(name: attributes.displayName, traits: attributes.traits, file: file, line: index + 1, platform: platform) {
                    return box.view
                }
            }
        }
        return open(provider)
    }

    /// The views a `previews` value lists at the top, through groups, lists and `ForEach`es.
    @MainActor private static func items(of view: any View) -> [any View] {
        if let list = view as? any _PreviewList { return list._previewItems.flatMap { items(of: $0) } }
        return [view]
    }

    #if canImport(MachO)
    /// The `_PreviewRegistration` and `PreviewProvider` conformers in every loaded Mach-O image.
    private static func conformers() -> [Any.Type] {
        var result: [Any.Type] = []
        for index in 0..<_dyld_image_count() {
            guard let header = _dyld_get_image_header(index) else { continue }
            var size: UInt = 0
            let mh = UnsafeRawPointer(header).assumingMemoryBound(to: mach_header_64.self)
            guard let section = getsectiondata(mh, "__TEXT", "__swift5_proto", &size) else { continue }
            let base = UnsafeRawPointer(section)
            for offset in stride(from: 0, to: Int(size), by: 4) {
                let entry = base.advanced(by: offset)
                let descriptor = entry.advanced(by: Int(entry.load(as: Int32.self)))
                guard let proto = relativeIndirectable(descriptor), ["_PreviewRegistration", "PreviewProvider"].contains(contextName(proto)) else { continue }
                // The conformance's flags: bits 3–5 say how the type is referenced.
                let flags = descriptor.load(fromByteOffset: 12, as: UInt32.self)
                let kind = (flags >> 3) & 0x7
                guard kind == 0 || kind == 1 else { continue }
                let typeField = descriptor.advanced(by: 4)
                var typeDescriptor = typeField.advanced(by: Int(typeField.load(as: Int32.self)))
                if kind == 1 { typeDescriptor = typeDescriptor.load(as: UnsafeRawPointer.self) }
                // A generic type's accessor takes its arguments, which no conformance gives: skip it
                // (the context descriptor's flags, its first word, have the generic bit 0x80).
                guard typeDescriptor.load(as: UInt32.self) & 0x80 == 0 else { continue }
                // The type descriptor's metadata accessor (its fourth word; it takes a size_t) hands back the
                // metadata; the second return word (the state) is dropped.
                let accessField = typeDescriptor.advanced(by: 12)
                let accessor = unsafeBitCast(accessField.advanced(by: Int(accessField.load(as: Int32.self))), to: (@convention(c) (CUnsignedLong) -> UnsafeRawPointer).self)
                let metadata = unsafeBitCast(accessor(0), to: Any.Type.self)
                if metadata is any _PreviewRegistration.Type || metadata is any PreviewProvider.Type { result.append(metadata) }
            }
        }
        return result
    }

    /// A relative pointer whose low bit means "to a pointer to the target".
    private static func relativeIndirectable(_ field: UnsafeRawPointer) -> UnsafeRawPointer? {
        let offset = field.load(as: Int32.self)
        if offset == 0 { return nil }
        let target = field.advanced(by: Int(offset & ~1))
        return offset & 1 == 1 ? target.load(as: UnsafeRawPointer.self) : target
    }

    /// A context descriptor's name (its third word, a relative pointer to a C string).
    private static func contextName(_ descriptor: UnsafeRawPointer) -> String {
        let field = descriptor.advanced(by: 8)
        return String(cString: field.advanced(by: Int(field.load(as: Int32.self))).assumingMemoryBound(to: CChar.self))
    }
    #else
    private static func conformers() -> [Any.Type] { [] }
    #endif
}

/// A preview's view, made once and handed to each render (a `PreviewProvider`'s are values).
private final class _PreviewViewBox: @unchecked Sendable {
    let view: any View
    init(_ view: any View) { self.view = view }
}
