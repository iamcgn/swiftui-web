// GroupBox (Docs/elements/GroupBox.md): a label above a rounded card holding the content;
// styles.

/// A stylized view, with an optional label, that visually collects a logical grouping of content.
public struct GroupBox<Label: View, Content: View>: View {
    package let label: Label?
    package let content: Content

    @Environment(\.groupBoxStyle) private var style
    /// Made from a style's configuration: drawn in the default style, as Apple's.
    package var fromConfiguration = false

    /// Creates a group box with a custom label.
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }

    /// Creates a group box with a label view given first (the iOS 14 form, deprecated there in
    /// favour of `init(content:label:)`; Clendar's event rows use it).
    public init(label: Label, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        let configuration = GroupBoxStyleConfiguration(
            label: GroupBoxStyleConfiguration.Label(view: label.map { AnyView($0) } ?? AnyView(EmptyView()), isEmpty: label == nil),
            content: GroupBoxStyleConfiguration.Content(view: AnyView(content)))
        (fromConfiguration ? DefaultGroupBoxStyle() : style).makeBodyErased(configuration)
    }
}

extension GroupBox where Label == EmptyView {
    /// Creates an unlabeled group box.
    public init(@ViewBuilder content: () -> Content) {
        label = nil
        self.content = content()
    }
}

extension GroupBox where Label == Text {
    /// Creates a group box titled by a localized string key.
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        label = Text(titleKey)
        self.content = content()
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) {
        label = Text(title)
        self.content = content()
    }
}

extension GroupBox where Label == GroupBoxStyleConfiguration.Label, Content == GroupBoxStyleConfiguration.Content {
    /// Creates a group box based on a style configuration (custom styles).
    public init(_ configuration: GroupBoxStyleConfiguration) {
        label = configuration.label
        content = configuration.content
        fromConfiguration = true
    }
}

// MARK: - Styles

/// The properties of a group box instance.
public struct GroupBoxStyleConfiguration {
    public struct Label {
        package let view: AnyView
        package let isEmpty: Bool
        package init(view: AnyView, isEmpty: Bool) {
            self.view = view
            self.isEmpty = isEmpty
        }
    }

    public struct Content {
        package let view: AnyView
        package init(view: AnyView) { self.view = view }
    }

    public let label: Label
    public let content: Content

    package init(label: Label, content: Content) {
        self.label = label
        self.content = content
    }
}

extension GroupBoxStyleConfiguration.Label: View {
    public var body: some View { view }
}

extension GroupBoxStyleConfiguration.Content: View {
    public var body: some View { view }
}

/// A type that specifies the appearance and interaction of all group boxes within a view hierarchy.
@MainActor @preconcurrency
public protocol GroupBoxStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = GroupBoxStyleConfiguration
}

extension GroupBoxStyle {
    @MainActor
    package func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

/// The default group box style: the label in the subheadline font above a rounded card.
public struct DefaultGroupBoxStyle {
    public init() {}
}

extension DefaultGroupBoxStyle: GroupBoxStyle {
    public func makeBody(configuration: Configuration) -> some View {
        _DefaultGroupBox(configuration: configuration)
    }
}

/// The default style's body: macOS's card under a label, or iOS's card around both.
package struct _DefaultGroupBox: View {
    package let configuration: GroupBoxStyleConfiguration
    @Environment(\.platformProfile) private var profile
    @Environment(\._formStyle) private var formStyle
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\._groupBoxDepth) private var depth

    package var body: some View {
        if profile.isIOS {
            // iOS (ios/groupbox/stack, ios/dark/groupbox, and as a row: ios/groupbox/form, -list; iOS 27.2): one card around the label
            // and the content, padded 16, radius 8. The label is a headline at the leading edge
            // of a row as wide as it is offered, so a labelled box fills the width and an
            // unlabelled one hugs its content; the content is a centred column under it, at
            // the stack's own distances (2 under the label for a text, 14.81 for a control or
            // another box).
            VStack {
                if !configuration.label.isEmpty {
                    HStack(spacing: 0) {
                        configuration.label.font(.headline)
                        Spacer(minLength: 0)
                    }
                }
                configuration.content
            }
            .environment(\._groupBoxDepth, depth + 1)
            .padding(PlatformMetrics.groupBoxPadding)
            .background(RoundedRectangle(cornerRadius: PlatformMetrics.groupBoxCornerRadius, style: .continuous).fill(iOSFill))
            .modifier(_GroupBoxSpacing())
        } else {
            VStack(alignment: .leading, spacing: PlatformMetrics.groupBoxLabelSpacing) {
                if !configuration.label.isEmpty {
                    configuration.label.font(.subheadline).padding(.leading, PlatformMetrics.groupBoxLabelInset)
                }
                // The content is a column of its own (groupbox/form: a toggle centred over a wider
                // row, the two at their own distance), inside one card.
                VStack { configuration.content }
                    .modifier(_GroupBoxCard())
            }
            .modifier(_GroupBoxSpacing())
        }
    }

