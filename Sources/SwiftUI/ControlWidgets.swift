// Controls (iOS 18): the protocols a widget extension's controls are written with, which Apple
// declares in SwiftUI, and their builders. WidgetKit supplies the configurations and templates
// (`StaticControlConfiguration`, `ControlWidgetButton`, `ControlWidgetToggle`). A page has no
// Control Center, Lock Screen or Action button to put a control in, so nothing shows one; the
// types are here so a control's files compile with the app (Docs/support.json, "WidgetKit").
import SwiftUIWebCore

/// A control in Control Center, on the Lock Screen or on the Action button.
@MainActor @preconcurrency
public protocol ControlWidget {
    associatedtype Body: ControlWidgetConfiguration
    init()
    @ControlWidgetConfigurationBuilder var body: Body { get }
}

/// What describes a control: its kind, the template it shows and the gallery's name for it.
@MainActor @preconcurrency
public protocol ControlWidgetConfiguration {
    associatedtype Body: ControlWidgetConfiguration
    @ControlWidgetConfigurationBuilder var body: Body { get }
}

/// Builds a control's configuration.
@resultBuilder
public struct ControlWidgetConfigurationBuilder {
    public static func buildExpression<Content: ControlWidgetConfiguration>(_ content: Content) -> Content { content }
    public static func buildBlock<Content: ControlWidgetConfiguration>(_ content: Content) -> Content { content }
    public static func buildLimitedAvailability<Content: ControlWidgetConfiguration>(_ content: Content) -> Content { content }
}

/// What a control shows: a button or a toggle, with its label.
@MainActor @preconcurrency
public protocol ControlWidgetTemplate {
    associatedtype Body: ControlWidgetTemplate
    @ControlWidgetTemplateBuilder var body: Body { get }
}

/// Builds a control's template.
@resultBuilder
public struct ControlWidgetTemplateBuilder {
    public static func buildExpression<Content: ControlWidgetTemplate>(_ content: Content) -> Content { content }
    public static func buildBlock<Content: ControlWidgetTemplate>(_ content: Content) -> Content { content }
    public static func buildLimitedAvailability<Content: ControlWidgetTemplate>(_ content: Content) -> Content { content }
}

extension Never: ControlWidgetConfiguration, ControlWidgetTemplate {}

/// A control configuration with nothing in it.
public struct EmptyControlWidgetConfiguration: ControlWidgetConfiguration {
    public typealias Body = Never
    nonisolated public init() {}
    public var body: Never { fatalError("EmptyControlWidgetConfiguration has no body") }
}

/// A control template with nothing in it.
public struct EmptyControlWidgetTemplate: ControlWidgetTemplate {
    public typealias Body = Never
    nonisolated public init() {}
    public var body: Never { fatalError("EmptyControlWidgetTemplate has no body") }
}
