#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A color or pattern to use when rendering a shape.
public protocol ShapeStyle: Sendable {
    /// The type of shape style this will resolve to: an app's style returns another style from
    /// `resolve(in:)`; the system styles are primitive and resolve to `Never`.
    associatedtype Resolved: ShapeStyle = Never
    /// Evaluate to a resolved shape style given the current environment.
    func resolve(in environment: EnvironmentValues) -> Resolved
}

extension ShapeStyle where Resolved == Never {
    /// A primitive style paints itself and never resolves to another.
    public func resolve(in environment: EnvironmentValues) -> Never {
        fatalError("\(Self.self) is a primitive shape style")
    }
}

extension Never: ShapeStyle {
    public typealias Resolved = Never
}

extension ShapeStyle {
    /// The style an app's style resolves to in `environment`, followed through further app
    /// styles; nil for a primitive style.
    package func _resolvedCustomStyle(in environment: EnvironmentValues) -> (any ShapeStyle)? {
        guard Resolved.self != Never.self, !(self is Color) else { return nil }
        let resolved = resolve(in: environment)
        return resolved._resolvedCustomStyle(in: environment) ?? resolved
    }
}

extension Color: ShapeStyle {}

package struct ForegroundStyleKey: EnvironmentKey {
    package static let defaultValue: Color? = nil
}

/// A foreground style that draws with a blend mode or a shadow: shapes painted in the
/// foreground style draw through it; text and images take its colour.
package struct ForegroundEffectStyleKey: EnvironmentKey {
    package static let defaultValue: (any _GradientStyle)? = nil
}

package struct ForegroundGradientKey: EnvironmentKey {
    package static let defaultValue: (any _GradientStyle)? = nil
}

extension EnvironmentValues {
    /// The foreground colour set by `foregroundStyle`/`foregroundColor`, if any.
    package var foregroundColor: Color? {
        get { self[ForegroundStyleKey.self] }
        set { self[ForegroundStyleKey.self] = newValue }
    }

    package var _foregroundEffectStyle: (any _GradientStyle)? {
        get { self[ForegroundEffectStyleKey.self] }
        set { self[ForegroundEffectStyleKey.self] = newValue }
    }

    /// A gradient set by `foregroundStyle`: text draws with it (Docs/elements/Gradient.md); a
    /// colour set afterwards clears it.
    package var foregroundGradient: (any _GradientStyle)? {
        get { self[ForegroundGradientKey.self] }
        set { self[ForegroundGradientKey.self] = newValue }
    }
}

/// A shape style that takes its levels from the current foreground style: `.primary` keeps it,
/// the lower levels fade it (approximate: 50 %, 35 %, 25 % and 18 % of its opacity).
public struct HierarchicalShapeStyle: ShapeStyle, Hashable, Sendable {
    package let level: Int
    package init(level: Int) { self.level = level }

    public static let primary = HierarchicalShapeStyle(level: 0)
    public static let secondary = HierarchicalShapeStyle(level: 1)
    public static let tertiary = HierarchicalShapeStyle(level: 2)
    public static let quaternary = HierarchicalShapeStyle(level: 3)
    public static let quinary = HierarchicalShapeStyle(level: 4)

    /// What a level leaves of an inherited colour (measured on macOS 27.0.1,
    /// `gradient/hierarchy`: red and blue at 128, 64, 46 and 46 of 255), as of a gradient.
    package var opacity: Double { [1, 0.5, 0.25, 0.18, 0.18][min(level, 4)] }
    /// The label colours' alphas on macOS with no colour inherited (`gradient/hierarchy`:
    /// black at 216, 127, 66, 25 and 12 of 255).
    package var labelAlpha: Double { [0.85, 0.5, 0.26, 0.1, 0.05][min(level, 4)] }

