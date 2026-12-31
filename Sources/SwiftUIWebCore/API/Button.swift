/// A value that describes the purpose of a button.
public struct ButtonRole: Equatable, Sendable {
    package let name: String
    public static let destructive = ButtonRole(name: "destructive")
    public static let cancel = ButtonRole(name: "cancel")
    /// A button that closes the view it is in (iOS 26): a button with no label shows the
    /// close mark.
    public static let close = ButtonRole(name: "close")
    /// A button that confirms the view's operation (iOS 26).
    public static let confirm = ButtonRole(name: "confirm")
}

/// Holds a button's action. A class rather than a bare closure field so the runtime's field
/// reflection stays warning-free (the runtime cannot demangle `@MainActor` function types).
package final class _ActionBox: @unchecked Sendable {
    package let run: @MainActor () -> Void
    /// A value link's value (`NavigationLink(value:)`): in a list with a selection it is the
    /// row's selection tag.
    package private(set) var linkValue: AnyHashable?
    /// A navigation link with no stack to push onto: its row's chevron is dimmed with its label.
    package private(set) var isDisabledLink = false
    package init(_ run: @escaping @MainActor () -> Void) { self.run = run }
    package init(linkValue: AnyHashable?, isDisabledLink: Bool = false, _ run: @escaping @MainActor () -> Void) {
        self.run = run
        self.linkValue = linkValue
        self.isDisabledLink = isDisabledLink
    }
    /// A plain closure, as Apple's `onTapGesture`, `onAppear`, `onSubmit` and the like take
    /// (a Swift 6 app passes a stored `() -> Void` to them); it runs on the main actor.
    package init(plain run: @escaping () -> Void) {
        nonisolated(unsafe) let run = run
        self.run = { run() }
    }
}

/// A control that initiates an action.
public struct Button<Label: View>: View {
    package let action: _ActionBox
    nonisolated(unsafe) package let label: Label
    package let role: ButtonRole?
    @State private var isPressed = false

    /// Creates a button that displays a custom label.
    @preconcurrency nonisolated public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
        self.action = _ActionBox(action)
        self.label = label()
        self.role = nil
    }

    /// Creates a button with a specified role that displays a custom label.
    @preconcurrency nonisolated public init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) {
        self.action = _ActionBox(action)
        self.label = label()
        self.role = role
    }

    @Environment(\.buttonStyle) private var style
    @Environment(\._primitiveButtonStyle) private var primitiveStyle
    @Environment(\._inMenu) private var inMenu

    public var body: some View {
        if inMenu {
            // A menu item: the label in a row, no button chrome.
            _ButtonHost(action: action, isPressed: $isPressed, label: AnyView(_MenuRowLabel(label: AnyView(label), submenu: false)))
        } else if let primitiveStyle {
            // A primitive style owns the interaction: its body decides when `trigger` runs. The
            // body is drawn without the style, so its `Button(configuration)` draws with the
            // `ButtonStyle` in effect, or with a style the body sets itself; the label keeps it.
            let configuration = PrimitiveButtonStyleConfiguration(
                label: PrimitiveButtonStyleConfiguration.Label(AnyView(label.environment(\._primitiveButtonStyle, primitiveStyle))),
                role: role, action: action)
            primitiveStyle.makeBodyErased(configuration)
                .environment(\._primitiveButtonStyle, nil)
                .layoutValue(key: _ButtonRoleKey.self, value: role)
        } else {
            let configuration = ButtonStyleConfiguration(
                label: ButtonStyleConfiguration.Label(AnyView(label)), isPressed: isPressed, role: role, _labelIsImage: Label.self == Image.self)
            // The role travels as a layout value for layouts that order or hide actions by it (iOS alerts).
            _ButtonHost(action: action, isPressed: $isPressed, label: AnyView(style.makeBodyErased(configuration)))
                .layoutValue(key: _ButtonRoleKey.self, value: role)
        }
    }
}

