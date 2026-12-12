// Controls (iOS 18), as a widget extension declares them (Docs/support.json, "WidgetKit"): the
// configurations (`StaticControlConfiguration`, `AppIntentControlConfiguration`), the value
// providers they read, the button and toggle templates, and the modifiers on each. A page has no
// Control Center, Lock Screen or Action button, so no control is shown and no provider is asked
// for its current value; a configuration keeps its kind, its gallery name and description, and
// the template its provider's preview value makes, so an app or a test can still look at what a
// control would show. `ControlWidget`, `ControlWidgetConfiguration` and `ControlWidgetTemplate`
// are SwiftUI's (Sources/SwiftUI/ControlWidgets.swift), as in Apple's SDK.
import SwiftUI
import AppIntents

extension ControlWidget {
    /// The extension's entry point when the control is its `@main` type. A page runs no widget
    /// extension, so there is nothing to start.
    public static func main() {}
}

// MARK: - Value providers

/// Gives a control its value (a toggle's state, a button's status) when the system asks.
public protocol ControlValueProvider<Value> {
    associatedtype Value
    /// The value the controls gallery shows.
    var previewValue: Value { get }
    /// The control's value now.
    func currentValue() async throws -> Value
}

/// Gives a control its value for the intent the person configured it with.
public protocol AppIntentControlValueProvider<Configuration, Value> {
    associatedtype Value
    associatedtype Configuration: ControlConfigurationIntent
    /// The value the controls gallery shows for a configuration.
    func previewValue(configuration: Configuration) -> Value
    /// The control's value now, for a configuration.
    func currentValue(configuration: Configuration) async throws -> Value
}

// MARK: - Configurations

/// What a control configuration's modifiers set: its name and description in the controls
/// gallery, and whether adding it asks the person to configure it first.
public struct _ControlWidgetInfo: Sendable {
    public var displayName: String?
    public var description: String?
    public var promptsForUserConfiguration = false
}

/// A control configuration that keeps the values its modifiers set (`_ControlWidgetInfo`).
public protocol _ControlWidgetConfigurationValues: ControlWidgetConfiguration {
    var _controlInfo: _ControlWidgetInfo { get set }
}

extension ControlWidgetConfiguration {
    /// The name the controls gallery shows for the control.
    public func displayName(_ displayName: LocalizedStringResource) -> some ControlWidgetConfiguration {
        _settingControl { $0.displayName = Text(displayName).resolvedString }
    }

    /// The description the controls gallery shows for the control.
    public func description(_ description: LocalizedStringResource) -> some ControlWidgetConfiguration {
        _settingControl { $0.description = Text(description).resolvedString }
    }

    /// Whether adding the control asks the person to configure it first.
    public func promptsForUserConfiguration() -> some ControlWidgetConfiguration {
        _settingControl { $0.promptsForUserConfiguration = true }
    }

    /// The type told when the control's push tokens change. A page gets no push tokens, so the
    /// handler is never made.
    public func pushHandler<Handler: ControlPushHandler>(_ pushHandler: Handler.Type) -> some ControlWidgetConfiguration { self }

    func _settingControl(_ change: (inout _ControlWidgetInfo) -> Void) -> Self {
        guard var values = self as? any _ControlWidgetConfigurationValues else { return self }
        change(&values._controlInfo)
        return values as? Self ?? self
    }

    /// The values its modifiers set, when it keeps them.
    public var _controlWidgetInfo: _ControlWidgetInfo? { (self as? any _ControlWidgetConfigurationValues)?._controlInfo }
}

/// A control with no configuration of its own, whose value, if any, comes from a provider.
public struct StaticControlConfiguration<Content: ControlWidgetTemplate>: _ControlWidgetConfigurationValues {
    /// The string the app reloads the control by.
    public let kind: String
    public var _controlInfo = _ControlWidgetInfo()
    let template: () -> Content

    /// A control that always shows the same template.
    public init(kind: String, @ControlWidgetTemplateBuilder content: () -> Content) {
        self.kind = kind
        let made = content()
        template = { made }
    }

    /// A control that shows a template for its provider's value.
    public init<Provider: ControlValueProvider>(kind: String, provider: Provider,
                                                @ControlWidgetTemplateBuilder content: @escaping (Provider.Value) -> Content) {
        self.kind = kind
        template = { content(provider.previewValue) }
    }

