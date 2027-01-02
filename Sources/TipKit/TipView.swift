// The views that show tips: `TipView` inline, `popoverTip` in a popover, and the styles and
// appearance modifiers around them. A tip shows while its status is available; its close button
// invalidates it (`tipClosed`), and an action button calls the view's action handler.
import WebFoundation
import SwiftUI

/// What a tip view style draws: the tip and the handler of its actions.
public struct TipViewStyleConfiguration {
    public let tip: any Tip
    let actionHandler: (Tips.Action) -> Void
    let arrowEdge: Edge?
    /// Called after the close button invalidates the tip (sets the view's `isPresented` to false).
    var onClose: (() -> Void)? = nil

    /// The tip's title, message, image and actions, for a style that draws them itself.
    public var title: Text? { tip.title }
    public var message: Text? { tip.message }
    public var image: Image? { tip.image }
    public var actions: [Tips.Action] { tip.actions }

    /// Runs the action: its own closure, then the view's handler.
    public func perform(_ action: Tips.Action) {
        action.handler()
        actionHandler(action)
    }
}

/// How a `TipView` draws its tip.
@MainActor @preconcurrency
public protocol TipViewStyle {
    associatedtype Body: View
    typealias Configuration = TipViewStyleConfiguration
    @ViewBuilder @MainActor func makeBody(configuration: Configuration) -> Body
}

/// The standard tip: its image, title, message, close button and actions, on a rounded panel.
public struct _DefaultTipViewStyle: TipViewStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _TipContent(configuration: configuration) }
}

/// The compact tip, as the standard one here.
public struct MiniTipViewStyle: TipViewStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { _TipContent(configuration: configuration) }
}

extension TipViewStyle where Self == MiniTipViewStyle {
    public static var miniTip: MiniTipViewStyle { MiniTipViewStyle() }
}

extension TipViewStyle where Self == _DefaultTipViewStyle {
    public static var automatic: _DefaultTipViewStyle { _DefaultTipViewStyle() }
}

struct _AnyTipViewStyle {
    let make: @MainActor (TipViewStyleConfiguration) -> AnyView
}

struct _TipAppearance {
    var style: _AnyTipViewStyle?
    var background: AnyShapeStyle?
    var cornerRadius: CGFloat = 13
    var imageSize: CGSize?
    var imageStyle: AnyShapeStyle?
    /// Whether the views behind a popover tip take presses (`tipBackgroundInteraction`).
    var backgroundInteraction: PresentationBackgroundInteraction?
}

private struct _TipAppearanceKey: EnvironmentKey {
    static var defaultValue: _TipAppearance { _TipAppearance() }
}

extension EnvironmentValues {
    var _tipAppearance: _TipAppearance {
        get { self[_TipAppearanceKey.self] }
        set { self[_TipAppearanceKey.self] = newValue }
    }
}

/// A tip's image, title, message, close button and actions.
struct _TipContent: View {
    let configuration: TipViewStyleConfiguration
    @Environment(\._tipAppearance) private var appearance

    var body: some View {
        let tip = configuration.tip
        let actions = tip.actions
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                if let image = tip.image {
                    image
                        .font(.title2)
                        .foregroundStyle(appearance.imageStyle ?? AnyShapeStyle(.tint))
                        .frame(width: appearance.imageSize?.width, height: appearance.imageSize?.height)
                }
                VStack(alignment: .leading, spacing: 4) {
                    tip.title
                        .font(.headline)
                    if let message = tip.message {
                        message
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    tip.invalidate(reason: .tipClosed)
                    configuration.onClose?()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            if !actions.isEmpty {
                Divider()
                ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                    Button {
                        configuration.perform(Tips.Action(action, index: index))
                    } label: {
                        (action.title ?? Text(action.id))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                }
            }
        }
    }
}

/// Shows the tip while it may show, and counts its displays.
struct _TipPresence<Content: View>: View {
    let id: String
    let content: Content
    @State private var shownAt: Date?

