// Nodes for Image and the aspect-ratio modifier (Docs/elements/Image.md).

/// A named image resolved against the runtime's catalog. Rigid at its point size unless
/// resizable; paints one `drawImage` with the variant for the paint scale.
/// A node that shows an image (a picker treats such options as icons).
@MainActor
package protocol _ImageNodeMarker: AnyObject {}

@MainActor
package final class ImageNode: LeafNode<Image>, _FrameSubscriber, _ImageNodeMarker {
    package private(set) var resource: CatalogImage?

    override package init(_ context: _NodeContext<Image>) {
        super.init(context)
        resolve()
        updateSymbolEffects()
    }

    // MARK: Symbol effects (Runtime/SymbolEffects.swift)

    /// Effects running on this symbol: the request, when it started, and whether it plays once.
    package struct RunningEffect {
        package var request: _SymbolEffectRequest
        package var start: Double
        package var discrete: Bool
    }
    package var runningEffects: [RunningEffect] = []
    package var seenGenerations: [_SymbolEffectKind: Int] = [:]

    /// A symbol replaced under an animation with a fading `contentTransition` (`.symbolEffect`,
    /// `.opacity`, `.interpolate`): the old glyph fades out as the new one fades in.
    package private(set) var outgoingSymbol: (glyph: SymbolGlyph, outline: SymbolGlyphOutline)?

    override package func update(view: Image, environment: EnvironmentValues, force: Bool) {
        let previousSymbol = symbol
        let previousName: String? = { if case .system(let name) = self.view.source { return name } else { return nil } }()
        super.update(view: view, environment: environment, force: force)
        resolve()
        updateSymbolEffects()
        if case .system(let name) = view.source, let previousName, name != previousName, let previousSymbol, environment.contentTransition.fades,
           let animation = runtime.effectiveUpdateAnimation(for: self) {
            outgoingSymbol = previousSymbol
            let presentation = self.presentation ?? NodePresentation()
            presentation.opacity = Tween(from: [0], to: [1], animation: animation, start: runtime.animationClock)
            self.presentation = presentation
            runtime.register(animating: self)
        }
    }

    /// The full symbol table arrived: a symbol resolves its size again.
    package func symbolMetricsDidLoad() {
        guard case .system = view.source else { return }
        resolve()
    }

    /// Progress of the running symbol content transition (1 when none).
    package var symbolTransitionProgress: Double {
        guard outgoingSymbol != nil, let tween = presentation?.opacity else { outgoingSymbol = nil; return 1 }
        if tween.isFinished(at: runtime.animationClock) { outgoingSymbol = nil; return 1 }
        return tween.value(at: runtime.animationClock)[0]
    }

    override package func unmount() {
        runtime.unsubscribeFrames(self)
        super.unmount()
    }

    /// A system symbol's glyph (an open icon standing in for the SF Symbol) and its measured
    /// layout size at the environment's font, weight and image scale.
    package private(set) var symbol: (glyph: SymbolGlyph, outline: SymbolGlyphOutline)?
    package private(set) var symbolSize: SystemSymbolMetrics.Size?
    /// The name the symbol's glyph was found under (nil for the dashed-square placeholder).
    package private(set) var symbolName: String?

    private func resolve() {
        switch view.source {
        case .named(let name):
            resource = environment.assetCatalog.image(named: name)
            symbol = nil
            symbolSize = nil
        case .drawing, .renderer:
            resource = nil
            symbol = nil
            symbolSize = nil
        case .url(let url, let pixelSize, let scale):
            // A loaded URL is a one-variant resource the painters fetch by its URL.
            resource = CatalogImage(name: url, variants: [ImageVariant(file: url, scale: scale, pixelWidth: Int(pixelSize.width), pixelHeight: Int(pixelSize.height))])
            symbol = nil
            symbolSize = nil
        case .system(let base):
            resource = nil
            // The environment's variants pick the named variant symbol: the first candidate with a
            // glyph and a measured size, else the first with a glyph (sized like the star).
            let font = environment._resolvedFont
            let candidates = environment.symbolVariants.names(for: base)
            // Both profiles read the OS 27 table; iOS has rows of its own for the few symbols it
            // lays out differently (the stars, `wifi`, the batteries: `ios/symbol/descents`).
            let isIOS = environment.platformProfile.isIOS
            func measure(_ name: String) -> SystemSymbolMetrics.Size? {
                SystemSymbolMetrics.size(named: name, pointSize: font.size, weight: font.weight, scale: environment.imageScale, iOS: isIOS, extended: runtime.extendedSymbolMetrics)
            }
            let name = candidates.first { SystemSymbolGlyphs.glyph(named: $0) != nil && measure($0) != nil }
                ?? candidates.first { SystemSymbolGlyphs.glyph(named: $0) != nil }
                ?? candidates.first { measure($0) != nil } ?? base
            let measured = measure(name)
            // Until a host that can load the full table has, a name outside the built-in set is
            // pending: sized like the star and drawn as the dashed square. Once the table is in
            // (or no host loads it), a catalog symbol without a stand-in glyph of its own draws
            // the dashed square and an unknown name nothing (sw-symbols).
            let pending = measured == nil && runtime.onNeedsSymbolMetrics != nil && !runtime.isSymbolMetricsExtended
            if pending { runtime.requestSymbolMetrics() }
            symbol = SystemSymbolGlyphs.glyph(named: name) ?? (measured != nil || pending ? SystemSymbolGlyphs.glyph(named: "square.dashed") : nil)
            symbolName = SystemSymbolGlyphs.glyph(named: name) != nil ? name : nil
            if let measured {
                symbolSize = measured
            } else if symbol != nil {
                // A symbol with a glyph but no measurement takes the star's size at this font.
                let star = SystemSymbolMetricsTable.values(named: "star", iOS: isIOS) ?? []
                symbolSize = star.count >= 36 ? SystemSymbolMetrics.size(values: star, pointSize: font.size, weight: font.weight, scale: environment.imageScale)
                    : SystemSymbolMetrics.fallback
            } else {
                symbolSize = nil
            }
        }
    }

    /// The image's size in points, or zero when the name did not resolve. A symbol under
    /// `redacted(reason: .placeholder)` takes the placeholder's size, the same for every symbol:
    /// a square of 1.18 × the point size, rounded (measured on `redacted/widths`, macOS 27;
    /// macOS 26 made it 1.145 × tall, a point less from 17 pt up).
    package var pointSize: CGSize {
        if case .system = view.source, environment._usesPlaceholderLayout {
            let size = environment._resolvedFont.size
            let side = (size * 1.18).rounded()
            return CGSize(width: side, height: side)
        }
        if let symbolSize {
            // A resizable symbol's own size is its ink's, not its layout frame's (symbol/ink
            // `ownSize`, `fitted`): what `scaledToFit` keeps the shape of.
            if view.resizing != nil, let symbol {
                let own = (symbol.glyph.ink ?? .typical).resizableSize(pointSize: Double(symbolInkPointSize))
                return CGSize(width: own.width, height: own.height)
            }
            return CGSize(width: symbolSize.width, height: symbolSize.height)
        }
        if case .drawing(let drawing) = view.source { return drawing.size }
        if case .renderer(let renderer) = view.source { return renderer.size }
        return resource?.pointSize(scheme: environment.colorScheme, idiom: environment.assetIdiom) ?? .zero
    }

    /// The point size a symbol's ink is scaled to: the font's, times the image scale's share
    /// (the frames' measured 0.81 and 1.28; a resizable symbol's were not measured apart).
    private var symbolInkPointSize: CGFloat {
        let scale: CGFloat = environment.imageScale == .small ? 0.81 : environment.imageScale == .large ? 1.28 : 1
        return environment._resolvedFont.size * scale
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let size = pointSize
        guard view.resizing != nil else { return size }
        return proposal.replacingUnspecifiedDimensions(by: size)
    }

    /// A symbol keeps distances of its own above and below; an image, and a symbol made
    /// resizable, are plain views (`layout/spacing-symbols`).
    override package var layoutSpacing: ViewSpacing {
        guard let symbolSize, view.resizing == nil, !environment._usesPlaceholderLayout else { return ViewSpacing.plain }
        return .symbol(descent: symbolSize.descent, pointSize: environment._resolvedFont.size, scale: environment.imageScale)
    }

    /// A symbol sits on the text baseline like a glyph: its baselines are its bottom less the
    /// measured descent (scaled with the frame when resizable).
    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let size = computeSizeThatFits(proposal)
        guard let symbolSize, symbolSize.height > 0 else { return ViewDimensions(size: size) }
        let baseline = size.height - symbolSize.descent * (size.height / symbolSize.height)
        // Labels centre a symbol half a cap height above its baseline, the cap height taken to
        // the half point (4.5 above at 13 pt, 7.75 at 22 pt: symbol/basic `labelIcon`).
        let font = environment._resolvedFont
        let measured = environment.platformProfile.systemFontMetrics(for: font).capHeight
        let capHeight = ((measured > 0 ? measured : font.size * 0.7046) * 2).rounded() / 2
        return ViewDimensions(size: size, explicit: [
            VerticalAlignment.firstTextBaseline.key: baseline,
            VerticalAlignment.lastTextBaseline.key: baseline,
            VerticalAlignment._iconCenter.key: baseline - capHeight / 2,
        ])
    }

    /// Whether the image is drawn as a mask for the foreground colour.
    package var isTemplate: Bool {
        switch view.renderingMode {
        case .template: return true
        case .original: return false
        case nil: return resource?.isTemplate ?? false
        }
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        if environment._drawsPlaceholders {
            // A flat square for a symbol (its glyph box, about 3 pt inside the frame), the whole
            // frame for a catalog image; measured on `redacted/placeholder`.
            let bounds = absoluteBounds(context)
            guard bounds.width > 0, bounds.height > 0 else { return }
            var rect = bounds
            if case .system = view.source {
                // The grey square is the point size, centred in the placeholder frame.
                let side = min(environment._resolvedFont.size, min(bounds.width, bounds.height))
                rect = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
            }
            list.append(.fillRect(context.absoluteRect(CGRect(x: rect.minX - context.origin.x, y: rect.minY - context.origin.y, width: rect.width, height: rect.height)), environment._placeholderColor))
            return
        }
        if case .system = view.source {
            paintSymbol(into: &list, context: context)
            return
        }
        if case .drawing(let drawing) = view.source {
            // The recording replayed into the frame; a template takes the foreground colour (a
            // `withTintColor` tint alone leaves the colours, as measured:
            // ios/representable/renderedimage).
            let bounds = absoluteBounds(context)
            guard bounds.width > 0, bounds.height > 0 else { return }
            let tint: RGBA? = isTemplate ? (environment.foregroundColor ?? .primary).resolve(in: environment) : nil
            for command in drawing.commands(in: bounds, tint: tint) { list.append(command) }
            return
        }
        if case .renderer(let renderer) = view.source {
            // The closure draws into a context of the image's size, scaled into the frame (a
            // template takes the foreground colour like a recording).
            let bounds = absoluteBounds(context)
            guard bounds.width > 0, bounds.height > 0, renderer.size.width > 0, renderer.size.height > 0 else { return }
            let recorder = _GraphicsRecorder(environment: environment, textEngine: runtime.textEngine, scale: context.scale)
            recorder.node = self
            var graphics = GraphicsContext(recorder: recorder)
            renderer.draw(&graphics)
            guard !recorder.list.commands.isEmpty else { return }
            let tint: RGBA? = isTemplate ? (environment.foregroundColor ?? .primary).resolve(in: environment) : nil
            let drawing = _ImageDrawing(commands: recorder.list.commands, size: renderer.size, scale: context.scale)
            list.append(.save)
            list.append(.clipRect(bounds))
            for command in drawing.commands(in: bounds, tint: tint) { list.append(command) }
            list.append(.restore)
            return
        }
        guard let resource,
              let variant = resource.variant(scale: context.scale, scheme: environment.colorScheme, idiom: environment.assetIdiom)
        else { return }
        let bounds = absoluteBounds(context)
        guard bounds.width > 0, bounds.height > 0 else { return }
        var draw = ImageDraw(file: variant.file, scale: variant.scale,
                             pixelSize: CGSize(width: variant.pixelWidth, height: variant.pixelHeight), rect: bounds)
        if let resizing = view.resizing {
            // The catalog's slicing applies to a resizable image unless the view slices itself.
            if resizing.capInsets == EdgeInsets(), let catalogInsets = resource.capInsets {
                draw.capInsets = catalogInsets
                draw.tiles = resource.tilesCenter || resizing.mode == .tile
            } else {
                draw.capInsets = resizing.capInsets
                draw.tiles = resizing.mode == .tile
            }
        }
        draw.smoothing = view.interpolation != .none
        if isTemplate {
            draw.tint = (environment.foregroundColor ?? .primary).resolve(in: environment)
            draw.tintGradient = environment.foregroundGradient?._resolveGradient(in: bounds, environment: environment)
        }
        // Measured for cap insets the view gives with `.tile`; a catalog's own tiled slicing is
        // not, and keeps all nine parts.
        let viewTiles = view.resizing.map { $0.mode == .tile && $0.capInsets != EdgeInsets() } ?? false
        if viewTiles, let rows = middleRowsOverBottom(draw, in: bounds) {
            // AppKit tiles the middle rows in whole tiles, one more than fit, over the bottom
            // row (`image/cap-tiles`): the same draw in a taller rect, whose middle rows end
            // where those tiles do, clipped to what they cover of the frame.
            if rows.covered < bounds.height { list.append(.drawImage(draw)) }
            var tall = draw
            tall.rect.size.height = rows.covered + draw.capInsets.bottom
            list.append(.save)
            list.append(.clipRect(CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: min(bounds.height, rows.covered))))
            list.append(.drawImage(tall))
            list.append(.restore)
            return
        }
        list.append(.drawImage(draw))
    }

    /// For a nine-part tiled image on macOS: how far down the middle rows reach, from the top of
    /// the frame. Measured on macOS 27 (`image/cap-tiles`): the rows between the top and bottom
    /// caps are drawn as whole tiles, one more than fit whole in the middle, after the bottom
    /// row and over it, so the bottom row shows only where those tiles stop short of the frame
    /// (uneven insets), and not at all with even ones. An image at its own size is drawn as it
    /// is. nil where this does not apply (iOS is not measured and keeps all nine parts).
    private func middleRowsOverBottom(_ draw: ImageDraw, in bounds: CGRect) -> (count: Int, covered: CGFloat)? {
        let insets = draw.capInsets
        guard draw.tiles, insets.bottom > 0, !environment.platformProfile.isIOS, draw.scale > 0 else { return nil }
        let size = CGSize(width: draw.pixelSize.width / draw.scale, height: draw.pixelSize.height / draw.scale)
        let tile = size.height - insets.top - insets.bottom
        let middle = bounds.height - insets.top - insets.bottom
        guard tile > 0, middle > 0, bounds.size != size else { return nil }
        let count = Int((middle / tile).rounded(.down)) + 1
        return (count, insets.top + CGFloat(count) * tile)
    }
}