    /// The colour a level below the first resolves to when no foreground colour is set: the
    /// secondary label, then the label colour at the level's alpha. On macOS that is black at
    /// `labelAlpha`, and in the dark appearance white at 0.25, 0.1 and 0.05
    /// (`gradient/hierarchy-dark`: 63, 25 and 12 of 255). On an iPhone the label is
    /// (60, 60, 67), or (235, 235, 245) in the dark, at 0.3, then 0.18 and 0.09, or 0.16 and
    /// 0.08 in the dark (`ios/drawing/hierarchy`, `ios/dark/hierarchy`, iOS 27.2).
    package func color(foreground: Color?, isIOS: Bool) -> Color {
        if let foreground { return foreground.opacity(opacity) }
        if level == 1 { return Color.secondary }
        let index = min(level, 4) - 2
        if isIOS {
            return Color(storage: .dynamic(light: RGBA(r: 60, g: 60, b: 67, a: [0.3, 0.18, 0.09][index]),
                                           dark: RGBA(r: 235, g: 235, b: 245, a: [0.3, 0.16, 0.08][index])))
        }
        return Color(storage: .dynamic(light: RGBA(r: 0, g: 0, b: 0, a: labelAlpha),
                                       dark: RGBA(r: 255, g: 255, b: 255, a: [0.25, 0.1, 0.05][index])))
    }
}

/// A background material: the content beneath, blurred, under a tint of the appearance's
/// ground (`ultraThin` … `ultraThick`, and `bar`, the material of a toolbar). The substrate
/// blurs what the view is over (`backdropBlur`); the tint is white in the light appearance and
/// near-black in the dark one, at an alpha that grows with the thickness (iOS 17 measured
/// over black and white: ultra-thin 0.55 / thin 0.7 / regular 0.82 / thick 0.9 / ultra-thick
/// 0.96; the bar is the regular material).
public struct Material: ShapeStyle, Hashable, Sendable {
    package enum Thickness: Hashable, Sendable { case ultraThin, thin, regular, thick, ultraThick, bar }
    package let thickness: Thickness
    package init(thickness: Thickness) { self.thickness = thickness }

    public static let ultraThinMaterial = Material(thickness: .ultraThin)
    public static let thinMaterial = Material(thickness: .thin)
    public static let regularMaterial = Material(thickness: .regular)
    public static let thickMaterial = Material(thickness: .thick)
    public static let ultraThickMaterial = Material(thickness: .ultraThick)
    public static let bar = Material(thickness: .bar)
    // Apple's own spellings on the type (`Material.regular`).
    public static let ultraThin = Material(thickness: .ultraThin)
    public static let thin = Material(thickness: .thin)
    public static let regular = Material(thickness: .regular)
    public static let thick = Material(thickness: .thick)
    public static let ultraThick = Material(thickness: .ultraThick)

    package var tintAlpha: Double {
        switch thickness {
        case .ultraThin: return 0.55
        case .thin: return 0.7
        case .regular, .bar: return 0.82
        case .thick: return 0.9
        case .ultraThick: return 0.96
        }
    }
    package var blurRadius: CGFloat {
        switch thickness {
        case .ultraThin: return 12
        case .thin: return 16
        case .regular, .bar: return 20
        case .thick: return 24
        case .ultraThick: return 28
        }
    }

    /// The tint over the blur, for the appearance.
    package func tint(in environment: EnvironmentValues) -> RGBA {
        environment.colorScheme == .dark ? RGBA(red: 0.12, green: 0.12, blue: 0.12, alpha: tintAlpha) : RGBA(red: 1, green: 1, blue: 1, alpha: tintAlpha)
    }

    /// Paints the material under `path`: the backdrop blurred within it, then the tint.
    @MainActor
    package func _fill(_ path: Path, in bounds: CGRect, environment: EnvironmentValues, into list: inout DisplayList) {
        list.append(.backdropBlur(path, bounds: bounds, radius: blurRadius))
        list.append(.fillPath(path, tint(in: environment), eoFill: false))
    }
}

extension ShapeStyle where Self == Material {
    public static var ultraThinMaterial: Material { .ultraThinMaterial }
    public static var thinMaterial: Material { .thinMaterial }
    public static var regularMaterial: Material { .regularMaterial }
    public static var thickMaterial: Material { .thickMaterial }
    public static var ultraThickMaterial: Material { .ultraThickMaterial }
    public static var bar: Material { .bar }
}

extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .primary }
    public static var secondary: HierarchicalShapeStyle { .secondary }
    public static var tertiary: HierarchicalShapeStyle { .tertiary }
    public static var quaternary: HierarchicalShapeStyle { .quaternary }
    public static var quinary: HierarchicalShapeStyle { .quinary }
}

