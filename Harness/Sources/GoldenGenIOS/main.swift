// GoldenGenIOS: renders the iOS fixtures (`ios/…`) with Apple's SwiftUI in a UIKit window and
// writes their goldens under Fixtures/Goldens/ios. Two hosts run it: an iPhone simulator
// (scripts/gen-goldens-sim.sh ios, decision 0015: the real iPhone idiom and looks) and Mac
// Catalyst (scripts/gen-goldens-ios.sh, decision 0013: the Command Line Tools' SDK carries the
// Catalyst UIKit and SwiftUI under System/iOSSupport; the idiom is iPad). UIKit only runs inside
// an app bundle with a bundle identifier, through UIApplicationMain: the scripts build the bundle
// and run it; meta.json's `host` says which produced a golden.
#if os(iOS)
import UIKit
import SwiftUI
import FixtureKit
import Fixtures
import GoldenKit

/// Hosts a view in a UIKit window sized so the hosting view is exactly the fixture size (the
/// window's own title bar is outside it); the safe area is off so content fills the view.
@MainActor
final class UIKitHost: GoldenHost {
    private let collector = FrameCollector()
    private let controller: UIHostingController<AnyView>
    private let window: UIWindow
    private let size: CGSize
    /// Whether the capture is the whole window (sheets, alerts and dialogs presented over the view).
    private let capturesWindow: Bool

    init(_ view: AnyView, size: CGSize, colorScheme: ColorScheme, capturesWindow: Bool) {
        self.size = size
        self.capturesWindow = capturesWindow
        controller = UIHostingController(rootView: Self.root(view, collector: collector, colorScheme: colorScheme))
        controller.safeAreaRegions = []
        controller.view.backgroundColor = .clear
        // iOS 27 insists on the scene lifecycle for an app linked against its SDK: windows
        // belong to the connected scene (SceneDelegate); Catalyst's older linkage has none.
        if let scene = SceneDelegate.scene {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        // A window under 415 pt tall would get the compact vertical size class (a landscape
        // phone), which drops large titles and shortens bars; fixtures are portrait screens.
        window.traitOverrides.verticalSizeClass = .regular
        window.backgroundColor = .clear
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        // The window's content may be smaller than its frame (title bar): grow it by the difference.
        let actual = controller.view.bounds.size
        if actual != size {
            window.frame = CGRect(origin: .zero, size: CGSize(width: size.width + (size.width - actual.width), height: size.height + (size.height - actual.height)))
            controller.view.layoutIfNeeded()
        }
    }

    func frames() -> [String: CGRect] {
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return collector.frames
    }

    /// A navigation push or pop animates for 0.35 s in UIKit and a sheet's presentation about
    /// 0.5 s plus its settling; the capture waits them out.
    func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(2.0))
    }

    func png(scale: Int) throws -> (data: Data, width: Int, height: Int) {
        let root: UIView = capturesWindow ? window : controller.view
        let bounds = root.bounds
        guard bounds.size == size else {
            throw NSError(domain: "GoldenGenIOS", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(capturesWindow ? "window" : "hosting view") is \(bounds.size), fixture is \(size)"])
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = CGFloat(scale)
        format.opaque = false
        // 8-bit sRGB, as the goldens have always been. Left automatic, the iOS 27.2 simulator
        // renders 16-bit Display P3, and `pngData()` then writes the premultiplied values as if
        // they were straight: every translucent pixel comes out darkened by its own alpha.
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: bounds.size, format: format)
        var drawn = false
        let image = renderer.image { _ in drawn = root.drawHierarchy(in: bounds, afterScreenUpdates: true) }
        guard drawn, let png = image.pngData() else { throw NSError(domain: "GoldenGenIOS", code: 2, userInfo: [NSLocalizedDescriptionKey: "drawHierarchy failed"]) }
        return (png, Int(bounds.width) * scale, Int(bounds.height) * scale)
    }
}

/// UIKit's content size categories by the short names the fixtures use.
let contentSizeCategories: [String: UIContentSizeCategory] = [
    "XS": .extraSmall, "S": .small, "M": .medium, "L": .large, "XL": .extraLarge, "XXL": .extraExtraLarge, "XXXL": .extraExtraExtraLarge,
    "AXM": .accessibilityMedium, "AXL": .accessibilityLarge, "AXXL": .accessibilityExtraLarge, "AXXXL": .accessibilityExtraExtraLarge, "AXXXXL": .accessibilityExtraExtraExtraLarge,
]

