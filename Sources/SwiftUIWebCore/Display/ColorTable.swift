extension PlatformProfile {
    /// System colours in the light appearance, sampled from `paint/system-colors` goldens
    /// (macOS 26.2, 2026-09-02). Dark appearance arrives with `colorScheme`.
    package static let macOSLightColors: [Color.SystemColor: RGBA] = [
        .red: RGBA(r: 255, g: 56, b: 60),
        .orange: RGBA(r: 255, g: 141, b: 40),
        .yellow: RGBA(r: 255, g: 204, b: 0),
        .green: RGBA(r: 52, g: 199, b: 89),
        .mint: RGBA(r: 0, g: 200, b: 179),
        .teal: RGBA(r: 0, g: 195, b: 208),
        .cyan: RGBA(r: 0, g: 192, b: 232),
        .blue: RGBA(r: 0, g: 136, b: 255),
        .indigo: RGBA(r: 97, g: 85, b: 245),
        .purple: RGBA(r: 203, g: 48, b: 224),
        .pink: RGBA(r: 255, g: 45, b: 85),
        .brown: RGBA(r: 172, g: 127, b: 94),
        .white: RGBA(r: 255, g: 255, b: 255),
        .gray: RGBA(r: 142, g: 142, b: 147),
        .black: RGBA(r: 0, g: 0, b: 0),
        .clear: .clear,
        .primary: RGBA(r: 0, g: 0, b: 0, a: 0.85),      // labelColor (216/255)
        .secondary: RGBA(r: 0, g: 0, b: 0, a: 0.5),     // secondaryLabelColor (127/255)
        .accentColor: RGBA(r: 0, g: 122, b: 255),       // paint/accent: not the blue (0, 136, 255); the same in dark
        .link: RGBA(r: 0, g: 104, b: 218),              // link/basic: 0, 104, 218
        .controlInk: .black,
        .windowBackground: .white,                      // NSColor.windowBackgroundColor (macOS 26.2)
        .controlBackground: .white,
        .groupedBackground: .white,
        .groupedCard: .white,
        .knob: .white,
    ]

    /// System colours in the dark appearance, sampled from `dark/system-colors`, `dark/text` and
    /// `dark/controls` (macOS 26.2, 2026-09-04).
    package static let macOSDarkColors: [Color.SystemColor: RGBA] = [
        .red: RGBA(r: 255, g: 66, b: 69),
        .orange: RGBA(r: 255, g: 146, b: 48),
        .yellow: RGBA(r: 255, g: 214, b: 0),
        .green: RGBA(r: 48, g: 209, b: 88),
        .mint: RGBA(r: 0, g: 218, b: 195),
        .teal: RGBA(r: 0, g: 210, b: 224),
        .cyan: RGBA(r: 60, g: 211, b: 254),
        .blue: RGBA(r: 0, g: 145, b: 255),
        .indigo: RGBA(r: 109, g: 124, b: 255),
        .purple: RGBA(r: 219, g: 52, b: 242),
        .pink: RGBA(r: 255, g: 55, b: 95),
        .brown: RGBA(r: 183, g: 138, b: 102),
        .white: RGBA(r: 255, g: 255, b: 255),
        .gray: RGBA(r: 152, g: 152, b: 157),
        .black: RGBA(r: 0, g: 0, b: 0),
        .clear: .clear,
        .primary: RGBA(r: 255, g: 255, b: 255, a: 216.0 / 255),      // labelColor
        .secondary: RGBA(r: 255, g: 255, b: 255, a: 140.0 / 255),    // secondaryLabelColor
        .accentColor: RGBA(r: 0, g: 122, b: 255),                    // dark/accent: the light accent, not the dark blue (0, 145, 255)
        .link: RGBA(r: 65, g: 156, b: 255),
        .controlInk: .white,
        .windowBackground: RGBA(r: 30, g: 30, b: 30),
        .controlBackground: RGBA(r: 30, g: 30, b: 30),               // text field and list fills
        .groupedBackground: RGBA(r: 30, g: 30, b: 30),
        .groupedCard: RGBA(r: 30, g: 30, b: 30),
        .knob: RGBA(r: 255, g: 255, b: 255, a: 222.0 / 255),
    ]

    /// iOS system colours (Docs/elements/iOS.md), from `ios/color/system` and
    /// `ios/dark/system-colors` on an iPhone: the tints match macOS 26's except the dark grey,
    /// indigo and accent; labels are opaque black or white with (60, 60, 67) / (235, 235, 245)
    /// secondaries at 60 %; the grounds are the grouped grey with white cards in the light
    /// appearance and black windows, fields and lists with (28, 28, 30) cards in the dark one.
    package static let iOSLightColors: [Color.SystemColor: RGBA] = macOSLightColors.merging([
        .primary: .black,                                     // label: opaque black (ios/color/system, ios/toggle/basic)
        .secondary: RGBA(r: 60, g: 60, b: 67, a: 0.6),        // secondaryLabel
        .accentColor: RGBA(r: 0, g: 136, b: 255),             // ios/color/accent: the accent is the blue, in dark too (0, 145, 255)
        .groupedBackground: RGBA(r: 242, g: 242, b: 247),     // systemGroupedBackground (ios/nav/basic)
        .groupedCard: .white,
    ]) { $1 }

    package static let iOSDarkColors: [Color.SystemColor: RGBA] = macOSDarkColors.merging([
        .primary: .white,
        .secondary: RGBA(r: 235, g: 235, b: 245, a: 0.6),
        .gray: RGBA(r: 142, g: 142, b: 147),                  // ios/dark/system-colors
        .indigo: RGBA(r: 107, g: 93, b: 255),                 // iOS 26.0; 27.2 resolves macOS's (resolve below)
        .accentColor: RGBA(r: 0, g: 145, b: 255),
        .windowBackground: .black,
        .controlBackground: .black,
        .groupedBackground: .black,
        .groupedCard: RGBA(r: 28, g: 28, b: 30),
    ]) { $1 }

    package func resolve(_ system: Color.SystemColor, scheme: ColorScheme = .light) -> RGBA {
        // iOS 27.2's dark indigo is macOS's (109, 124, 255); 26.0 drew (107, 93, 255)
        // (ios/dark/system-colors).
        if isIOS, scheme == .dark, system == .indigo, !isPreviousBaseline { return Self.macOSDarkColors[.indigo] ?? .black }
        let table = isIOS ? (scheme == .dark ? Self.iOSDarkColors : Self.iOSLightColors)
                          : (scheme == .dark ? Self.macOSDarkColors : Self.macOSLightColors)
        return table[system] ?? .black
    }
}

