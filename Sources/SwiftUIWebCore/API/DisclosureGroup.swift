// DisclosureGroup (Docs/elements/DisclosureGroup.md): a label row with a chevron that shows or
// hides its content; styles.

/// A view that shows or hides another content view, based on the state of a disclosure control.
public struct DisclosureGroup<Label: View, Content: View>: View {
    package let isExpanded: Binding<Bool>?
    package let label: Label
    package let content: Content

    /// Creates a disclosure group with the given label and content views, bound to an expansion state.
    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        self.isExpanded = isExpanded
        self.label = label()
        self.content = content()
    }

    /// Creates a disclosure group with its own expansion state (collapsed at first).
    public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) {
        isExpanded = nil
        self.label = label()
        self.content = content()
    }

    public var body: some View {
        if let isExpanded {
            _DisclosureGroupBody(isExpanded: isExpanded, label: AnyView(label), content: AnyView(content))
        } else {
            _StatefulDisclosureGroup(label: AnyView(label), content: AnyView(content))
        }
    }
}

extension DisclosureGroup where Label == Text {
    /// Creates a disclosure group titled by a localized string key.
    public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(title) }
    }
}

/// A group without a binding keeps its own state.
package struct _StatefulDisclosureGroup: View {
    package let label: AnyView
    package let content: AnyView
    @State private var isExpanded = false

    package init(label: AnyView, content: AnyView) {
        self.label = label
        self.content = content
    }

    package var body: some View {
        _DisclosureGroupBody(isExpanded: $isExpanded, label: label, content: content)
    }
}

/// Applies the environment's style.
package struct _DisclosureGroupBody: View {
    package let isExpanded: Binding<Bool>
    package let label: AnyView
    package let content: AnyView
    @Environment(\.disclosureGroupStyle) private var style
    @Environment(\._inListRow) private var inList
    @Environment(\._outlineDepth) private var depth

    package init(isExpanded: Binding<Bool>, label: AnyView, content: AnyView) {
        self.isExpanded = isExpanded
        self.label = label
        self.content = content
    }

    package var body: some View {
        if inList {
            // In a list the group is an outline: the label a row with a chevron, the content rows
            // a level deeper while expanded (list/outline).
            let binding = isExpanded
            // iOS: the label's row is as wide as the list's content (ios/disclosure/form).
            label
                .frame(maxWidth: PlatformMetrics.disclosureChevronTrailing ? .infinity : nil, alignment: .leading)
                .layoutValue(key: OutlineRowKey.self, value: _OutlineRow(depth: depth, hasChildren: true, isExpanded: binding.wrappedValue, toggle: _ActionBox { binding.wrappedValue.toggle() }))
            if binding.wrappedValue {
                content.environment(\._outlineDepth, depth + 1)
            }
        } else {
            style.makeBodyErased(DisclosureGroupStyleConfiguration(
                label: DisclosureGroupStyleConfiguration.Label(view: label), content: DisclosureGroupStyleConfiguration.Content(view: content),
                isExpanded: isExpanded))
        }
    }
}

// MARK: - Styles

/// The properties of a disclosure group instance.
public struct DisclosureGroupStyleConfiguration {
    public struct Label {
        package let view: AnyView
        package init(view: AnyView) { self.view = view }
    }

    public struct Content {
        package let view: AnyView
        package init(view: AnyView) { self.view = view }
    }

    public let label: Label
    public let content: Content
    /// Whether the content is shown; setting it expands or collapses the group.
    @Binding public var isExpanded: Bool

    package init(label: Label, content: Content, isExpanded: Binding<Bool>) {
        self.label = label
        self.content = content
        _isExpanded = isExpanded
    }
}

extension DisclosureGroupStyleConfiguration.Label: View {
    public var body: some View { view }
}

extension DisclosureGroupStyleConfiguration.Content: View {
    public var body: some View { view }
}

/// A type that specifies the appearance and behavior of disclosure groups within a view hierarchy.
@MainActor @preconcurrency
public protocol DisclosureGroupStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = DisclosureGroupStyleConfiguration
}

extension DisclosureGroupStyle {
    @MainActor
    package func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

/// The default style: a full-width row (the chevron, 5, the label; 4 above and below) that
/// toggles the group, then the content centred under it.
public struct AutomaticDisclosureGroupStyle {
    public init() {}
}

extension AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    public func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 0) {
            _DisclosureRow(isExpanded: configuration.$isExpanded, label: AnyView(configuration.label))
            if configuration.isExpanded {
                // macOS 27.0.1 and iOS 27.2 (2026-12-30): the content is cut at its own bounds
                // (disclosure/clip, ios/disclosure/clip); opening uncovers it from the top as the
                // group grows, closing takes it away at once and the group shrinks.
                VStack { configuration.content }.clipped().transition(AnyTransition(kind: .reveal))
            }
        }
    }
}

