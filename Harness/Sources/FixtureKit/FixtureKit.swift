// FixtureKit (real-SwiftUI side). The root package has a twin module with the same API built on
// SwiftUIWeb, so fixture sources compile unchanged against both.
import SwiftUI

/// One mutation of a behaviour fixture's model, applied between renders.
public struct FixtureStep<Model>: Sendable {
    public let name: String
    public let run: @MainActor @Sendable (Model) -> Void

    public init(_ name: String, _ run: @escaping @MainActor @Sendable (Model) -> Void) {
        self.name = name
        self.run = run
    }
}

/// A fixture instantiated for one render session: its root view and the steps bound to the
/// model that view observes. Each instantiation gets a fresh model.
public struct FixtureInstance {
    public struct BoundStep {
        public let name: String
        public let run: @MainActor () -> Void
    }
    public let view: AnyView
    public let steps: [BoundStep]
}

/// The platform a fixture's goldens come from (and the profile the runtime reproduces).
public enum FixturePlatform: String, Sendable {
    case macOS, iOS
}

public struct Fixture: Sendable {
    public let name: String            // e.g. "text/hello"; becomes Fixtures/Goldens/text/hello/
    public let size: CGSize
    /// Names of the behaviour steps, in order; empty for layout-only fixtures.
    public let stepNames: [String]
    public let instantiate: @MainActor @Sendable () -> FixtureInstance
    /// The appearance the fixture is rendered in (the harness sets the window's appearance and
    /// the environment; the runtime sets its root environment).
    public var colorScheme: ColorScheme = .light

    /// The same fixture rendered in `scheme`.
    public func colorScheme(_ scheme: ColorScheme) -> Fixture {
        var copy = self
        copy.colorScheme = scheme
        return copy
    }

    /// The platform whose look the fixture is rendered in: macOS goldens come from an AppKit
    /// window, iOS ones from a UIKit window on Mac Catalyst (`scripts/gen-goldens-ios.sh`); the
    /// runtime sets its platform profile to match. iOS fixtures are named `ios/…`.
    public var platform: FixturePlatform = .macOS

    /// The same fixture rendered for `platform`.
    public func platform(_ platform: FixturePlatform) -> Fixture {
        var copy = self
        copy.platform = platform
        return copy
    }

    /// Whether the golden shows the whole window rather than the hosting view: what a sheet,
    /// an alert or a dialog presented over the fixture looks like. The fixture's size is then the
    /// window's; the runtime's window is the fixture already.
    public var capturesWindow = false

    /// The same fixture captured as its whole window.
    public func capturesWindow(_ flag: Bool = true) -> Fixture {
        var copy = self
        copy.capturesWindow = flag
        return copy
    }

    /// Whether the harness takes the fixture's picture with SwiftUI's `ImageRenderer` instead of
    /// from the window: a window capture leaves out layers turned in 3D (`rotation3DEffect`
    /// about the x or y axis, perspective projections), and a `drawingGroup` draws them broken.
    /// Frames still come from the window. The renderer draws its own copy of the view, so such
    /// a fixture has no steps, and it resolves the default font differently (decision 0010), so
    /// it holds no text.
    public var rendersOffscreen = false

    /// The same fixture pictured by `ImageRenderer`.
    public func rendersOffscreen(_ flag: Bool = true) -> Fixture {
        var copy = self
        copy.rendersOffscreen = flag
        return copy
    }

    /// Whether the harness rasterises the fixture through SwiftUI's own renderer (`drawingGroup`)
    /// instead of the window's layer tree: layer filters (colour effects, blur, blend modes) are
    /// applied by the render server on screen and skipped by an offscreen capture, while the
    /// rasteriser draws them. AppKit-backed views do not draw in a rasterised fixture.
    public var rasterized = false

    /// The same fixture captured through SwiftUI's rasteriser.
    public func rasterized(_ flag: Bool = true) -> Fixture {
        var copy = self
        copy.rasterized = flag
        return copy
    }

    /// Whether the harness waits before the first picture, as it does after each step: for a view
    /// that UIKit is still fading something into (a resting search field's clear circle).
    public var settles = false

    /// The same fixture first captured once it has settled.
    public func settles(_ flag: Bool = true) -> Fixture {
        var copy = self
        copy.settles = flag
        return copy
    }

    /// The root view of a fresh instance.
    public var content: @MainActor @Sendable () -> AnyView {
        let instantiate = instantiate
        return { instantiate().view }
    }

    /// A layout fixture: a static view.
    public init<V: View>(_ name: String, size: CGSize = CGSize(width: 400, height: 300),
                         @ViewBuilder content: @escaping @MainActor @Sendable () -> V) {
        self.name = name
        self.size = size
        self.stepNames = []
        self.instantiate = { FixtureInstance(view: AnyView(content()), steps: []) }
    }