    public var body: Never { fatalError("StaticControlConfiguration has no body") }

    /// The template the controls gallery shows (for its provider's preview value).
    public func _previewTemplate() -> Content { template() }
}

/// A control the person configures with an app intent.
public struct AppIntentControlConfiguration<ConfigurationIntent: ControlConfigurationIntent, Content: ControlWidgetTemplate>: _ControlWidgetConfigurationValues {
    /// The string the app reloads the control by.
    public let kind: String
    public var _controlInfo = _ControlWidgetInfo()
    let template: (ConfigurationIntent) -> Content

    /// A control whose template depends on the intent it was configured with.
    public init(kind: String, intent: ConfigurationIntent.Type = ConfigurationIntent.self,
                @ControlWidgetTemplateBuilder content: @escaping (ConfigurationIntent) -> Content) {
        self.kind = kind
        template = content
    }

    /// A control that shows a template for its provider's value for the configured intent.
    public init<Provider: AppIntentControlValueProvider>(kind: String, provider: Provider,
                                                         @ControlWidgetTemplateBuilder content: @escaping (Provider.Value) -> Content)
    where Provider.Configuration == ConfigurationIntent {
        self.kind = kind
        template = { content(provider.previewValue(configuration: $0)) }
    }

    public var body: Never { fatalError("AppIntentControlConfiguration has no body") }

    /// The template the controls gallery shows for a configuration (the intent's defaults when
    /// none is given).
    public func _previewTemplate(for configuration: ConfigurationIntent = ConfigurationIntent()) -> Content {
        template(configuration)
    }
}

// MARK: - Templates

/// A control that performs an action when tapped.
public struct ControlWidgetButton<Label: View, ActionLabel: View, Action: AppIntent>: ControlWidgetTemplate {
    /// The intent the button performs.
    public let _action: Action
    /// The button's label.
    public let _label: Label
    let actionLabel: (Bool) -> ActionLabel

    /// A button with a label, and a label for while its action runs (`true`) or after (`false`).
    public init(action: Action, @ViewBuilder label: () -> Label, @ViewBuilder actionLabel: @escaping (Bool) -> ActionLabel) {
        _action = action
        _label = label()
        self.actionLabel = actionLabel
    }

    public var body: Never { fatalError("ControlWidgetButton has no body") }

    /// The label shown while the action runs (`true`) or once it has finished (`false`).
    public func _actionLabel(isActive: Bool) -> ActionLabel { actionLabel(isActive) }
}

/// The label a button shows while its action runs when it gives none: its own label.
public struct ControlWidgetButtonDefaultActionLabel: View {
    public typealias Body = EmptyView
    nonisolated init() {}
    public var body: EmptyView { EmptyView() }
}

extension ControlWidgetButton where ActionLabel == ControlWidgetButtonDefaultActionLabel {
    /// A button with a label, which it keeps while its action runs.
    public init(action: Action, @ViewBuilder label: () -> Label) {
        self.init(action: action, label: label, actionLabel: { _ in ControlWidgetButtonDefaultActionLabel() })
    }
}

extension ControlWidgetButton where Label == Text {
    /// A button with a title, and a label for while its action runs.
    public init(_ titleKey: LocalizedStringKey, action: Action, @ViewBuilder actionLabel: @escaping (Bool) -> ActionLabel) {
        self.init(action: action, label: { Text(titleKey) }, actionLabel: actionLabel)
    }

    /// A button with a title, and a label for while its action runs.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, action: Action, @ViewBuilder actionLabel: @escaping (Bool) -> ActionLabel) {
        self.init(action: action, label: { Text(title) }, actionLabel: actionLabel)
    }
}

/// A control that turns something on or off, with an intent that sets the new state.
public struct ControlWidgetToggle<Label: View, ValueLabel: View, Action: SetValueIntent>: ControlWidgetTemplate where Action.ValueType == Bool {
    /// Whether the toggle is on.
    public let _isOn: Bool
    /// The intent that sets the toggle's new state.
    public let _action: Action
    /// The toggle's label.
    public let _label: Label
    let valueLabel: (Bool) -> ValueLabel