/// The row that toggles the group: a plain button holding the chevron and the label.
package struct _DisclosureRow {
    package let isExpanded: Binding<Bool>
    package let label: AnyView
    package init(isExpanded: Binding<Bool>, label: AnyView) {
        self.isExpanded = isExpanded
        self.label = label
    }
}

/// The row's button: the plain style's pressed look without its disabled dimming, which the
/// row applies to the label alone (the chevron of a disabled group keeps its strength:
/// button/disabled-more, ios/controls/disabled-more).
struct _DisclosureRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension _DisclosureRow: View {
    package var body: some View { _DisclosureRowBody(isExpanded: isExpanded, label: label) }
}

struct _DisclosureRowBody: View {
    let isExpanded: Binding<Bool>
    let label: AnyView
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let binding = isExpanded
        let isEnabled = isEnabled
        // A press expands or collapses with the default animation, as SwiftUI does; a binding
        // changed elsewhere snaps unless its own transaction animates.
        let row = Button(action: { withAnimation(PlatformMetrics.disclosureAnimation) { binding.wrappedValue.toggle() } }) {
            if PlatformMetrics.disclosureChevronTrailing {
                // iOS: the label in the accent colour at the leading edge, the chevron at the
                // trailing one (ios/disclosure/basic).
                HStack(spacing: 0) {
                    // Disabled: the secondary colour at half, (60, 60, 67) at 76/255.
                    label.foregroundStyle(isEnabled ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.secondary.opacity(PlatformMetrics.buttonPlainDisabledAlpha)))
                    Spacer(minLength: 0)
                    _DisclosureChevron(isExpanded: binding.wrappedValue)
                }
                .padding(.vertical, PlatformMetrics.disclosureRowPadding)
            } else {
                HStack(spacing: PlatformMetrics.disclosureChevronSpacing) {
                    _DisclosureChevron(isExpanded: binding.wrappedValue)
                    label.opacity(isEnabled ? 1 : PlatformMetrics.buttonPlainDisabledAlpha)
                }
                .padding(.vertical, PlatformMetrics.disclosureRowPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(_DisclosureRowButtonStyle())
        // iOS: the row keeps the default distances whatever its label is (8 between two closed
        // groups, not a text's 14.81: ios/disclosure/basic).
        return Group { if PlatformMetrics.disclosureChevronTrailing { row.modifier(_GroupBoxSpacing()) } else { row } }
    }
}

extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle {
    public static var automatic: AutomaticDisclosureGroupStyle { AutomaticDisclosureGroupStyle() }
}

/// The chevron: down when expanded, pointing right when collapsed; the secondary grey.
package struct _DisclosureChevron: View {
    package let isExpanded: Bool
    @Environment(\.colorScheme) private var colorScheme

    package var body: some View {
        // macOS: (191, 191, 191) in light and white in dark (dark/disabled-more; a disabled
        // group's chevron is the enabled one's in light, so the dark one is taken to be too).
        let macOS = colorScheme == .dark ? Color.white : Color.black.opacity(PlatformMetrics.disclosureChevronAlpha)
        let stroke = StrokeStyle(lineWidth: PlatformMetrics.disclosureChevronStroke, lineCap: .round, lineJoin: .round)
        return ZStack {
            if PlatformMetrics.disclosureChevronTrailing {
                // One chevron turns a quarter clockwise and back (iOS 27.2).
                _DisclosureChevronShape(isExpanded: isExpanded).stroke(style: stroke)
            } else {
                // The two chevrons change over in a crossfade (macOS 27.0.1).
                _DisclosureChevronShape(isExpanded: false).stroke(style: stroke).opacity(isExpanded ? 0 : 1)
                _DisclosureChevronShape(isExpanded: true).stroke(style: stroke).opacity(isExpanded ? 1 : 0)
            }
        }
        .foregroundStyle(PlatformMetrics.disclosureChevronTrailing ? Color.primary : macOS)
        .frame(width: PlatformMetrics.disclosureChevronWidth, height: PlatformMetrics.disclosureChevronHeight)
    }
}

package struct _DisclosureChevronShape: Sendable {
    package let isExpanded: Bool
    /// iOS: how far the chevron has turned from pointing right (0) to down (1).
    package var turn: Double

    package init(isExpanded: Bool) {
        self.isExpanded = isExpanded
        turn = isExpanded ? 1 : 0
    }
}

extension _DisclosureChevronShape {
    /// iOS's chevron against a trailing edge and a row's middle (iOS 27.2, ios/disclosure/basic
    /// and /form): pointing right its ink is 7 × 12, 1 in from the edge and 0.25 below the
    /// middle; pointing down 11.5 × 7.5 at the edge, 1 below. Stroked 2 with round ends.
    package static func trailingPath(maxX: CGFloat, midY: CGFloat, isExpanded: Bool) -> Path {
        trailingPath(maxX: maxX, midY: midY, turn: isExpanded ? 1 : 0)
    }

