// FixtureKit (SwiftUIWeb side). The harness has a twin module with the same API built on Apple's
// SwiftUI, so fixture sources compile unchanged against both.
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

// MARK: - Running fixtures on SwiftUIWeb

@MainActor
private final class FrameCollector {
    var frames: [String: CGRect] = [:]
}

extension Fixture {
    /// The profile a fixture is compared under: its platform's, or that platform's previous
    /// baseline while its golden is still from it (decision 0028). Every host that renders a
    /// fixture against its golden uses this: FixtureRunner natively, the Gallery in the browser.
    public var baselineProfile: PlatformProfile {
        let previous = GoldenBaselines.previous.contains(name)
        return platform == .iOS ? (previous ? .iOS26 : .iOS) : (previous ? .macOS26 : .macOS)
    }
}

/// A fixture mounted in its own runtime. Lays out on demand and applies behaviour steps.
@MainActor
public final class FixtureRunner {
    public let fixture: Fixture
    public let runtime: Runtime
    private let instance: FixtureInstance
    private let collector = FrameCollector()

    public init(_ fixture: Fixture, textEngine: (any TextEngine)? = nil, assets: AssetCatalog = .empty) {
        self.fixture = fixture
        var environment = EnvironmentValues()
        // Match the Apple golden generator, independent of the host machine's locale.
        environment.locale = Locale(identifier: "en_US")
        environment.colorScheme = fixture.colorScheme
        // A fixture whose golden is still from the previous baseline runs against that baseline's
        // metrics (decision 0028; GoldenBaselines.swift is generated from the goldens' meta.json).
        environment.platformProfile = fixture.baselineProfile
        runtime = Runtime(environment: environment)
        if let textEngine { runtime.textEngine = textEngine }
        runtime.assetCatalog = assets
        instance = fixture.instantiate()
        let collector = collector
        runtime.mount(
            instance.view
                .frame(width: fixture.size.width, height: fixture.size.height)
                .fixtureRasterized(fixture.rasterized)
                .coordinateSpace(name: fixtureRootSpace)
                .onPreferenceChange(ProbeKey.self) { collector.frames = $0 })
    }

    /// Applies pending updates, lays out at the fixture size and returns the probe frames.
    /// Actions the layout queues (scroll geometry observers) apply in further frames, as a host
    /// would run them.
    public func layoutFrames() -> [String: CGRect] {
        runtime.layout(in: fixture.size)
        var frames = 0
        while runtime.scheduler.hasPendingWork, frames < 8 {
            frames += 1
            runtime.layout(in: fixture.size)
        }
        // A scroll gliding to a target under withAnimation moves frames: compare where it comes
        // to rest, as the harness records Apple's frames once the step has settled.
        var glides = 0
        while glides < 60, runtime.isGlidingToScrollTarget {
            _ = runtime.advanceScrollAnimations(elapsed: 0.5)
            glides += 1
            runtime.layout(in: fixture.size)
        }
        // The presented panels' frames (`window.<kind>`) join the probes when the fixture
        // captures its windows (the macOS harness records the presented windows the same way).
        var result = collector.frames
        if fixture.capturesWindow {
            for (name, frame) in runtime.probeFrames where name.hasPrefix("window.") { result[name] = frame }
        }
        return result
    }

    /// Runs step `index` (0-based) against the instance's model.
    public func apply(step index: Int) {
        instance.steps[index].run()
    }
}

extension Fixture {
    /// Mounts the fixture in a fresh runtime, lays it out at its size and returns the probe frames.
    @MainActor
    public func layoutFrames(textEngine: (any TextEngine)? = nil, assets: AssetCatalog = .empty) -> [String: CGRect] {
        FixtureRunner(self, textEngine: textEngine, assets: assets).layoutFrames()
    }
}

extension View {
    /// Puts the view in an active edit mode (the twin of the harness's, on this runtime's `editMode`).
    public func fixtureEditModeActive() -> some View {
        environment(\.editMode, .constant(.active))
    }
}

extension View {
    /// Row and section spacing (the twin of the harness's helper).
    public func fixtureListSpacing(row: CGFloat, section: CGFloat) -> some View {
        listRowSpacing(row).listSectionSpacing(section)
    }
    public func fixtureCompactSections() -> some View { listSectionSpacing(.compact) }
    public func fixtureSectionSpacing(_ spacing: CGFloat) -> some View { listSectionSpacing(spacing) }
}

// MARK: - Rich text (text/attributed)

/// The attributed strings of `text/attributed`, built with explicit keys (the twin in the
/// harness's FixtureKit uses Apple's dynamic members).
@MainActor
public func fixtureRichString() -> AttributedString {
    var hello = AttributedString("Hello ")
    var world = AttributedString("world")
    world[_SwiftUIFontAttribute.self] = .title
    world[_SwiftUIForegroundColorAttribute.self] = .red
    var under = AttributedString(" under")
    under[_SwiftUIUnderlineStyleAttribute.self] = .single
    var up = AttributedString(" up")
    up[_SwiftUIBaselineOffsetAttribute.self] = 4
    var link = AttributedString(" link")
    link[AttributeScopes.FoundationAttributes.LinkAttribute.self] = URL(string: "https://example.com")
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
        result[AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute.self] = intent
        return result
    }
    return intent("Strong", .stronglyEmphasized) + intent(" emphasized", .emphasized) + intent(" code", .code) + intent(" struck", .strikethrough)
}

extension View {
    /// The page tab view style (the twin of the harness's helper).
    public func fixturePageTabStyle() -> some View {
        tabViewStyle(.page)
    }
}

extension View {
    /// The wheel date picker style (the twin of the harness's helper).
    public func fixtureWheelDateStyle() -> some View {
        datePickerStyle(.wheel)
    }
}

/// A `MultiDatePicker` (the twin of the harness's helper).
@MainActor @ViewBuilder public func fixtureMultiDatePicker(_ title: String, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) -> some View {
    MultiDatePicker(title, selection: selection, in: bounds)
}

extension View {
    /// `fullScreenCover` (the twin of the harness's helper).
    public func fixtureFullScreenCover<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        fullScreenCover(isPresented: isPresented, content: content)
    }
}

extension View {
    /// Draws a rasterised fixture (`Fixture.rasterized`) through a `drawingGroup`, as the
    /// harness does: applied to the fixture's view at the fixture's size.
    @ViewBuilder public func fixtureRasterized(_ rasterizes: Bool) -> some View {
        if rasterizes { drawingGroup() } else { self }
    }
}