/// The UIKit font behind a fixture font, for metrics layout cannot reveal.
func uiFont(_ font: FixtureFont) -> UIFont {
    let weights: [String: UIFont.Weight] = ["ultraLight": .ultraLight, "thin": .thin, "light": .light, "regular": .regular, "medium": .medium,
                                            "semibold": .semibold, "bold": .bold, "heavy": .heavy, "black": .black]
    let designs: [String: UIFontDescriptor.SystemDesign] = ["rounded": .rounded, "serif": .serif, "monospaced": .monospaced]
    let styles: [String: UIFont.TextStyle] = ["largeTitle": .largeTitle, "title": .title1, "title2": .title2, "title3": .title3, "headline": .headline,
                                              "subheadline": .subheadline, "body": .body, "callout": .callout, "footnote": .footnote,
                                              "caption": .caption1, "caption2": .caption2]
    var result: UIFont
    var design: String?
    switch font {
    case .system(let size, let weight, let d, _):
        result = UIFont.systemFont(ofSize: size, weight: weights[weight]!)
        design = d
    case .style(let name, let weight, let d, _, let category):
        // A Dynamic Type category: the preferred font at that content size (sw-dynamic-type).
        let traits = category.map { UITraitCollection(preferredContentSizeCategory: contentSizeCategories[$0]!) }
        result = UIFont.preferredFont(forTextStyle: styles[name]!, compatibleWith: traits)
        if let weight { result = UIFont.systemFont(ofSize: result.pointSize, weight: weights[weight]!) }
        design = d
    case .custom(let name, let size, _, _):
        FixtureAssets.registerFonts()
        result = UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size)
    case .systemTabular(let size, let weight):
        result = UIFont.monospacedDigitSystemFont(ofSize: size, weight: weights[weight]!)
    }
    if let design, let systemDesign = designs[design], let descriptor = result.fontDescriptor.withDesign(systemDesign) {
        result = UIFont(descriptor: descriptor, size: result.pointSize)
    }
    return result
}

/// Runs the generator (once a scene is connected on iOS 27, at launch under Catalyst).
@MainActor
func runGenerator() {
    #if targetEnvironment(macCatalyst)
    let host = "macCatalyst"
    #else
    let host = "iPhoneSimulator \(UIDevice.current.systemVersion) \(UIDevice.current.name)"
    #endif
    // The fixtures' bundled fonts (`Font.custom`) must be registered before anything renders.
    FixtureAssets.registerFonts()

    let platform = GoldenPlatform(profile: "iOS", host: host, subdirectory: "ios", fixturePlatform: .iOS,
                                  makeHost: { UIKitHost($0, size: $1, colorScheme: $2, capturesWindow: $3) },
                                  fontMetrics: { fixtureFont in
                                      let font = uiFont(fixtureFont)
                                      let ct = CTFontCreateWithFontDescriptor(font.fontDescriptor as CTFontDescriptor, font.pointSize, nil)
                                      return ["capHeight": Double(font.capHeight), "xHeight": Double(font.xHeight),
                                              "underlinePosition": Double(CTFontGetUnderlinePosition(ct)), "underlineThickness": Double(CTFontGetUnderlineThickness(ct))]
                                  })
    let options = GoldenOptions(arguments: CommandLine.arguments)
    DispatchQueue.main.async {
        exit(Generator.run(options, platform: platform) == 0 ? 0 : 1)
    }
}

final class Delegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Without a scene manifest (Catalyst) the generator starts here; with one, when the
        // scene connects.
        if Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") == nil { runGenerator() }
        return true
    }
}

/// The one window scene of the simulator app (gen-goldens-sim.sh's Info.plist names this class).
@objc(SceneDelegate)
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    @MainActor static var scene: UIWindowScene?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        Self.scene = windowScene
        runGenerator()
    }
}

_ = UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self))
#else
print("GoldenGenIOS renders the iOS goldens on Mac Catalyst: run scripts/gen-goldens-ios.sh")
#endif