    var body: some View {
        content
            .onAppear {
                shownAt = Date()
                _TipStore.shared.beginDisplay(id)
            }
            .onDisappear {
                _TipStore.shared.endDisplay(id, seconds: shownAt.map { Date().timeIntervalSince($0) } ?? 0)
                shownAt = nil
            }
    }
}

/// A tip shown inline, where the view is placed, while its status is available.
public struct TipView<Content: Tip>: View {
    let tip: Content?
    let isPresented: Binding<Bool>?
    let arrowEdge: Edge?
    let action: (Tips.Action) -> Void
    @Environment(\._tipAppearance) private var appearance

    public init(_ tip: Content, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        isPresented = nil
        self.arrowEdge = arrowEdge
        self.action = action
    }

    /// A tip view that shows nothing while there is no tip.
    public init(_ tip: Content?, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        isPresented = nil
        self.arrowEdge = arrowEdge
        self.action = action
    }

    /// A tip view that shows while `isPresented` is true and the tip may show; closing the tip
    /// sets it to false.
    public init(_ tip: Content?, isPresented: Binding<Bool>, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.tip = tip
        self.isPresented = isPresented
        self.arrowEdge = arrowEdge
        self.action = action
    }

    /// A tip view pointing at the view marked with `tipAnchor(anchorID)` (here, drawn in place).
    public init<AnchorID: Hashable>(_ tip: Content?, isPresented: Binding<Bool>, arrowEdge: Edge? = nil, anchorID: AnchorID, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.init(tip, isPresented: isPresented, arrowEdge: arrowEdge, action: action)
    }

    public var body: some View {
        let _ = _TipsObserver.shared.revision
        if let tip, tip.shouldDisplay, isPresented?.wrappedValue ?? true {
            let configuration = TipViewStyleConfiguration(tip: tip, actionHandler: action, arrowEdge: arrowEdge,
                                                          onClose: isPresented.map { binding -> () -> Void in { binding.wrappedValue = false } })
            _TipPresence(id: tip.id, content: Group {
                if let style = appearance.style {
                    style.make(configuration)
                } else {
                    _TipContent(configuration: configuration)
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: appearance.cornerRadius, style: .continuous)
                                .fill(appearance.background ?? AnyShapeStyle(Color(uiColor: .secondarySystemBackground)))
                        )
                }
            })
        }
    }
}

extension TipView where Content == AnyTip {
    /// A tip view for a tip of any type, such as a tip group's current tip.
    public init(_ tip: (any Tip)?, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) {
        self.init(tip.map(AnyTip.init), arrowEdge: arrowEdge, action: action)
    }
}

/// Presents the tip in a popover from the view while its status is available (and, with a
/// binding, while that is true).
struct _PopoverTipModifier<T: Tip>: ViewModifier {
    let tip: T?
    let isPresented: Binding<Bool>?
    let attachmentAnchor: PopoverAttachmentAnchor
    let arrowEdge: Edge
    let action: @Sendable (Tips.Action) -> Void
    @Environment(\._tipAppearance) private var appearance

    nonisolated init(tip: T?, isPresented: Binding<Bool>? = nil, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                     arrowEdge: Edge, action: @escaping @Sendable (Tips.Action) -> Void) {
        self.tip = tip
        self.isPresented = isPresented
        self.attachmentAnchor = attachmentAnchor
        self.arrowEdge = arrowEdge
        self.action = action
    }

    func body(content: Content) -> some View {
        let _ = _TipsObserver.shared.revision
        if let tip {
            presenting(tip, on: content)
        } else {
            content
        }
    }

    private func presenting(_ tip: T, on content: Content) -> some View {
        let isPresented = isPresented
        let interaction = appearance.backgroundInteraction ?? .automatic
        return content.popover(isPresented: Binding(get: { tip.shouldDisplay && (isPresented?.wrappedValue ?? true) },
                                                    set: { shown in
                                                        guard !shown else { return }
                                                        isPresented?.wrappedValue = false
                                                        tip.invalidate(reason: .tipClosed)
                                                    }),
                               attachmentAnchor: attachmentAnchor, arrowEdge: arrowEdge) {
            _TipPresence(id: tip.id, content: _TipContent(configuration: TipViewStyleConfiguration(tip: tip, actionHandler: action, arrowEdge: arrowEdge))
                .padding(16)
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 360))
                .presentationCompactAdaptation(.popover)
                .presentationBackgroundInteraction(interaction)
        }
    }
}