extension Button where Label == PrimitiveButtonStyleConfiguration.Label {
    /// Creates a button from a primitive style's configuration: its label, role and action,
    /// drawn and pressed as a button with the `ButtonStyle` in effect. A primitive style's body
    /// uses it to wrap the standard button.
    @preconcurrency nonisolated public init(_ configuration: PrimitiveButtonStyleConfiguration) {
        self.action = configuration.action
        self.label = configuration.label
        self.role = configuration.role
    }
}

/// The label a button with a role and no label of its own shows (iOS 26): the close mark, the
/// confirm checkmark, or the role's word.
public struct DefaultButtonLabel: View {
    let role: ButtonRole
    public var body: some View {
        switch role.name {
        case "close": Image(systemName: "xmark").accessibilityLabel("Close")
        case "confirm": Image(systemName: "checkmark").accessibilityLabel("Done")
        case "destructive": Image(systemName: "trash").accessibilityLabel("Delete")
        default: Image(systemName: "xmark").accessibilityLabel("Cancel")
        }
    }
}

extension Button where Label == DefaultButtonLabel {
    /// Creates a button with a role that shows the role's system label (iOS 26).
    @preconcurrency nonisolated public init(role: ButtonRole, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { DefaultButtonLabel(role: role) }
    }
}

extension Button where Label == SwiftUIWebCore.Label<Text, Image> {
    /// Creates a button that generates its label from a localized string key and a system image.
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }
    /// Creates a button with a label from a localized string key and a catalog image.
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, image: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, image: String, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(title, image: image) }
    }
    /// Creates a button with a label from a localized string key and an image set of the app's
    /// asset catalogs (`.logo`).
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { SwiftUIWebCore.Label(title, image: image) }
    }
    /// Creates a button with a role and a label from a title and an image of the asset catalogs.
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUIWebCore.Label(titleKey, image: image) }
    }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { SwiftUIWebCore.Label(title, image: image) }
    }
}

extension Button where Label == Text {
    /// Creates a button that generates its label from a localized string key.
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(titleKey) }
    }

    /// Creates a button that generates its label from a string.
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, action: @escaping @MainActor () -> Void) {
        self.init(action: action) { Text(title) }
    }

    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(titleKey) }
    }

    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol>(_ title: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {
        self.init(role: role, action: action) { Text(title) }
    }
}

// MARK: - Styles

/// The properties of a button.
public struct ButtonStyleConfiguration {
    /// A type-erased label of a button.
    public struct Label: View {
        package let content: AnyView
        package init(_ content: AnyView) { self.content = content }
        public var body: some View { content }
    }

    public let label: Label
    public let isPressed: Bool
    public let role: ButtonRole?
    /// Whether the button's label is an `Image` alone: an iOS bar button sizes a symbol
    /// differently from a title (`_IOSBarButtonStyle`).
    package var _labelIsImage = false
}

/// A type that applies standard interaction behavior and a custom appearance to all buttons
/// within a view hierarchy.
@MainActor @preconcurrency
public protocol ButtonStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = ButtonStyleConfiguration
}

extension ButtonStyle {
    @MainActor
    package func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

/// The properties of a button with a primitive style: the label, the role and `trigger()`,
/// which runs the action.
public struct PrimitiveButtonStyleConfiguration {
    public struct Label: View {
        package let content: AnyView
        package init(_ content: AnyView) { self.content = content }
        public var body: some View { content }
    }

    public let label: Label
    public let role: ButtonRole?
    package let action: _ActionBox

    /// Performs the button's action.
    @MainActor public func trigger() { action.run() }
}

/// A type that applies custom interaction behavior and a custom appearance to all buttons
/// within a view hierarchy: its body decides when the action runs.
@MainActor @preconcurrency
public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = PrimitiveButtonStyleConfiguration
}

extension PrimitiveButtonStyle {
    @MainActor
    package func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

package struct PrimitiveButtonStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: (any PrimitiveButtonStyle)? = nil
}