extension View {
    /// Sets a view's foreground elements to use a given style: a colour or a gradient replaces
    /// the inherited style; a hierarchical style keeps it (`.primary`) or fades it; other styles
    /// (`.foreground`) leave it.
    nonisolated public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\.self) { environment in
            if !environment._foregroundPalette.isEmpty { environment._foregroundPalette = [] }
            // A style with a blend mode or a shadow keeps them for the shapes drawn in the
            // foreground style (measured, `paint/style-blends`).
            let effect: (any _GradientStyle)? = style is any _BlendedStyle || style is any _ShadowedStyle ? MainActor.assumeIsolated { style as? any _GradientStyle } : nil
            if effect != nil || environment._foregroundEffectStyle != nil { environment._foregroundEffectStyle = effect }
            if let color = style._asColor {
                environment.foregroundColor = color
                environment.foregroundGradient = nil
            } else if let level = style as? HierarchicalShapeStyle {
                if level.level > 0 {
                    // Fading a gradient is not supported: the level applies to the colour.
                    environment.foregroundColor = level.color(foreground: environment.foregroundColor, isIOS: environment.platformProfile.isIOS)
                    environment.foregroundGradient = nil
                }
            } else {
                // Gradient conformances are main-actor isolated; the cast must run there.
                let gradient: (any _GradientStyle)? = MainActor.assumeIsolated { style as? any _GradientStyle }
                if let gradient { environment.foregroundGradient = gradient }
            }
        }
    }

    /// Sets the color of the foreground elements displayed by this view.
    nonisolated public func foregroundColor(_ color: Color?) -> some View {
        transformEnvironment(\.self) { environment in
            if !environment._foregroundPalette.isEmpty { environment._foregroundPalette = [] }
            if environment._foregroundEffectStyle != nil { environment._foregroundEffectStyle = nil }
            environment.foregroundColor = color
            environment.foregroundGradient = nil
        }
    }
}

/// A gradient style held by a `Text` (a class so the text's modifiers stay `Equatable`).
package final class _GradientBox: Equatable, @unchecked Sendable {
    package let style: any _GradientStyle
    package init(_ style: any _GradientStyle) { self.style = style }
    package static func == (lhs: _GradientBox, rhs: _GradientBox) -> Bool { lhs === rhs }
}

/// The background style: the window's ground (white in the light appearance, black in the
/// dark one on iOS), as `.fill(.background)` paints it.
public struct BackgroundStyle: ShapeStyle, Hashable, Sendable {
    public init() {}
}

extension ShapeStyle where Self == BackgroundStyle {
    /// The current background style.
    nonisolated public static var background: BackgroundStyle { BackgroundStyle() }
}

package struct BackgroundStyleKey: EnvironmentKey {
    package static let defaultValue: AnyShapeStyle? = nil
}

extension EnvironmentValues {
    /// The style `.background` resolves to below a `backgroundStyle(_:)` (the window's ground
    /// when unset).
    package var _backgroundStyle: AnyShapeStyle? {
        get { self[BackgroundStyleKey.self] }
        set { self[BackgroundStyleKey.self] = newValue }
    }

    /// The style `.background` resolves to in this environment, as `backgroundStyle(_:)` set it;
    /// nil for the window's ground.
    public var backgroundStyle: AnyShapeStyle? {
        get { _backgroundStyle }
        set { _backgroundStyle = newValue }
    }
}

extension View {
    /// Sets the specified style to render backgrounds within the view: `.background` in it
    /// resolves to the style.
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        environment(\._backgroundStyle, AnyShapeStyle(style))
    }
}

/// An overlay fill style for filling shapes: the system fill, a translucent grey (iOS
/// `systemFill`: (120, 120, 128) at 20 % in the light appearance, 36 % in the dark one).
public struct FillShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if environment.platformProfile.isIOS {
            return RGBA(r: 120, g: 120, b: 128, a: environment._isDark ? 0.36 : 0.2)
        }
        return environment._ink(0.1)
    }
}

extension ShapeStyle where Self == FillShapeStyle {
    /// An overlay fill style for filling shapes.
    nonisolated public static var fill: FillShapeStyle { FillShapeStyle() }
}

