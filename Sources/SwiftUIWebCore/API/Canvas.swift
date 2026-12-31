/// A view type that supports immediate mode drawing (`Docs/elements/Canvas.md`).
///
/// The renderer draws into a `GraphicsContext` that records display-list commands in the
/// canvas's coordinate space: paths are filled and stroked with colours, text is laid out with
/// the environment's font, and the context's transform, opacity and clip apply to what follows.
public struct Canvas<Symbols: View>: View {
    package var _renderer: _CanvasRenderer
    package var opaque: Bool
    /// The working colour space and storage format of the drawing (accepted: a page draws in sRGB).
    public var colorMode: ColorRenderingMode
    /// Whether the canvas may draw off the main thread (accepted: the page draws it in place).
    public var rendersAsynchronously: Bool
    /// The views the renderer can draw by tag (`resolveSymbol(id:)`).
    public var symbols: Symbols
    /// Whether the drawing is clipped to the canvas's bounds (a chart's axis labels spill over
    /// its edges, as Swift Charts' do).
    package var clipsToBounds = true

    /// Creates and configures a canvas.
    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                renderer: @escaping (inout GraphicsContext, CGSize) -> Void, @ViewBuilder symbols: () -> Symbols) {
        self._renderer = _CanvasRenderer(renderer)
        self.opaque = opaque
        self.colorMode = colorMode
        self.rendersAsynchronously = rendersAsynchronously
        self.symbols = symbols()
    }

    /// The drawing closure.
    public var renderer: (inout GraphicsContext, CGSize) -> Void {
        get { _renderer.draw }
        set { _renderer = _CanvasRenderer(newValue) }
    }

    /// Whether the canvas is fully opaque (accepted: the drawing paints over what's behind it).
    public var isOpaque: Bool {
        get { opaque }
        set { opaque = newValue }
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<Canvas<Symbols>>) -> TypedNode<Canvas<Symbols>> {
        CanvasNode(context)
    }
}

extension Canvas {
    /// A canvas whose drawing is not clipped to its bounds (Charts).
    package func _unclipped() -> Canvas { var c = self; c.clipsToBounds = false; return c }
}

extension Canvas where Symbols == EmptyView {
    /// Creates and configures a canvas without symbols.
    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false,
                renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        self.init(opaque: opaque, colorMode: colorMode, rendersAsynchronously: rendersAsynchronously, renderer: renderer) { EmptyView() }
    }
}

/// The working color space and storage format used to render a canvas.
public enum ColorRenderingMode: Hashable, Sendable {
    case nonLinear, linear, extendedLinear
}

/// Holds a canvas renderer (a class so the runtime's field reflection ignores it).
package final class _CanvasRenderer {
    package let draw: (inout GraphicsContext, CGSize) -> Void
    package init(_ draw: @escaping (inout GraphicsContext, CGSize) -> Void) { self.draw = draw }
}

/// The records a `GraphicsContext` appends to (shared by copies of the context).
@MainActor
package final class _GraphicsRecorder {
    package var list = DisplayList()
    package let environment: EnvironmentValues
    package let textEngine: any TextEngine
    package let scale: CGFloat
    /// The canvas node: images and symbols paint through nodes made under it.
    package weak var node: ViewNode?
    /// The `symbols` views, by their tags (`resolveSymbol`).
    package var symbols: [(id: AnyHashable, node: ViewNode)] = []
    /// The union of the bounds of the operations recorded since a `drawLayer` began (the box
    /// its layer is composited over; a text's ink is not in the list's own extent).
    package var extent = CGRect.null
    /// Whether an operation blended with a mode that reads or erases the destination's alpha
    /// (the Porter-Duff operators): the drawing's destination is the canvas's own layer, as in
    /// SwiftUI, so the canvas paints in a group and not straight onto what is under it.
    package var blendsWithOwnLayer = false
    /// Whether the drawing is a chart's: a mark's shadow blurs at its radius on a Mac too.
    package var drawsChart = false
    /// How far right and down of its drawing's origin, which is on the pixel grid, the canvas
    /// itself starts.
    package var pastPixel = CGSize.zero

    package init(environment: EnvironmentValues, textEngine: any TextEngine, scale: CGFloat) {
        self.environment = environment
        self.textEngine = textEngine
        self.scale = scale
    }
}

/// An immediate-mode drawing destination, and its current state.
public struct GraphicsContext {
    package let recorder: _GraphicsRecorder
    /// The current transform from the context's space to the canvas's. Assigning it replaces
    /// what `translateBy`, `scaleBy`, `rotate` and `concatenate` built up (measured,
    /// `canvas/shading-forms`).
    public var transform: CGAffineTransform {
        get { _ctm.concatenating(_base.inverted()) }
        set { _ctm = newValue.concatenating(_base) }
    }
    /// The transform from the context's space to the window's, which drawing goes through.
    package var _ctm: CGAffineTransform = .identity
    /// The canvas's own place in the window: where an identity `transform` draws.
    package var _base: CGAffineTransform = .identity
    /// The opacity of drawing that follows.
    public var opacity: Double = 1
    /// The blend mode of drawing that follows: each operation composites with it.
    public var blendMode: BlendMode = .normal
    /// Layers from `clipToLayer`: each masks the drawing that follows by its alpha, or, when
    /// `inverse`, by what its alpha leaves uncovered.
    package var layerMasks: [(commands: [DisplayCommand], inverse: Bool)] = []
    /// Clips accumulated on this context, in the canvas's space.
    package var clips: [(Path, Bool)] = []
    /// The bounding rectangle of the clips of the context a `drawLayer` layer was made from:
    /// the layer reports it, and the clips themselves apply once, to the finished layer.
    package var inheritedClipBounds: CGRect? = nil
    /// Filters applied to each operation that follows (`addFilter`), in order.
    package var filters: [Filter] = []
    /// The environment of the canvas view.
    public var environment: EnvironmentValues { _runOnMainActor(recorder) { $0.environment } }

    package init(recorder: _GraphicsRecorder) { self.recorder = recorder }