extension EnvironmentValues {
    /// The primitive style set by `buttonStyle(_:)`, taking over from the `ButtonStyle`.
    package var _primitiveButtonStyle: (any PrimitiveButtonStyle)? {
        get { self[PrimitiveButtonStyleKey.self] }
        set { self[PrimitiveButtonStyleKey.self] = newValue }
    }
}

/// The default button style, based on the button's context (bordered on macOS).
public struct DefaultButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension DefaultButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .automatic))
    }
}

/// Picks the platform's look for a style: macOS's bordered buttons, or iOS's (a body-font label
/// in the accent colour, borderless by default, a capsule when bordered; ios/button/basic).
struct _PlatformButtonBody: View {
    enum Kind { case automatic, bordered, prominent, borderless, link, accessoryBar }
    let configuration: ButtonStyleConfiguration
    let kind: Kind
    @Environment(\.platformProfile) private var profile

    var body: some View {
        if profile.isIOS {
            switch kind {
            case .automatic, .borderless, .link, .accessoryBar: _IOSBorderlessButtonBody(configuration: configuration, metrics: profile.metrics)
            case .bordered: _IOSBorderedButtonBody(configuration: configuration, metrics: profile.metrics, prominent: false)
            case .prominent: _IOSBorderedButtonBody(configuration: configuration, metrics: profile.metrics, prominent: true)
            }
        } else {
            switch kind {
            case .automatic, .bordered: _MacBorderedButtonBody(configuration: configuration)
            case .prominent: _MacProminentButtonBody(configuration: configuration)
            case .borderless:
                _MacTextButtonBody(configuration: configuration, look: .borderless)
            case .link:
                _MacTextButtonBody(configuration: configuration, look: .link)
            case .accessoryBar:
                _MacTextButtonBody(configuration: configuration, look: .accessoryBar)
            }
        }
    }
}

/// iOS: the label's tint, red for a destructive role, dimmed when disabled. A borderless
/// destructive button stays red under a tint; a bordered or prominent one takes the tint
/// (`tintFirst`; ios/color/tint-states: destructive buttons under a green tint).
func _iosButtonTint(_ role: ButtonRole?, enabled: Bool, metrics: PlatformMetricsTable, tint: Color? = nil, tintFirst: Bool = false) -> Color {
    guard enabled else { return metrics.disabledLabelInk }
    if tintFirst, let tint { return tint }
    let red = metrics.destructiveColor   // components already 0…1
    return role == .destructive ? Color(red: red.red, green: red.green, blue: red.blue) : tint ?? Color.accentColor
}

/// A bordered button's fill under `tint(_:)`: the tint at the platform's alpha (paint/tint,
/// ios/color/tint and their dark twins).
func _tintedButtonFill(_ tint: Color, metrics: PlatformMetricsTable, scheme: ColorScheme) -> Color {
    // iOS 27.2 (ios/color/tint-states, ios/dark/tint-states): 46/255, and 64/255 in dark, for
    // blue, green, orange, purple and gray; red is 51/255 in dark and yellow 51/255 in light.
    if scheme == .dark, tint == Color.red, let alpha = metrics.buttonTintedFillRedAlphaDark { return tint.opacity(alpha) }
    if scheme != .dark, tint == Color.yellow, let alpha = metrics.buttonTintedFillYellowAlpha { return tint.opacity(alpha) }
    return tint.opacity(scheme == .dark ? metrics.buttonTintedFillAlphaDark : metrics.buttonTintedFillAlpha)
}

/// The geometry a control size gives a bordered button (ios/button/looks, button/looks).
struct _ButtonSizeMetrics {
    var font: Font
    var height: CGFloat
    var horizontal: CGFloat
    var vertical: CGFloat
    /// macOS: the bezel's corner radius, or nil for the large and extra large capsules.
    var cornerRadius: CGFloat?