extension View {
    /// Presents the tip in a popover anchored to the view while its status is available.
    nonisolated public func popoverTip<Content: Tip>(_ tip: Content, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_PopoverTipModifier(tip: tip, arrowEdge: arrowEdge ?? .top, action: { action($0) }))
    }

    /// Presents the tip, of any type, in a popover anchored to the view while its status is
    /// available (nothing while there is no tip).
    nonisolated public func popoverTip(_ tip: (any Tip)?, arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_PopoverTipModifier(tip: tip.map(AnyTip.init), arrowEdge: arrowEdge ?? .top, action: { action($0) }))
    }

    /// Presents the tip in a popover while `isPresented` is true and the tip may show; closing
    /// the tip sets it to false.
    nonisolated public func popoverTip(_ tip: (any Tip)?, isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                       arrowEdge: Edge? = nil, action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        nonisolated(unsafe) let action = action
        return modifier(_PopoverTipModifier(tip: tip.map(AnyTip.init), isPresented: isPresented, attachmentAnchor: attachmentAnchor,
                                            arrowEdge: arrowEdge ?? .top, action: { action($0) }))
    }

    /// Presents the tip in a popover with its arrow on one of the edges (the first of top,
    /// bottom, leading and trailing in the set).
    nonisolated public func popoverTip(_ tip: (any Tip)?, isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
                                       arrowEdges: Edge.Set, action: @escaping (Tips.Action) -> Void = { _ in }) -> some View {
        let edge: Edge = arrowEdges.contains(.top) ? .top : arrowEdges.contains(.bottom) ? .bottom
            : arrowEdges.contains(.leading) ? .leading : arrowEdges.contains(.trailing) ? .trailing : .top
        return popoverTip(tip, isPresented: isPresented, attachmentAnchor: attachmentAnchor, arrowEdge: edge, action: action)
    }

    /// Marks the view as the one a tip view with this anchor points at (tip views draw in place
    /// here).
    nonisolated public func tipAnchor<AnchorID: Hashable>(_ anchorID: AnchorID) -> some View { self }

    /// Whether the views behind the popover tips inside take presses: enabled, a press beside the
    /// tip goes to them and the tip stays; otherwise it closes the tip, as a popover's does.
    nonisolated public func tipBackgroundInteraction(_ interaction: PresentationBackgroundInteraction) -> some View {
        transformEnvironment(\._tipAppearance) { $0.backgroundInteraction = interaction }
    }

    /// How the tip views inside draw their tips.
    nonisolated public func tipViewStyle<S: TipViewStyle>(_ style: S) -> some View {
        nonisolated(unsafe) let style = style
        return transformEnvironment(\._tipAppearance) { appearance in
            appearance.style = _AnyTipViewStyle { configuration in AnyView(style.makeBody(configuration: configuration)) }
        }
    }

    /// The panel behind the tip views inside.
    nonisolated public func tipBackground<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\._tipAppearance) { $0.background = AnyShapeStyle(style) }
    }

    /// The corner radius of the tip views' panels.
    nonisolated public func tipCornerRadius(_ cornerRadius: CGFloat, antialiased: Bool = true) -> some View {
        transformEnvironment(\._tipAppearance) { $0.cornerRadius = cornerRadius }
    }

    /// The size of the tip views' images.
    nonisolated public func tipImageSize(_ size: CGSize) -> some View {
        transformEnvironment(\._tipAppearance) { $0.imageSize = size }
    }

    /// The style of the tip views' images.
    nonisolated public func tipImageStyle<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\._tipAppearance) { $0.imageStyle = AnyShapeStyle(style) }
    }
    nonisolated public func tipImageStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View {
        transformEnvironment(\._tipAppearance) { $0.imageStyle = AnyShapeStyle(primary) }
    }
    nonisolated public func tipImageStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(_ primary: S1, _ secondary: S2, _ tertiary: S3) -> some View {
        transformEnvironment(\._tipAppearance) { $0.imageStyle = AnyShapeStyle(primary) }
    }
}