    /// A color or pattern that you can use to outline or fill paths and shapes.
    public struct Shading: Sendable {
        package enum Kind: Sendable {
            case color(Color), foreground, background
            /// Gradients in the context's space (transformed when drawn).
            case linear(Gradient, start: CGPoint, end: CGPoint)
            case radial(Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
            case conic(Gradient, center: CGPoint, angle: Angle)
            /// A shape style resolved against the drawn path's bounds.
            case style(any ShapeStyle)
            /// An image repeated across the filled area, in the context's space.
            case tiled(Image, origin: CGPoint, sourceRect: CGRect, scale: CGFloat)
            /// Shadings for the layers of a symbol, the first for anything else.
            case palette([Shading])
        }
        package let kind: Kind
        /// `GradientOptions.linearColor`: the gradient's colours mix in linear sRGB.
        package var linearColor = false
        /// `GradientOptions.repeat` and `.mirror`: how the gradient goes on outside its ends on
        /// an iPhone (a Mac draws neither).
        package enum Spread: Sendable { case none, `repeat`, mirror }
        package var spread = Spread.none

        /// The shading that paths, text and one-layer images draw with: a palette's first.
        package var primary: Shading {
            if case .palette(let shadings) = kind { return shadings.first?.primary ?? .foreground }
            return self
        }

        /// A shading that fills with an image repeated from `origin` at `scale`.
        public static func tiledImage(_ image: Image, origin: CGPoint = .zero, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) -> Shading {
            Shading(kind: .tiled(image, origin: origin, sourceRect: sourceRect, scale: scale))
        }

        public static func color(_ color: Color) -> Shading { Shading(kind: .color(color)) }
        public static var foreground: Shading { Shading(kind: .foreground) }
        public static var backgroundStyle: Shading { Shading(kind: .background) }
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) -> Shading {
            // Measured on macOS 27.0.1 (color/spaces): this form reads Display P3 components as
            // linear sRGB ones; `.color(Color(.displayP3, ...))` converts them as a view does.
            Shading(kind: .color(Color(colorSpace == .displayP3 ? .sRGBLinear : colorSpace, red: red, green: green, blue: blue, opacity: opacity)))
        }
        /// A grey of `white` (0 black, 1 white).
        public static func color(_ colorSpace: Color.RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) -> Shading {
            // A Display P3 white reads as a linear one too (0.5 paints 188).
            Shading(kind: .color(Color(colorSpace == .displayP3 ? .sRGBLinear : colorSpace, white: white, opacity: opacity)))
        }
        public static func linearGradient(_ gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint, options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .linear(gradient, start: startPoint, end: endPoint), linearColor: options.contains(.linearColor), spread: options._spread)
        }
        public static func radialGradient(_ gradient: Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .radial(gradient, center: center, startRadius: startRadius, endRadius: endRadius), linearColor: options.contains(.linearColor), spread: options._spread)
        }
        public static func conicGradient(_ gradient: Gradient, center: CGPoint, angle: Angle = .zero, options: GradientOptions = GradientOptions()) -> Shading {
            Shading(kind: .conic(gradient, center: center, angle: angle), linearColor: options.contains(.linearColor))
        }
        public static func style<S: ShapeStyle>(_ style: S) -> Shading { Shading(kind: .style(style)) }

        /// The flat colour of a colour shading (gradients resolve through `gradient`).
        @MainActor package func resolve(in environment: EnvironmentValues) -> RGBA {
            switch kind {
            case .color(let color): return color.resolve(in: environment)
            case .foreground: return (environment.foregroundColor ?? .primary).resolve(in: environment)
            case .background: return Color.white.resolve(in: environment)
            case .style(let style): return style.resolveColor(in: environment)
            case .linear, .radial, .conic, .tiled: return Color.primary.resolve(in: environment)
            case .palette: return primary.resolve(in: environment)
            }
        }

        /// Whether this is a gradient given in the context's points that `transform` changes
        /// in more than place, turn and size, so that it has to be drawn in the context's
        /// space. A radial one under an axis-aligned scale is an elliptical one instead.
        package func followsContext(_ transform: CGAffineTransform) -> Bool {
            let across = transform.a * transform.a + transform.b * transform.b, down = transform.c * transform.c + transform.d * transform.d
            let determinant = transform.a * transform.d - transform.b * transform.c
            guard abs(determinant) > 1e-9 else { return false }
            let similar = abs(transform.a * transform.c + transform.b * transform.d) < 1e-9 * max(across, down) && abs(across - down) < 1e-9 * max(across, down)
            switch kind {
            case .linear: return !similar
            case .radial: return !similar && !(transform.b == 0 && transform.c == 0)
            case .conic: return !similar || determinant < 0
            case .palette: return primary.followsContext(transform)
            case .style(let style):
                // A gradient style is laid out in the path's own box and transformed with the
                // context like the others (measured, `canvas/gradient-strokes`: under a shear
                // its circles are slanted ellipses). A move and an even scale change nothing.
                let base = (style as? AnyShapeStyle)?.base ?? style
                guard base._asColor == nil, !(base is HierarchicalShapeStyle), base is any _GradientStyle else { return false }
                return !(transform.b == 0 && transform.c == 0 && transform.a == transform.d && transform.a > 0)
            default: return false
            }
        }

        /// The gradient a gradient shading paints, in the canvas's absolute space: the
        /// context's points through `transform`, a style against the path's `bounds`.
        @MainActor package func gradient(bounds: CGRect, transform: CGAffineTransform, environment: EnvironmentValues) -> DisplayGradient? {
            let magnitude = (transform.a * transform.a + transform.b * transform.b).squareRoot()
            func stops(_ gradient: Gradient) -> [DisplayGradient.Stop] {
                linearColor ? gradient.resolvedLinearColorStops(in: environment) : gradient.resolvedDeviceStops(in: environment)
            }
            // An iPhone repeats or mirrors a linear or radial shading over what it fills
            // (measured on iOS 27.2, `ios/drawing/gradient-options`); a Mac does neither.
            let spreads = spread != .none && environment.platformProfile.isIOS
            switch kind {
            case .linear(let gradient, let start, let end):
                let plain = DisplayGradient(kind: .linear(start: start.applying(transform), end: end.applying(transform)), stops: stops(gradient))
                return spreads ? Self.spreading(plain, mirrored: spread == .mirror, over: bounds) : plain
            case .radial(let gradient, let center, let r0, let r1):
                // Under a scale that differs by axis the circles are ellipses, as the shape
                // is (measured, `canvas/stroke-forms`).
                if transform.b == 0, transform.c == 0, transform.a != 0, abs(abs(transform.a) - abs(transform.d)) > 1e-9 {
                    let across = abs(transform.a)
                    return DisplayGradient(kind: .elliptical(center: center.applying(transform), startRadius: r0 * across, endRadius: r1 * across,
                                                             aspect: abs(transform.d) / across),
                                           stops: stops(gradient))
                }
                let plain = DisplayGradient(kind: .radial(center: center.applying(transform), startRadius: r0 * magnitude, endRadius: r1 * magnitude),
                                            stops: stops(gradient))
                return spreads ? Self.spreading(plain, mirrored: spread == .mirror, over: bounds) : plain
            case .conic(let gradient, let center, let angle):
                return DisplayGradient(kind: .angular(center: center.applying(transform), startAngle: angle.radians + _atan2(Double(transform.b), Double(transform.a))),
                                       stops: stops(gradient))
            case .style(let style):
                // An erased flat style stays a colour: a one-stop gradient paints nothing in Canvas2D.
                let base = (style as? AnyShapeStyle)?.base ?? style
                guard base._asColor == nil, !(base is HierarchicalShapeStyle), let gradient = base as? any _GradientStyle else { return nil }
                return gradient._resolveGradient(in: bounds, environment: environment)
            case .color, .foreground, .background, .tiled:
                return nil
            case .palette:
                return primary.gradient(bounds: bounds, transform: transform, environment: environment)
            }
        }

        /// `gradient` drawn again and again over `bounds` (a little past it, for a stroke's
        /// width): the stops laid out once for each period the box reaches, every other
        /// period backwards when mirrored. The painters know one run of stops between two
        /// ends, so the ends move out to whole periods. A gradient with no length, or one
        /// the box holds more than 256 times, is left as it is.
        package static func spreading(_ gradient: DisplayGradient, mirrored: Bool, over bounds: CGRect) -> DisplayGradient {
            let box = bounds.insetBy(dx: -32, dy: -32)
            let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)]
            guard gradient.stops.count > 1, !box.isNull, !box.isInfinite else { return gradient }
            func period(_ n: Int) -> [DisplayGradient.Stop] {
                mirrored && n % 2 != 0 ? gradient.stops.reversed().map { DisplayGradient.Stop(location: 1 - $0.location, color: $0.color) } : gradient.stops
            }
            func run(from first: Int, to last: Int) -> [DisplayGradient.Stop] {
                let count = Double(last - first + 1)
                return (first...last).flatMap { n in period(n).map { DisplayGradient.Stop(location: (Double(n - first) + $0.location) / count, color: $0.color) } }
            }
            switch gradient.kind {
            case .linear(let start, let end):
                let dx = end.x - start.x, dy = end.y - start.y
                let length = dx * dx + dy * dy
                guard length > 1e-9 else { return gradient }
                let along = corners.map { Double((($0.x - start.x) * dx + ($0.y - start.y) * dy) / length) }
                let first = Int((along.min() ?? 0).rounded(.down)), last = Int((along.max() ?? 1).rounded(.up)) - 1
                guard last >= first, last - first < 256 else { return gradient }
                return DisplayGradient(kind: .linear(start: CGPoint(x: start.x + dx * CGFloat(first), y: start.y + dy * CGFloat(first)),
                                                     end: CGPoint(x: start.x + dx * CGFloat(last + 1), y: start.y + dy * CGFloat(last + 1))),
                                       stops: run(from: first, to: last))
            case .radial(let center, let startRadius, let endRadius):
                let step = endRadius - startRadius
                guard step > 1e-6 else { return gradient }
                let reach = corners.map { (($0.x - center.x) * ($0.x - center.x) + ($0.y - center.y) * ($0.y - center.y)).squareRoot() }.max() ?? endRadius
                let first = -Int((startRadius / step).rounded(.up)), last = max(Int(((reach - startRadius) / step).rounded(.up)) - 1, 0)
                guard last - first < 256 else { return gradient }
                // The run starts at or inside the centre: what lies inside it is cut off.
                let inner = startRadius + step * CGFloat(first), outer = startRadius + step * CGFloat(last + 1)
                let all = run(from: first, to: last)
                guard inner < -1e-6 else { return DisplayGradient(kind: .radial(center: center, startRadius: max(inner, 0), endRadius: outer), stops: all) }
                let cut = Double(-inner / (outer - inner))
                var kept: [DisplayGradient.Stop] = []
                for (a, b) in zip(all, all.dropFirst()) where b.location > cut && a.location <= cut {
                    let t = b.location > a.location ? (cut - a.location) / (b.location - a.location) : 1
                    func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
                    kept = [DisplayGradient.Stop(location: 0, color: RGBA(red: mix(a.color.red, b.color.red), green: mix(a.color.green, b.color.green),
                                                                        blue: mix(a.color.blue, b.color.blue), alpha: mix(a.color.alpha, b.color.alpha)))]
                }
                kept += all.filter { $0.location > cut }.map { DisplayGradient.Stop(location: ($0.location - cut) / (1 - cut), color: $0.color) }
                return DisplayGradient(kind: .radial(center: center, startRadius: 0, endRadius: outer), stops: kept)
            default:
                return gradient
            }
        }
    }

    /// Options for gradient shadings. `.linearColor` mixes the colours in linear sRGB; `.repeat`
    /// and `.mirror` change nothing on macOS 27.0.1 (measured, `canvas/gradient-options`). On
    /// iOS 27.2 (`ios/drawing/gradient-options`) a linear or radial shading with `.repeat`
    /// starts again at each end, inwards from a radial one's start radius too, and with
    /// `.mirror`, alone or with `.repeat`, runs back and forth; a conic one is unchanged.
    public struct GradientOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let `repeat` = GradientOptions(rawValue: 1)
        public static let mirror = GradientOptions(rawValue: 2)
        public static let linearColor = GradientOptions(rawValue: 4)
        var _spread: Shading.Spread { contains(.mirror) ? .mirror : contains(.repeat) ? .repeat : .none }
    }

    // MARK: Transforms

    public mutating func translateBy(x: CGFloat, y: CGFloat) { _ctm = _ctm.translatedBy(x: x, y: y) }
    public mutating func scaleBy(x: CGFloat, y: CGFloat) { _ctm = _ctm.scaledBy(x: x, y: y) }
    public mutating func rotate(by angle: Angle) { _ctm = _ctm.rotated(by: CGFloat(angle.radians)) }
    public mutating func concatenate(_ matrix: CGAffineTransform) { _ctm = matrix.concatenating(_ctm) }

    // MARK: Clipping

    /// Adds a clip to the context, in the context's current space. With the `inverse` option
    /// the drawing is kept outside the path instead: a mask of everything but the path's fill,
    /// which leaves `clipBoundingRect` as it was, as SwiftUI does (`canvas/clip-inverse`).
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions()) {
        let placed = path.applying(_ctm)
        if options.contains(.inverse) {
            layerMasks.append((commands: [.fillPath(placed, RGBA(r: 0, g: 0, b: 0), eoFill: style.isEOFilled)], inverse: true))
        } else {
            clips.append((placed, style.isEOFilled))
        }
    }

    /// Options that affect the use of clip shapes.
    public struct ClipOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let inverse = ClipOptions(rawValue: 1)
    }

    /// The bounding rectangle of the intersection of all current clip shapes.
    public var clipBoundingRect: CGRect {
        var result: CGRect? = inheritedClipBounds
        for (path, _) in clips { result = result.map { $0.intersection(path.boundingRect) } ?? path.boundingRect }
        return result ?? CGRect(x: -CGFloat.infinity, y: -CGFloat.infinity, width: CGFloat.infinity, height: CGFloat.infinity)
    }

    // MARK: Drawing

    /// Records one operation inside the context's state: its opacity group, its clips, and the
    /// filters and blend mode as effect groups over `bounds` (each operation on its own, as
    /// SwiftUI applies them).
    ///
    /// `coverage` is the shape a fill or stroke covers. Core Graphics composites inside the shape
    /// only, which matters for the blend modes that change the canvas where the source is clear
    /// (`copy`, `sourceIn`, `sourceOut`, `destinationIn`, `destinationAtop`): their blend group
    /// composites over its whole bounds, so the shape is a clip around it.
    @MainActor private func withState(bounds: CGRect = .zero, coverage: (path: Path, eoFill: Bool)? = nil, _ body: (inout DisplayList) -> Void) {
        if !bounds.isEmpty { recorder.extent = recorder.extent.union(bounds) }
        let needsGroup = opacity < 1
        let confined = confinesBlend ? coverage : nil
        if blendMode._displayMode?._readsDestinationAlpha == true { recorder.blendsWithOwnLayer = true }
        let needsClip = !clips.isEmpty || confined != nil
        if needsClip {
            recorder.list.append(.save)
            for (path, eo) in clips { recorder.list.append(.clipPath(path, eoFill: eo)) }
            if let confined { recorder.list.append(.clipPath(confined.path, eoFill: confined.eoFill)) }
        }
        var stages: [EffectStage] = []
        var projection = CGAffineTransform.identity
        for filter in filters {
            switch filter.kind {
            case .transform(let matrix): projection = projection.concatenating(matrix)
            case .threshold(let min, let max, let color):
                // The filter's colour where the alpha is in range: its own alpha is an opacity
                // group around the cut.
                let resolved = color.resolve(in: environment)
                if resolved.alpha < 1 { stages.append(.effect(.opacity(resolved.alpha))) }
                let low = Self.thresholdMatrix(resolved, over: min, inclusive: true)
                if max < 1 {
                    stages.append(.band(low: low, above: Self.thresholdMatrix(resolved, over: max, inclusive: false)))
                } else {
                    stages.append(.effect(.filter(.colorMatrix(low))))
                }
            default: stages.append(.effect(filter.effect(in: environment)))
            }
        }
        // A projection is about the canvas's origin, not the window's (measured,
        // `canvas/shading-forms`: a shear keeps the canvas's corner where it is).
        if projection != .identity { projection = _base.inverted().concatenating(projection).concatenating(_base) }
        // The blend mode is the outermost group: the operation is finished first (its filters,
        // the layer masks, the context's opacity) and then blended with the canvas, as SwiftUI
        // does (`canvas/blend-effects`). Inside another group it would blend with that group's
        // empty layer, which is no blend at all.
        var blending = PaintContext(origin: .zero, scale: recorder.scale)
        if let mode = blendMode._displayMode, mode != .normal { blending.effects = [.blend(mode)] }
        let alpha = opacity, masks = layerMasks
        blending.withEffects(bounds.applying(projection), into: &recorder.list) { list in
            if needsGroup { list.append(.beginGroup(opacity: alpha)) }
            for mask in masks {
                list.append(.beginMask(bounds: bounds))
                if mask.inverse {
                    // An inverse layer masks by one minus its alpha (measured, `canvas/clip-layer`):
                    // the mask is the operation's whole box with the layer erased from it, in ops
                    // every painter already has. The box is a point wider than the operation so its
                    // own antialiased edge never thins the drawing's.
                    let cover = bounds.insetBy(dx: -1, dy: -1)
                    list.append(.fillRect(cover, RGBA(r: 0, g: 0, b: 0)))
                    list.append(.beginBlend(.destinationOut, bounds: cover))
                    list.commands += mask.commands
                    list.append(.endGroup)
                } else {
                    list.commands += mask.commands
                }
                list.append(.beginMasked)
            }
            if projection == .identity {
                record(stages[...], bounds: bounds, into: &list, body)
            } else {
                record(stages[...], bounds: bounds.applying(projection), into: &list) { list in
                    list.append(.save)
                    list.append(.concat(projection))
                    body(&list)
                    list.append(.restore)
                }
            }
            for _ in masks { list.append(.endGroup) }
            if needsGroup { list.append(.endGroup) }
        }
        if needsClip { recorder.list.append(.restore) }
    }

    /// One step between an operation and the canvas, outermost first: an effect group, or an
    /// alpha threshold with an upper bound, which needs the operation's drawing twice.
    private enum EffectStage {
        case effect(PendingEffect)
        case band(low: ColorMatrix, above: ColorMatrix)
    }

    /// Records `body` inside the stages' groups and returns the box they cover (null when the
    /// body drew nothing). Each group's box takes in what the groups inside it spread to: a
    /// colour matrix around a blur filters the blur's whole halo, not only the drawing's own box
    /// (a painter filters a group within its box and composites the rest as it is). A band is
    /// the drawing cut at its lower alpha, masked by what is left of its box when the drawing
    /// cut at its upper alpha is erased from it: ops every painter has.
    @MainActor @discardableResult
    private func record(_ stages: ArraySlice<EffectStage>, bounds: CGRect, into list: inout DisplayList, _ body: (inout DisplayList) -> Void) -> CGRect {
        let split = stages.firstIndex { if case .band = $0 { return true } else { return false } } ?? stages.endIndex
        let effects: [PendingEffect] = stages[..<split].compactMap { if case .effect(let effect) = $0 { return effect } else { return nil } }
        var inner = DisplayList()
        var box: CGRect
        if split < stages.endIndex, case .band(let low, let above) = stages[split] {
            var content = DisplayList()
            let covered = record(stages[(split + 1)...], bounds: bounds, into: &content, body)
            guard !content.commands.isEmpty, !covered.isNull else { return .null }
            box = covered.insetBy(dx: -1, dy: -1)
            inner.append(.beginMask(bounds: box))
            inner.append(.fillRect(box, RGBA(r: 0, g: 0, b: 0)))
            inner.append(.beginBlend(.destinationOut, bounds: box))
            inner.append(.beginFilter(.colorMatrix(above), bounds: box))
            inner.commands += content.commands
            inner.append(.endGroup)
            inner.append(.endGroup)
            inner.append(.beginMasked)
            inner.append(.beginFilter(.colorMatrix(low), bounds: box))
            inner.commands += content.commands
            inner.append(.endGroup)
            inner.append(.endGroup)
        } else {
            // The body paints first so the groups can cover what it paints outside `bounds` (a
            // stroke wider than its frame is filtered whole).
            body(&inner)
            guard !inner.commands.isEmpty else { return .null }
            let painted = inner.paintedExtent()
            box = painted.isNull ? bounds : bounds.union(painted)
        }
        guard !effects.isEmpty else {
            list.commands += inner.commands
            return box
        }
        // SwiftUI's renderer draws a canvas: the shadow of one simple shape blurs half as wide
        // (`PaintContext.rasterized`, `canvas/shadow`). An iPhone's blurs it at the radius
        // like any other drawing's (iOS 27.2, `ios/drawing/canvas-shadow`: 3.05 % of pixels
        // with the Mac's rule, 0.00 % without). So does a chart mark's (`charts/mark-shadows`).
        let narrow = split == stages.endIndex && effects.contains { if case .shadow = $0 { return true } else { return false } }
            && PaintContext.drawsOneSimpleShape(inner.commands) && !recorder.environment.platformProfile.isIOS && !recorder.drawsChart
        var begins: [DisplayCommand] = []
        for effect in effects.reversed() {
            begins.append(effect.begin(bounds: box, narrowShadow: narrow, strokeWidth: narrow ? PaintContext.simpleStrokeWidth(inner.commands) : nil))
            switch effect {
            case .filter(.blur(let radius, let opaque)) where !opaque:
                box = box.insetBy(dx: -(radius * 3).rounded(.up), dy: -(radius * 3).rounded(.up))
            case .shadow(_, let radius, let offset):
                let reach = (radius * 3).rounded(.up)
                box = box.union(box.offsetBy(dx: offset.width, dy: offset.height).insetBy(dx: -reach, dy: -reach))
            default: break
            }
        }
        list.commands += begins.reversed()
        list.commands += inner.commands
        for _ in effects { list.append(.endGroup) }
        return box
    }

    /// How steeply an alpha threshold turns on. SwiftUI's cut across a 60 pt fade from clear to
    /// opaque is a single part-covered pixel at 2x (`canvas/alpha-threshold`), under 1/120 in
    /// alpha; this ramp is two 8-bit alpha levels wide.
    private static let thresholdSlope = 128.0

    /// A colour matrix that paints `color` (opaque) where the alpha is over `edge` and nothing
    /// under it. `inclusive` puts the ramp just below the edge, so an alpha equal to it passes
    /// whole (a minimum); otherwise just above it, so an alpha equal to it does not (a maximum).
    private static func thresholdMatrix(_ color: RGBA, over edge: Double, inclusive: Bool) -> ColorMatrix {
        let slope = thresholdSlope
        return ColorMatrix([0, 0, 0, 0, color.red,
                            0, 0, 0, 0, color.green,
                            0, 0, 0, 0, color.blue,
                            0, 0, 0, slope, (inclusive ? 1 : 0) - slope * edge])
    }

    /// Whether the blend mode changes the canvas where the source is clear, so that a fill or
    /// stroke is confined to its shape by a clip (see `withState`).
    ///
    /// Not under a filter: a filtered operation is a picture of its own (a blur reaches past the
    /// shape), composited over its bounds.
    private var confinesBlend: Bool { filters.isEmpty && (blendMode._displayMode?._changesDestinationUnderClearSource ?? false) }

    /// The colour a fill or stroke paints with: `clear` erases under the whole shape whatever
    /// the colour's alpha, so its source is opaque.
    private func ink(_ color: RGBA) -> RGBA { blendMode == .clear ? RGBA(r: 0, g: 0, b: 0) : color }

    /// Appends commands recorded in another space, `base` mapping the context's untransformed
    /// space into it (a text run's glyphs for a text renderer): drawn through the context's
    /// transform, opacity and clips.
    @MainActor package func _appendRecorded(_ commands: [DisplayCommand], from base: CGAffineTransform, bounds: CGRect) {
        guard opacity > 0, !commands.isEmpty else { return }
        let delta = base.inverted().concatenating(_ctm)
        withState(bounds: bounds.applying(_ctm)) { list in
            if delta == .identity {
                list.commands.append(contentsOf: commands)
            } else {
                list.append(.save)
                list.append(.concat(delta))
                list.commands.append(contentsOf: commands)
                list.append(.restore)
            }
        }
    }

    /// Fills a path with the given shading.
    @MainActor private func _fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        let shading = shading.primary
        guard opacity > 0 else { return }
        let transformed = path.applying(_ctm)
        if case .tiled(let image, let origin, let sourceRect, let scale) = shading.kind {
            // The image repeated over the path: a clip to the path, then the image tiled across
            // the clip's bounds from the origin.
            let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
            if sourceRect.standardized != unit {
                let draws = tileDraws(image, origin: origin, sourceRect: sourceRect.standardized, scale: scale, over: transformed.boundingRect)
                guard !draws.isEmpty else { return }
                withState(bounds: transformed.boundingRect) { list in
                    list.append(.save)
                    list.append(.clipPath(transformed, eoFill: style.isEOFilled))
                    for (cell, draw) in draws {
                        list.append(.save)
                        list.append(.clipRect(cell))
                        list.append(.drawImage(draw))
                        list.append(.restore)
                    }
                    list.append(.restore)
                }
                return
            }
            guard let draw = resolvedImage(image, in: CGRect(origin: origin, size: .zero), scale: scale, tiling: transformed.boundingRect) else { return }
            withState(bounds: transformed.boundingRect) { list in
                list.append(.save)
                list.append(.clipPath(transformed, eoFill: style.isEOFilled))
                list.append(.drawImage(draw))
                list.append(.restore)
            }
            return
        }
        // `clear` erases under the whole shape whatever the gradient's alpha (measured,
        // canvas/blend-sources), so a gradient erases as a colour does.
        // A gradient shading is laid out in the context's space and transformed with it: under
        // a shear, an uneven scale or a mirror its circles are ellipses, its sweep is slanted
        // or runs the other way, and its lines of one colour stay along the context's axes
        // (measured, `canvas/gradient-transforms`). There the fill is drawn in that space.
        // A style with shadows casts them as a shape's style does when it is one of several:
        // at half the radius, a drop shadow moved down (measured, `paint/shadow-targets`).
        if blendMode != .clear, case .style(let shadingStyle) = shading.kind, let shadowed = ((shadingStyle as? AnyShapeStyle)?.base ?? shadingStyle) as? any _ShadowedStyle {
            paintShadowed(path, eoFill: style.isEOFilled, stroked: false, style: shadowed)
            return
        }
        if blendMode != .clear, shading.followsContext(_ctm),
           let gradient = shading.gradient(bounds: path.boundingRect, transform: .identity, environment: environment) {
            let matrix = _ctm
            withState(bounds: transformed.boundingRect, coverage: (transformed, style.isEOFilled)) { list in
                list.append(.save)
                list.append(.concat(matrix))
                list.append(.fillGradient(path, gradient, eoFill: style.isEOFilled))
                list.append(.restore)
            }
            return
        }
        if blendMode != .clear, let gradient = shading.gradient(bounds: transformed.boundingRect, transform: _ctm, environment: environment) {
            withState(bounds: transformed.boundingRect, coverage: (transformed, style.isEOFilled)) { $0.append(.fillGradient(transformed, gradient, eoFill: style.isEOFilled)) }
            return
        }
        let color = ink(shading.resolve(in: environment))
        if confinesBlend {
            // The shape is the clip: the colour fills its box, so the shape's edge is covered
            // once (by the clip), not twice.
            let box = transformed.boundingRect
            withState(bounds: box, coverage: (transformed, style.isEOFilled)) { $0.append(.fillRect(box.insetBy(dx: -1, dy: -1), color)) }
            return
        }
        // Under a shadow, a rectangle, rounded rectangle or circle in a turned context stays the
        // simple shape it is (its outline is slanted once transformed): the renderer blurs its
        // shadow half as wide at any angle (measured, `effects/shadow-shapes`).
        let turned = abs(_ctm.b) > 1e-9 && abs(_ctm.a) > 1e-9
        let shadowed = filters.contains { if case .shadow = $0.kind { return true } else { return false } }
        if turned, shadowed, path.isRoundedRectangle {
            let matrix = _ctm
            withState(bounds: transformed.boundingRect) { list in
                list.append(.save)
                list.append(.concat(matrix))
                list.append(.fillPath(path, color, eoFill: style.isEOFilled))
                list.append(.restore)
            }
            return
        }
        withState(bounds: transformed.boundingRect) { $0.append(.fillPath(transformed, color, eoFill: style.isEOFilled)) }
    }

    /// Strokes a path with the given shading and line width.
    @MainActor private func _stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) {
        stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth))
    }

    /// Paints `outline` (in the context's space) in a style with shadows. Under a transform
    /// that is more than a move the whole is drawn in the context's space, so the shadow's
    /// move and blur turn and scale with it (measured, `canvas/style-strokes`: under a quarter
    /// turn a shadow moved along x falls down the page).
    @MainActor private func paintShadowed(_ outline: Path, eoFill: Bool, stroked: Bool, style shadowed: any _ShadowedStyle) {
        let environment = environment, matrix = _ctm
        let moved = matrix.a == 1 && matrix.b == 0 && matrix.c == 0 && matrix.d == 1
        let drawn = moved ? outline.applying(matrix) : outline
        withState(bounds: outline.applying(matrix).boundingRect.insetBy(dx: -40, dy: -40), coverage: nil) { list in
            if !moved { list.append(.save); list.append(.concat(matrix)) }
            // A gradient under the shadows is laid out in the outline's box; an inner shadow
            // on one is not drawn in a Mac's canvas (measured, `paint/shadow-bases`); on an
            // iPhone it is, as a fill's (`ios/drawing/shadow-bases`).
            var root: any ShapeStyle = shadowed._shadowBase
            while let next = root as? any _ShadowedStyle { root = next._shadowBase }
            if root is any _GradientStyle, !shadowed._castsDrop, !environment.platformProfile.isIOS {
                AnyShapeStyle(root)._fill(drawn, in: drawn.boundingRect, eoFill: eoFill, environment: environment, scale: 1, into: &list)
            } else {
                shadowed._paintShadowed(drawn, eoFill: eoFill, bounds: drawn.boundingRect, nested: true, stroked: stroked, coverage: nil, environment: environment, into: &list) { list, base in
                    if base is any _GradientStyle {
                        AnyShapeStyle(base)._fill(drawn, in: drawn.boundingRect, eoFill: eoFill, environment: environment, scale: 1, into: &list)
                    } else {
                        list.append(.fillPath(drawn, base.resolveColor(in: environment), eoFill: eoFill))
                    }
                }
            }
            if !moved { list.append(.restore) }
        }
    }

    /// Strokes a path with the given shading and stroke style.
    @MainActor private func _stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        guard opacity > 0 else { return }
        if blendMode != .clear, case .style(let shadingStyle) = shading.kind {
            // A stroke in a style with shadows: its outline casts them (`canvas/style-strokes`).
            if let shadowed = ((shadingStyle as? AnyShapeStyle)?.base ?? shadingStyle) as? any _ShadowedStyle {
                paintShadowed(path.strokedPath(style), eoFill: false, stroked: true, style: shadowed)
                return
            }
            // A gradient style on a stroke is laid out in the path's own box and turned with
            // the context, as on a fill (`canvas/style-strokes`).
            if shading.followsContext(_ctm), let gradient = shading.gradient(bounds: path.boundingRect, transform: .identity, environment: environment) {
                let matrix = _ctm, outline = path.strokedPath(style).applying(matrix)
                withState(bounds: outline.boundingRect, coverage: (outline, false)) { list in
                    list.append(.save)
                    list.append(.concat(matrix))
                    list.append(.strokeGradient(path, style: style, gradient))
                    list.append(.restore)
                }
                return
            }
        }
        // A stroke is drawn in the context's space and transformed with it: under a scale
        // that differs by axis, or a shear, its width differs by direction (a 4 pt line in a
        // context scaled 2 × 1 is 8 pt wide on the upright sides and 4 pt on the level ones;
        // measured, `canvas/stroke-forms`). A line width has one value, so there the outline
        // of the stroke is filled.
        let across = _ctm.a * _ctm.a + _ctm.b * _ctm.b
        let along = _ctm.c * _ctm.c + _ctm.d * _ctm.d
        let slant = _ctm.a * _ctm.c + _ctm.b * _ctm.d
        if abs(across - along) > 1e-9 * max(across, along, 1) || abs(slant) > 1e-9 * max(across, along, 1) {
            _fill(path.strokedPath(style), with: shading)
            return
        }
        let color = ink(shading.resolve(in: environment))
        let scale = (_ctm.a * _ctm.a + _ctm.b * _ctm.b).squareRoot()
        var scaled = style
        scaled.lineWidth = style.lineWidth * (scale > 0 ? scale : 1)
        let transformed = path.applying(_ctm)
        let bounds = transformed.boundingRect.insetBy(dx: -scaled.lineWidth, dy: -scaled.lineWidth)
        if blendMode != .clear, let gradient = shading.gradient(bounds: transformed.boundingRect, transform: _ctm, environment: environment) {
            withState(bounds: bounds, coverage: confinesBlend ? (transformed.strokedPath(scaled), false) : nil) { $0.append(.strokeGradient(transformed, style: scaled, gradient)) }
            return
        }
        if confinesBlend {
            withState(bounds: bounds, coverage: (transformed.strokedPath(scaled), false)) { $0.append(.fillRect(bounds.insetBy(dx: -1, dy: -1), color)) }
            return
        }
        withState(bounds: bounds) { $0.append(.strokePath(transformed, style: scaled, color)) }
    }

    /// Draws a text view, positioned by an anchor point.
    @MainActor private func _draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        let resolved = resolve(text)
        let size = resolved.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
        draw(resolved, in: CGRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height))
    }

    /// Draws a text view, wrapped and positioned at the top leading corner of a rectangle.
    @MainActor private func _draw(_ text: Text, in rect: CGRect) {
        draw(resolve(text), in: rect)
    }

    @MainActor private func _draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        let size = text.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
        // Drawn as it was measured, without a width: laying the text out again in exactly its
        // own width can truncate it when the engine's two answers differ by a rounding.
        _draw(text, in: CGRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height), unconstrained: true)
    }

    /// Draws resolved text into a rectangle (wrapped at its width, from its top leading corner).
    @MainActor private func _draw(_ text: ResolvedText, in rect: CGRect, unconstrained: Bool = false) {
        guard opacity > 0 else { return }
        let layout = text.layout(width: rect.width.isFinite && !unconstrained ? rect.width : nil)
        let isTranslation = _ctm.a == 1 && _ctm.b == 0 && _ctm.c == 0 && _ctm.d == 1
        // A shading set on the resolved text replaces its runs' own colours (`.foreground`, the
        // default, keeps them).
        let shading: RGBA? = text._shading.map { $0.resolve(in: environment) }
        var bounds = rect.applying(_ctm)
        if blendMode == .clear || confinesBlend {
            // Measured (canvas/blend-sources, and a probe at 10, 17, 24 and 40 pt): a mode that
            // changes the canvas where the source is clear works on a box far larger than the
            // text, each line's glyphs with the font's own bounding box around them: two font
            // sizes above and below the baseline, one before the first glyph, and 2.23 past the
            // last glyph's origin (1.66 past the line's end here, the advance of a middling
            // glyph). `clear` erases the whole box.
            var box = CGRect.null
            for line in layout.lines {
                for fragment in line.fragments where !fragment.text.isEmpty {
                    let size = text.runs[min(max(fragment.run, 0), max(text.runs.count - 1, 0))].font.size
                    box = box.union(CGRect(x: rect.minX + fragment.x - 1.03 * size, y: rect.minY + line.baseline - 2 * size,
                                           width: fragment.width + 2.69 * size, height: 4 * size))
                }
            }
            guard !box.isNull else { return }
            bounds = box.applying(_ctm)
            if blendMode == .clear {
                let erased = Path(box).applying(_ctm)
                withState(bounds: bounds) { $0.append(.fillPath(erased, RGBA(r: 0, g: 0, b: 0), eoFill: false)) }
                return
            }
        }
        withState(bounds: bounds) { list in
            if !isTranslation { list.append(.save); list.append(.concat(_ctm)) }
            let origin = isTranslation ? CGPoint(x: rect.minX + _ctm.tx, y: rect.minY + _ctm.ty) : rect.origin
            for line in layout.lines {
                for fragment in line.fragments where !fragment.text.isEmpty {
                    let run = min(max(fragment.run, 0), max(text.runs.count - 1, 0))
                    list.append(.drawText(fragment.text, DisplayFont(text.runs[run].font),
                                          origin: CGPoint(x: origin.x + fragment.x, y: origin.y + line.baseline), shading ?? text.colors[run]))
                }
            }
            if !isTranslation { list.append(.restore) }
        }
    }

    /// Resolves a text view for measuring and repeated drawing.
    @MainActor private func _resolve(_ text: Text) -> ResolvedText {
        let environment = recorder.environment
        let parts = text.parts()
        let runs = parts.map { part -> StyledRun in
            let font = part.modifiers.font ?? environment.font ?? environment.platformProfile.defaultFont
            var resolved = font.resolve(in: environment)
            if let weight = part.modifiers.weight { resolved.weight = weight; resolved.weightOverridden = true }
            else if part.modifiers.bold { resolved.weight = environment.platformProfile.boldTraitWeight(for: resolved.textStyle); resolved.weightOverridden = true }
            if part.modifiers.italic { resolved.italic = true }
            return StyledRun(part.string, font: resolved)
        }
        let inherited = environment.foregroundColor ?? .primary
        let colors = parts.map { ($0.modifiers.foregroundColor ?? inherited).resolve(in: environment) }
        return ResolvedText(runs: runs, colors: colors, engine: recorder.textEngine, options: environment.textLayoutOptions)
    }

    /// Draws a layer: `content` draws into a context of its own that starts with this context's
    /// transform, full opacity, the normal blend mode and no filters, and what it drew is then
    /// composited here as one picture through this context's opacity, clips, layer masks,
    /// filters and blend mode. Two overlapping fills in a half-transparent layer are one flat
    /// shape, and a layer has one shadow (measured, `canvas/draw-layer`). What `content` drew
    /// before throwing is still drawn, as SwiftUI draws it.
    public func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {
        var layer = self
        guard opacity < 1 || blendMode != .normal || !filters.isEmpty || !clips.isEmpty || !layerMasks.isEmpty else {
            // Nothing to apply to the layer as a whole: its drawing goes straight in.
            try content(&layer)
            return
        }
        // The layer keeps the bounding rectangle of the clips (`clipBoundingRect` reads the same
        // inside); the clips themselves cut the finished layer.
        if !clips.isEmpty { layer.inheritedClipBounds = clipBoundingRect }
        layer.opacity = 1
        layer.blendMode = .normal
        layer.filters = []
        layer.clips = []
        layer.layerMasks = []
        let (mark, outer): (Int, CGRect) = _runOnMainActor(recorder) { recorder in
            let outer = recorder.extent
            recorder.extent = .null
            return (recorder.list.commands.count, outer)
        }
        do {
            try content(&layer)
        } catch {
            _runOnMainActor(self) { $0.composite(layerFrom: mark, outerExtent: outer) }
            throw error
        }
        _runOnMainActor(self) { $0.composite(layerFrom: mark, outerExtent: outer) }
    }

    /// Takes the commands recorded since `mark` out of the list and records them again as one
    /// operation of this context.
    @MainActor private func composite(layerFrom mark: Int, outerExtent: CGRect) {
        let extent = recorder.extent.union(recorder.list.paintedExtent(from: mark))
        let recorded = Array(recorder.list.commands[mark...])
        recorder.list.commands.removeSubrange(mark...)
        recorder.extent = outerExtent
        guard !recorded.isEmpty, opacity > 0 else { return }
        withState(bounds: extent.isNull ? .zero : extent) { $0.commands += recorded }
    }

    // MARK: Images

    /// An image resolved for measuring and repeated drawing.
    public struct ResolvedImage {
        package let image: Image
        /// The image's size in points (zero when the name did not resolve).
        public let size: CGSize
        /// The image's baseline from its top (a symbol's; the bottom otherwise).
        public let baseline: CGFloat
        /// A shading to draw the image with instead of its own colours (a tint).
        public var shading: Shading?
    }

    /// Resolves an image to its size at the canvas's environment.
    @MainActor private func _resolve(_ image: Image) -> ResolvedImage {
        guard let node = makeNode(for: image) else { return ResolvedImage(image: image, size: .zero, baseline: 0, shading: nil) }
        let size = node.sizeThatFits(.unspecified)
        let baseline = node.dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline]
        node.unmount()
        return ResolvedImage(image: image, size: size, baseline: baseline.isFinite ? baseline : size.height, shading: nil)
    }

    /// Draws an image, resized into a rectangle.
    @MainActor private func _draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) {
        draw(resolve(image), in: rect)
    }

    /// Draws an image at its own size, positioned by an anchor point.
    @MainActor private func _draw(_ image: Image, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(resolve(image), at: point, anchor: anchor)
    }

    @MainActor private func _draw(_ image: ResolvedImage, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(image, in: CGRect(x: point.x - image.size.width * anchor.x, y: point.y - image.size.height * anchor.y,
                               width: image.size.width, height: image.size.height))
    }

    /// Draws a resolved image into a rectangle: the image's node, resizable, painted through
    /// the context's transform (a translation moves the rect; anything else wraps the paint).
    @MainActor private func _draw(_ image: ResolvedImage, in rect: CGRect) {
        guard opacity > 0, rect.width > 0, rect.height > 0 else { return }
        var resized = image.image.resizable()
        var foreground: _ShadedForeground?
        if let shading = image.shading {
            // Measured (symbol/canvas-shadings): the shading replaces the image's colours, a
            // gradient running through the whole image; a palette's shadings colour a symbol's
            // layers as palette mode does, unless the image asks for another mode.
            var shadings = [shading]
            if case .palette(let list) = shading.kind { shadings = list.map(\.primary) }
            let isTranslation = _ctm.a == 1 && _ctm.b == 0 && _ctm.c == 0 && _ctm.d == 1
            foreground = _ShadedForeground(
                color: Color(Color.Resolved((shadings.first ?? .foreground).resolve(in: environment))),
                palette: shadings.dropFirst().map { Color(Color.Resolved($0.resolve(in: environment))) },
                gradient: shadings.first?.gradient(bounds: isTranslation ? rect.applying(_ctm) : rect, transform: isTranslation ? _ctm : .identity, environment: environment))
            resized = resized.renderingMode(.template)
        }
        // Palette mode with fewer than two shadings draws as hierarchical mode does in a canvas
        // (a view draws every layer in the one colour).
        if (resized._symbolMode ?? environment.symbolRenderingMode) == .palette, (foreground?.palette ?? environment._foregroundPalette).isEmpty {
            resized = resized.symbolRenderingMode(.hierarchical)
        }
        guard let node = makeNode(for: resized, foreground: foreground) else { return }
        paint(node, in: rect)
        node.unmount()
    }

    /// What a shading on a resolved image puts in its node's environment.
    private struct _ShadedForeground {
        var color: Color
        var palette: [Color]
        var gradient: DisplayGradient?
    }

    /// Paints a node into a rectangle of the context's space.
    @MainActor private func paint(_ node: ViewNode, in rect: CGRect) {
        guard let owner = recorder.node else { return }
        node.place(at: .zero, anchor: .topLeading, proposal: ProposedViewSize(rect.size), by: owner)
        let isTranslation = _ctm.a == 1 && _ctm.b == 0 && _ctm.c == 0 && _ctm.d == 1
        let absolute = rect.applying(_ctm)
        if blendMode == .clear {
            // Measured (canvas/blend-sources): `clear` erases the image's whole rectangle,
            // whatever the image's own alpha.
            let box = Path(rect).applying(_ctm)
            withState(bounds: absolute) { $0.append(.fillPath(box, RGBA(r: 0, g: 0, b: 0), eoFill: false)) }
            return
        }
        withState(bounds: absolute) { list in
            if isTranslation {
                node.paint(into: &list, context: PaintContext(origin: CGPoint(x: rect.minX + _ctm.tx, y: rect.minY + _ctm.ty), scale: recorder.scale))
            } else {
                list.append(.save)
                list.append(.concat(_ctm))
                node.paint(into: &list, context: PaintContext(origin: rect.origin, scale: recorder.scale))
                list.append(.restore)
            }
        }
    }

    @MainActor private func makeNode(for image: Image, foreground: _ShadedForeground? = nil) -> ViewNode? {
        guard let owner = recorder.node else { return nil }
        var environment = environment
        if let foreground {
            environment.foregroundColor = foreground.color
            environment._foregroundPalette = foreground.palette
            environment.foregroundGradient = foreground.gradient.map(_FixedGradient.init)
        }
        return Image._makeNode(_NodeContext(view: image, parent: owner, environment: environment))
    }

    /// The image's draw command for a tiled shading, or nil when it did not resolve.
    @MainActor private func resolvedImage(_ image: Image, in rect: CGRect, scale: CGFloat, tiling bounds: CGRect) -> ImageDraw? {
        guard let node = makeNode(for: image.resizable()) as? any _ImageDrawProviding else { return nil }
        defer { (node as? ViewNode)?.unmount() }
        guard var draw = node._imageDraw(scale: recorder.scale) else { return nil }
        let size = CGSize(width: draw.pixelSize.width / draw.scale * scale, height: draw.pixelSize.height / draw.scale * scale)
        guard size.width > 0, size.height > 0 else { return nil }
        // The tiles start at the origin: the drawn rect spans the bounds from the tile grid's
        // first cell before them.
        let start = rect.origin.applying(_ctm)
        let dx = ((bounds.minX - start.x) / size.width).rounded(.down) * size.width
        let dy = ((bounds.minY - start.y) / size.height).rounded(.down) * size.height
        let width = (((bounds.maxX - (start.x + dx)) / size.width).rounded(.up)) * size.width
        let height = (((bounds.maxY - (start.y + dy)) / size.height).rounded(.up)) * size.height
        draw.rect = CGRect(x: start.x + dx, y: start.y + dy, width: width, height: height)
        draw.tiles = true
        // The painters tile at pixelSize / scale points: the shading's scale divides the file's.
        draw.scale = draw.scale / scale
        return draw
    }

    /// The draws of a tiled shading with a source rectangle, one per tile over `bounds`, each
    /// with the tile's cell to clip it to. As SwiftUI tiles (`canvas/tiled-source`): a tile is
    /// the source rectangle's size of the scaled image; it shows the part of the image the
    /// rectangle covers, and a rectangle reaching past the image shows the part inside it
    /// stretched over the whole tile; the image's own corner sits at the origin, so the tiles
    /// start at the rectangle's offset from it.
    @MainActor private func tileDraws(_ image: Image, origin: CGPoint, sourceRect: CGRect, scale: CGFloat, over bounds: CGRect) -> [(CGRect, ImageDraw)] {
        let inside = sourceRect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard scale > 0, !inside.isNull, inside.width > 0, inside.height > 0, !bounds.isEmpty else { return [] }
        guard let node = makeNode(for: image.resizable()) as? any _ImageDrawProviding else { return [] }
        defer { (node as? ViewNode)?.unmount() }
        guard var draw = node._imageDraw(scale: recorder.scale) else { return [] }
        let imageSize = CGSize(width: draw.pixelSize.width / draw.scale * scale, height: draw.pixelSize.height / draw.scale * scale)
        let tile = CGSize(width: imageSize.width * sourceRect.width, height: imageSize.height * sourceRect.height)
        guard tile.width > 0, tile.height > 0 else { return [] }
        // The image as drawn behind one tile: stretched so that the part of the source inside
        // the image fills the tile.
        let drawn = CGSize(width: tile.width / inside.width, height: tile.height / inside.height)
        let start = origin.applying(_ctm)
        let first = CGPoint(x: start.x + sourceRect.minX * imageSize.width, y: start.y + sourceRect.minY * imageSize.height)
        let x = first.x + ((bounds.minX - first.x) / tile.width).rounded(.down) * tile.width
        let y = first.y + ((bounds.minY - first.y) / tile.height).rounded(.down) * tile.height
        let columns = Int(((bounds.maxX - x) / tile.width).rounded(.up)), rows = Int(((bounds.maxY - y) / tile.height).rounded(.up))
        // A shading that would take thousands of tiles is not drawn tile by tile.
        guard columns > 0, rows > 0, columns * rows <= 4096 else { return [] }
        var draws: [(CGRect, ImageDraw)] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let cell = CGRect(x: x + CGFloat(column) * tile.width, y: y + CGFloat(row) * tile.height, width: tile.width, height: tile.height)
                draw.rect = CGRect(x: cell.minX - inside.minX * drawn.width, y: cell.minY - inside.minY * drawn.height, width: drawn.width, height: drawn.height)
                draws.append((cell, draw))
            }
        }
        return draws
    }

    // MARK: Symbols

    /// A symbol view resolved for drawing.
    public struct ResolvedSymbol {
        package let node: ViewNode
        /// The symbol's ideal size.
        public let size: CGSize
    }

    /// Finds the `symbols` child tagged `id` and resolves it to its ideal size.
    @MainActor private func _resolveSymbol<ID: Hashable>(id: ID) -> ResolvedSymbol? {
        guard let entry = recorder.symbols.first(where: { $0.id == AnyHashable(id) }) else { return nil }
        return ResolvedSymbol(node: entry.node, size: entry.node.sizeThatFits(.unspecified))
    }

    /// Draws a symbol at its ideal size, positioned by an anchor point.
    @MainActor private func _draw(_ symbol: ResolvedSymbol, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(symbol, in: CGRect(x: point.x - symbol.size.width * anchor.x, y: point.y - symbol.size.height * anchor.y,
                                width: symbol.size.width, height: symbol.size.height))
    }

    /// Draws a symbol resized into a rectangle.
    @MainActor private func _draw(_ symbol: ResolvedSymbol, in rect: CGRect) {
        guard opacity > 0, rect.width > 0, rect.height > 0 else { return }
        paint(symbol.node, in: rect)
    }

    // MARK: Filters

    /// An effect applied to each drawing operation that follows (`addFilter`).
    public struct Filter: Sendable {
        package enum Kind: Sendable {
            case blur(radius: CGFloat, opaque: Bool)
            case shadow(Color, radius: CGFloat, offset: CGSize)
            case matrix(ColorMatrix)
            /// A projection's affine part, applied to each operation's drawing.
            case transform(CGAffineTransform)
            /// The colour where the drawing's alpha lies in `min ... max`, nothing elsewhere.
            case threshold(min: Double, max: Double, color: Color)
            case none
        }
        package let kind: Kind

        @MainActor package func effect(in environment: EnvironmentValues) -> PendingEffect {
            switch kind {
            case .blur(let radius, let opaque): return .filter(.blur(radius: radius, opaque: opaque))
            case .shadow(let color, let radius, let offset): return .shadow(color.resolve(in: environment), radius: radius, offset: offset)
            case .matrix(let matrix): return .filter(.colorMatrix(matrix))
            case .transform, .threshold, .none: return .opacity(1)
            }
        }

        public static func blur(radius: CGFloat, options: BlurOptions = BlurOptions()) -> Filter {
            Filter(kind: .blur(radius: radius, opaque: options.contains(.opaque)))
        }
        public static func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0,
                                  blendMode: BlendMode = .normal, options: ShadowOptions = ShadowOptions()) -> Filter {
            Filter(kind: .shadow(color, radius: radius, offset: CGSize(width: x, height: y)))
        }
        public static func colorMatrix(_ matrix: ColorMatrix) -> Filter { Filter(kind: .matrix(matrix)) }
        public static func colorMultiply(_ color: Color) -> Filter {
            // Resolved against sRGB without an environment: a plain colour's components.
            let c = color.resolve(in: EnvironmentValues())
            return Filter(kind: .matrix(ColorMatrix([c.red, 0, 0, 0, 0, 0, c.green, 0, 0, 0, 0, 0, c.blue, 0, 0, 0, 0, 0, c.alpha, 0])))
        }
        public static func grayscale(_ amount: Double) -> Filter { Filter(kind: .matrix(_ColorFilters.saturation(1 - min(max(amount, 0), 1)))) }
        public static func saturation(_ amount: Double) -> Filter { Filter(kind: .matrix(_ColorFilters.saturation(amount))) }
        public static func brightness(_ amount: Double) -> Filter {
            Filter(kind: .matrix(ColorMatrix([1, 0, 0, 0, amount, 0, 1, 0, 0, amount, 0, 0, 1, 0, amount, 0, 0, 0, 1, 0])))
        }
        public static func contrast(_ amount: Double) -> Filter {
            let t = (1 - amount) / 2
            return Filter(kind: .matrix(ColorMatrix([amount, 0, 0, 0, t, 0, amount, 0, 0, t, 0, 0, amount, 0, t, 0, 0, 0, 1, 0])))
        }
        public static func colorInvert(_ amount: Double = 1) -> Filter {
            let a = 1 - 2 * amount
            return Filter(kind: .matrix(ColorMatrix([a, 0, 0, 0, amount, 0, a, 0, 0, amount, 0, 0, a, 0, amount, 0, 0, 0, 1, 0])))
        }
        public static func hueRotation(_ angle: Angle) -> Filter { Filter(kind: .matrix(_ColorFilters.hueRotation(angle.radians))) }
        public static var luminanceToAlpha: Filter {
            Filter(kind: .matrix(ColorMatrix([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.2125, 0.7154, 0.0721, 0, 0])))
        }
        /// Paints `color` wherever the drawing's alpha is from `min` to `max` and nothing
        /// elsewhere, whatever colours the drawing has (after a blur, the gooey look).
        public static func alphaThreshold(min: Double, max: Double = 1, color: Color = .black) -> Filter {
            Filter(kind: .threshold(min: min, max: max, color: color))
        }
    }

    public struct BlurOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let opaque = BlurOptions(rawValue: 1)
        public static let dithersResult = BlurOptions(rawValue: 2)
    }

    public struct ShadowOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let shadowAbove = ShadowOptions(rawValue: 1)
        public static let shadowOnly = ShadowOptions(rawValue: 2)
        public static let invertsAlpha = ShadowOptions(rawValue: 4)
        public static let disablesGroup = ShadowOptions(rawValue: 8)
    }

    public struct FilterOptions: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let linearColor = FilterOptions(rawValue: 1)
    }

    /// Adds a filter to the context: every drawing operation that follows runs through it.
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = FilterOptions()) {
        filters.append(filter)
    }

    #if canImport(CoreGraphics) && !os(WASI)
    /// Runs `content` with a scratch Core Graphics context the canvas's size. The web has no
    /// Core Graphics, so what is drawn into it is not shown (accepted for source compatibility).
    public func withCGContext(content: (CGContext) throws -> Void) rethrows {
        let (size, scale) = _runOnMainActor(recorder) { ($0.node?.frame.size ?? CGSize(width: 1, height: 1), $0.scale) }
        guard let context = CGContext(data: nil, width: max(Int(size.width * scale), 1), height: max(Int(size.height * scale), 1),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        try content(context)
    }
    #endif
}