extension ImageNode: _ImageDrawProviding {
    /// The draw command of a catalog image (nil for symbols and recordings), sized to this
    /// node's frame; tiled shadings reshape it.
    package func _imageDraw(scale: CGFloat) -> ImageDraw? {
        guard let resource, let variant = resource.variant(scale: scale, scheme: environment.colorScheme, idiom: environment.assetIdiom) else { return nil }
        var draw = ImageDraw(file: variant.file, scale: variant.scale,
                             pixelSize: CGSize(width: variant.pixelWidth, height: variant.pixelHeight), rect: frame)
        if isTemplate { draw.tint = (environment.foregroundColor ?? .primary).resolve(in: environment) }
        return draw
    }
}

extension ImageNode {
    /// Draws the symbol's stand-in glyph: the outline (on Lucide's 24 × 24 grid) fitted to the
    /// part of the frame the SF Symbol's ink covers, stroked in the foreground colour as heavily
    /// as SF Symbols are at that size and font weight (`_SymbolPainter.placement`); `.fill` symbols are filled too, `.circle.fill` symbols fill their first
    /// element and stroke the rest in the knockout colour.
    private func paintSymbol(into list: inout DisplayList, context: PaintContext) {
        guard var symbol else { return }
        // A resizable symbol's frame is its ink's; otherwise the ink sits where SF's does.
        if view.resizing != nil { symbol.glyph.ink = (symbol.glyph.ink ?? .typical).resizable(pointSize: Double(symbolInkPointSize)) }
        let bounds = absoluteBounds(context)
        guard bounds.width > 0, bounds.height > 0 else { return }
        var effects = symbolEffectPresentation()
        // A symbol effect transition around this image scales it about its centre and fades it.
        let transition = presentedSymbolTransition
        guard transition.opacity > 0, transition.drawn > 0 else { return }
        effects.opacity *= transition.opacity
        if transition.scale != 1 { effects.transform = effects.transform.concatenating(CGAffineTransform(scaleX: transition.scale, y: transition.scale)) }
        if effects.opacity < 1 { list.append(.beginGroup(opacity: effects.opacity)) }
        defer { if effects.opacity < 1 { list.append(.endGroup) } }
        if effects.transform != .identity {
            let centre = CGPoint(x: context.absoluteRect(CGRect(x: bounds.midX - context.origin.x, y: bounds.midY - context.origin.y, width: 0, height: 0)).minX,
                                 y: context.absoluteRect(CGRect(x: bounds.midX - context.origin.x, y: bounds.midY - context.origin.y, width: 0, height: 0)).minY)
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: centre.x, y: centre.y).concatenating(effects.transform).concatenating(CGAffineTransform(translationX: -centre.x, y: -centre.y))))
        }
        defer { if effects.transform != .identity { list.append(.restore) } }
        // Drawn on or off: only the leading part of the symbol so far.
        if transition.drawn < 1 {
            list.append(.save)
            list.append(.clipRect(CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width * transition.drawn, height: bounds.height)))
        }
        defer { if transition.drawn < 1 { list.append(.restore) } }
        let color = (environment.foregroundColor ?? .primary).resolve(in: environment)
        let gradient = environment.foregroundGradient?._resolveGradient(in: bounds, environment: environment)
        let progress = symbolTransitionProgress
        if let outgoingSymbol, progress < 1 {
            list.append(.beginGroup(opacity: 1 - progress))
            _SymbolPainter.paint(outgoingSymbol, in: bounds, weight: environment._resolvedFont.weight.value, color: color, gradient: gradient, into: &list)
            list.append(.endGroup)
            list.append(.beginGroup(opacity: progress))
            _SymbolPainter.paint(symbol, in: bounds, weight: environment._resolvedFont.weight.value, color: color, gradient: gradient, into: &list)
            list.append(.endGroup)
            return
        }
        // A variable value lights a symbol's variable layers one by one and draws the rest
        // faint; a symbol without such layers (most) draws the same at any value (measured:
        // `SystemSymbolVariable`). The stand-in has no such layers, so the part of it inside
        // the box SwiftUI's lit layers cover is lit.
        if let value = view.variableValue, let symbolName, let variable = SystemSymbolVariable.layers(named: symbolName) {
            let level = variable.level(for: value)
            if level < variable.count {
                list.append(.beginGroup(opacity: SystemSymbolVariable.unlitOpacity))
                _SymbolPainter.paint(symbol, in: bounds, weight: environment._resolvedFont.weight.value, color: color, gradient: gradient, into: &list)
                list.append(.endGroup)
                guard let box = variable.levels[level] else { return }
                list.append(.save)
                list.append(.clipRect(CGRect(x: bounds.minX + bounds.width * CGFloat(box.x0), y: bounds.minY + bounds.height * CGFloat(box.y0),
                                             width: bounds.width * CGFloat(box.x1 - box.x0), height: bounds.height * CGFloat(box.y1 - box.y0))))
                _SymbolPainter.paint(symbol, in: bounds, weight: environment._resolvedFont.weight.value, color: color, gradient: gradient, into: &list)
                list.append(.restore)
                return
            }
        }
        // A foreground style with shadows: the symbol casts them as a shape does
        // (`paint/shadow-targets`).
        if let shadowed = environment._foregroundEffectStyle as? any _ShadowedStyle {
            let weight = environment._resolvedFont.weight.value
            let layers = symbolLayerColors(symbol.glyph.mode, color: color)
            let black = RGBA(red: 0, green: 0, blue: 0, alpha: 1)
            shadowed._paintShadowed(Path(_SymbolPainter.placement(of: symbol, in: bounds, weight: weight).ink), eoFill: false, bounds: bounds, nested: false, stroked: true,
                                    coverage: { _SymbolPainter.paint(symbol, in: bounds, weight: weight, color: black, into: &$0) },
                                    environment: environment, into: &list) { list, base in
                _SymbolPainter.paint(symbol, in: bounds, weight: weight, color: environment.foregroundColor == nil ? base.resolveColor(in: environment) : color, layers: layers, into: &list)
            }
            return
        }
        _SymbolPainter.paint(symbol, in: bounds, weight: environment._resolvedFont.weight.value, color: color, gradient: gradient,
                             layers: gradient == nil ? symbolLayerColors(symbol.glyph.mode, color: color) : nil, into: &list)
    }

    /// The colours the rendering mode gives the stand-in's two parts, nil for one colour (the
    /// monochrome mode, and a symbol whose layers the stand-in does not have). Measured on macOS
    /// 27 (`symbol/rendering-modes`, Fixtures/Goldens/symbol/layers.txt): hierarchical fades the
    /// container layer (a filled container to 25 %, an outlined one to 50 %); palette gives the
    /// 100 %, 50 % and 25 % layers the first, second and third colour, the last one given
    /// standing in for those missing; multicolor gives a symbol its own system colour and a
    /// filled container a white glyph. Two foreground styles and no mode are the palette mode.
    private func symbolLayerColors(_ glyphMode: Int, color: RGBA) -> _SymbolLayerColors? {
        guard let symbolName else { return nil }
        let palette = environment._foregroundPalette
        let mode = view._symbolMode ?? environment.symbolRenderingMode ?? (palette.isEmpty ? .monochrome : .palette)
        guard mode != .monochrome else { return nil }
        let layers = SystemSymbolLayers.layers(named: symbolName, mode: glyphMode)
        func layered(_ colour: (Int) -> RGBA) -> _SymbolLayerColors? {
            switch layers.parts {
            case .single: return nil
            case .container(let level): return _SymbolLayerColors(container: colour(level), rest: colour(100), split: true)
            case .cutout(let level): return level >= 100 ? nil : _SymbolLayerColors(container: colour(level), rest: nil)
            }
        }
        switch mode {
        case .hierarchical:
            return layered { level in
                var faded = color
                faded.alpha *= Double(level) / 100
                return faded
            }
        case .palette:
            let colours = [color] + palette.map { $0.resolve(in: environment) }
            return layered { level in colours[min(level >= 100 ? 0 : level >= 50 ? 1 : 2, colours.count - 1)] }
        case .multicolor:
            let own = layers.multicolor.flatMap(Self.systemColor)?.resolve(in: environment)
            if glyphMode == 2 {
                if case .cutout = layers.parts { return own.map { _SymbolLayerColors(container: $0, rest: nil) } }
                return _SymbolLayerColors(container: own ?? color, rest: RGBA(red: 1, green: 1, blue: 1, alpha: 1))
            }
            return own.map { _SymbolLayerColors(container: $0, rest: $0, split: true) }
        default:
            return nil
        }
    }

    /// The system colour the layer table names.
    private static func systemColor(_ name: String) -> Color? {
        switch name {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "mint": return .mint
        case "teal": return .teal
        case "cyan": return .cyan
        case "blue": return .blue
        case "indigo": return .indigo
        case "purple": return .purple
        case "pink": return .pink
        case "brown": return .brown
        case "gray": return .gray
        case "white": return .white
        default: return nil
        }
    }
}