    /// A toggle with a label, and a label for each state.
    public init(isOn: Bool, action: Action, @ViewBuilder label: () -> Label, @ViewBuilder valueLabel: @escaping (Bool) -> ValueLabel) {
        _isOn = isOn
        _action = action
        _label = label()
        self.valueLabel = valueLabel
    }

    public var body: Never { fatalError("ControlWidgetToggle has no body") }

    /// The label for a state.
    public func _valueLabel(isOn: Bool) -> ValueLabel { valueLabel(isOn) }
}

/// The label a toggle shows for its state when it gives none: On or Off.
public struct ControlWidgetToggleDefaultLabel: View {
    let isOn: Bool
    nonisolated init(isOn: Bool) { self.isOn = isOn }
    public var body: some View { Text(isOn ? "On" : "Off") }
}

extension ControlWidgetToggle where ValueLabel == ControlWidgetToggleDefaultLabel {
    /// A toggle with a label, showing On or Off for its state.
    public init(isOn: Bool, action: Action, @ViewBuilder label: () -> Label) {
        self.init(isOn: isOn, action: action, label: label, valueLabel: { ControlWidgetToggleDefaultLabel(isOn: $0) })
    }
}

extension ControlWidgetToggle where Label == Text {
    /// A toggle with a title, and a label for each state.
    public init(_ titleKey: LocalizedStringKey, isOn: Bool, action: Action, @ViewBuilder valueLabel: @escaping (Bool) -> ValueLabel) {
        self.init(isOn: isOn, action: action, label: { Text(titleKey) }, valueLabel: valueLabel)
    }

    /// A toggle with a title, and a label for each state.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isOn: Bool, action: Action, @ViewBuilder valueLabel: @escaping (Bool) -> ValueLabel) {
        self.init(isOn: isOn, action: action, label: { Text(title) }, valueLabel: valueLabel)
    }
}

extension ControlWidgetTemplate {
    /// Whether the control can be used. A page shows no controls, so this is kept by nothing.
    public func disabled(_ disabled: Bool) -> some ControlWidgetTemplate { self }

    /// Whether the control's value is hidden while the device is locked; kept by nothing here.
    public func privacySensitive(_ sensitive: Bool = true) -> some ControlWidgetTemplate { self }

    /// The control's tint when it is on or active; kept by nothing here.
    public func tint(_ tint: Color?) -> some ControlWidgetTemplate { self }
}

extension View {
    /// What the Action button says it will do when pressed (on the control's label). A page has
    /// no Action button, so the view is drawn as it is.
    nonisolated public func controlWidgetActionHint(_ hint: Text) -> some View { self }

    /// What the Action button says it will do when pressed.
    nonisolated public func controlWidgetActionHint(_ hintKey: LocalizedStringKey) -> some View { self }

    /// What the Action button says it will do when pressed.
    @_disfavoredOverload
    nonisolated public func controlWidgetActionHint<S: StringProtocol>(_ hint: S) -> some View { self }

    /// The status the system shows when the control's state changes (on its label); there is no
    /// control to show it here.
    nonisolated public func controlWidgetStatus(_ status: Text) -> some View { self }

    /// The status the system shows when the control's state changes.
    nonisolated public func controlWidgetStatus(_ statusKey: LocalizedStringKey) -> some View { self }

    /// The status the system shows when the control's state changes.
    @_disfavoredOverload
    nonisolated public func controlWidgetStatus<S: StringProtocol>(_ status: S) -> some View { self }
}

// MARK: - Push updates

/// Told when the push tokens of the app's controls change, so its server can update them.
public protocol ControlPushHandler {
    init()
    func pushTokensDidChange(controls: [ControlInfo])
}

/// The push token of a control the person added.
public struct ControlPushInfo: Hashable, Sendable {
    /// The token the app's server sends updates with.
    public let token: Data
}

extension ControlInfo {
    /// The control's push token; none on the web.
    public var pushInfo: ControlPushInfo? { nil }

    /// The intent the person configured the control with, if it is of `type`; a page has no
    /// controls, so none.
    public func configurationIntent<Intent: ControlConfigurationIntent>(of type: Intent.Type = Intent.self) -> Intent? { nil }
}