/// Colour matrices for the filters that are not a plain product.
package enum _ColorFilters {
    package static func saturation(_ s: Double) -> ColorMatrix {
        let (lr, lg, lb) = (0.2126, 0.7152, 0.0722)
        return ColorMatrix([lr + (1 - lr) * s, lg - lg * s, lb - lb * s, 0, 0,
                            lr - lr * s, lg + (1 - lg) * s, lb - lb * s, 0, 0,
                            lr - lr * s, lg - lg * s, lb + (1 - lb) * s, 0, 0,
                            0, 0, 0, 1, 0])
    }

    package static func hueRotation(_ radians: Double) -> ColorMatrix {
        let c = _cos(radians), sn = _sin(radians)
        return ColorMatrix([0.213 + c * 0.787 - sn * 0.213, 0.715 - c * 0.715 - sn * 0.715, 0.072 - c * 0.072 + sn * 0.928, 0, 0,
                            0.213 - c * 0.213 + sn * 0.143, 0.715 + c * 0.285 + sn * 0.140, 0.072 - c * 0.072 - sn * 0.283, 0, 0,
                            0.213 - c * 0.213 - sn * 0.787, 0.715 - c * 0.715 + sn * 0.715, 0.072 + c * 0.928 + sn * 0.072, 0, 0,
                            0, 0, 0, 1, 0])
    }
}