    init(_ size: ControlSize, metrics: PlatformMetricsTable, isIOS: Bool) {
        func systemFont(_ size: CGFloat) -> Font { isIOS && metrics.buttonSmallUsesTextStyle ? .subheadline : .system(size: size) }
        switch size {
        case .mini:
            font = systemFont(metrics.buttonMiniFontSize)
            height = metrics.buttonMiniHeight
            horizontal = metrics.buttonMiniHorizontalPadding
            vertical = metrics.buttonMiniVerticalPadding
            cornerRadius = metrics.buttonMiniCornerRadius
        case .small:
            font = systemFont(metrics.buttonSmallFontSize)
            height = metrics.buttonSmallHeight
            horizontal = metrics.buttonSmallHorizontalPadding
            vertical = metrics.buttonSmallVerticalPadding
            cornerRadius = metrics.buttonSmallCornerRadius
        case .large, .extraLarge:
            font = isIOS ? .body : .system(size: metrics.buttonLargeFontSize)
            // iOS gives the extra large the large's capsule; macOS a 36 pt one.
            if size == .extraLarge && !isIOS {
                height = metrics.buttonExtraLargeHeight
                horizontal = metrics.buttonExtraLargeHorizontalPadding
                vertical = metrics.buttonExtraLargeVerticalPadding
            } else {
                height = metrics.buttonLargeHeight
                horizontal = metrics.buttonLargeHorizontalPadding
                vertical = metrics.buttonLargeVerticalPadding
            }
            cornerRadius = nil
        case .regular:
            font = isIOS ? .body : .system(size: metrics.buttonLabelSize)
            height = metrics.buttonHeight
            horizontal = metrics.buttonHorizontalPadding
            vertical = metrics.buttonVerticalPadding
            cornerRadius = metrics.buttonCornerRadius
        }
    }

    /// macOS: the bezel for this size, filled.
    @MainActor @ViewBuilder func bezel(_ fill: Color) -> some View {
        if let cornerRadius {
            RoundedRectangle(cornerRadius: cornerRadius, style: .circular).fill(fill)
        } else {
            Capsule().fill(fill)
        }
    }
}

struct _IOSBorderlessButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let metrics: PlatformMetricsTable
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\._tint) private var ownTint

    var body: some View {
        configuration.label
            .font(_ButtonSizeMetrics(controlSize, metrics: metrics, isIOS: true).font)
            .foregroundColor(_iosButtonTint(configuration.role, enabled: isEnabled, metrics: metrics, tint: ownTint).opacity(configuration.isPressed ? 0.5 : 1))
            .environment(\._placeholderInk, _iosButtonTint(configuration.role, enabled: isEnabled, metrics: metrics, tint: ownTint).opacity(metrics.placeholderTintedInkAlpha))
    }
}

struct _IOSBorderedButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let metrics: PlatformMetricsTable
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\._tint) private var ownTint
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tint = _iosButtonTint(configuration.role, enabled: isEnabled, metrics: metrics, tint: ownTint, tintFirst: true)
        let size = _ButtonSizeMetrics(controlSize, metrics: metrics, isIOS: true)
        // A disabled prominent button wears the bordered fill with a faint label (ios/button/looks).
        // Disabled, bordered and prominent wear the same fill and the same fainter label
        // (ios/color/tint-states: both read (80, 80, 86) at 89/255 over the fill).
        let disabledLabel: Color = metrics.disabledInk.map { $0.opacity(metrics.buttonBorderedDisabledInkScale) }
            ?? (prominent ? Color.primary.opacity(metrics.buttonProminentDisabledLabelAlpha) : tint)
        let label: Color = isEnabled ? (prominent ? Color.white : tint) : disabledLabel
        let fill: Color = prominent
            ? (isEnabled ? tint : (metrics.buttonProminentDisabledUsesPlainFill ? metrics.buttonFill : Color.primary.opacity(0.12)))
            : (isEnabled ? ownTint.map { _tintedButtonFill($0, metrics: metrics, scheme: colorScheme) } : nil) ?? metrics.buttonFill
        configuration.label
            .font(size.font)
            .foregroundColor(label)
            // Redacted (ios/redacted/controls): the bar is the label's colour at 41/255.
            .environment(\._placeholderInk, label.opacity(metrics.placeholderTintedInkAlpha))
            .padding(.horizontal, size.horizontal)
            .padding(.vertical, size.vertical)
            .frame(minHeight: size.height)
            .background(Capsule().fill(fill).opacity(configuration.isPressed ? 0.7 : 1))
            .modifier(_PlainSpacingModifier())
    }
}