/// A style appropriate for foreground separator or border lines (iOS `separator`: (60, 60, 67)
/// at 29 % in the light appearance, (84, 84, 88) at 60 % in the dark one).
public struct SeparatorShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if environment.platformProfile.isIOS {
            return environment._isDark ? RGBA(r: 84, g: 84, b: 88, a: 0.6) : RGBA(r: 60, g: 60, b: 67, a: 0.29)
        }
        return environment._ink(0.1)
    }
}

extension ShapeStyle where Self == SeparatorShapeStyle {
    /// A style appropriate for foreground separator or border lines.
    nonisolated public static var separator: SeparatorShapeStyle { SeparatorShapeStyle() }
}

/// A style appropriate for links: the link colour `Link` draws with.
public struct LinkShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        // An iPhone's link style is UIKit's link colour (iOS 27.2, `ios/drawing/semantic-styles`:
        // (0, 122, 255), and (9, 132, 255) in the dark), not the accent a `Link` is drawn in.
        if environment.platformProfile.isIOS {
            return environment._isDark ? RGBA(r: 9, g: 132, b: 255) : RGBA(r: 0, g: 122, b: 255)
        }
        return environment.platformProfile.resolve(.link, scheme: environment.colorScheme)
    }
}

extension ShapeStyle where Self == LinkShapeStyle {
    /// A style appropriate for links.
    nonisolated public static var link: LinkShapeStyle { LinkShapeStyle() }
}

/// A style appropriate for placeholder text: the secondary label colour, on a Mac and on an
/// iPhone (iOS 27.2, `ios/drawing/semantic-styles`: 138, 138, 142 over white and 141, 141, 147
/// over black, not UIKit's `placeholderText` at 30 %).
public struct PlaceholderTextShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        // Measured (paint/semantic-styles): the secondary label colour, 128 over white and
        // 140 over black.
        return Color.secondary.resolve(in: environment)
    }
}

extension ShapeStyle where Self == PlaceholderTextShapeStyle {
    /// A style appropriate for placeholder text.
    nonisolated public static var placeholder: PlaceholderTextShapeStyle { PlaceholderTextShapeStyle() }
}

/// A style that marks a selection. An iPhone fills it with the environment's accent colour (its
/// tint); the page has no key-window or focus states to dim it by, so it does the same.
public struct SelectionShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        TintShapeStyle().resolveColor(in: environment)
    }
}

extension ShapeStyle where Self == SelectionShapeStyle {
    /// A style used to visually indicate selection following platform conventions.
    nonisolated public static var selection: SelectionShapeStyle { SelectionShapeStyle() }
}

/// A style that matches the window's background: the window's ground, whatever
/// `backgroundStyle(_:)` says (white or black on iOS; macOS's window colour on a Mac).
public struct WindowBackgroundShapeStyle: ShapeStyle, _ModifiedStyle {
    public init() {}
    /// A primitive style: it paints itself.
    public typealias Resolved = Never
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { environment._windowBackground }
}

extension ShapeStyle where Self == WindowBackgroundShapeStyle {
    /// A style appropriate for elements that match the background of their containing window.
    nonisolated public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() }
}

/// A shadow a shape style casts: dropped behind the shape, or inside its edge.
public struct ShadowStyle: Equatable, Sendable {
    package enum Kind: Equatable, Sendable { case drop, inner }
    package let kind: Kind
    package let color: Color
    package let radius: CGFloat
    package let x: CGFloat
    package let y: CGFloat

    /// A shadow behind the shape.
    public static func drop(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .drop, color: color, radius: radius, x: x, y: y)
    }

    /// A shadow inside the shape's edge.
    public static func inner(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(kind: .inner, color: color, radius: radius, x: x, y: y)
    }
}

/// A style with a shadow (`.white.shadow(.drop(radius: 2))`): a shape it fills or strokes
/// casts the shadow behind itself, or inside its own edge, and so do the glyphs of a text
/// given it as its own style; as a colour (a resolved tint, a view's foreground on text) it
/// is its base (Docs/elements/Paint.md, "Shadows of a style").
public struct _ShadowShapeStyle<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package let base: Base
    package let shadow: ShadowStyle
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { base.resolveColor(in: environment) }
}

