/// Gradients as shape styles (`Docs/elements/Gradient.md`): linear, radial and angular gradients
/// resolve to a `DisplayGradient` over the shape's bounds and paint through the display list's
/// gradient fill and stroke ops.

/// A color gradient represented as an array of color stops, each having a parametric location value.
public struct Gradient: Hashable, Sendable {
    /// One color stop in the gradient.
    public struct Stop: Hashable, Sendable {
        public var color: Color
        public var location: CGFloat
        public init(color: Color, location: CGFloat) {
            self.color = color
            self.location = location
        }
    }

    public var stops: [Stop]

    /// Set by `colorSpace(.device)`: the stops are mixed in sRGB as they stand, not
    /// perceptually (measured, `gradient/color-space`).
    package var _device = false
    /// Set on the stops of a colour's own gradient (`Color.gradient` in a gradient of another
    /// kind): the stops are worked out from the colour as it resolves.
    package var _colorSource: Color?

    /// Creates a gradient from an array of color stops.
    public init(stops: [Stop]) { self.stops = stops }

    /// Creates a gradient from an array of colors, evenly spaced.
    public init(colors: [Color]) {
        let count = max(colors.count - 1, 1)
        stops = colors.enumerated().map { Stop(color: $1, location: colors.count == 1 ? 0 : CGFloat($0) / CGFloat(count)) }
    }
}

/// A style that resolves to a display-list gradient over the painted bounds.
@MainActor
package protocol _GradientStyle: ShapeStyle {
    func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient
    /// Fills `path` (absolute) with the style resolved over `bounds`; a mesh clips and draws a
    /// bitmap instead of a gradient op.
    func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList)
    func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList)
}

extension _GradientStyle {
    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        list.append(.fillGradient(path, _resolveGradient(in: bounds, environment: environment), eoFill: eoFill))
    }

    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        list.append(.strokeGradient(path, style: style, _resolveGradient(in: bounds, environment: environment)))
    }
}

/// A gradient style modified by `opacity`, a hierarchical level or `in(_:)`: the stops' alpha is
/// multiplied, the frame replaced by the rect (in the view's space). Measured 2026-10-11:
/// `.secondary` … `.quinary` on a gradient multiply alpha by 0.5, 0.25, 0.18 and 0.18.
public struct _ModifiedGradientStyle<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package var base: Base
    package var alpha: Double = 1
    package var rect: CGRect?
    /// The hierarchical level asked of the base (`secondary` is 1 … `quinary` 4; 0 for none).
    package var level = 0

    /// What is left of the base's alpha: the opacity, and the level's share (0.5, 0.25, 0.18,
    /// 0.18) unless the base has colours of its own for its levels (`_LeveledStyle`).
    package var _alpha: Double { alpha }
    package func _alpha(in environment: EnvironmentValues) -> Double {
        guard level > 0 else { return alpha }
        if let leveled = base as? any _LeveledStyle, leveled._resolveColor(level: level, in: environment) != nil { return alpha }
        return alpha * [1, 0.5, 0.25, 0.18, 0.18][min(level, 4)]
    }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA {
        if level > 0, let leveled = base as? any _LeveledStyle, let color = leveled._resolveColor(level: level, in: environment) { return color }
        return base.resolveColor(in: environment)
    }
}

/// A style whose hierarchical levels are colours of its own rather than shares of its alpha:
/// the foreground style's are the label colours, the fill style's its own ladder, the window
/// background keeps its colour (measured on macOS 27, `paint/semantic-styles`). Nil where a
/// level is a share of the alpha after all.
package protocol _LeveledStyle {
    func _resolveColor(level: Int, in environment: EnvironmentValues) -> RGBA?
}

/// A style wrapping another with an alpha (`resolveColor` unwraps it).
package protocol _ModifiedStyle {
    var _alpha: Double { get }
    func _alpha(in environment: EnvironmentValues) -> Double
    func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA
}

extension _ModifiedStyle {
    package func _alpha(in environment: EnvironmentValues) -> Double { _alpha }
}

extension _ModifiedGradientStyle: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        var gradient = (base as? any _GradientStyle)?._resolveGradient(in: frame(in: bounds), environment: environment)
            ?? {
                // A flat base (`Color.red.secondary`): two stops of its colour along the bounds,
                // since a one-stop gradient between equal points paints nothing in Canvas2D
                // (seen in the browser, `gradient/hierarchy`).
                let color = _resolveBaseColor(in: environment)
                return DisplayGradient(kind: .linear(start: bounds.origin, end: CGPoint(x: bounds.maxX + 1, y: bounds.minY)),
                                       stops: [DisplayGradient.Stop(location: 0, color: color), DisplayGradient.Stop(location: 1, color: color)])
            }()
        let alpha = _alpha(in: environment)
        if alpha != 1 { gradient.stops = gradient.stops.map { DisplayGradient.Stop(location: $0.location, color: $0.color.multiplyingAlpha(by: alpha)) } }
        return gradient
    }

    /// The style with a blended base's own base, and the mode: the opacity of a blended style
    /// fades what is blended (measured, `paint/style-blends`).
    private var unblended: (_ModifiedGradientStyle<AnyShapeStyle>, BlendMode)? {
        guard let blended = base as? any _BlendedStyle else { return nil }
        return (_ModifiedGradientStyle<AnyShapeStyle>(base: AnyShapeStyle(blended._blendBase), alpha: alpha, rect: rect, level: level), blended._blendMode)
    }

    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        if let (plain, mode) = unblended {
            list.append(.beginBlend(mode, bounds: path.boundingRect.union(bounds)))
            plain._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
            list.append(.endGroup)
            return
        }
        guard let mesh = base as? MeshGradient else {
            list.append(.fillGradient(path, _resolveGradient(in: bounds, environment: environment), eoFill: eoFill))
            return
        }
        mesh._fill(path, in: frame(in: bounds), eoFill: eoFill, environment: environment, scale: scale, alpha: _alpha(in: environment), into: &list)
    }

    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        if let (plain, mode) = unblended {
            let reach = -max(style.lineWidth, 1)
            list.append(.beginBlend(mode, bounds: path.boundingRect.union(bounds).insetBy(dx: reach, dy: reach)))
            plain._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
            list.append(.endGroup)
            return
        }
        guard let mesh = base as? MeshGradient else {
            list.append(.strokeGradient(path, style: style, _resolveGradient(in: bounds, environment: environment)))
            return
        }
        mesh._stroke(path, style: style, in: frame(in: bounds), environment: environment, scale: scale, alpha: _alpha(in: environment), into: &list)
    }

    private func frame(in bounds: CGRect) -> CGRect {
        guard let rect else { return bounds }
        return rect.offsetBy(dx: bounds.minX, dy: bounds.minY)
    }
}