/// Gives a view the plain 8 pt spacing to its neighbours whatever its content declares (an iOS
/// bordered button around a text label).
public struct _PlainSpacingModifier: ViewModifier {
    package init() {}
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        PlainSpacingNode(context)
    }
}

/// macOS: the label's colour for a role and state: dimmed when disabled; a destructive role
/// leaves it alone (button/looks) unless the metrics say otherwise.
func _macButtonLabel(_ role: ButtonRole?, enabled: Bool, metrics: PlatformMetricsTable) -> Color? {
    guard enabled else { return Color.primary.opacity(metrics.buttonDisabledLabelAlpha) }
    guard role == .destructive, metrics.buttonDestructiveTintsLabel else { return nil }
    let red = metrics.destructiveColor
    return Color(red: red.red, green: red.green, blue: red.blue)
}

/// macOS: what a held control lays over its filled bezel: the ink at a tenth, black in light and
/// white in dark ((0, 123, 255) reads (0, 111, 230) and (25, 136, 255)).
@MainActor func _macPressedOverlay(_ metrics: PlatformMetricsTable) -> Color {
    Color(storage: .system(.controlInk), opacityMultiplier: metrics.buttonPressedOverlayAlpha)
}

/// macOS: a coloured label while its button is held (macOS 27.0.1; fitted to the link blue and a
/// red tint, seven channels in light and five in dark): each channel at 0.92 less 19.5 in light,
/// 46 more in dark.
func _macPressedLabel(_ color: RGBA, dark: Bool) -> Color {
    func held(_ value: Double) -> Double { min(max(dark ? value + 46.0 / 255 : value * 0.92 - 19.5 / 255, 0), 1) }
    return Color(red: held(color.red), green: held(color.green), blue: held(color.blue), opacity: color.alpha)
}

/// macOS: the styles that show a label alone: borderless, link and, until it is held, the
/// accessory bar's (button/kinds, dark/button-kinds). The label follows the control size; its own
/// colours stay as they are. The role changes nothing.
struct _MacTextButtonBody: View {
    enum Look { case borderless, link, accessoryBar }
    let configuration: ButtonStyleConfiguration
    let look: Look
    @Environment(\.self) private var environment

    var body: some View {
        let metrics = environment.platformProfile.metrics
        let size = _ButtonSizeMetrics(environment.controlSize, metrics: metrics, isIOS: false)
        let held = configuration.isPressed
        let label = _macTextButtonLabel(look, held: held, environment: environment)
        let text = configuration.label
            .font(_macTextButtonFont(look, size, environment: environment))
            .foregroundStyle(label)
        if look == .accessoryBar {
            text
                .padding(.horizontal, size.horizontal)
                .padding(.vertical, size.vertical)
                .frame(minHeight: size.height)
                .background { if held { size.bezel(metrics.buttonPressedFill) } }
        } else {
            text
        }
    }
}

/// The label's font: the one around it, else the control size's; the accessory bar's, as the
/// bordered, always has the control size's.
@MainActor func _macTextButtonFont(_ look: _MacTextButtonBody.Look, _ size: _ButtonSizeMetrics, environment: EnvironmentValues) -> Font? {
    if look == .accessoryBar { return size.font }
    return environment.controlSize == .mini || environment.controlSize == .small ? environment.font ?? size.font : environment.font
}