/// A style that takes part in a chain of shadow styles.
package protocol _ShadowedStyle {
    var _shadowBase: any ShapeStyle { get }
    /// Whether this style or one under it has a drop shadow.
    var _castsDrop: Bool { get }
    var _isDrop: Bool { get }
    /// This style's own shadow.
    var _ownShadow: ShadowStyle { get }
    func _paintShadowed(_ outline: Path, eoFill: Bool, bounds: CGRect, nested: Bool, stroked: Bool, coverage: ((inout DisplayList) -> Void)?, environment: EnvironmentValues, into list: inout DisplayList, base paint: (inout DisplayList, any ShapeStyle) -> Void)
}

extension _ShadowShapeStyle: _ShadowedStyle {
    package var _shadowBase: any ShapeStyle { base }
    package var _ownShadow: ShadowStyle { shadow }
    package var _castsDrop: Bool {
        if case .drop = shadow.kind { return true }
        return (base as? any _ShadowedStyle)?._castsDrop ?? false
    }
    package var _isDrop: Bool {
        if case .drop = shadow.kind { return true }
        return false
    }
    /// Paints `outline` (the filled path, or a stroke's outline) through `paint` with this
    /// style's shadow.
    ///
    /// Measured on macOS 27.0.1 (`paint/shadow-styles`) and iOS 27.2
    /// (`ios/drawing/shadow-styles`), both at 2x:
    /// - A drop shadow painted by itself blurs as a view's `shadow` of its radius does. On
    ///   a Mac it is moved up by a positive `y`, the opposite of a view's; on an iPhone down.
    /// - An inner shadow, and a drop shadow under another shadow style, are moved down by a
    ///   positive `y` on both; on a Mac they blur as a view's shadow of half their radius
    ///   does, on an iPhone at their radius.
    /// - On a Mac a moved inner shadow keeps the unmoved one along the far edges: the shape
    ///   is shadowed by what is outside it and by that moved. On an iPhone only by that moved.
    package func _paintShadowed(_ outline: Path, eoFill: Bool, bounds: CGRect, nested: Bool, stroked: Bool, coverage: ((inout DisplayList) -> Void)?, environment: EnvironmentValues, into list: inout DisplayList, base paint: (inout DisplayList, any ShapeStyle) -> Void) {
        let color = shadow.color.resolveColor(in: environment)
        // The Mac's halved radius; an iPhone keeps the radius (`ios/drawing/shadow-styles`).
        let isIOS = environment.platformProfile.isIOS
        let inside = isIOS ? shadow.radius : shadow.radius / 2
        func inner(_ list: inout DisplayList) {
            if let chained = base as? any _ShadowedStyle {
                chained._paintShadowed(outline, eoFill: eoFill, bounds: bounds, nested: true, stroked: stroked, coverage: coverage, environment: environment, into: &list, base: paint)
            } else if let blended = base as? any _BlendedStyle {
                // The blend is the whole picture's, shadow and all (`_fill`, `_stroke`).
                paint(&list, blended._blendBase)
            } else {
                paint(&list, base)
            }
        }
        if !environment.platformProfile.isIOS, case .drop = shadow.kind, let chained = base as? any _ShadowedStyle, chained._isDrop {
            // On a Mac a drop shadow directly over another is not drawn, and the first is as if
            // it were not there (`paint/shadow-targets`); with an inner shadow between them
            // both are (`paint/shadow-bases`). An iPhone draws both (`ios/drawing/shadow-targets`).
            chained._paintShadowed(outline, eoFill: eoFill, bounds: bounds, nested: nested, stroked: stroked, coverage: coverage, environment: environment, into: &list, base: paint)
            return
        }
        // One of several shadows is drawn as a nested one, whichever it is.
        let nested = nested || base is any _ShadowedStyle
        switch shadow.kind {
        case .drop:
            if !nested, coverage == nil, !(base is any _GradientStyle), !(base is any _BlendedStyle), base.resolveColor(in: environment).alpha < 1 {
                // A base that is not opaque (a colour with an opacity, a hierarchical level):
                // its shadow is a nested one's, moved down and at half the radius (its own on an
                // iPhone), as faint as the base, and not seen through the shape
                // (`paint/shadow-bases`, `ios/drawing/shadow-bases`).
                let reach = 3 * inside + abs(shadow.x) + abs(shadow.y) + 2
                let box = outline.boundingRect.insetBy(dx: -reach, dy: -reach)
                var outside = Path(box)
                outside.addPath(outline)
                list.append(.beginMask(bounds: box))
                list.append(.fillPath(outside, RGBA(red: 0, green: 0, blue: 0, alpha: 1), eoFill: true))
                list.append(.beginMasked)
                list.append(.beginShadow(color, radius: inside, offset: CGSize(width: shadow.x, height: shadow.y)))
                inner(&list)
                list.append(.endGroup)
                list.append(.endGroup)
                inner(&list)
                return
            }
            if nested {
                list.append(.beginShadow(color, radius: inside, offset: CGSize(width: shadow.x, height: shadow.y)))
            } else {
                let flipped = !isIOS
                list.append(.beginShadow(color, radius: shadow.radius, offset: CGSize(width: shadow.x, height: flipped ? -shadow.y : shadow.y)))
            }
            inner(&list)
            list.append(.endGroup)
        case .inner:
            inner(&list)
            // The shadow of everything outside the outline, seen inside it.
            // A stroke's inner shadow keeps its radius (`paint/shadow-targets`, a border).
            let radius = stroked ? shadow.radius : inside, x = shadow.x, y = shadow.y
            let reach = 3 * radius + abs(x) + abs(y) + 2
            // Through a mask rather than a clip: a painter's group is no larger than the clip
            // it opens under, which would cut the casters off. They end where the blur's
            // bounds do, three sigmas and the move out: nothing is drawn outside those.
            let box = outline.boundingRect.insetBy(dx: -reach, dy: -reach)
            var outside = Path(box)
            outside.addPath(outline)
            list.append(.beginMask(bounds: box))
            if let coverage { coverage(&list) } else { list.append(.fillPath(outline, RGBA(red: 0, green: 0, blue: 0, alpha: 1), eoFill: eoFill)) }
            list.append(.beginMasked)
            // One shadow of both casters, not one of each over the other: along an edge the
            // move leaves alone it is as dark as an unmoved shadow (`paint/shadow-targets`).
            let opaque = RGBA(red: color.red, green: color.green, blue: color.blue, alpha: 1)
            list.append(.beginGroup(opacity: color.alpha))
            list.append(.beginFilter(.blur(radius: radius, opaque: false), bounds: box))
            // (A stroke's is the moved one alone, as it keeps its radius.)
            let both = !isIOS && !stroked && (x != 0 || y != 0)
            if let coverage {
                // What is drawn has no one outline (a symbol's fill and stroke): the casters
                // are everything less what both the drawing and the moved drawing cover.
                list.append(.fillRect(box, opaque))
                list.append(.beginBlend(.destinationOut, bounds: box))
                if both {
                    list.append(.beginMask(bounds: box))
                    coverage(&list)
                    list.append(.beginMasked)
                }
                list.append(.save)
                list.append(.concat(CGAffineTransform(translationX: x, y: y)))
                coverage(&list)
                list.append(.restore)
                if both { list.append(.endGroup) }
                list.append(.endGroup)
            } else {
                if both { list.append(.fillPath(outside, opaque, eoFill: true)) }
                var moved = Path(box)
                moved.addPath(outline.offsetBy(dx: x, dy: y))
                list.append(.fillPath(moved, opaque, eoFill: true))
            }
            list.append(.endGroup)
            list.append(.endGroup)
            list.append(.endGroup)
        }
    }
}