extension ShapeStyle {
    /// The style at an opacity (a colour's own `opacity` returns a colour).
    nonisolated public func opacity(_ opacity: Double) -> _ModifiedGradientStyle<Self> {
        _ModifiedGradientStyle(base: self, alpha: opacity)
    }

    /// The style resolved against `rect` (in the view's coordinate space) instead of the view's frame.
    nonisolated public func `in`(_ rect: CGRect) -> _ModifiedGradientStyle<Self> {
        _ModifiedGradientStyle(base: self, rect: rect)
    }

    nonisolated public var secondary: HierarchicalShapeStyleModifier<Self> { HierarchicalShapeStyleModifier(base: self, level: 1) }
    nonisolated public var tertiary: HierarchicalShapeStyleModifier<Self> { HierarchicalShapeStyleModifier(base: self, level: 2) }
    nonisolated public var quaternary: HierarchicalShapeStyleModifier<Self> { HierarchicalShapeStyleModifier(base: self, level: 3) }
    nonisolated public var quinary: HierarchicalShapeStyleModifier<Self> { HierarchicalShapeStyleModifier(base: self, level: 4) }
}

/// A style at one of the hierarchy's lower levels: `.secondary`, `.tertiary`, `.quaternary`
/// or `.quinary` of another style, which draws it at that level's opacity.
public struct HierarchicalShapeStyleModifier<Base: ShapeStyle>: ShapeStyle, _ModifiedStyle {
    package var base: Base
    /// 1 for secondary through 4 for quinary.
    package var level: Int

    nonisolated package init(base: Base, level: Int) {
        self.base = base
        self.level = level
    }

    /// The base at this level: a share of its alpha (0.5, 0.25, 0.18, 0.18), or the base's own
    /// colour for the level where it has one (`_LeveledStyle`).
    nonisolated var _faded: _ModifiedGradientStyle<Base> { _ModifiedGradientStyle(base: base, level: level) }

    nonisolated package var _alpha: Double { [1, 0.5, 0.25, 0.18, 0.18][min(max(level, 0), 4)] }
    package func _alpha(in environment: EnvironmentValues) -> Double { _faded._alpha(in: environment) }
    package func _resolveBaseColor(in environment: EnvironmentValues) -> RGBA { _faded._resolveBaseColor(in: environment) }
}

extension HierarchicalShapeStyleModifier: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        _faded._resolveGradient(in: bounds, environment: environment)
    }

    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        _faded._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
    }

    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        _faded._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
    }
}

extension _ModifiedGradientStyle {
    nonisolated public func opacity(_ opacity: Double) -> _ModifiedGradientStyle<Base> { _ModifiedGradientStyle(base: base, alpha: alpha * opacity, rect: rect, level: level) }
    nonisolated public func `in`(_ rect: CGRect) -> _ModifiedGradientStyle<Base> { _ModifiedGradientStyle(base: base, alpha: alpha, rect: rect, level: level) }
    /// A level on a style that has none yet; a second level on top of one is a further share
    /// of the alpha, as before.
    nonisolated private func leveled(_ next: Int) -> _ModifiedGradientStyle<Base> {
        level == 0 ? _ModifiedGradientStyle(base: base, alpha: alpha, rect: rect, level: next) : opacity([1, 0.5, 0.25, 0.18, 0.18][next])
    }
    nonisolated public var secondary: _ModifiedGradientStyle<Base> { leveled(1) }
    nonisolated public var tertiary: _ModifiedGradientStyle<Base> { leveled(2) }
    nonisolated public var quaternary: _ModifiedGradientStyle<Base> { leveled(3) }
    nonisolated public var quinary: _ModifiedGradientStyle<Base> { leveled(4) }
}

/// A type-erased shape style.
public struct AnyShapeStyle: ShapeStyle {
    package let base: any ShapeStyle
    public init<S: ShapeStyle>(_ style: S) { base = style }
}

extension AnyShapeStyle: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        (base as? any _GradientStyle)?._resolveGradient(in: bounds, environment: environment)
            ?? {
                // A flat base (`Color.red.secondary`): two stops of its colour along the bounds,
                // since a one-stop gradient between equal points paints nothing in Canvas2D
                // (seen in the browser, `gradient/hierarchy`).
                let color = base.resolveColor(in: environment)
                return DisplayGradient(kind: .linear(start: bounds.origin, end: CGPoint(x: bounds.maxX + 1, y: bounds.minY)),
                                       stops: [DisplayGradient.Stop(location: 0, color: color), DisplayGradient.Stop(location: 1, color: color)])
            }()
    }
    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        if let gradient = base as? any _GradientStyle {
            gradient._fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, into: &list)
        } else {
            list.append(.fillPath(path, base.resolveColor(in: environment), eoFill: eoFill))
        }
    }
    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        if let gradient = base as? any _GradientStyle {
            gradient._stroke(path, style: style, in: bounds, environment: environment, scale: scale, into: &list)
        } else {
            list.append(.strokePath(path, style: style, base.resolveColor(in: environment)))
        }
    }
}