    /// The card's fill by how deep the box sits in other boxes: the secondary system background,
    /// then the tertiary one; a third level is the secondary again in the light appearance and
    /// (58, 58, 60) in the dark one. Deeper levels are unmeasured and repeat the pattern.
    private var iOSFill: Color {
        func grey(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        if colorScheme == .dark {
            return depth == 0 ? grey(28, 28, 30) : depth == 1 ? grey(44, 44, 46) : grey(58, 58, 60)
        }
        return depth.isMultiple(of: 2) ? grey(242, 242, 247) : .white
    }
}

package struct _GroupBoxDepthKey: EnvironmentKey {
    package static let defaultValue = 0
}

extension EnvironmentValues {
    /// How many default-style group boxes enclose the view (iOS: the cards' fills alternate).
    package var _groupBoxDepth: Int {
        get { self[_GroupBoxDepthKey.self] }
        set { self[_GroupBoxDepthKey.self] = newValue }
    }
}

/// A group box keeps the plain distance from its neighbours, not the distances of the label and
/// content at its edges: 8 from another box and a text's own distance from a text (8.15 under
/// one and 4.74 above one on macOS 27, groupbox/form; 14.81 under one and 8.43 above one on
/// iOS 27.2, ios/groupbox/stack).
package struct _GroupBoxSpacing: ViewModifier {
    nonisolated package init() {}
    package typealias Body = Never

    package static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        GroupBoxSpacingNode(context)
    }
}

@MainActor
package final class GroupBoxSpacingNode<Content: View>: UnaryLayoutModifierNode<Content, _GroupBoxSpacing> {
    override package func spacing(of target: ViewNode) -> ViewSpacing { ViewSpacing.plain }
}

/// A view that asks nothing of the views above and below it, so in a row its neighbours'
/// preferences stand alone there (a label's icon beside its title on iOS: a label stands a
/// text's 2 from the texts around it, ios/link/basic).
package struct _NoVerticalSpacing: ViewModifier {
    nonisolated package init() {}
    package typealias Body = Never

    package static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        NoVerticalSpacingNode(context)
    }
}

@MainActor
package final class NoVerticalSpacingNode<Content: View>: UnaryLayoutModifierNode<Content, _NoVerticalSpacing> {
    override package func spacing(of target: ViewNode) -> ViewSpacing {
        var spacing = target.layoutSpacing
        spacing.minima = spacing.minima.filter { $0.key.edge != .top && $0.key.edge != .bottom }
        return spacing
    }
}

extension GroupBoxStyle where Self == DefaultGroupBoxStyle {
    public static var automatic: DefaultGroupBoxStyle { DefaultGroupBoxStyle() }
}

package struct GroupBoxStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: any GroupBoxStyle = DefaultGroupBoxStyle()
}

extension EnvironmentValues {
    package var groupBoxStyle: any GroupBoxStyle {
        get { self[GroupBoxStyleKey.self] }
        set { self[GroupBoxStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for group boxes within this view.
    nonisolated public func groupBoxStyle<S: GroupBoxStyle>(_ style: S) -> some View {
        environment(\.groupBoxStyle, style)
    }
}

/// The content's card: 5 pt of padding on a rounded fill; inside a grouped form's card the
/// content sits bare under its label (form/grouped `box`: 37.5 × 35 for a 16 pt text).
package struct _GroupBoxCard: ViewModifier {
    @Environment(\._formStyle) private var formStyle
    @Environment(\.colorScheme) private var colorScheme
    nonisolated package init() {}

    package func body(content: Content) -> some View {
        if formStyle == .grouped {
            content
        } else {
            content
                .padding(PlatformMetrics.groupBoxPadding)
                .background(RoundedRectangle(cornerRadius: PlatformMetrics.groupBoxCornerRadius, style: .continuous)
                    // The ink at 8/255: black in light, white in dark (dark/groupbox; a nested box
                    // composites to 16/255).
                    .fill((colorScheme == .dark ? Color.white : Color.black).opacity(PlatformMetrics.groupBoxFillAlpha)))
        }
    }
}