extension _ShadowShapeStyle: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        AnyShapeStyle(base)._resolveGradient(in: bounds, environment: environment)
    }
    /// The blend mode of the style the shadows are on, if it has one.
    private var blend: BlendMode? {
        var style: any ShapeStyle = base
        while let shadowed = style as? any _ShadowedStyle { style = shadowed._shadowBase }
        return (style as? any _BlendedStyle)?._blendMode
    }
    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let reach = 3 * shadow.radius + abs(shadow.x) + abs(shadow.y) + 2
        if let blend { list.append(.beginBlend(blend, bounds: path.boundingRect.union(bounds).insetBy(dx: -reach, dy: -reach))) }
        _paintShadowed(path, eoFill: eoFill, bounds: bounds, nested: false, stroked: false, coverage: nil, environment: environment, into: &list) { list, style in
            AnyShapeStyle(style)._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
        }
        if blend != nil { list.append(.endGroup) }
    }
    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let reach = 3 * shadow.radius + abs(shadow.x) + abs(shadow.y) + 2 + style.lineWidth
        if let blend { list.append(.beginBlend(blend, bounds: path.boundingRect.union(bounds).insetBy(dx: -reach, dy: -reach))) }
        _paintShadowed(path.strokedPath(style), eoFill: false, bounds: bounds, nested: false, stroked: true, coverage: nil, environment: environment, into: &list) { list, base in
            AnyShapeStyle(base)._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
        }
        if blend != nil { list.append(.endGroup) }
    }
}