/// The label's colour: the link blue, a borderless button's tint, or the ink at half strength;
/// disabled, the colour at half strength or the ink at a quarter.
@MainActor func _macTextButtonLabel(_ look: _MacTextButtonBody.Look, held: Bool, own: Color? = nil, environment: EnvironmentValues) -> Color {
    let metrics = environment.platformProfile.metrics
    let own: Color? = own ?? (look == .link ? Color(storage: .system(.link)) : look == .borderless ? environment._tint : nil)
    guard environment.isEnabled else { return own?.opacity(0.5) ?? Color(storage: .system(.controlInk), opacityMultiplier: metrics.buttonBorderlessDisabledAlpha) }
    if let own { return held ? _macPressedLabel(own.resolve(in: environment), dark: environment._isDark) : own }
    if held { return look == .accessoryBar ? .primary : Color(storage: .system(.controlInk), opacityMultiplier: metrics.buttonBorderlessPressedAlpha) }
    return metrics.buttonBorderlessLabel
}

struct _MacBorderedButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.platformProfile) private var profile
    @Environment(\._tint) private var ownTint
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let size = _ButtonSizeMetrics(controlSize, metrics: profile.metrics, isIOS: false)
        // Under a tint (paint/tint, macOS 27): the label in the tint over the tint at 13/255.
        // The tint wins over a destructive role, and a disabled one keeps it: the label at
        // 82/255 over the tint at 7/255 (paint/tint-states).
        let metrics = profile.metrics
        let disabledTint = isEnabled ? nil : metrics.buttonTintedDisabledFillAlpha.flatMap { alpha in ownTint.map { ($0.opacity(alpha), $0.opacity(metrics.buttonTintedDisabledLabelAlpha)) } }
        let tinted = isEnabled ? ownTint : nil
        let fill = disabledTint?.0 ?? (tinted.map { configuration.isPressed ? $0.opacity(metrics.buttonTintedPressedFillAlpha) : _tintedButtonFill($0, metrics: metrics, scheme: colorScheme) }
            ?? (configuration.isPressed ? PlatformMetrics.buttonPressedFill : PlatformMetrics.buttonFill).opacity(isEnabled ? 1 : PlatformMetrics.buttonDisabledFillAlpha))
        configuration.label
            .font(size.font)
            .foregroundColor(disabledTint?.1 ?? tinted ?? _macButtonLabel(configuration.role, enabled: isEnabled, metrics: metrics))
            .padding(.horizontal, size.horizontal)
            .padding(.vertical, size.vertical)
            .frame(minHeight: size.height)
            .background(size.bezel(fill))
    }
}