/// A gradient already placed in the space it is painted in (a canvas shading on an image).
package struct _FixedGradient: _GradientStyle {
    package var gradient: DisplayGradient
    package init(_ gradient: DisplayGradient) { self.gradient = gradient }
    package func _resolveGradient(in bounds: CGRect, environment: EnvironmentValues) -> DisplayGradient { gradient }
}

/// A node that can hand out its image draw command (tiled shadings).
@MainActor
package protocol _ImageDrawProviding: AnyObject {
    func _imageDraw(scale: CGFloat) -> ImageDraw?
}

extension GraphicsContext {
    /// A text view resolved for drawing in a graphics context.
    public struct ResolvedText {
        package let runs: [StyledRun]
        package let colors: [RGBA]
        package let engine: any TextEngine
        package let options: TextLayoutOptions
        /// The shading set on the text (nil: its runs' own colours).
        package var _shading: GraphicsContext.Shading?

        package init(runs: [StyledRun], colors: [RGBA], engine: any TextEngine, options: TextLayoutOptions) {
            self.runs = runs
            self.colors = colors
            self.engine = engine
            self.options = options
        }

        @MainActor package func layout(width: CGFloat?) -> TextLayout {
            engine.layout(runs, options: options, width: width)
        }

        /// The size of the text when drawn in the given amount of space.
        @MainActor private func _measure(in size: CGSize) -> CGSize {
            layout(width: size.width.isFinite ? size.width : nil).size
        }