extension ShapeStyle {
    /// The style with a shadow.
    nonisolated public func shadow(_ style: ShadowStyle) -> _ShadowShapeStyle<Self> {
        _ShadowShapeStyle(base: self, shadow: style)
    }
}

extension ShapeStyle where Self == ForegroundStyle {
    /// The foreground style with a shadow (`.background(.shadow(.drop(radius: 10)), in: shape)`).
    nonisolated public static func shadow(_ style: ShadowStyle) -> _ShadowShapeStyle<ForegroundStyle> {
        ForegroundStyle().shadow(style)
    }

    /// The foreground style at an opacity (`.background(.opacity(0.2), in: .capsule)`).
    nonisolated public static func opacity(_ opacity: Double) -> _ModifiedGradientStyle<ForegroundStyle> {
        ForegroundStyle().opacity(opacity)
    }
}

/// A style composited with a blend mode (`.blue.blendMode(.plusDarker)`): a shape it fills or
/// strokes is blended onto what is behind it; as a colour (text, a resolved tint) it is its base.
public struct _BlendModeShapeStyle<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package let base: Base
    package let blendMode: BlendMode
    package var _alpha: Double { 1 }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { base.resolveColor(in: environment) }
}

/// A style that is another drawn with a blend mode; seen through where a colour is wanted.
package protocol _BlendedStyle {
    var _blendBase: any ShapeStyle { get }
    var _blendMode: BlendMode { get }
}

extension _BlendModeShapeStyle: _BlendedStyle {
    package var _blendBase: any ShapeStyle { base }
    package var _blendMode: BlendMode { blendMode }
}

extension _BlendModeShapeStyle: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        AnyShapeStyle(base)._resolveGradient(in: bounds, environment: environment)
    }
    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        list.append(.beginBlend(blendMode, bounds: path.boundingRect.union(bounds)))
        AnyShapeStyle(base)._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
        list.append(.endGroup)
    }
    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        let reach = -max(style.lineWidth, 1)
        list.append(.beginBlend(blendMode, bounds: path.boundingRect.union(bounds).insetBy(dx: reach, dy: reach)))
        AnyShapeStyle(base)._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
        list.append(.endGroup)
    }
}

extension ShapeStyle {
    /// The style composited onto what is behind it with `mode` (nil draws it normally).
    ///
    /// A colour or gradient is a view too, and `overlay` and `background` take a view or a style,
    /// so `.overlay(Color.black.blendMode(.multiply))` could mean either. The view's
    /// `blendMode(_:)` is what such code has always meant: this one is disfavoured, and its
    /// optional parameter costs the mode a conversion, so it loses to the view's even where the
    /// view-taking `overlay` is disfavoured too.
    @_disfavoredOverload
    nonisolated public func blendMode(_ mode: BlendMode?) -> _BlendModeShapeStyle<Self> {
        _BlendModeShapeStyle(base: self, blendMode: mode ?? .normal)
    }
}

// MARK: - Active appearance

extension Material {
    /// The material with the given look in an active or inactive window. A page's windows are
    /// all drawn active, so the material is the same.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> Material { self }
}

extension ShapeStyle {
    /// The style with the given look in an active or inactive window. A page's windows are all
    /// drawn active, so the style is the same.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some ShapeStyle { self }
}

// MARK: - Levels of the semantic styles