@MainActor
package final class AspectRatioNode<Content: View>: UnaryLayoutModifierNode<Content, _AspectRatioLayout> {
    override package var changesChildSize: Bool { true }
    /// The proposal the content receives: the rectangle of the ratio that fits (or fills) the
    /// proposal; a single proposed dimension derives the other; none leaves the content its ideal.
    private func proposal(for target: ViewNode, _ proposal: ProposedViewSize) -> ProposedViewSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let height = proposal.height.flatMap { $0.isFinite ? $0 : nil }
        let ratio: CGFloat
        if let explicit = modifier.aspectRatio {
            // A negative ratio counts as its size, and a ratio of zero fits as no width at the
            // offered height (measured, `layout/aspect-ratio-forms`: -2 in 50 × 40 is 50 × 25,
            // 0 is 0 × 40).
            ratio = abs(explicit)
            if ratio == 0 {
                guard modifier.contentMode == .fit, width != nil, let height else { return proposal }
                return ProposedViewSize(width: 0, height: height)
            }
        } else {
            let ideal = target.sizeThatFits(.unspecified)
            guard ideal.width > 0, ideal.height > 0 else { return proposal }
            ratio = ideal.width / ideal.height
        }
        guard ratio > 0, ratio.isFinite else { return proposal }
        switch (width, height) {
        case (nil, nil):
            return proposal
        case (let w?, nil):
            return ProposedViewSize(width: w, height: w / ratio)
        case (nil, let h?):
            return ProposedViewSize(width: h * ratio, height: h)
        case (let w?, let h?):
            let wider = h > 0 ? w / h > ratio : true
            let fitToHeight = modifier.contentMode == .fit ? wider : !wider
            return fitToHeight ? ProposedViewSize(width: h * ratio, height: h) : ProposedViewSize(width: w, height: w / ratio)
        }
    }

    override package func measure(_ target: ViewNode, proposal: ProposedViewSize) -> CGSize {
        target.sizeThatFits(self.proposal(for: target, proposal))
    }

    override package func dimensions(of target: ViewNode, in proposal: ProposedViewSize) -> ViewDimensions {
        target.dimensions(in: self.proposal(for: target, proposal))
    }

    override package func placeTarget(_ target: ViewNode, in bounds: CGRect, proposal: ProposedViewSize, by placer: ViewNode) {
        target.place(at: bounds.origin, anchor: .topLeading, proposal: self.proposal(for: target, proposal), by: placer)
    }
}