struct _MacProminentButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\._accentColor) private var ownAccent
    @Environment(\._tint) private var ownTint
    @Environment(\.assetCatalog) private var catalog
    @Environment(\.assetIdiom) private var assetIdiom
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlSize) private var controlSize
    @Environment(\.platformProfile) private var profile

    var body: some View {
        let size = _ButtonSizeMetrics(controlSize, metrics: profile.metrics, isIOS: false)
        let metrics = profile.metrics
        let red = metrics.destructiveColor
        // The platform's fill, (0, 123, 255) on macOS 27 beside an accent of (0, 122, 255)
        // (paint/accent), unless the app has an accent of its own.
        let own = ownAccent != nil || catalog.color(named: "AccentColor", scheme: colorScheme, idiom: assetIdiom) != nil
        let accent: Color = ownTint ?? (own ? Color.accentColor : metrics.buttonProminentFill.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? Color.accentColor)
        // A tint wins over the destructive red (paint/tint-states).
        let tint: Color = configuration.role == .destructive && metrics.buttonDestructiveTintsLabel && ownTint == nil
            ? Color(red: red.red, green: red.green, blue: red.blue) : accent
        // Disabled (button/looks): the accent at 69 % under a white label at half strength.
        let disabledFill = metrics.buttonProminentDisabledKeepsTint
            ? tint.opacity(metrics.buttonProminentDisabledFillAlpha) : metrics.buttonFill.opacity(metrics.buttonDisabledFillAlpha)
        let disabledLabel = metrics.buttonProminentDisabledKeepsTint
            ? Color.white.opacity(metrics.buttonProminentDisabledLabelAlpha) : Color.primary.opacity(metrics.buttonProminentDisabledLabelAlpha)
        configuration.label
            .font(size.font)
            .foregroundStyle(isEnabled ? Color.white : disabledLabel)
            // Redacted (redacted/controls): the bar is white at 41/255 over the fill.
            .environment(\._placeholderInk, Color.white.opacity(metrics.placeholderTintedInkAlpha))
            .padding(.horizontal, size.horizontal)
            .padding(.vertical, size.vertical)
            .frame(minHeight: size.height)
            // Held, the ink at a tenth lies over the fill and under the label.
            .background { if configuration.isPressed { size.bezel(_macPressedOverlay(metrics)) } }
            .background(size.bezel(isEnabled ? tint : disabledFill))
    }
}

/// A button style that applies standard border artwork based on the button's context.
///
/// Geometry from `button/basic` goldens (macOS 26.2): 24 pt tall, 12 pt horizontal padding,
/// label in the 13 pt point-size font (16 pt line), 6 pt corner radius, fill black at 7.5 %.
public struct BorderedButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension BorderedButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .bordered))
    }
}

/// A button style that applies standard border prominent artwork based on the button's context.
public struct BorderedProminentButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension BorderedProminentButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .prominent))
    }
}

/// A button style that doesn't apply a border. On macOS the label is the ink at half strength
/// (button/styles `borderless`).
public struct BorderlessButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension BorderlessButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .borderless))
    }
}

/// A button style that doesn't style or decorate its content while idle.
public struct PlainButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension PlainButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_PlainButtonBodyStyle())
    }
}

/// The plain style: the label, at 75 % while held on macOS (black reads 64, the label's 39 reads
/// 93), 70 % on iOS (not measured), and 50 % while disabled (ios/button/looks
/// `disabledPlain` reads (127) for the black label; button/looks the same on macOS).
struct _PlainButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.platformProfile) private var profile
    var body: some View {
        configuration.label.opacity(configuration.isPressed ? (profile.isIOS ? 0.7 : profile.metrics.buttonPlainPressedAlpha) : (isEnabled ? 1 : PlatformMetrics.buttonPlainDisabledAlpha))
    }
}

/// A button style for buttons that emulate links (macOS): the label in the link blue, whatever the
/// tint, in the control size's font. On iOS, where Apple has none, a borderless button.
public struct LinkButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension LinkButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .link))
    }
}

/// A button style for the buttons of an accessory toolbar that narrow a search or a list (macOS):
/// a bordered button's size without its fill, which shows while the button is held or, as a
/// toggle, on.
public struct AccessoryBarButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension AccessoryBarButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .accessoryBar))
    }
}

/// A button style for the buttons of an accessory toolbar that act (macOS): the bordered look.
public struct AccessoryBarActionButtonStyle {
    @preconcurrency nonisolated public init() {}
}

extension AccessoryBarActionButtonStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(_StandardButtonBodyStyle(kind: .bordered))
    }
}

/// The standard styles' looks, as the `ButtonStyle`s that the standard (primitive) styles draw
/// their `Button(configuration)` with. SwiftUI's standard styles are primitive styles, so
/// `BorderedButtonStyle()` satisfies `some PrimitiveButtonStyle` as `.bordered` does. Plain
/// non-generic structs: Swift 6.3.3 asserted in SIL type lowering on a generic wrapper inside
/// Hipstapaper V3Style's opaque `some ActionStyle` stored properties.
struct _StandardButtonBodyStyle: ButtonStyle {
    let kind: _PlatformButtonBody.Kind
    func makeBody(configuration: Configuration) -> some View {
        _PlatformButtonBody(configuration: configuration, kind: kind)
    }
}