        /// The first baseline of the text when drawn in the given amount of space.
        @MainActor private func _firstBaseline(in size: CGSize) -> CGFloat {
            layout(width: size.width.isFinite ? size.width : nil).firstBaseline
        }
    }
}

// MARK: Drawing from any code

// On Apple's platforms a graphics context isn't tied to the main actor: a renderer may hand it to
// a nonisolated helper (OscarWeather's signature strip). Each entry point runs its main-actor
// recording through `_runOnMainActor`, since a page has one thread and a context only lives
// inside a canvas's render.
extension GraphicsContext {
    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        _runOnMainActor((self, path, shading, style)) { $0.0._fill($0.1, with: $0.2, style: $0.3) }
    }
    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) {
        _runOnMainActor((self, path, shading, lineWidth)) { $0.0._stroke($0.1, with: $0.2, lineWidth: $0.3) }
    }
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {
        _runOnMainActor((self, path, shading, style)) { $0.0._stroke($0.1, with: $0.2, style: $0.3) }
    }
    public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) {
        _runOnMainActor((self, text, point, anchor)) { $0.0._draw($0.1, at: $0.2, anchor: $0.3) }
    }
    public func draw(_ text: Text, in rect: CGRect) {
        _runOnMainActor((self, text, rect)) { $0.0._draw($0.1, in: $0.2) }
    }
    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        _runOnMainActor((self, text, point, anchor)) { $0.0._draw($0.1, at: $0.2, anchor: $0.3) }
    }
    public func draw(_ text: ResolvedText, in rect: CGRect) {
        _runOnMainActor((self, text, rect)) { $0.0._draw($0.1, in: $0.2) }
    }
    public func resolve(_ text: Text) -> ResolvedText {
        _runOnMainActor((self, text)) { $0.0._resolve($0.1) }
    }
    public func resolve(_ image: Image) -> ResolvedImage {
        _runOnMainActor((self, image)) { $0.0._resolve($0.1) }
    }
    public func draw(_ image: Image, in rect: CGRect, style: FillStyle = FillStyle()) {
        _runOnMainActor((self, image, rect, style)) { $0.0._draw($0.1, in: $0.2, style: $0.3) }
    }
    public func draw(_ image: Image, at point: CGPoint, anchor: UnitPoint = .center) {
        _runOnMainActor((self, image, point, anchor)) { $0.0._draw($0.1, at: $0.2, anchor: $0.3) }
    }
    public func draw(_ image: ResolvedImage, at point: CGPoint, anchor: UnitPoint = .center) {
        _runOnMainActor((self, image, point, anchor)) { $0.0._draw($0.1, at: $0.2, anchor: $0.3) }
    }
    public func draw(_ image: ResolvedImage, in rect: CGRect) {
        _runOnMainActor((self, image, rect)) { $0.0._draw($0.1, in: $0.2) }
    }
    public func resolveSymbol<ID: Hashable>(id: ID) -> ResolvedSymbol? {
        _runOnMainActor((self, id)) { $0.0._resolveSymbol(id: $0.1) }
    }
    public func draw(_ symbol: ResolvedSymbol, at point: CGPoint, anchor: UnitPoint = .center) {
        _runOnMainActor((self, symbol, point, anchor)) { $0.0._draw($0.1, at: $0.2, anchor: $0.3) }
    }
    public func draw(_ symbol: ResolvedSymbol, in rect: CGRect) {
        _runOnMainActor((self, symbol, rect)) { $0.0._draw($0.1, in: $0.2) }
    }
}

extension GraphicsContext.ResolvedText {
    /// The size of the text when drawn in the given amount of space.
    public func measure(in size: CGSize) -> CGSize {
        _runOnMainActor((self, size)) { $0.0._measure(in: $0.1) }
    }
    /// The first baseline of the text when drawn in the given amount of space.
    public func firstBaseline(in size: CGSize) -> CGFloat {
        _runOnMainActor((self, size)) { $0.0._firstBaseline(in: $0.1) }
    }
}