extension EnvironmentValues {
    /// The control ink at `alpha`: black in the light appearance, white in the dark one.
    package func _ink(_ alpha: Double) -> RGBA {
        platformProfile.resolve(.controlInk, scheme: colorScheme).multiplyingAlpha(by: alpha)
    }

    /// The band of a selected row in a focused macOS list or table.
    package var _focusedSelectionFill: RGBA { _isDark ? PlatformMetrics.listFocusedSelectionFillDark : PlatformMetrics.listFocusedSelectionFill }
    /// The fill of text fields, lists and tables.
    package var _controlBackground: RGBA { platformProfile.resolve(.controlBackground, scheme: colorScheme) }
    /// The cards of an inset grouped list (iOS).
    package var _groupedCard: RGBA { platformProfile.resolve(.groupedCard, scheme: colorScheme) }
    package var _windowBackground: RGBA { platformProfile.resolve(.windowBackground, scheme: colorScheme) }
    package var _knob: RGBA { platformProfile.resolve(.knob, scheme: colorScheme) }
    package var _isDark: Bool { colorScheme == .dark }
}

extension Color {
    /// The colour's components in the given environment.
    package func resolve(in environment: EnvironmentValues) -> RGBA {
        let base: RGBA
        if _SelectionInk.isActive, let white = _SelectionInk.alpha(of: storage) {
            return RGBA(red: 1, green: 1, blue: 1, alpha: white * opacityMultiplier)
        }
        switch storage {
        case .system(.listIconTint):
            base = Color.accentColor.resolve(in: environment)
        case .system(.borderlessLabel):
            base = environment._ink((environment._isDark ? 140.0 : 128.0) / 255)   // button/kinds, dark/button-kinds
        case .rgba(let r, let g, let b, let a):
            base = RGBA(red: r, green: g, blue: b, alpha: a)
        case .extended(let r, let g, let b, let a):
            func unit(_ value: Double) -> Double { min(max(value, 0), 1) }
            base = RGBA(red: unit(r), green: unit(g), blue: unit(b), alpha: a)
        case .system(.accentColor) where environment._accentColor != nil:
            // `accentColor(_:)` on an enclosing view, resolved outside it (it may itself be
            // `.accentColor`).
            var outer = environment
            outer._accentColor = nil
            base = environment._accentColor!.resolve(in: outer)
        case .system(.accentColor):
            // The app's accent: its catalog's `AccentColor` set (Xcode's ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME)
            // when it has one, the platform's blue otherwise.
            base = environment.assetCatalog.color(named: "AccentColor", scheme: environment.colorScheme, idiom: environment.assetIdiom,
                                                  displayP3: environment._displaySupportsP3)
                ?? environment.platformProfile.resolve(.accentColor, scheme: environment.colorScheme)
        case .system(let system):
            base = environment.platformProfile.resolve(system, scheme: environment.colorScheme)
        case .named(let name):
            if let reference = environment.assetCatalog.colorReference(named: name, scheme: environment.colorScheme, idiom: environment.assetIdiom,
                                                                       displayP3: environment._displaySupportsP3),
               let system = Color.SystemColor(catalogReference: reference) {
                // A colour set that names a system colour is that colour, here and now (#1063).
                base = Color(storage: .system(system)).resolve(in: environment)
            } else {
                // A missing colour set draws nothing (an assumption, see Docs/elements/Image.md).
                base = environment.assetCatalog.color(named: name, scheme: environment.colorScheme, idiom: environment.assetIdiom,
                                                      displayP3: environment._displaySupportsP3) ?? .clear
            }
        case .dynamic(let light, let dark):
            base = environment.colorScheme == .dark ? dark : light
        case .mixed(let first, let second, let fraction, let perceptual):
            let a = first.resolve(in: environment), b = second.resolve(in: environment)
            let alpha = a.alpha + (b.alpha - a.alpha) * fraction
            if perceptual {
                base = _Oklab(a).mixed(with: _Oklab(b), t: fraction).rgba(alpha: alpha)
            } else {
                base = RGBA(red: a.red + (b.red - a.red) * fraction, green: a.green + (b.green - a.green) * fraction,
                            blue: a.blue + (b.blue - a.blue) * fraction, alpha: alpha)
            }
        }
        return base.multiplyingAlpha(by: opacityMultiplier)
    }
}