extension Gradient {
    /// The stops for the display list. SwiftUI blends gradients perceptually (measured against
    /// Apple's pixels: Oklab reproduces the midpoint of red → blue exactly, sRGB blending is far
    /// off), and Canvas2D blends in sRGB, so each pair of stops is expanded into sub-stops
    /// interpolated in Oklab that the painter joins with short sRGB segments.
    @MainActor package func resolvedStops(in environment: EnvironmentValues) -> [DisplayGradient.Stop] {
        if let color = _colorSource { return AnyGradient.colorStops(color, in: environment) }
        if _device { return resolvedDeviceStops(in: environment) }
        var resolved = stops.map { DisplayGradient.Stop(location: Double(min(max($0.location, 0), 1)), color: $0.color.resolve(in: environment)) }
        guard resolved.count > 1 else { return resolved }
        // Stops out of order: a Mac sorts them (the painters do); an iPhone keeps their order
        // and moves a stop before the one ahead of it up to that one's place (measured on
        // iOS 27.2, `ios/drawing/gradient-forms`: red at 0.8, yellow at 0.2 and blue at 0.5
        // are red up to 0.8 and blue after it).
        if environment.platformProfile.isIOS {
            var reach = 0.0
            for index in resolved.indices {
                reach = max(reach, resolved[index].location)
                resolved[index] = DisplayGradient.Stop(location: reach, color: resolved[index].color)
            }
        }
        if let cached = Self.subdividedStops[resolved] { return cached }
        let result = Self.subdivide(resolved)
        if Self.subdividedStops.count >= 256 { Self.subdividedStops.removeAll(keepingCapacity: true) }
        Self.subdividedStops[resolved] = result
        return result
    }

    /// The subdivided stops by their resolved stops: a page's gradients repeat, and every paint
    /// of one would otherwise mix its stops in Oklab (powers and logarithms per step) again.
    @MainActor private static var subdividedStops: [[DisplayGradient.Stop]: [DisplayGradient.Stop]] = [:]

    private static func subdivide(_ resolved: [DisplayGradient.Stop]) -> [DisplayGradient.Stop] {
        var result: [DisplayGradient.Stop] = [resolved[0]]
        for (a, b) in zip(resolved, resolved.dropFirst()) {
            let steps = Self.subdivisions
            if a.color == b.color || b.location <= a.location {
                result.append(b)
                continue
            }
            let la = _Oklab(a.color), lb = _Oklab(b.color)
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                let color = i == steps ? b.color : la.mixed(with: lb, t: t).rgba(alpha: a.color.alpha + (b.color.alpha - a.color.alpha) * t)
                result.append(DisplayGradient.Stop(location: a.location + (b.location - a.location) * t, color: color))
            }
        }
        return result
    }

    package static let subdivisions = 8

    /// The stops as given, for a painter to mix in sRGB as it does: a gradient shading of a
    /// `GraphicsContext` with no option (measured, `canvas/gradient-options`: halfway from
    /// system red to system green is 153, 128, 75, the mean of the two).
    @MainActor package func resolvedDeviceStops(in environment: EnvironmentValues) -> [DisplayGradient.Stop] {
        stops.map { DisplayGradient.Stop(location: Double(min(max($0.location, 0), 1)), color: $0.color.resolve(in: environment)) }
    }

    /// The stops of a gradient drawn with `GraphicsContext.GradientOptions.linearColor`: mixed
    /// in linear sRGB rather than perceptually (measured, `canvas/gradient-options`: halfway
    /// from system red to system green is 190, 150, 76 where the plain gradient has 153, 128, 75).
    @MainActor package func resolvedLinearColorStops(in environment: EnvironmentValues) -> [DisplayGradient.Stop] {
        let resolved = stops.map { DisplayGradient.Stop(location: Double(min(max($0.location, 0), 1)), color: $0.color.resolve(in: environment)) }
        guard resolved.count > 1 else { return resolved }
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : _pow((c + 0.055) / 1.055, 2.4) }
        func encoded(_ c: Double) -> Double {
            let v = min(max(c, 0), 1)
            return v <= 0.0031308 ? v * 12.92 : 1.055 * _pow(v, 1 / 2.4) - 0.055
        }
        var result: [DisplayGradient.Stop] = [resolved[0]]
        for (a, b) in zip(resolved, resolved.dropFirst()) {
            if a.color == b.color || b.location <= a.location {
                result.append(b)
                continue
            }
            let steps = Self.subdivisions
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                func mix(_ x: Double, _ y: Double) -> Double { encoded(linear(x) + (linear(y) - linear(x)) * t) }
                let color = i == steps ? b.color : RGBA(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green), blue: mix(a.color.blue, b.color.blue),
                                                        alpha: a.color.alpha + (b.color.alpha - a.color.alpha) * t)
                result.append(DisplayGradient.Stop(location: a.location + (b.location - a.location) * t, color: color))
            }
        }
        return result
    }
}

/// A linear gradient: colors along an axis from a start point to an end point of the bounds.
public struct LinearGradient: ShapeStyle, Sendable {
    package let gradient: Gradient
    package let startPoint: UnitPoint
    package let endPoint: UnitPoint

    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }

    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
}