    /// The chevron on its way between the two: turning about the point 5.5 in from the edge at
    /// the row's middle takes the first one's centre to the second's; the half point its arms
    /// differ by comes in evenly.
    package static func trailingPath(maxX: CGFloat, midY: CGFloat, turn: Double) -> Path {
        let pivot = CGPoint(x: maxX - 5.5, y: midY), angle = Angle.degrees(90 * turn).radians
        let c = CGFloat(_cos(angle)), s = CGFloat(_sin(angle)), t = CGFloat(turn)
        let right = restingPoints(maxX: maxX, midY: midY, isExpanded: false), down = restingPoints(maxX: maxX, midY: midY, isExpanded: true)
        // The arm that is on top pointing right is on the right pointing down.
        let points = zip(right, down.reversed()).map { a, b -> CGPoint in
            let dx = a.x - pivot.x, dy = a.y - pivot.y
            let turned = CGPoint(x: pivot.x + dx * c - dy * s, y: pivot.y + dx * s + dy * c)
            let quarter = CGPoint(x: pivot.x - dy, y: pivot.y + dx)
            return CGPoint(x: turned.x + (b.x - quarter.x) * t, y: turned.y + (b.y - quarter.y) * t)
        }
        var path = Path()
        let ordered = turn < 1 ? points : down
        path.move(to: ordered[0])
        path.addLine(to: ordered[1])
        path.addLine(to: ordered[2])
        return path
    }

    private static func restingPoints(maxX: CGFloat, midY: CGFloat, isExpanded: Bool) -> [CGPoint] {
        if isExpanded {
            let centre = CGPoint(x: maxX - 5.75, y: midY + 1)
            return [CGPoint(x: centre.x - 4.75, y: centre.y - 2.75), CGPoint(x: centre.x, y: centre.y + 2.75), CGPoint(x: centre.x + 4.75, y: centre.y - 2.75)]
        } else {
            let centre = CGPoint(x: maxX - 4.5, y: midY + 0.25)
            return [CGPoint(x: centre.x - 2.5, y: centre.y - 5), CGPoint(x: centre.x + 2.5, y: centre.y), CGPoint(x: centre.x - 2.5, y: centre.y + 5)]
        }
    }
}

extension _DisclosureChevronShape: Shape {
    package var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    package func path(in rect: CGRect) -> Path {
        if PlatformMetrics.disclosureChevronTrailing { return Self.trailingPath(maxX: rect.maxX, midY: rect.midY, turn: turn) }
        var path = Path()
        let w = PlatformMetrics.disclosureChevronSpan, h = PlatformMetrics.disclosureChevronRise
        if isExpanded {
            path.move(to: CGPoint(x: rect.midX - w / 2, y: rect.midY - h / 2))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.midY + h / 2))
            path.addLine(to: CGPoint(x: rect.midX + w / 2, y: rect.midY - h / 2))
        } else {
            path.move(to: CGPoint(x: rect.midX - h / 2, y: rect.midY - w / 2))
            path.addLine(to: CGPoint(x: rect.midX + h / 2, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX - h / 2, y: rect.midY + w / 2))
        }
        return path
    }
}

package struct DisclosureGroupStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: any DisclosureGroupStyle = AutomaticDisclosureGroupStyle()
}

extension EnvironmentValues {
    package var disclosureGroupStyle: any DisclosureGroupStyle {
        get { self[DisclosureGroupStyleKey.self] }
        set { self[DisclosureGroupStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for disclosure groups within this view.
    nonisolated public func disclosureGroupStyle<S: DisclosureGroupStyle>(_ style: S) -> some View {
        environment(\.disclosureGroupStyle, style)
    }
}