/// The inks inside a focused selected row of a macOS list or table (macOS 27.0.1, both
/// appearances): the label colours are white on the blue band, at 1, 0.7, 0.35, 0.2 and 0.1 from
/// primary to quinary, and so are list icons, links and borderless buttons; every colour set
/// explicitly stays, the accent and the tint too. On while such a row paints: rows share their
/// list's environment, and nothing painted is kept from one pass to the next.
package enum _SelectionInk {
    // Painting is main-actor only, but colours resolve in nonisolated code.
    nonisolated(unsafe) package private(set) static var isActive = false

    @MainActor package static func painting(_ active: Bool, _ body: () -> Void) {
        let outer = isActive
        isActive = active
        defer { isActive = outer }
        body()
    }

    package static func alpha(of storage: Color.Storage) -> Double? {
        switch storage {
        case .system(.primary), .system(.link), .system(.listIconTint), .system(.borderlessLabel): 1
        case .system(.secondary): 0.7
        case .dynamic(let light, _):
            // The label colour's lower levels (`HierarchicalShapeStyle.color`).
            (2...4).first { light == RGBA(r: 0, g: 0, b: 0, a: HierarchicalShapeStyle(level: $0).labelAlpha) }.map { [0.35, 0.2, 0.1][$0 - 2] }
        default: nil
        }
    }
}

/// The foreground style of the current environment (`Color.primary` unless overridden).
@frozen
public struct ForegroundStyle: ShapeStyle, Sendable {
    public init() {}
}

extension ShapeStyle where Self == ForegroundStyle {
    public static var foreground: ForegroundStyle { ForegroundStyle() }
}