extension UnitPoint {
    /// The point in `bounds`; a right-to-left layout mirrors it (`.leading` is the right edge:
    /// `layout/rtl-shapes`, macOS 27).
    package func _resolve(in bounds: CGRect, environment: EnvironmentValues) -> CGPoint {
        let fx = environment.layoutDirection == .rightToLeft ? 1 - x : x
        return CGPoint(x: bounds.minX + bounds.width * fx, y: bounds.minY + bounds.height * y)
    }
}

extension LinearGradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let start = startPoint._resolve(in: bounds, environment: environment)
        var end = endPoint._resolve(in: bounds, environment: environment)
        // Both points at one place: the first colour to its left, the last to its right
        // (measured, `gradient/forms`). A browser gradient of no length paints nothing, so
        // the end is set a hair to the right.
        if start == end {
            end.x += 1e-3
            // On an iPhone the whole shape is the last colour (iOS 27.2, `ios/drawing/gradient-forms`).
            if environment.platformProfile.isIOS, let last = gradient.resolvedStops(in: environment).last {
                return DisplayGradient(kind: .linear(start: start, end: end), stops: [DisplayGradient.Stop(location: 0, color: last.color), DisplayGradient.Stop(location: 1, color: last.color)])
            }
        }
        return DisplayGradient(kind: .linear(start: start, end: end), stops: gradient.resolvedStops(in: environment))
    }
}

/// A radial gradient: colors from a start radius to an end radius around a centre.
public struct RadialGradient: ShapeStyle, Sendable {
    package let gradient: Gradient
    package let center: UnitPoint
    package let startRadius: CGFloat
    package let endRadius: CGFloat

    public init(gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.gradient = gradient
        self.center = center
        self.startRadius = startRadius
        self.endRadius = endRadius
    }

    public init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.init(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.init(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension RadialGradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let c = center._resolve(in: bounds, environment: environment)
        // Radii that are equal leave the last colour outside them (both zero: everywhere;
        // measured, `gradient/forms`). A browser gradient between equal circles paints
        // nothing, so the end is a hair larger.
        let end = endRadius == startRadius ? startRadius + 1e-3 : endRadius
        return DisplayGradient(kind: .radial(center: c, startRadius: startRadius, endRadius: end), stops: gradient.resolvedStops(in: environment))
    }
}

/// An elliptical gradient: a radial gradient whose radii are fractions of the bounds' width and
/// height (an end fraction of 0.5 touches all four edges; measured 2026-10-11).
public struct EllipticalGradient: ShapeStyle, Sendable {
    package let gradient: Gradient
    package let center: UnitPoint
    package let startRadiusFraction: CGFloat
    package let endRadiusFraction: CGFloat

    public init(gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.gradient = gradient
        self.center = center
        self.startRadiusFraction = startRadiusFraction
        self.endRadiusFraction = endRadiusFraction
    }