struct _PlainButtonBodyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        _PlainButtonBody(configuration: configuration)
    }
}

extension PrimitiveButtonStyle where Self == DefaultButtonStyle {
    public static var automatic: DefaultButtonStyle { DefaultButtonStyle() }
}
extension PrimitiveButtonStyle where Self == LinkButtonStyle {
    public static var link: LinkButtonStyle { LinkButtonStyle() }
}
extension PrimitiveButtonStyle where Self == AccessoryBarButtonStyle {
    public static var accessoryBar: AccessoryBarButtonStyle { AccessoryBarButtonStyle() }
}
extension PrimitiveButtonStyle where Self == AccessoryBarActionButtonStyle {
    public static var accessoryBarAction: AccessoryBarActionButtonStyle { AccessoryBarActionButtonStyle() }
}
extension PrimitiveButtonStyle where Self == BorderedButtonStyle {
    public static var bordered: BorderedButtonStyle { BorderedButtonStyle() }
}
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle {
    public static var borderedProminent: BorderedProminentButtonStyle { BorderedProminentButtonStyle() }
}
extension PrimitiveButtonStyle where Self == BorderlessButtonStyle {
    public static var borderless: BorderlessButtonStyle { BorderlessButtonStyle() }
}
extension PrimitiveButtonStyle where Self == PlainButtonStyle {
    public static var plain: PlainButtonStyle { PlainButtonStyle() }
}

package struct ButtonStyleKey: EnvironmentKey {
    // `ButtonStyle` is not Sendable (as in SwiftUI); the default is an immutable value type.
    package nonisolated(unsafe) static let defaultValue: any ButtonStyle = _StandardButtonBodyStyle(kind: .automatic)
}

extension EnvironmentValues {
    package var buttonStyle: any ButtonStyle {
        get { self[ButtonStyleKey.self] }
        set { self[ButtonStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for buttons within this view to a button style with a custom appearance
    /// and standard interaction behavior.
    nonisolated public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View {
        environment(\.buttonStyle, style).environment(\._primitiveButtonStyle, nil)
    }

    /// Sets the style for buttons within this view to a primitive style, which owns the
    /// interaction as well as the look.
    nonisolated public func buttonStyle<S: PrimitiveButtonStyle>(_ style: S) -> some View {
        environment(\._primitiveButtonStyle, style)
    }
}

// MARK: - Interaction host

/// Primitive that owns a button's press state and activation. Transparent to layout.
public struct _ButtonHost: View {
    package let action: _ActionBox
    package let isPressed: Binding<Bool>
    package let label: AnyView

    package init(action: _ActionBox, isPressed: Binding<Bool>, label: AnyView) {
        self.action = action
        self.isPressed = isPressed
        self.label = label
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<_ButtonHost>) -> TypedNode<_ButtonHost> {
        ButtonHostNode(context)
    }
}

/// Runs an action on tap. Transparent to layout.
public struct _TapGestureModifier {
    package let count: Int
    package let action: _ActionBox
}

extension _TapGestureModifier: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        TapGestureNode(context)
    }
}

extension View {
    /// Adds an action to perform when this view recognizes a tap gesture.
    nonisolated public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> some View {
        modifier(_TapGestureModifier(count: count, action: _ActionBox(plain: action)))
    }
}

extension PlatformMetricsTable {
    /// A disabled control's label ink: the platform's colour for it (`disabledInk`, iOS's
    /// tertiaryLabel) or the label colour at `disabledLabelOpacity`.
    var disabledLabelInk: Color { disabledInk ?? Color.primary.opacity(disabledLabelOpacity) }
}