/// Measured on macOS 27.0.1 (`paint/semantic-styles`, light over white and dark over black)
/// and on iOS 27.2 (`ios/drawing/semantic-styles`, `ios/drawing/style-levels`). On an iPhone
/// the separator's, the link's and the window ground's levels stay a share of the style's alpha.
extension ForegroundStyle: _LeveledStyle {
    /// `.foreground.secondary` is `.secondary`: the label colours, or the levels of a
    /// foreground colour set above.
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        HierarchicalShapeStyle(level: level).resolveColor(in: environment)
    }
}

extension SeparatorShapeStyle: _LeveledStyle {
    /// A separator's levels are the label's (128 over white and 140 over black at the second).
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        environment.platformProfile.isIOS ? nil : HierarchicalShapeStyle(level: level).color(foreground: nil, isIOS: false).resolve(in: environment)
    }
}

extension PlaceholderTextShapeStyle: _LeveledStyle {
    /// The placeholder colour's levels are the label's: its second is the colour itself (the
    /// secondary label colour), its third the tertiary label colour (189 over white, 63
    /// over black; `paint/style-levels`). Its fourth and fifth are not measured.
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        HierarchicalShapeStyle(level: level).color(foreground: nil, isIOS: environment.platformProfile.isIOS).resolve(in: environment)
    }
}

extension WindowBackgroundShapeStyle: _LeveledStyle {
    /// The window's ground has no levels either.
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        environment.platformProfile.isIOS ? nil : _resolveBaseColor(in: environment)
    }
}

extension FillShapeStyle: _LeveledStyle {
    /// The fill's ladder: the ink at 10 %, then 8 %, 5 % and 3 % (230, 235, 243 and 248 over
    /// white; 25, 20, 12 and 7 over black). The fifth is all but clear: 253 over white and 2 over black
    /// (`paint/style-levels`), the ink at just under 1 %.
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        // An iPhone's are UIKit's system fills: (120, 120, 128) at 16 %, (118, 118, 128) at
        // 12 % and (116, 116, 128) at 8 %, the fifth as the fourth; in the dark 32 %, then
        // (118, 118, 128) at 24 % and at 18 %.
        if environment.platformProfile.isIOS {
            let index = min(level, 4) - 1
            guard index >= 0 else { return nil }
            return environment._isDark
                ? [RGBA(r: 120, g: 120, b: 128, a: 0.32), RGBA(r: 118, g: 118, b: 128, a: 0.24), RGBA(r: 118, g: 118, b: 128, a: 0.18), RGBA(r: 118, g: 118, b: 128, a: 0.18)][index]
                : [RGBA(r: 120, g: 120, b: 128, a: 0.16), RGBA(r: 118, g: 118, b: 128, a: 0.12), RGBA(r: 116, g: 116, b: 128, a: 0.08), RGBA(r: 116, g: 116, b: 128, a: 0.08)][index]
        }
        return environment._ink([0.1, 0.08, 0.05, 0.03, 0.009][min(level, 4)])
    }
}

extension BackgroundStyle: _LeveledStyle {
    /// The background's levels are grounds of their own: 248 and then white again in the light
    /// appearance, 36 and 42 over the dark one's 30; the fourth and the fifth are 248 again
    /// and 48 (`paint/style-levels`). A `backgroundStyle(_:)` set above keeps the share of
    /// its alpha.
    package func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA? {
        guard environment._backgroundStyle == nil else { return nil }
        // An iPhone's are UIKit's grounds: (242, 242, 247) and white, and again for the fourth
        // and fifth; in the dark (28, 28, 30), (44, 44, 46) and (58, 58, 60) twice.
        if environment.platformProfile.isIOS {
            let index = min(level, 4) - 1
            guard index >= 0 else { return nil }
            return environment._isDark
                ? [RGBA(r: 28, g: 28, b: 30), RGBA(r: 44, g: 44, b: 46), RGBA(r: 58, g: 58, b: 60), RGBA(r: 58, g: 58, b: 60)][index]
                : [RGBA(r: 242, g: 242, b: 247), RGBA(r: 255, g: 255, b: 255), RGBA(r: 242, g: 242, b: 247), RGBA(r: 255, g: 255, b: 255)][index]
        }
        let value = environment._isDark ? (level == 1 ? 36 : level == 2 ? 42 : 48) : (level == 2 ? 255 : 248)
        return RGBA(r: value, g: value, b: value)
    }
}