    public init(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.init(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) {
        self.init(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

extension EllipticalGradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let c = center._resolve(in: bounds, environment: environment)
        let stops = gradient.resolvedStops(in: environment)
        guard bounds.width > 0, bounds.height > 0, bounds.width != bounds.height else {
            return DisplayGradient(kind: .radial(center: c, startRadius: bounds.width * startRadiusFraction, endRadius: bounds.width * endRadiusFraction), stops: stops)
        }
        return DisplayGradient(kind: .elliptical(center: c, startRadius: bounds.width * startRadiusFraction, endRadius: bounds.width * endRadiusFraction,
                                                 aspect: bounds.height / bounds.width), stops: stops)
    }
}

extension ShapeStyle where Self == EllipticalGradient {
    public static func ellipticalGradient(_ gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
    public static func ellipticalGradient(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(colors: colors, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
    public static func ellipticalGradient(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(stops: stops, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

/// An angular (conic) gradient: colors around a centre, starting at the trailing direction and
/// running clockwise.
public struct AngularGradient: ShapeStyle, Sendable {
    package let gradient: Gradient
    package let center: UnitPoint
    package let startAngle: Angle
    package let endAngle: Angle

    public init(gradient: Gradient, center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .degrees(360)) {
        self.gradient = gradient
        self.center = center
        self.startAngle = startAngle
        self.endAngle = endAngle
    }

    public init(colors: [Color], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .degrees(360)) {
        self.init(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .degrees(360)) {
        self.init(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public init(gradient: Gradient, center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: gradient, center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * Double.pi))
    }

    public init(colors: [Color], center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: Gradient(colors: colors), center: center, angle: angle)
    }

    /// A conic gradient of `stops`, a full turn from `angle`.
    public init(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: Gradient(stops: stops), center: center, angle: angle)
    }
}

extension AngularGradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let c = center._resolve(in: bounds, environment: environment)
        // A partial sweep compresses the stops into its angular range and leaves the rest at the end colour.
        var sweep = (endAngle.radians - startAngle.radians) / (2 * Double.pi)
        var stops = gradient.resolvedStops(in: environment)
        // The painters draw a sweep as wedges between stops: stops mixed in sRGB as they stand
        // (`colorSpace(.device)`) are cut as finely as the perceptual ones are.
        if gradient._device || gradient._colorSource != nil, stops.count > 1 {
            var fine: [DisplayGradient.Stop] = [stops[0]]
            for (a, b) in zip(stops, stops.dropFirst()) {
                guard b.location > a.location, a.color != b.color else { fine.append(b); continue }
                for i in 1...Gradient.subdivisions {
                    let t = Double(i) / Double(Gradient.subdivisions)
                    func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
                    let color = i == Gradient.subdivisions ? b.color : RGBA(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green),
                                                                            blue: mix(a.color.blue, b.color.blue), alpha: mix(a.color.alpha, b.color.alpha))
                    fine.append(DisplayGradient.Stop(location: a.location + (b.location - a.location) * t, color: color))
                }
            }
            stops = fine
        }
        // Measured on macOS 27.0.1 (`gradient/forms`, `gradient/angular-sweeps`). Over more
        // than a turn, forwards or backwards, the last turn before the end shows. An end
        // before the start is the same sweep from the end with the stops reversed. Over part
        // of a turn, the rest is halved: the half after the end keeps the end's colour, the
        // half before the start the start's. A start and an end at one angle make the half
        // turn after it the first colour and the half before it the last.
        var start = startAngle.radians
        let end = endAngle.radians
        // An iPhone (measured on iOS 27.2, `ios/drawing/angular-sweeps`,
        // `ios/drawing/gradient-forms`) draws no gradient for an end before the start: the
        // angles between the two are the first colour, and the rest is halved as after any
        // part of a turn, the last colour after the start and the first before the end
        // (180° to 90°: the last colour from 180° to 315°). Backwards by a turn or more is
        // the first colour all round. A start and an end at one angle are the last colour
        // for the half turn after it and the first before it, the other way round from a Mac.
        if environment.platformProfile.isIOS, sweep <= 0, let first = stops.first, let last = stops.last {
            let span = min(-sweep, 1)
            let half = span + (1 - span) / 2
            let flat = span >= 0.9999 ? [DisplayGradient.Stop(location: 0, color: first.color), DisplayGradient.Stop(location: 1, color: first.color)]
                : [DisplayGradient.Stop(location: 0, color: first.color), DisplayGradient.Stop(location: span, color: first.color),
                   DisplayGradient.Stop(location: span, color: last.color), DisplayGradient.Stop(location: half, color: last.color),
                   DisplayGradient.Stop(location: half, color: first.color), DisplayGradient.Stop(location: 1, color: first.color)]
            return Self._stretched(start: end, stops: flat, center: c, bounds: bounds)
        }
        if abs(sweep) > 1.0001, let last = stops.last {
            let turns = abs(sweep)
            let from = 1 - 1 / turns
            var shown: [DisplayGradient.Stop] = []
            for (a, b) in zip(stops, stops.dropFirst()) where b.location > from && a.location <= from {
                let t = b.location > a.location ? (from - a.location) / (b.location - a.location) : 1
                func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
                shown = [DisplayGradient.Stop(location: 0, color: RGBA(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green),
                                                                       blue: mix(a.color.blue, b.color.blue), alpha: mix(a.color.alpha, b.color.alpha)))]
            }
            if shown.isEmpty { shown = [DisplayGradient.Stop(location: 0, color: (stops.first { $0.location > from } ?? last).color)] }
            shown += stops.filter { $0.location > from }.map { DisplayGradient.Stop(location: min(1, ($0.location - from) * turns), color: $0.color) }
            if let tail = shown.last, tail.location < 1 { shown.append(DisplayGradient.Stop(location: 1, color: tail.color)) }
            stops = shown
            sweep = sweep < 0 ? -1 : 1
            start = end - sweep * 2 * Double.pi
        }
        if sweep < 0 {
            stops = stops.reversed().map { DisplayGradient.Stop(location: 1 - $0.location, color: $0.color) }
            start = end
            sweep = -sweep
        }
        if sweep == 0, let first = stops.first, let last = stops.last {
            stops = [DisplayGradient.Stop(location: 0, color: first.color), DisplayGradient.Stop(location: 0.5, color: first.color),
                     DisplayGradient.Stop(location: 0.5, color: last.color), DisplayGradient.Stop(location: 1, color: last.color)]
        } else if sweep < 0.9999, sweep > 0, let first = stops.first, let last = stops.last {
            let half = sweep + (1 - sweep) / 2
            stops = stops.map { DisplayGradient.Stop(location: $0.location * sweep, color: $0.color) }
            stops.append(DisplayGradient.Stop(location: sweep, color: last.color))
            stops.append(DisplayGradient.Stop(location: half, color: last.color))
            stops.append(DisplayGradient.Stop(location: half, color: first.color))
            stops.append(DisplayGradient.Stop(location: 1, color: first.color))
        }
        if environment.platformProfile.isIOS { return Self._stretched(start: start, stops: stops, center: c, bounds: bounds) }
        return DisplayGradient(kind: .angular(center: c, startAngle: start), stops: stops)
    }

    /// An iPhone's angular gradient is drawn in the shape's unit square and stretched with
    /// it: an angle of 45° points at the corner of a 60 × 44 shape, 36.3° on the screen
    /// (measured on iOS 27.2, `ios/drawing/angular-sweeps`: the colours 20 pt along and
    /// 14.67 down from the centre are those a Mac has 15 along and 15 down). The painters
    /// draw a sweep even in its angle, so the stops are moved to where their angles land,
    /// with stops added between them at least every 64th of a turn.
    private static func _stretched(start: Double, stops: [DisplayGradient.Stop], center: CGPoint, bounds: CGRect) -> DisplayGradient {
        guard bounds.width > 0, bounds.height > 0, abs(bounds.width - bounds.height) > 0.001, stops.count > 1 else {
            return DisplayGradient(kind: .angular(center: center, startAngle: start), stops: stops)
        }
        let w = Double(bounds.width), h = Double(bounds.height)
        func landed(_ angle: Double) -> Double {
            var shift = _atan2(_sin(angle) * h, _cos(angle) * w) - _atan2(_sin(angle), _cos(angle))
            if shift > Double.pi { shift -= 2 * Double.pi }
            if shift < -Double.pi { shift += 2 * Double.pi }
            return angle + shift
        }
        var fine: [DisplayGradient.Stop] = [stops[0]]
        for (a, b) in zip(stops, stops.dropFirst()) {
            let pieces = Int(((b.location - a.location) * 64).rounded(.up))
            if pieces > 1 {
                for i in 1..<pieces {
                    let t = Double(i) / Double(pieces)
                    func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
                    fine.append(DisplayGradient.Stop(location: a.location + (b.location - a.location) * t,
                                                     color: RGBA(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green),
                                                                 blue: mix(a.color.blue, b.color.blue), alpha: mix(a.color.alpha, b.color.alpha))))
                }
            }
            fine.append(b)
        }
        let from = landed(start)
        let moved = fine.map { stop in
            DisplayGradient.Stop(location: min(max((landed(start + stop.location * 2 * Double.pi) - from) / (2 * Double.pi), 0), 1), color: stop.color)
        }
        return DisplayGradient(kind: .angular(center: center, startAngle: from), stops: moved)
    }
}

extension ShapeStyle where Self == LinearGradient {
    public static func linearGradient(_ gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint)
    }
    public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: startPoint, endPoint: endPoint)
    }
    public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(stops: stops, startPoint: startPoint, endPoint: endPoint)
    }
}

