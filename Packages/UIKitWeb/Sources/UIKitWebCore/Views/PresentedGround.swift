// What a presented view's background colours become on iOS 27 (Docs/elements/UIKit/Presentation.md).
// A sheet at a detent and a popover are glass, and the system background colours are steps on
// it; in the dark a full-height sheet takes the elevated system backgrounds. Colours an app
// makes itself, `systemGray6` and the accent colours stay as they are.

/// The ground a presentation gives the view it presents, and every view inside that view.
enum PresentedGround {
    /// A full-height page sheet: opaque, one level up in the dark.
    case elevated
    /// A sheet at the medium or a custom detent.
    case sheet
    case popover

    /// The glass under the presented view, as it reads over iOS's own dimmed white or black
    /// screen: drawn opaque, so what lies behind doesn't tint it (it does on iOS: a dark popover
    /// over white reads 152, not 63).
    func rgba(for style: UIUserInterfaceStyle) -> RGBA {
        switch (self, style) {
        case (_, .dark): RGBA(r: 32, g: 32, b: 32)
        case (.sheet, _): RGBA(r: 229, g: 229, b: 229)
        default: RGBA(r: 252, g: 252, b: 252)
        }
    }

    /// The hairline around the glass in the light: iOS darkens the pixel outside it by 27 to 37 %
    /// at the sides and by about 10 % at the top and bottom; one value all round (fitted).
    static let edge = RGBA(r: 0, g: 0, b: 0, a: 0.2)

    /// The three levels of the system's plain and grouped backgrounds, which read alike here.
    enum Level {
        case primary, secondary, tertiary

        @MainActor init?(_ color: UIColor) {
            if color === UIColor.systemBackground || color === UIColor.systemGroupedBackground { self = .primary }
            else if color === UIColor.secondarySystemBackground || color === UIColor.secondarySystemGroupedBackground { self = .secondary }
            else if color === UIColor.tertiarySystemBackground || color === UIColor.tertiarySystemGroupedBackground { self = .tertiary }
            else { return nil }
        }
    }

    /// The colour a system background of `level` paints here, nil for its usual one. On glass in
    /// the dark every level is a lighter step (32 to 63, 47 and 63; 63 to 94, 78 and 94 inside a
    /// primary one); in the light the primary is white and the others darken it to 240 and 245.
    func background(_ level: Level, style: UIUserInterfaceStyle) -> RGBA? {
        let white = RGBA(r: 255, g: 255, b: 255), black = RGBA(r: 0, g: 0, b: 0)
        if self == .elevated {
            guard style == .dark else { return nil }
            switch level {
            case .primary: return RGBA(r: 28, g: 28, b: 30)
            case .secondary: return RGBA(r: 44, g: 44, b: 46)
            case .tertiary: return RGBA(r: 58, g: 58, b: 60)
            }
        }
        if style == .dark { return white.multiplyingAlpha(by: level == .secondary ? 0.07 : 0.14) }
        switch level {
        case .primary: return white
        case .secondary: return black.multiplyingAlpha(by: 0.059)
        case .tertiary: return black.multiplyingAlpha(by: 0.039)
        }
    }
}

extension UIView {
    /// The ground of the presentation this view is in, nil outside one.
    var enclosingGround: PresentedGround? {
        var view: UIView? = self
        while let current = view {
            if let ground = current.presentedGround { return ground }
            view = current.superview
        }
        return nil
    }
}

extension CALayer {
    /// The background to paint: `color` unless the view's own background is a system one that
    /// its presentation changes, or a dynamic colour with an elevated value in an elevated view;
    /// the presented view itself also paints the glass under it.
    func groundedBackground(_ color: RGBA?, style: UIUserInterfaceStyle) -> RGBA? {
        guard let view else { return color }
        var shown = color
        if let own = view.backgroundColor, let level = PresentedGround.Level(own), color == own.rgba(for: style), let ground = view.enclosingGround {
            shown = ground.background(level, style: style) ?? color
        } else if style == .dark, let own = view.backgroundColor, let elevated = own.elevatedDark, color == own.rgba(for: style),
                  view.traitCollection.userInterfaceLevel == .elevated {
            // Any other dynamic colour with an elevated value paints it where the view is elevated.
            shown = elevated
        }
        guard let ground = view.presentedGround, ground != .elevated else { return shown }
        let glass = ground.rgba(for: style)
        guard let shown else { return glass }
        let a = shown.alpha
        return RGBA(red: shown.red * a + glass.red * (1 - a), green: shown.green * a + glass.green * (1 - a), blue: shown.blue * a + glass.blue * (1 - a), alpha: 1)
    }
}
