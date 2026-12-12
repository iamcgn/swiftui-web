// Where a widget may be put and how it is shown (Docs/support.json, "WidgetKit"): the locations
// and mounting styles a configuration names, its push handler, the widget's relevance and the
// configurations it recommends, the label an accessory widget carries, and the environment its
// view reads (level of detail, label, reduced Live Activity updates). A page has no Home Screen,
// Lock Screen, Smart Stack or StandBy to put a widget in, so the system never reads any of
// these; the types are here so a widget's files compile with the app, and a provider's
// relevance and recommendations can still be asked for, as a test would.
import SwiftUI
import Intents
import AppIntents

// MARK: - Locations and mounting styles

/// A place the system can show a widget.
public struct WidgetLocation: Hashable, Sendable, CustomStringConvertible {
    let name: String
    public static let homeScreen = WidgetLocation(name: "homeScreen")
    public static let lockScreen = WidgetLocation(name: "lockScreen")
    public static let standBy = WidgetLocation(name: "standBy")
    public static let iPhoneWidgetsOnMac = WidgetLocation(name: "iPhoneWidgetsOnMac")
    public static let carPlay = WidgetLocation(name: "carPlay")
    public var description: String { name }
}

/// How a widget sits in a visionOS room: raised from its surface or set into it.
public struct WidgetMountingStyle: Hashable, Sendable, CustomStringConvertible {
    let name: String
    public static let elevated = WidgetMountingStyle(name: "elevated")
    public static let recessed = WidgetMountingStyle(name: "recessed")
    public var description: String { name }
}

extension WidgetConfiguration {
    /// Places the system should not offer the widget in, for some of its sizes; kept by nothing
    /// here, as a page shows no widgets.
    public func disfavoredLocations(_ locations: [WidgetLocation], for families: [WidgetFamily]) -> some WidgetConfiguration { self }

    /// How the widget may sit in a room (visionOS); kept by nothing here.
    public func supportedMountingStyles(_ styles: [WidgetMountingStyle]) -> some WidgetConfiguration { self }

    /// The type told when the widget's push token changes. A page gets no push tokens, so the
    /// handler is never made.
    public func pushHandler<Handler: WidgetPushHandler>(_ pushHandler: Handler.Type) -> some WidgetConfiguration { self }
}

// MARK: - The widgets the person added

extension WidgetInfo {
    /// The SiriKit intent the person set the widget up with; a page has no widgets, so none.
    public var configuration: INIntent? { nil }

    /// The app intent the person set the widget up with, if it is of `type`; none on the web.
    public func widgetConfigurationIntent<Intent: WidgetConfigurationIntent>(of type: Intent.Type = Intent.self) -> Intent? { nil }
}

// MARK: - Relevance

/// A group of widgets the system weighs together when it picks which to show.
public struct WidgetRelevanceGroup: Hashable, Sendable {
    let name: String?
    let isGrouped: Bool

    /// The system groups the widget as it sees fit.
    public static let automatic = WidgetRelevanceGroup(name: nil, isGrouped: true)
    /// The widget is weighed on its own.
    public static let ungrouped = WidgetRelevanceGroup(name: nil, isGrouped: false)
    /// The widget is weighed with the others that name the same group.
    public static func named(_ name: String) -> WidgetRelevanceGroup { WidgetRelevanceGroup(name: name, isGrouped: true) }
}

/// One reason a widget is relevant: for a configuration, in a group.
public struct WidgetRelevanceAttribute<Configuration> {
    /// The configuration the attribute is for, if it names one.
    public let _configuration: Configuration?
    /// The group the widget is weighed in.
    public let _group: WidgetRelevanceGroup?

    /// The widget, set up with `configuration`, weighed in `group`.
    public init(configuration: Configuration, group: WidgetRelevanceGroup) {
        _configuration = configuration
        _group = group
    }

    /// The widget weighed in `group`.
    public init(group: WidgetRelevanceGroup) {
        _configuration = nil
        _group = group
    }
}

/// When a widget is relevant, as its provider tells the system.
public struct WidgetRelevance<Configuration> {
    /// The reasons the widget is relevant, in order.
    public let attributes: [WidgetRelevanceAttribute<Configuration>]

    public init(_ attributes: [WidgetRelevanceAttribute<Configuration>]) {
        self.attributes = attributes
    }
}

extension TimelineProvider {
    /// When the widget is relevant: never, unless the provider says otherwise.
    public func relevance() async -> WidgetRelevance<Void> { WidgetRelevance([]) }
}

extension IntentTimelineProvider {
    /// When the widget is relevant: never, unless the provider says otherwise.
    public func relevance() async -> WidgetRelevance<Intent> { WidgetRelevance([]) }

    /// The configurations the widget offers ready made (on the watch): none, unless the
    /// provider lists some.
    public func recommendations() -> [IntentRecommendation<Intent>] { [] }
}

extension AppIntentTimelineProvider {
    /// When the widget is relevant: never, unless the provider says otherwise.
    public func relevance() async -> WidgetRelevance<Intent> { WidgetRelevance([]) }