extension ShapeStyle where Self == RadialGradient {
    public static func radialGradient(_ gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(gradient: gradient, center: center, startRadius: startRadius, endRadius: endRadius)
    }
    public static func radialGradient(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(colors: colors, center: center, startRadius: startRadius, endRadius: endRadius)
    }
    public static func radialGradient(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(stops: stops, center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension ShapeStyle where Self == AngularGradient {
    public static func angularGradient(_ gradient: Gradient, center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, startAngle: startAngle, endAngle: endAngle)
    }
    public static func angularGradient(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(colors: colors, center: center, startAngle: startAngle, endAngle: endAngle)
    }
    public static func angularGradient(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(stops: stops, center: center, startAngle: startAngle, endAngle: endAngle)
    }
    public static func conicGradient(_ gradient: Gradient, center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, angle: angle)
    }
    public static func conicGradient(colors: [Color], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(colors: colors, center: center, angle: angle)
    }
    public static func conicGradient(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(stops: stops, center: center, angle: angle)
    }
}

// Gradients are also views: a rectangle filled with the gradient, flexible like `Color`.
extension LinearGradient: View {
    public var body: some View { Rectangle().fill(self) }
}

extension RadialGradient: View {
    public var body: some View { Rectangle().fill(self) }
}

extension AngularGradient: View {
    public var body: some View { Rectangle().fill(self) }
}

extension EllipticalGradient: View {
    public var body: some View { Rectangle().fill(self) }
}

extension MeshGradient: View {
    public var body: some View { Rectangle().fill(self) }
}

extension Gradient {
    /// The space gradients blend in: `device` (sRGB components, a mesh's default) or
    /// `perceptual` (Oklab; linear, radial, angular and elliptical gradients always blend so).
    public struct ColorSpace: Hashable, Sendable {
        package let perceptual: Bool
        public static let device = ColorSpace(perceptual: false)
        public static let perceptual = ColorSpace(perceptual: true)
    }
}

/// A two-dimensional gradient: a grid of positioned colours joined by smooth patches
/// (`MeshRasterizer`, Docs/elements/Gradient.md). Rasterised into a bitmap at the paint scale.
public struct MeshGradient: ShapeStyle, Sendable {
    /// A grid point with its Bézier control points (the mesh's edges leave and enter it along them).
    public struct BezierPoint: Equatable, Sendable {
        public var position: SIMD2<Float>
        public var leadingControlPoint: SIMD2<Float>
        public var topControlPoint: SIMD2<Float>
        public var trailingControlPoint: SIMD2<Float>
        public var bottomControlPoint: SIMD2<Float>
        public var topLeadingControlPoint: SIMD2<Float>
        public var topTrailingControlPoint: SIMD2<Float>
        public var bottomLeadingControlPoint: SIMD2<Float>
        public var bottomTrailingControlPoint: SIMD2<Float>

        public init(position: SIMD2<Float>, leadingControlPoint: SIMD2<Float>, topControlPoint: SIMD2<Float>, trailingControlPoint: SIMD2<Float>, bottomControlPoint: SIMD2<Float>,
                    topLeadingControlPoint: SIMD2<Float>, topTrailingControlPoint: SIMD2<Float>, bottomLeadingControlPoint: SIMD2<Float>, bottomTrailingControlPoint: SIMD2<Float>) {
            self.position = position
            self.leadingControlPoint = leadingControlPoint
            self.topControlPoint = topControlPoint
            self.trailingControlPoint = trailingControlPoint
            self.bottomControlPoint = bottomControlPoint
            self.topLeadingControlPoint = topLeadingControlPoint
            self.topTrailingControlPoint = topTrailingControlPoint
            self.bottomLeadingControlPoint = bottomLeadingControlPoint
            self.bottomTrailingControlPoint = bottomTrailingControlPoint
        }

        /// A point with its four edge control points; the corner control points sit at the point.
        public init(position: SIMD2<Float>, leadingControlPoint: SIMD2<Float>, topControlPoint: SIMD2<Float>, trailingControlPoint: SIMD2<Float>,
                    bottomControlPoint: SIMD2<Float>) {
            self.init(position: position, leadingControlPoint: leadingControlPoint, topControlPoint: topControlPoint,
                      trailingControlPoint: trailingControlPoint, bottomControlPoint: bottomControlPoint,
                      topLeadingControlPoint: position, topTrailingControlPoint: position, bottomLeadingControlPoint: position,
                      bottomTrailingControlPoint: position)
        }
    }