    /// A behaviour fixture: the view reads an observable `model`; each step mutates it, and the
    /// golden records frames and pixels after every step.
    public init<Model: AnyObject, V: View>(_ name: String, size: CGSize = CGSize(width: 400, height: 300),
                                           model: @escaping @MainActor @Sendable () -> Model,
                                           steps: [FixtureStep<Model>],
                                           @ViewBuilder content: @escaping @MainActor @Sendable (Model) -> V) {
        self.name = name
        self.size = size
        self.stepNames = steps.map(\.name)
        self.instantiate = {
            let model = model()
            return FixtureInstance(view: AnyView(_ModelView(model: model, content: content)),
                                   steps: steps.map { step in .init(name: step.name, run: { @MainActor in step.run(model) }) })
        }
    }
}

/// Reads the model inside a `body`, so observation re-renders the fixture after each step.
public struct _ModelView<Model: AnyObject, Content: View>: View {
    let model: Model
    let content: @MainActor @Sendable (Model) -> Content

    public var body: some View { content(model) }
}

public struct ProbeKey: PreferenceKey {
    public static let defaultValue: [String: CGRect] = [:]
    public static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

public let fixtureRootSpace = "fixtureRoot"

extension View {
    /// Records this view's frame (in the fixture root's coordinate space) under `id`.
    /// Identical on both sides, so the whole GeometryReader/preference chain is exercised by
    /// every fixture.
    public func probe(_ id: String) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: ProbeKey.self, value: [id: proxy.frame(in: .named(fixtureRootSpace))])
        })
    }
}

extension View {
    /// Puts the view in an active edit mode: iOS's `editMode` environment (macOS has none: the
    /// fixture is an iOS one, and the harness's macOS build only needs it to compile).
    public func fixtureEditModeActive() -> some View {
        #if os(iOS)
        environment(\.editMode, .constant(.active))
        #else
        self
        #endif
    }
}

extension View {
    /// Row and section spacing: iOS API on Apple's SwiftUI (the macOS harness only compiles the fixture).
    public func fixtureListSpacing(row: CGFloat, section: CGFloat) -> some View {
        #if os(iOS)
        listRowSpacing(row).listSectionSpacing(section)
        #else
        self
        #endif
    }

    /// `listSectionSpacing(.compact)` (iOS API).
    public func fixtureCompactSections() -> some View {
        #if os(iOS)
        listSectionSpacing(.compact)
        #else
        self
        #endif
    }

    /// `listSectionSpacing(_:)` alone (iOS API).
    public func fixtureSectionSpacing(_ spacing: CGFloat) -> some View {
        #if os(iOS)
        listSectionSpacing(spacing)
        #else
        self
        #endif
    }
}

// MARK: - Rich text (text/attributed)

/// The attributed strings of `text/attributed`, through Apple's dynamic members.
@MainActor
public func fixtureRichString() -> AttributedString {
    var hello = AttributedString("Hello ")
    var world = AttributedString("world")
    world.font = .title
    world.foregroundColor = .red
    var under = AttributedString(" under")
    under.underlineStyle = .single
    var up = AttributedString(" up")
    up.baselineOffset = 4
    var link = AttributedString(" link")
    link.link = URL(string: "https://example.com")
    hello += world
    hello += under
    hello += up
    hello += link
    return hello
}

@MainActor
public func fixtureIntentString() -> AttributedString {
    func intent(_ string: String, _ intent: InlinePresentationIntent) -> AttributedString {
        var result = AttributedString(string)
        result.inlinePresentationIntent = intent
        return result
    }
    return intent("Strong", .stronglyEmphasized) + intent(" emphasized", .emphasized) + intent(" code", .code) + intent(" struck", .strikethrough)
}

extension View {
    /// The page tab view style: iOS-only in Apple's SwiftUI (the macOS harness only compiles the fixture).
    public func fixturePageTabStyle() -> some View {
        #if os(iOS)
        tabViewStyle(.page)
        #else
        self
        #endif
    }
}

extension View {
    /// The wheel date picker style: iOS-only in Apple's SwiftUI (the macOS harness only compiles the fixture).
    public func fixtureWheelDateStyle() -> some View {
        #if os(iOS)
        datePickerStyle(.wheel)
        #else
        self
        #endif
    }
}

/// A `MultiDatePicker` (iOS API; the macOS harness only compiles the fixture).
@MainActor @ViewBuilder public func fixtureMultiDatePicker(_ title: String, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) -> some View {
    #if os(iOS)
    MultiDatePicker(title, selection: selection, in: bounds)
    #else
    EmptyView()
    #endif
}

extension View {
    /// `fullScreenCover` (iOS API; the macOS harness only compiles the fixture).
    public func fixtureFullScreenCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        self
        #endif
    }
}
