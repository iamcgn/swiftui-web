// WidgetKit on the web: the calls an app's own target makes to its widgets. A page has no
// home screen, so there are no widgets to reload: `WidgetCenter` accepts every reload and
// reports no configured widgets, as on a device where the user has added none. The timeline
// types are values, so code shared between an app and its widget extension compiles and runs.
// Apple's frameworks re-export Foundation: a file importing only this module names Date.
@_exported import WebFoundation

/// The sizes a widget can take.
public enum WidgetFamily: Int, CaseIterable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    case systemSmall = 0
    case systemMedium = 1
    case systemLarge = 2
    case systemExtraLarge = 3
    case accessoryCorner = 4
    case accessoryCircular = 5
    case accessoryRectangular = 6
    case accessoryInline = 7

    public var description: String {
        switch self {
        case .systemSmall: "systemSmall"
        case .systemMedium: "systemMedium"
        case .systemLarge: "systemLarge"
        case .systemExtraLarge: "systemExtraLarge"
        case .accessoryCorner: "accessoryCorner"
        case .accessoryCircular: "accessoryCircular"
        case .accessoryRectangular: "accessoryRectangular"
        case .accessoryInline: "accessoryInline"
        }
    }

    public var debugDescription: String { "WidgetFamily.\(description)" }
}

/// A widget the user has configured.
public struct WidgetInfo: Hashable, Identifiable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public typealias ID = String

    /// The widget's kind, as its configuration names it.
    public let kind: String
    /// The size the user chose.
    public let family: WidgetFamily

    /// The widget's identity: its kind and size.
    public var id: String { "\(kind).\(family)" }

    public var description: String { "WidgetInfo(kind: \(kind), family: \(family))" }
    public var debugDescription: String { description }
}

/// The app's way to tell its widgets that their data changed.
public final class WidgetCenter: @unchecked Sendable {
    /// The shared center.
    public static let shared = WidgetCenter()

    private init() {}

    /// Reloads the timelines of every widget the app has (none on the web).
    public func reloadAllTimelines() {}

    /// Reloads the timelines of the widgets of one kind (none on the web).
    public func reloadTimelines(ofKind kind: String) {}

    /// The widgets the user has configured: none on the web.
    public func getCurrentConfigurations(_ completion: @escaping (Result<[WidgetInfo], any Error>) -> Void) {
        completion(.success([]))
    }

    /// The widgets the user has configured: none on the web.
    public func currentConfigurations() async throws -> [WidgetInfo] { [] }

    /// Tells the system the app's widgets may have changed which kinds they offer.
    public func invalidateConfigurationRecommendations() {}

    /// Tells the system the relevance of the widgets of one kind changed (none on the web).
    public func invalidateRelevance(ofKind kind: String) {}

    /// The push token the app's widgets are updated with; a page gets none.
    public var currentPushInfo: WidgetPushInfo? { nil }

    /// The keys of an `NSUserActivity`'s user info when a tap on a widget or a Live Activity
    /// opens the app.
    public enum UserInfoKey {
        /// The kind of the widget that was tapped.
        public static let kind = "WGWidgetUserInfoKeyKind"
        /// The family of the widget that was tapped.
        public static let family = "WGWidgetUserInfoKeyFamily"
        /// The identifier of the Live Activity that was tapped.
        public static let activityID = "ActivityKitUserInfoKeyActivityID"
    }
}

/// The activity type of the `NSUserActivity` the app continues when a Live Activity is tapped.
public let NSUserActivityTypeLiveActivity = "NSUserActivityTypeLiveActivity"

/// A widget's push token, for its server to update it with.
public struct WidgetPushInfo: Hashable, Sendable {
    /// The token the app's server sends updates with.
    public let token: Data
}

/// Told when the push token of the app's widgets changes, so its server can update them.
public protocol WidgetPushHandler {
    init()
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo])
}

/// A control the user has added to Control Center, the Lock Screen or the Action button.
public struct ControlInfo: Hashable, Identifiable, Sendable, CustomStringConvertible {
    public typealias ID = String

    /// The control's kind, as its configuration names it.
    public let kind: String

    /// The control's identity: its kind.
    public var id: String { kind }

    public var description: String { "ControlInfo(kind: \(kind))" }
}

/// The app's way to tell its controls that their values changed (iOS 18). A page has no Control
/// Center, so there are no controls to reload: every reload is accepted and none is configured.
public struct ControlCenter: Sendable {
    /// The shared center.
    public static let shared = ControlCenter()

    private init() {}

    /// Reloads every control the app has (none on the web).
    public func reloadAllControls() {}

    /// Reloads the controls of one kind (none on the web).
    public func reloadControls(ofKind kind: String) {}

    /// The controls the user has added: none on the web.
    public func currentControls() async throws -> [ControlInfo] { [] }
}

/// A type that specifies the date to display a widget, and, optionally, its relevance.
public protocol TimelineEntry {
    /// The date for WidgetKit to render the widget.
    var date: Date { get }
    /// How relevant this entry is to show, compared with others.
    var relevance: TimelineEntryRelevance? { get }
}

extension TimelineEntry {
    public var relevance: TimelineEntryRelevance? { nil }
}

/// How relevant a timeline entry is, compared with the others.
public struct TimelineEntryRelevance: Codable, Hashable, Sendable {
    public let score: Float
    public let duration: TimeInterval

    public init(score: Float, duration: TimeInterval = 0) {
        self.score = score
        self.duration = duration
    }
}

/// When WidgetKit asks for a new timeline once the entries run out.
public struct TimelineReloadPolicy: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case atEnd
        case never
        case after(Date)
    }

    let kind: Kind

    /// A new timeline after the last entry's date.
    public static let atEnd = TimelineReloadPolicy(kind: .atEnd)
    /// No new timeline until the app asks for one.
    public static let never = TimelineReloadPolicy(kind: .never)
    /// A new timeline after `date`.
    public static func after(_ date: Date) -> TimelineReloadPolicy { TimelineReloadPolicy(kind: .after(date)) }
}

/// The entries of a widget's timeline and when to ask for the next one.
public struct Timeline<EntryType: TimelineEntry> {
    public let entries: [EntryType]
    public let policy: TimelineReloadPolicy

    public init(entries: [EntryType], policy: TimelineReloadPolicy) {
        self.entries = entries
        self.policy = policy
    }
}

extension Timeline: Sendable where EntryType: Sendable {}