    /// The configurations the widget offers ready made (on the watch): none, unless the
    /// provider lists some.
    public func recommendations() -> [AppIntentRecommendation<Intent>] { [] }
}

/// A configuration a widget set up with a SiriKit intent offers ready made.
public struct IntentRecommendation<Intent: INIntent> {
    public let intent: Intent
    /// The description the system shows for it.
    public let _description: String

    public init(intent: Intent, description: Text) {
        self.intent = intent
        _description = description.resolvedString
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(intent: Intent, description: S) {
        self.intent = intent
        _description = String(description)
    }
}

/// A configuration a widget set up with an app intent offers ready made.
public struct AppIntentRecommendation<Intent: WidgetConfigurationIntent> {
    public let intent: Intent
    /// The description the system shows for it.
    public let _description: String

    public init(intent: Intent, description: LocalizedStringResource) {
        self.intent = intent
        _description = Text(description).resolvedString
    }

    @_disfavoredOverload
    public init(intent: Intent, description: Text) {
        self.intent = intent
        _description = description.resolvedString
    }
}

// MARK: - The environment a widget's view reads

/// How much a widget shows: all of it, or a simpler version when it is seen from afar (visionOS).
public struct LevelOfDetail: Hashable, Sendable, CustomStringConvertible {
    let name: String
    public static let `default` = LevelOfDetail(name: "default")
    public static let simplified = LevelOfDetail(name: "simplified")
    public var description: String { name }
}

struct _LevelOfDetailKey: EnvironmentKey {
    static let defaultValue = LevelOfDetail.default
}

struct _ShowsWidgetLabelKey: EnvironmentKey {
    static let defaultValue = false
}

struct _IsActivityUpdateReducedKey: EnvironmentKey {
    static let defaultValue = false
}

/// The families a Live Activity's view is asked for.
public struct SupportedActivityFamiliesEnvironmentKey: EnvironmentKey {
    public typealias Value = [ActivityFamily]
    /// The iPhone Lock Screen's family alone.
    public static var defaultValue: [ActivityFamily] { [.medium] }
}

extension EnvironmentValues {
    /// How much the widget shows: everything, as here a widget's view is only drawn up close.
    public var levelOfDetail: LevelOfDetail {
        get { self[_LevelOfDetailKey.self] }
        set { self[_LevelOfDetailKey.self] = newValue }
    }

    /// Whether the accessory widget shows the label it gave with `widgetLabel` (false here, as
    /// no watch face draws it).
    public var showsWidgetLabel: Bool {
        get { self[_ShowsWidgetLabelKey.self] }
        set { self[_ShowsWidgetLabelKey.self] = newValue }
    }

    /// Whether the system updates the Live Activity less often (never here).
    public var isActivityUpdateReduced: Bool {
        get { self[_IsActivityUpdateReducedKey.self] }
        set { self[_IsActivityUpdateReducedKey.self] = newValue }
    }

    /// The families the Live Activity's view is asked for.
    public var supportedActivityFamilies: [ActivityFamily] {
        get { self[SupportedActivityFamiliesEnvironmentKey.self] }
        set { self[SupportedActivityFamiliesEnvironmentKey.self] = newValue }
    }
}

extension View {
    /// The label a watch face draws around an accessory widget (its corner or circular
    /// complication). A page has no watch face, so the view is drawn without it.
    nonisolated public func widgetLabel(_ label: Text) -> some View { self }

    /// The label a watch face draws around an accessory widget.
    nonisolated public func widgetLabel(_ labelKey: LocalizedStringKey) -> some View { self }

    /// The label a watch face draws around an accessory widget.
    @_disfavoredOverload
    nonisolated public func widgetLabel<S: StringProtocol>(_ label: S) -> some View { self }

    /// The label a watch face draws around an accessory widget, as a view (a gauge, an image).
    nonisolated public func widgetLabel<Label: View>(@ViewBuilder label: () -> Label) -> some View { self }

    /// Whether a watch face's corner bends the view along its curve; drawn straight here.
    nonisolated public func widgetCurvesContent(_ curvesContent: Bool = true) -> some View { self }
}

// MARK: - The context a provider is asked in

extension TimelineProviderContext {
    /// The values the environment may take where the widget is shown (its color schemes,
    /// rendering modes and the rest).
    @dynamicMemberLookup
    public struct EnvironmentVariants: Sendable {
        init() {}

        /// The values an environment property may take: a page shows widget views only in the
        /// default environment, so its value there.
        public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> [T]? {
            self[keyPath]
        }

        /// The values an environment property may take (see the dynamic member).
        public subscript<T>(_ keyPath: KeyPath<EnvironmentValues, T>) -> [T]? {
            [EnvironmentValues()[keyPath: keyPath]]
        }
    }

    /// The values the environment may take where the widget is shown.
    public var environmentVariants: EnvironmentVariants { EnvironmentVariants() }
}
