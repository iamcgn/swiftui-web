// A Live Activity's views, as a widget extension declares them (Docs/support.json, "WidgetKit"):
// `ActivityConfiguration` with its Lock Screen view and its Dynamic Island (the expanded regions
// and the compact and minimal views), the context those views read, and the families an activity
// comes in. A page has no Lock Screen or Dynamic Island to show an activity on (ActivityKit reads
// as a device without Live Activities), so nothing asks for these views; a configuration keeps
// them, so an app or a test can still draw an activity's views for attributes and a state it
// makes, as a preview does.
import SwiftUI
import ActivityKit

// MARK: - The configuration

/// What a Live Activity's views are given: its attributes, its current state, and whether that
/// state has gone stale.
public struct ActivityViewContext<Attributes: ActivityAttributes> {
    /// The activity's current dynamic data.
    public let state: Attributes.ContentState
    /// The activity's fixed data.
    public let attributes: Attributes
    /// The activity's identifier.
    public let activityID: String
    /// Whether the state's stale date has passed.
    public let isStale: Bool

    /// A context for drawing an activity's views (a preview's, or a test's).
    public init(_attributes attributes: Attributes, state: Attributes.ContentState, activityID: String = "", isStale: Bool = false) {
        self.attributes = attributes
        self.state = state
        self.activityID = activityID
        self.isStale = isStale
    }
}

/// A Live Activity's views: the one the Lock Screen and the notification banner show, and its
/// Dynamic Island.
public struct ActivityConfiguration<Attributes: ActivityAttributes>: _WidgetConfigurationValues {
    public var _info = _WidgetInfo()
    let content: (ActivityViewContext<Attributes>) -> AnyView
    let island: (ActivityViewContext<Attributes>) -> DynamicIsland

    public init<Content: View>(for attributesType: Attributes.Type = Attributes.self,
                               @ViewBuilder content: @escaping (ActivityViewContext<Attributes>) -> Content,
                               dynamicIsland: @escaping (ActivityViewContext<Attributes>) -> DynamicIsland) {
        self.content = { AnyView(content($0)) }
        island = dynamicIsland
    }

    public var body: Never { fatalError("ActivityConfiguration has no body") }

    /// The Lock Screen view for a context, as a preview draws it.
    public func _lockScreenView(for context: ActivityViewContext<Attributes>) -> AnyView { content(context) }

    /// The Dynamic Island for a context.
    public func _dynamicIsland(for context: ActivityViewContext<Attributes>) -> DynamicIsland { island(context) }
}

/// The sizes a Live Activity's Lock Screen view takes: the iPhone's (medium) and the smaller one
/// of the Apple Watch's Smart Stack and CarPlay.
public enum ActivityFamily: Hashable, Sendable, CaseIterable {
    case small
    case medium
}

extension WidgetConfiguration {
    /// The families besides medium that the activity's Lock Screen view comes in; kept by
    /// nothing here, as no activity is shown.
    public func supplementalActivityFamilies(_ families: [ActivityFamily]) -> some WidgetConfiguration { self }
}

struct _ActivityFamilyKey: EnvironmentKey {
    static let defaultValue = ActivityFamily.medium
}

struct _IsActivityFullscreenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The family the activity's view is drawn in: medium, the iPhone Lock Screen's, unless set.
    public var activityFamily: ActivityFamily {
        get { self[_ActivityFamilyKey.self] }
        set { self[_ActivityFamilyKey.self] = newValue }
    }

    /// Whether the activity fills the screen (StandBy); never here.
    public var isActivityFullscreen: Bool {
        get { self[_IsActivityFullscreenKey.self] }
        set { self[_IsActivityFullscreenKey.self] = newValue }
    }
}

extension View {
    /// The background color of the activity's Lock Screen view (nil for the system's), drawn
    /// behind the view.
    nonisolated public func activityBackgroundTint(_ color: Color?) -> some View {
        background(color ?? Color.clear)
    }

    /// The color of the system's button that dismisses the activity; there is none here.
    nonisolated public func activitySystemActionForegroundColor(_ color: Color?) -> some View { self }

    /// Where an expanded region's view goes when it is too wide for its place beside the camera;
    /// kept by nothing here.
    nonisolated public func dynamicIsland(verticalPlacement: DynamicIslandExpandedRegionVerticalPlacement) -> some View { self }
}

// MARK: - The Dynamic Island

/// The views of a Live Activity in the Dynamic Island: expanded (regions around the camera),
/// compact (one view each side of it) and minimal (one view, when several activities share it).
public struct DynamicIsland {
    /// The expanded presentation's regions, in the order they were listed.
    public let _expandedRegions: [_DynamicIslandRegion]
    public let _compactLeading: AnyView
    public let _compactTrailing: AnyView
    public let _minimal: AnyView
    /// The color of the island's outline, when set.
    public private(set) var _keylineTint: Color?
    /// The URL a tap on the island opens, when set.
    public private(set) var _widgetURL: URL?