    /// The grid's locations: plain points (control points derived from the neighbours) or Bézier points.
    public struct Locations: Equatable, Sendable {
        package let points: [SIMD2<Float>]
        public static func points(_ points: [SIMD2<Float>]) -> Locations { Locations(points: points) }
        /// Bézier points: the positions are used, the control points derived (approximate).
        public static func bezierPoints(_ points: [BezierPoint]) -> Locations { Locations(points: points.map(\.position)) }
    }

    /// The grid's colours.
    public struct Colors: Equatable, Sendable {
        package let colors: [Color]
        public static func colors(_ colors: [Color]) -> Colors { Colors(colors: colors) }
        /// Colours already resolved.
        public static func resolvedColors(_ colors: [Color.Resolved]) -> Colors { Colors(colors: colors.map(Color.init)) }
    }

    public var width: Int
    public var height: Int
    public var locations: Locations
    public var colors: Colors
    public var background: Color
    public var smoothsColors: Bool
    public var colorSpace: Gradient.ColorSpace

    public init(width: Int, height: Int, locations: Locations, colors: Colors, background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.width = width
        self.height = height
        self.locations = locations
        self.colors = colors
        self.background = background
        self.smoothsColors = smoothsColors
        self.colorSpace = colorSpace
    }

    public init(width: Int, height: Int, points: [SIMD2<Float>], colors: [Color], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .colors(colors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, bezierPoints: [BezierPoint], colors: [Color], background: Color = .clear, smoothsColors: Bool = true, colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .colors(colors), background: background, smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, points: [SIMD2<Float>], resolvedColors: [Color.Resolved], background: Color = .clear, smoothsColors: Bool = true,
                colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .points(points), colors: .resolvedColors(resolvedColors), background: background,
                  smoothsColors: smoothsColors, colorSpace: colorSpace)
    }

    public init(width: Int, height: Int, bezierPoints: [BezierPoint], resolvedColors: [Color.Resolved], background: Color = .clear, smoothsColors: Bool = true,
                colorSpace: Gradient.ColorSpace = .device) {
        self.init(width: width, height: height, locations: .bezierPoints(bezierPoints), colors: .resolvedColors(resolvedColors), background: background,
                  smoothsColors: smoothsColors, colorSpace: colorSpace)
    }
}

extension MeshGradient: Equatable {}

extension MeshGradient: _GradientStyle {
    @MainActor package func description(in environment: EnvironmentValues, alpha: Double) -> MeshDescription {
        MeshDescription(width: width, height: height,
                        points: locations.points.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) },
                        colors: colors.colors.map { $0.resolve(in: environment).multiplyingAlpha(by: alpha) },
                        background: background.resolve(in: environment).multiplyingAlpha(by: alpha),
                        smoothsColors: smoothsColors, perceptual: colorSpace.perceptual,
                        dividesEvenCells: environment.platformProfile.isIOS)
    }

    /// Text and canvas shadings take a linear gradient of the first row's colours (approximate).
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let row = Array(colors.colors.prefix(max(width, 1)))
        return LinearGradient(colors: row.isEmpty ? [.clear] : row, startPoint: .leading, endPoint: .trailing)._resolveGradient(in: bounds, environment: environment)
    }

    package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        _fill(path, in: bounds, eoFill: eoFill, environment: environment, scale: scale, alpha: 1, into: &list)
    }

    package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, into list: inout DisplayList) {
        _stroke(path, style: style, in: bounds, environment: environment, scale: scale, alpha: 1, into: &list)
    }

    @MainActor package func _fill(_ path: Path, in bounds: CGRect, eoFill: Bool, environment: EnvironmentValues, scale: CGFloat, alpha: Double, into list: inout DisplayList) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let bitmap = _MeshCache.bitmap(description(in: environment, alpha: alpha), size: bounds.size, scale: scale)
        list.append(.save)
        list.append(.clipPath(path, eoFill: eoFill))
        list.append(.drawBitmap(bitmap, rect: bounds))
        list.append(.restore)
    }

    /// A stroke clips to the stroked outline.
    @MainActor package func _stroke(_ path: Path, style: StrokeStyle, in bounds: CGRect, environment: EnvironmentValues, scale: CGFloat, alpha: Double, into list: inout DisplayList) {
        let outline = path.strokedPath(style)
        let reach = bounds.union(outline.boundingRect)
        _fill(outline, in: reach, eoFill: false, environment: environment, scale: scale, alpha: alpha, into: &list)
    }
}

/// The last few rasterised meshes: an animated mesh re-rasterises every frame, a still one once.
@MainActor
package enum _MeshCache {
    private static var entries: [(key: MeshDescription, size: CGSize, scale: CGFloat, bitmap: DisplayBitmap)] = []

    package static func bitmap(_ mesh: MeshDescription, size: CGSize, scale: CGFloat) -> DisplayBitmap {
        if let hit = entries.first(where: { $0.key == mesh && $0.size == size && $0.scale == scale }) { return hit.bitmap }
        let bitmap = MeshRasterizer.rasterize(mesh, size: size, scale: scale)
        entries.append((mesh, size, scale, bitmap))
        if entries.count > 8 { entries.removeFirst() }
        return bitmap
    }
}

