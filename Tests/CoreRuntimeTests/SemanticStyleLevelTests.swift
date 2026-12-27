// The semantic shape styles' levels (`paint/semantic-styles`, Docs/elements/Paint.md): colours of
// their own on a Mac rather than shares of the style's alpha.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct SemanticStyleLevelTests {
    /// The style's colour as "r g b a" (components of 255, the alpha in hundredths).
    private func color<S: ShapeStyle>(_ style: S, dark: Bool = false) -> String {
        var environment = EnvironmentValues()
        environment.colorScheme = dark ? .dark : .light
        let c = style.resolveColor(in: environment)
        return "\(Int((c.red * 255).rounded())) \(Int((c.green * 255).rounded())) \(Int((c.blue * 255).rounded())) \(Int((c.alpha * 100).rounded()))"
    }

    @Test func theForegroundsLevelsAreTheLabelColours() {
        #expect(color(.foreground.secondary) == "0 0 0 50" && color(.foreground.tertiary) == "0 0 0 26")
        #expect(color(.foreground.quaternary) == "0 0 0 10" && color(.foreground.quinary) == "0 0 0 5")
        #expect(color(.foreground.tertiary, dark: true) == "255 255 255 25")
    }

    @Test func fillSeparatorPlaceholderAndGroundsHaveTheirOwnLevels() {
        #expect(color(.fill) == "0 0 0 10" && color(.fill.secondary) == "0 0 0 8" && color(.fill.tertiary) == "0 0 0 5" && color(.fill.quaternary) == "0 0 0 3")
        #expect(color(.separator.secondary) == "0 0 0 50")
        #expect(color(.placeholder) == "0 0 0 50" && color(.placeholder.secondary) == "0 0 0 50")
        #expect(color(.background.secondary) == "248 248 248 100" && color(.background.tertiary) == "255 255 255 100")
        #expect(color(.background.secondary, dark: true) == "36 36 36 100" && color(.background.tertiary, dark: true) == "42 42 42 100")
        #expect(color(.windowBackground.secondary, dark: true) == color(.windowBackground, dark: true))
        // Measured in `paint/style-levels`: the levels past those.
        #expect(color(.background.quaternary) == "248 248 248 100" && color(.background.quinary) == "248 248 248 100")
        #expect(color(.background.quaternary, dark: true) == "48 48 48 100" && color(.background.quinary, dark: true) == "48 48 48 100")
        #expect(color(.fill.quinary) == "0 0 0 1" && color(.placeholder.tertiary) == "0 0 0 26" && color(.placeholder.tertiary, dark: true) == "255 255 255 25")
    }

    @Test func aTintsLevelsAreSharesOfItsAlpha() {
        #expect(color(.tint) == "0 122 255 100" && color(.tint.secondary) == "0 122 255 50" && color(.tint.quaternary) == "0 122 255 18")
        #expect(color(.tint.opacity(0.5)) == "0 122 255 50" && color(Color.red.secondary).hasSuffix(" 50"))
        // A level on a level is a further share, and an opacity keeps the level.
        #expect(color(.fill.secondary.opacity(0.5)) == "0 0 0 4" && color(.tint.secondary.secondary) == "0 122 255 25")
    }
}
#endif
