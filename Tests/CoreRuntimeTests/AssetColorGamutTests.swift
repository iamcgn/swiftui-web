// Asset colours (`Color(_:bundle:)`): a resolved colour keeps a wide entry's extended sRGB
// components, and a set with an entry for each display gamut gives its display-P3 one on a
// Display P3 display (`Runtime.hostSupportsDisplayP3`, from `(color-gamut: p3)` in a page).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct AssetColorGamutTests {
    static let catalog = AssetCatalog(colors: [
        // A set whose Gamut is "sRGB and Display P3", with a dark entry for sRGB displays only.
        "Brand": [
            ColorVariant(colorSpace: "srgb", red: 0.2, green: 0.4, blue: 0.6, gamut: "sRGB"),
            ColorVariant(colorSpace: "display-p3", red: 0.3, green: 0.6, blue: 0.8, gamut: "display-P3"),
            ColorVariant(appearance: "dark", colorSpace: "srgb", red: 0.1, green: 0.1, blue: 0.1, gamut: "sRGB"),
        ],
        "Wide": [ColorVariant(colorSpace: "display-p3", red: 1, green: 0, blue: 0)],
        "Extended": [ColorVariant(colorSpace: "extended-srgb", red: 1.2, green: -0.1, blue: 0.5)],
    ])

    private func environment(p3: Bool, scheme: ColorScheme = .light) -> EnvironmentValues {
        var environment = EnvironmentValues()
        environment[AssetStoreKey.self] = _AssetStore(catalog: Self.catalog)
        environment._displaySupportsP3 = p3
        environment.colorScheme = scheme
        return environment
    }

    @Test func resolvedAssetColoursKeepExtendedComponents() {
        let wide: Color.Resolved = Color("Wide").resolve(in: environment(p3: false))
        let expected = Color.Resolved(colorSpace: .displayP3, red: 1, green: 0, blue: 0)
        #expect(abs(wide.red - expected.red) < 1e-5 && abs(wide.green - expected.green) < 1e-5 && abs(wide.blue - expected.blue) < 1e-5, "\(wide.red)")
        #expect(wide.red > 1 && wide.green < 0)
        let extended: Color.Resolved = Color("Extended").opacity(0.5).resolve(in: environment(p3: false))
        #expect(abs(extended.red - 1.2) < 1e-5 && abs(extended.green + 0.1) < 1e-5 && abs(extended.opacity - 0.5) < 1e-5)
        // What paints is still cut to sRGB's gamut.
        let painted = Color("Wide").resolve(in: environment(p3: false)) as RGBA
        #expect(painted == RGBA(red: 1, green: 0, blue: 0, alpha: 1))
    }

    @Test func theDisplaysGamutPicksTheEntry() {
        let srgb: Color.Resolved = Color("Brand").resolve(in: environment(p3: false))
        #expect(abs(srgb.red - 0.2) < 1e-5 && abs(srgb.blue - 0.6) < 1e-5)
        let p3: Color.Resolved = Color("Brand").resolve(in: environment(p3: true))
        let expected = Color.Resolved(colorSpace: .displayP3, red: 0.3, green: 0.6, blue: 0.8)
        #expect(abs(p3.red - expected.red) < 1e-5 && abs(p3.green - expected.green) < 1e-5)
        // The appearance comes first: the dark entry stands on a P3 display too.
        let dark: Color.Resolved = Color("Brand").resolve(in: environment(p3: true, scheme: .dark))
        #expect(abs(dark.red - 0.1) < 1e-5)
        // A set for any display gives its one entry on either.
        #expect(Self.catalog.color(named: "Wide", scheme: .light, displayP3: true) == Self.catalog.color(named: "Wide", scheme: .light))
    }

    /// The host's gamut reaches what paints (a test sets it as the canvas host does).
    @Test func theHostsGamutReachesPainting() {
        let r = Runtime()
        r.assetCatalog = Self.catalog
        r.mount(Color("Brand").frame(width: 10, height: 10))
        r.layout(in: CGSize(width: 40, height: 40))
        let before = r.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("fillRect") }
        #expect(before.count == 1 && before.first?.hasSuffix("#336699") == true, "\(before)")
        r.hostSupportsDisplayP3 = true
        r.layout(in: CGSize(width: 40, height: 40))
        let after = r.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("fillRect") }
        #expect(after.count == 1 && after.first?.hasSuffix("#259BD1") == true, "\(after)")
    }
}
#endif