extension EnvironmentValues {
    /// What a control fills with: the tint, else the app's own accent (`accentColor(_:)` or
    /// its catalog's `AccentColor`), else the platform's control accent. macOS 27 paints a
    /// checkbox, a radio button and a slider's fill (0, 120, 249), (6, 126, 255) in dark,
    /// beside an accent colour of (0, 122, 255) (paint/accent, dark/accent); iOS has one blue.
    package var _controlAccent: RGBA {
        if let tint = _tint { return _controlShaded(tint.resolve(in: self)) }
        let own = _accentColor != nil || assetCatalog.color(named: "AccentColor", scheme: colorScheme, idiom: assetIdiom) != nil
        let metrics = platformProfile.metrics
        if !own, let platform = colorScheme == .dark ? metrics.controlAccentColorDark : metrics.controlAccentColor { return platform }
        return Color.accentColor.resolve(in: self)
    }

    /// A tint as a macOS control fills with it: 2.4 % towards black, towards white in the
    /// dark appearance (paint/tint, dark/tint: red (255, 56, 60) fills (249, 55, 59), the
    /// dark (255, 66, 69) fills (255, 71, 74)). iOS fills with the tint itself.
    package func _controlShaded(_ color: RGBA) -> RGBA {
        let shade = platformProfile.metrics.controlTintShade
        guard shade > 0 else { return color }
        let toward: Double = colorScheme == .dark ? 1 : 0
        return RGBA(red: color.red + (toward - color.red) * shade, green: color.green + (toward - color.green) * shade,
                    blue: color.blue + (toward - color.blue) * shade, alpha: color.alpha)
    }

    /// What a button's label, a menu picker's value and the like are drawn in: the tint, else
    /// the accent colour.
    package var _tintOrAccent: Color { _tint ?? .accentColor }
}

/// The tint of the current environment (`tint(_:)`, the accent colour unless overridden).
@frozen
public struct TintShapeStyle: ShapeStyle, Sendable {
    public init() {}
}

extension ShapeStyle where Self == TintShapeStyle {
    public static var tint: TintShapeStyle { TintShapeStyle() }
}

extension ShapeStyle where Self == Color {
    public static var red: Color { .red }
    public static var orange: Color { .orange }
    public static var yellow: Color { .yellow }
    public static var green: Color { .green }
    public static var mint: Color { .mint }
    public static var teal: Color { .teal }
    public static var cyan: Color { .cyan }
    public static var blue: Color { .blue }
    public static var indigo: Color { .indigo }
    public static var purple: Color { .purple }
    public static var pink: Color { .pink }
    public static var brown: Color { .brown }
    public static var white: Color { .white }
    public static var gray: Color { .gray }
    public static var black: Color { .black }
    public static var clear: Color { .clear }
    public static var accentColor: Color { .accentColor }
}

extension ShapeStyle {
    /// Resolves the style to a flat colour. Gradients and materials arrive in Phase 2.
    package func resolveColor(in environment: EnvironmentValues) -> RGBA {
        if let color = _asColor {
            return color.resolve(in: environment)
        }
        if let erased = self as? AnyShapeStyle {
            return erased.base.resolveColor(in: environment)
        }
        if let modified = self as? any _ModifiedStyle {
            return modified._resolveBaseColor(in: environment).multiplyingAlpha(by: modified._alpha(in: environment))
        }
        if let material = self as? Material {
            return material.tint(in: environment)
        }
        if let gradient = self as? AnyGradient, let color = gradient.baseColor {
            return color.resolve(in: environment)
        }
        if let gradient = self as? Gradient, let color = gradient.stops.first?.color {
            return color.resolve(in: environment)
        }
        if self is BackgroundStyle {
            if let style = environment._backgroundStyle {
                // `backgroundStyle(.background)` and the like resolve outside the override.
                var outer = environment
                outer._backgroundStyle = nil
                return style.resolveColor(in: outer)
            }
            return Color(storage: .system(.windowBackground)).resolve(in: environment)
        }
        if self is Shader {
            return .clear   // a Metal shader can't run in a browser, so its fill draws nothing
        }
        if self is TintShapeStyle {
            return (environment._tint ?? .accentColor).resolve(in: environment)
        }
        if let level = self as? HierarchicalShapeStyle, level.level > 0 {
            return level.color(foreground: environment.foregroundColor, isIOS: environment.platformProfile.isIOS).resolve(in: environment)
        }
        if let custom = _resolvedCustomStyle(in: environment) {
            return custom.resolveColor(in: environment)
        }
        return (environment.foregroundColor ?? .primary).resolve(in: environment)
    }
}