/// A gradient as a shape style: `Color.gradient` (Docs/coverage.md: 3 apps, bar and line
/// marks filled `color.gradient`), or a `Gradient` wrapped for a style. It runs from the top of
/// the bounds to the bottom. A colour's gradient is as measured on macOS 27 over 400 colours
/// (`gradient/color-gradient`, Docs/elements/Gradient.md), each channel within a level: by
/// the colour's luma (Rec. 709 weights on the encoded components) it runs from a lighter
/// colour at the top to the colour itself 70 % of the way down, or, for a light colour (luma
/// from 0.75), from the colour 30 % of the way down to a darker one at the bottom; the stops
/// are mixed in sRGB.
public struct AnyGradient: ShapeStyle, Hashable, Sendable {
    package enum Source: Hashable, Sendable {
        case gradient(Gradient)
        case color(Color)
    }
    package let source: Source

    /// A gradient from the given stops.
    public init(_ gradient: Gradient) { source = .gradient(gradient) }
    package init(color: Color) { source = .color(color) }

    /// The flat colour where a gradient cannot be drawn (the colour of a colour's gradient, the
    /// first stop of the rest).
    package var baseColor: Color? {
        switch source {
        case .color(let color): return color
        case .gradient(let gradient): return gradient.stops.first?.color
        }
    }
}

extension AnyGradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        let kind = DisplayGradient.Kind.linear(start: CGPoint(x: bounds.midX, y: bounds.minY), end: CGPoint(x: bounds.midX, y: bounds.maxY))
        switch source {
        case .gradient(let gradient):
            return DisplayGradient(kind: kind, stops: gradient.resolvedStops(in: environment))
        case .color(let color):
            return DisplayGradient(kind: kind, stops: Self.colorStops(color, in: environment))
        }
    }

    /// The stops of a colour's gradient, mixed in sRGB as they stand. A gradient of another
    /// kind made from one runs through the same stops (measured, `gradient/color-gradient-kinds`:
    /// a radial one is lighter at its centre, an angular one where it starts).
    @MainActor package static func colorStops(_ color: Color, in environment: EnvironmentValues) -> [DisplayGradient.Stop] {
        let base = color.resolve(in: environment)
        let luma = 0.2126 * base.red + 0.7152 * base.green + 0.0722 * base.blue
        // The end's channel is the colour's plus k, less a of the luma and b of the channel.
        func end(_ k: Double, _ a: Double, _ b: Double) -> RGBA {
            func channel(_ v: Double) -> Double { min(max(v + k - a * luma - b * v, 0), 1) }
            return RGBA(red: channel(base.red), green: channel(base.green), blue: channel(base.blue), alpha: base.alpha)
        }
        func stop(_ location: Double, _ color: RGBA) -> DisplayGradient.Stop { DisplayGradient.Stop(location: location, color: color) }
        if luma >= 0.75 {
            return [stop(0, base), stop(0.3, base), stop(1, end(0, 0.175, -0.075))]
        }
        let lighter = luma < 0.25 ? end(0.2, 0.16, 0.04) : luma < 0.5 ? end(0.25, 0.15, 0.10) : end(0.3, 0.14, 0.16)
        return [stop(0, lighter), stop(0.7, base), stop(1, base)]
    }
}

/// A `Gradient` used as a style draws from the top of the bounds to the bottom, as SwiftUI's.
extension Gradient: ShapeStyle {}

extension Gradient: _GradientStyle {
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient {
        AnyGradient(self)._resolveGradient(in: bounds, environment: environment)
    }
}

extension Color {
    /// A gradient from this colour, a little lighter at the top.
    public var gradient: AnyGradient { AnyGradient(color: self) }
}

extension ShapeStyle where Self == LinearGradient {
    /// A gradient from a `Gradient`'s stops, as a style.
    public static func linearGradient(_ gradient: AnyGradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        switch gradient.source {
        case .gradient(let stops): return LinearGradient(gradient: stops, startPoint: startPoint, endPoint: endPoint)
        case .color: return LinearGradient(gradient: gradient._stops, startPoint: startPoint, endPoint: endPoint)
        }
    }
}

extension AnyGradient {
    /// The stops a gradient of another kind is made from: a `Gradient`'s own (with its colour
    /// space), a colour's marked to be worked out from the colour.
    package var _stops: Gradient {
        switch source {
        case .gradient(let gradient): return gradient
        case .color(let color):
            var gradient = Gradient(colors: [color, color])
            gradient._colorSource = color
            return gradient
        }
    }
}

extension ShapeStyle where Self == RadialGradient {
    public static func radialGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadius: CGFloat = 0, endRadius: CGFloat) -> RadialGradient {
        RadialGradient(gradient: gradient._stops, center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension ShapeStyle where Self == EllipticalGradient {
    public static func ellipticalGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: gradient._stops, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

extension ShapeStyle where Self == AngularGradient {
    public static func angularGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: gradient._stops, center: center, startAngle: startAngle, endAngle: endAngle)
    }
    public static func conicGradient(_ gradient: AnyGradient, center: UnitPoint = .center, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: gradient._stops, center: center, angle: angle)
    }
}

// MARK: - Interpolation colour space

extension Gradient {
    /// The gradient with its colours interpolated in `space`: perceptually (the default of a
    /// plain gradient) or in sRGB as the stops stand (measured, `gradient/color-space`).
    public func colorSpace(_ space: Gradient.ColorSpace) -> AnyGradient {
        var gradient = self
        gradient._device = !space.perceptual
        return AnyGradient(gradient)
    }
}

extension AnyGradient {
    /// The gradient with its colours interpolated in `space`: perceptually (the default of a
    /// plain gradient) or in sRGB as the stops stand (measured, `gradient/color-space`).
    public func colorSpace(_ space: Gradient.ColorSpace) -> AnyGradient {
        switch source {
        case .gradient(let gradient): return gradient.colorSpace(space)
        case .color: return self
        }
    }
}