    public init<Expanded: View, CompactLeading: View, CompactTrailing: View, Minimal: View>(
        @DynamicIslandExpandedContentBuilder expanded: () -> DynamicIslandExpandedContent<Expanded>,
        @ViewBuilder compactLeading: () -> CompactLeading,
        @ViewBuilder compactTrailing: () -> CompactTrailing,
        @ViewBuilder minimal: () -> Minimal
    ) {
        _expandedRegions = expanded().regions
        _compactLeading = AnyView(compactLeading())
        _compactTrailing = AnyView(compactTrailing())
        _minimal = AnyView(minimal())
    }

    /// The island with its outline in `color`.
    public func keylineTint(_ color: Color?) -> DynamicIsland {
        var copy = self
        copy._keylineTint = color
        return copy
    }

    /// The island with the URL a tap on it opens.
    public func widgetURL(_ url: URL?) -> DynamicIsland {
        var copy = self
        copy._widgetURL = url
        return copy
    }

    /// The island with other margins around its content in one presentation; kept by nothing
    /// here.
    public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for mode: DynamicIslandMode) -> DynamicIsland { self }
}

/// The presentations of the Dynamic Island.
public struct DynamicIslandMode: Hashable, Sendable {
    let name: String
    public static let compact = DynamicIslandMode(name: "compact")
    public static let minimal = DynamicIslandMode(name: "minimal")
    public static let expanded = DynamicIslandMode(name: "expanded")
}

/// Where an expanded region sits: beside the camera (leading, trailing), under it (center), or
/// across the bottom.
public struct DynamicIslandExpandedRegionPosition: Hashable, Sendable, CustomStringConvertible {
    let name: String
    public static let leading = DynamicIslandExpandedRegionPosition(name: "leading")
    public static let trailing = DynamicIslandExpandedRegionPosition(name: "trailing")
    public static let center = DynamicIslandExpandedRegionPosition(name: "center")
    public static let bottom = DynamicIslandExpandedRegionPosition(name: "bottom")
    public var description: String { name }
}

/// Where a region's view goes when it is too wide to sit beside the camera.
public struct DynamicIslandExpandedRegionVerticalPlacement: Hashable, Sendable {
    let name: String
    /// Under the camera, when the view is too wide beside it.
    public static let belowIfTooWide = DynamicIslandExpandedRegionVerticalPlacement(name: "belowIfTooWide")
}

/// A region of the expanded Dynamic Island, as it was made.
public struct _DynamicIslandRegion {
    public let position: DynamicIslandExpandedRegionPosition
    public let priority: Double
    public let view: AnyView
}

/// Content of the expanded Dynamic Island.
public protocol DynamicIslandContent {}

/// One region of the expanded Dynamic Island and its view.
public struct DynamicIslandExpandedRegion<Content: View>: DynamicIslandContent {
    let region: _DynamicIslandRegion

    /// A region at `position`; a higher priority gets its width first.
    public init(_ position: DynamicIslandExpandedRegionPosition, priority: Double = 0, @ViewBuilder content: () -> Content) {
        region = _DynamicIslandRegion(position: position, priority: priority, view: AnyView(content()))
    }
}

/// The regions the expanded Dynamic Island's builder made.
public struct DynamicIslandExpandedContent<Content: View>: DynamicIslandContent {
    let regions: [_DynamicIslandRegion]
}

/// Builds the expanded Dynamic Island's regions.
@resultBuilder
public enum DynamicIslandExpandedContentBuilder {
    public static func buildExpression<Content: View>(_ region: DynamicIslandExpandedRegion<Content>) -> DynamicIslandExpandedContent<Content> {
        DynamicIslandExpandedContent(regions: [region.region])
    }
    public static func buildBlock() -> DynamicIslandExpandedContent<EmptyView> { DynamicIslandExpandedContent(regions: []) }
    public static func buildBlock<each Content: View>(_ parts: repeat DynamicIslandExpandedContent<each Content>) -> DynamicIslandExpandedContent<EmptyView> {
        var regions: [_DynamicIslandRegion] = []
        for part in repeat each parts { regions += part.regions }
        return DynamicIslandExpandedContent(regions: regions)
    }
    public static func buildOptional<Content: View>(_ part: DynamicIslandExpandedContent<Content>?) -> DynamicIslandExpandedContent<EmptyView> {
        DynamicIslandExpandedContent(regions: part?.regions ?? [])
    }
    public static func buildEither<Content: View>(first part: DynamicIslandExpandedContent<Content>) -> DynamicIslandExpandedContent<EmptyView> {
        DynamicIslandExpandedContent(regions: part.regions)
    }
    public static func buildEither<Content: View>(second part: DynamicIslandExpandedContent<Content>) -> DynamicIslandExpandedContent<EmptyView> {
        DynamicIslandExpandedContent(regions: part.regions)
    }
    public static func buildLimitedAvailability<Content: View>(_ part: DynamicIslandExpandedContent<Content>) -> DynamicIslandExpandedContent<EmptyView> {
        DynamicIslandExpandedContent(regions: part.regions)
    }
}
