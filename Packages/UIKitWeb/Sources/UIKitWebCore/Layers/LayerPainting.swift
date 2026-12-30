// Painting the layer tree into the display list (decision 0014: UIKit views are painted
// leaves of the same display list SwiftUI views use). A layer paints its background, border and
// shadow, its view's content, then its sublayers in order; opacity and shadows are groups;
// `masksToBounds` clips. Frame edges are rounded to the pixel grid like SwiftUIWeb's.

extension UIView: CALayerDelegate {}

extension CALayer {
    /// Draws the layer and its sublayers into `ctx` in the layer's own space (its bounds at the
    /// context's origin), as a snapshot does: OldOS's magnifier renders the window's layer.
    public func render(in ctx: UIGraphicsRecordingContext) {
        var list = DisplayList()
        let origin = ctx.paintOrigin
        // The context's scale or rotation applies about its origin, as drawHierarchy's does.
        let m = ctx.ctm
        let linear = m.a != 1 || m.b != 0 || m.c != 0 || m.d != 1
        if linear {
            list.append(.save)
            list.append(.concat(CGAffineTransform(a: m.a, b: m.b, c: m.c, d: m.d, tx: origin.x - (m.a * origin.x + m.c * origin.y),
                                                  ty: origin.y - (m.b * origin.x + m.d * origin.y))))
        }
        let layerOrigin = CGPoint(x: position.x - bounds.width * anchorPoint.x, y: position.y - bounds.height * anchorPoint.y)
        paint(into: &list, context: PaintContext(origin: CGPoint(x: origin.x - layerOrigin.x, y: origin.y - layerOrigin.y), scale: ctx.scale),
              style: view?.traitCollection.userInterfaceStyle ?? .light)
        if linear { list.append(.restore) }
        ctx.append(painted: list)
    }

    /// Paints this layer and its sublayers. `context.origin` is the absolute position of the
    /// superlayer's bounds origin; the layer's own transform, if any, is concatenated, followed
    /// by `sublayerTransform`, the superlayer's sublayer transform about its anchor (absolute).
    /// A transform with perspective or depth terms that tilt the layer's plane paints the layer
    /// in a projection group (Docs/elements/UIKit/Animation.md, "Perspective").
    /// `inheritedOpacity` is a transform layer's above it, which each of its sublayers takes on.
    func paint(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle, sublayerTransform parentSublayer: CATransform3D? = nil,
               inheritedOpacity: Float = 1, untransformed: Bool = false) {
        // The presented geometry and looks: the running animations' values, else the model's.
        let animating = !animatingGroups.isEmpty
        let position = animating ? presented(.position, model: .point(self.position)).point : self.position
        let bounds = animating ? presented(.bounds, model: .rect(self.bounds)).rect : self.bounds
        let anchorPoint = animating ? presented(.anchorPoint, model: .point(self.anchorPoint)).point : self.anchorPoint
        let zPosition = animating ? CGFloat(presented(.zPosition, model: .scalar(Double(self.zPosition))).scalar) : self.zPosition
        let opacity = (animating ? Float(presented(.opacity, model: .scalar(Double(self.opacity))).scalar) : self.opacity) * inheritedOpacity
        // A running animation's transform, in 3D (its parts and any depth kept), else the model's.
        let shown = animating ? presented(.transform, model: modelValue(.transform)).transform3D : self.transform
        let cornerRadius = animating ? CGFloat(presented(.cornerRadius, model: .scalar(Double(self.cornerRadius))).scalar) : self.cornerRadius
        let borderWidth = animating ? CGFloat(presented(.borderWidth, model: .scalar(Double(self.borderWidth))).scalar) : self.borderWidth
        let shadowOpacity = animating ? Float(presented(.shadowOpacity, model: .scalar(Double(self.shadowOpacity))).scalar) : self.shadowOpacity
        let background: RGBA? = animating ? presented(.backgroundColor, model: .color(backgroundColor.flatMap { RGBA(cgColor: $0) })).color : backgroundColor.flatMap { RGBA(cgColor: $0) }
        let border: RGBA? = animating ? presented(.borderColor, model: .color(borderColor.flatMap { RGBA(cgColor: $0) })).color : borderColor.flatMap { RGBA(cgColor: $0) }
        isCommitted = true
        guard !isHidden, opacity > 0 else { return }
        if view == nil { layoutIfNeeded() }
        displayIfNeeded()
        let effective = view?.effectiveStyle(style) ?? style
        // The layer's origin in the superlayer's space, without the transform.
        let origin = CGPoint(x: position.x - bounds.width * anchorPoint.x, y: position.y - bounds.height * anchorPoint.y)
        let child = context.child(at: CGRect(origin: origin, size: bounds.size))
        let rect = child.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        // The whole transform in absolute coordinates: the layer's (and its zPosition) about its
        // position, then the superlayer's sublayer transform, multiplied as 4 × 4 matrices so
        // that depth a turn gives the layer meets the superlayer's perspective; then flattened
        // onto the plane it is drawn on. A running animation's transform takes the model's place.
        let anchor = CGPoint(x: context.origin.x + position.x, y: context.origin.y + position.y)
        var own = shown
        // zPosition places the layer along z after its own transform, as Core Animation's
        // frame transform does: under a superlayer's perspective it moves the layer towards
        // the eye or away (bigger or smaller); without one it changes nothing drawn.
        if zPosition != 0 { own = CATransform3DConcat(own, CATransform3DMakeTranslation(0, 0, zPosition)) }
        var whole = own.about(anchor)
        if let parentSublayer { whole = CATransform3DConcat(whole, parentSublayer) }
        // A transition's picture of the layer is taken in its own plane.
        if untransformed { whole = CATransform3DIdentity }
        if let transformLayer = self as? CATransformLayer {
            // Nothing of its own: its sublayers are drawn in the same 3D space, sorted by depth.
            var inner = child
            inner.origin = CGPoint(x: child.origin.x - bounds.minX, y: child.origin.y - bounds.minY)
            transformLayer.paintSublayersInDepth(into: &list, context: inner, rect: rect, whole: whole, opacity: opacity, style: effective)
            return
        }
        let projection = whole.flatProjection
        let perspective = projection.m13 != 0 || projection.m23 != 0
        if perspective {
            let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
            // A layer wholly behind the eye draws nothing; one partly behind it is cut at the eye.
            guard corners.contains(where: { projection.w(at: $0) > 1e-6 }) else { return }
            if !isDoubleSided, projection.showsBack { return }
            var inner = DisplayList()
            paintTransition(into: &inner, rect: rect) { body in
                var bodyChild = child
                paintBody(into: &body, child: &bodyChild, rect: rect, bounds: bounds, opacity: opacity, cornerRadius: cornerRadius, borderWidth: borderWidth,
                          shadowOpacity: shadowOpacity, background: background, border: border, effective: effective, context: context)
            }
            guard !inner.commands.isEmpty else { return }
            var extent = rect.union(inner.paintedExtent())
            for command in inner.commands {
                switch command {
                case .beginShadow(_, let radius, let offset):
                    extent = extent.union(extent.offsetBy(dx: offset.width, dy: offset.height).insetBy(dx: -3 * radius, dy: -3 * radius))
                case .beginFilter(.blur(let radius, false), _):
                    extent = extent.insetBy(dx: -3 * radius, dy: -3 * radius)
                default: break
                }
            }
            list.append(.beginProjection(projection, bounds: extent))
            list.commands.append(contentsOf: inner.commands)
            list.append(.endGroup)
            return
        }
        guard projection.m33 > 0, isDoubleSided || !projection.showsBack else { return }
        let flat = CGAffineTransform(a: projection.m11 / projection.m33, b: projection.m12 / projection.m33, c: projection.m21 / projection.m33,
                                     d: projection.m22 / projection.m33, tx: projection.m31 / projection.m33, ty: projection.m32 / projection.m33)
        let transformed = !flat.isIdentity
        if transformed {
            list.append(.save)
            list.append(.concat(flat))
        }
        paintTransition(into: &list, rect: rect) { body in
            var bodyChild = child
            paintBody(into: &body, child: &bodyChild, rect: rect, bounds: bounds, opacity: opacity, cornerRadius: cornerRadius, borderWidth: borderWidth,
                      shadowOpacity: shadowOpacity, background: background, border: border, effective: effective, context: context)
        }
        if transformed { list.append(.restore) }
    }

    /// What a layer paints in its own plane: its looks, its content and its sublayers.
    private func paintBody(into list: inout DisplayList, child: inout PaintContext, rect: CGRect, bounds: CGRect, opacity: Float, cornerRadius: CGFloat,
                           borderWidth: CGFloat, shadowOpacity: Float, background: RGBA?, border: RGBA?, effective: UIUserInterfaceStyle, context: PaintContext) {
        var groups = 0
        // With group opacity off, the opacity applies to the layer's own drawing and to each
        // sublayer on its own, so where sublayers overlap one shows through the other.
        let separate = opacity < 1 && !allowsGroupOpacity && !(self.sublayers ?? []).isEmpty
        func openPart() { if separate { list.append(.beginGroup(opacity: Double(opacity))) } }
        func closePart() {
            guard separate else { return }
            // A part that drew nothing leaves no empty group behind.
            if case .beginGroup? = list.commands.last { list.commands.removeLast() } else { list.append(.endGroup) }
        }
        if opacity < 1, !separate {
            list.append(.beginGroup(opacity: Double(opacity)))
            groups += 1
        }
        if let mask {
            // The mask's alpha (its own fill and shape) clips everything the layer paints.
            list.append(.beginMask(bounds: rect))
            var maskContext = child
            maskContext.origin = CGPoint(x: child.origin.x - bounds.minX, y: child.origin.y - bounds.minY)
            mask.paint(into: &list, context: maskContext, style: effective)
            list.append(.beginMasked)
            groups += 1
        }
        // The shadow's colour, blur and offset as they show now (a running animation's).
        let shadowAnimating = !animatingGroups.isEmpty
        let shadowModel = shadowColor.flatMap { RGBA(cgColor: $0) }
        let shownShadowColor = shadowAnimating ? presented(.shadowColor, model: .color(shadowModel)).color : shadowModel
        let shadowRadius = shadowAnimating ? CGFloat(presented(.shadowRadius, model: .scalar(Double(self.shadowRadius))).scalar) : self.shadowRadius
        let offsetPoint = shadowAnimating ? presented(.shadowOffset, model: .point(CGPoint(x: self.shadowOffset.width, y: self.shadowOffset.height))).point
            : CGPoint(x: self.shadowOffset.width, y: self.shadowOffset.height)
        let shadowOffset = CGSize(width: offsetPoint.x, height: offsetPoint.y)
        if shadowOpacity > 0, let color = shownShadowColor {
            let shadow = color.multiplyingAlpha(by: Double(shadowOpacity))
            if let shadowPath = shadowAnimating ? presented(.shadowPath, model: .path(self.shadowPath)).pathValue : self.shadowPath {
                // The shadow path casts the shadow on its own, under what the layer paints,
                // whatever the layer's content: an opaque layer's path is filled in its background
                // colour under its shadow (`uikit/view/looks`, measured), and a layer that isn't
                // opaque, a clear one included, casts the path's shadow alone, the path itself
                // unpainted and nothing knocked out under it (modelled on Core Animation, not yet
                // measured against the simulator).
                let placed = shadowPath.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
                if let fill = background, fill.alpha >= 1 {
                    list.append(.beginShadow(shadow, radius: shadowRadius, offset: CGSize(width: shadowOffset.width, height: shadowOffset.height)))
                    list.append(.fillPath(placed, fill))
                    list.append(.endGroup)
                } else {
                    list.commands.append(contentsOf: Self.pathShadow(placed, color: shadow, radius: shadowRadius, offset: shadowOffset))
                }
            } else {
                list.append(.beginShadow(shadow, radius: shadowRadius, offset: CGSize(width: shadowOffset.width, height: shadowOffset.height)))
                groups += 1
            }
        }
        // CoreAnimation does not clamp a corner radius past half a side: the arcs cross and the
        // nonzero fill makes a lens (uikit/view/looks `overRadius`); the painter's rounded rects
        // clamp, so those corners take an explicit path.
        // A drawing that blends or clears composites against the view's own background and
        // earlier drawing, as in a layer's backing store: the view's painting goes in a group.
        if let view, view.drawingRecorded(scale: context.scale).usesBlending {
            list.append(.beginGroup(opacity: 1))
            groups += 1
        }
        let overRadius = cornerRadius > min(rect.width, rect.height) / 2 && maskedCorners == .all && cornerCurve == .circular
        let radius = cornerRadius > 0 && maskedCorners == .all && !overRadius ? min(cornerRadius, min(rect.width, rect.height) / 2) : 0
        let popoverShape = popoverArrow.map { Self.popoverPath(rect, arrow: $0, pointsDown: popoverArrowPointsDown, cardHeight: popoverCardHeight, radius: cornerRadius) }
        if let color = background, color.alpha > 0 {
            openPart()
            defer { closePart() }
            if let popoverShape {
                list.append(.fillPath(popoverShape, color))
            } else if overRadius {
                list.append(.fillPath(Self.unclampedCornerPath(rect, radius: cornerRadius), color))
            } else if cornerRadius > 0, maskedCorners != .all {
                list.append(.fillPath(Self.cornerPath(rect, radius: cornerRadius, corners: maskedCorners, curve: cornerCurve), color))
            } else if radius > 0 {
                if cornerCurve == .continuous {
                    list.append(.fillPath(Path(roundedRect: rect, cornerRadius: radius, style: .continuous), color))
                } else {
                    list.append(.fillRRect(rect, cornerRadius: radius, color))
                }
            } else {
                list.append(.fillRect(rect, color))
            }
        }
        if masksToBounds {
            list.append(.save)
            if let popoverShape {
                list.append(.clipPath(popoverShape))
            } else if overRadius {
                list.append(.clipPath(Self.unclampedCornerPath(rect, radius: cornerRadius)))
            } else if cornerRadius > 0, maskedCorners != .all {
                list.append(.clipPath(Self.cornerPath(rect, radius: cornerRadius, corners: maskedCorners, curve: cornerCurve)))
            } else if radius > 0 {
                list.append(cornerCurve == .continuous ? .clipPath(Path(roundedRect: rect, cornerRadius: radius, style: .continuous)) : .clipRRect(rect, cornerRadius: radius))
            } else {
                list.append(.clipRect(rect))
            }
        }
        // The content is scrolled by the bounds origin.
        child.origin = CGPoint(x: child.origin.x - bounds.minX, y: child.origin.y - bounds.minY)
        openPart()
        if let shape = self as? CAShapeLayer {
            shape.paintShape(into: &list, context: child)
        } else if let gradient = self as? CAGradientLayer {
            gradient.paintGradient(into: &list, context: child)
        } else if let text = self as? CATextLayer {
            text.paintText(into: &list, context: child)
        } else if let emitter = self as? CAEmitterLayer {
            emitter.paintParticles(into: &list, context: child)
        }
        #if !canImport(CoreGraphics) || os(WASI)
        let paintedContents = paintContents(into: &list, in: rect)
        #else
        let paintedContents = false
        #endif
        if !paintedContents, let tiled = self as? CATiledLayer { tiled.drawMissingTiles() }
        if !paintedContents, let drawn = drawnContent { paintDrawnContent(drawn, into: &list, context: child, rect: rect, size: bounds.size) }
        if !paintedContents { view?.drawContent(into: &list, context: child, style: effective) }
        closePart()
        // What a page script draws beneath the canvas for this view (a MapLibre map) shows
        // through its frame, cleared here, under its subviews and what is painted after it.
        if let provider = view as? _UIHostElementProviding, case .script? = provider._hostElementKind {
            list.append(.beginBlend(.destinationOut, bounds: rect))
            list.append(.fillRect(rect, .black))
            list.append(.endGroup)
        }
        // The sublayer transform applies about the layer's anchor in its bounds.
        let sublayers = sublayerTransform.isIdentity ? nil
            : sublayerTransform.about(CGPoint(x: rect.minX + rect.width * anchorPoint.x, y: rect.minY + rect.height * anchorPoint.y))
        if let replicator = self as? CAReplicatorLayer {
            openPart()
            replicator.paintInstances(into: &list, context: child, rect: rect, sublayerTransform: sublayers, style: effective)
            closePart()
        } else {
            for layer in (self.sublayers ?? []).sorted(by: { $0.presentedZPosition < $1.presentedZPosition }) {
                openPart()
                layer.paint(into: &list, context: child, style: effective, sublayerTransform: sublayers)
                closePart()
            }
        }
        if masksToBounds { list.append(.restore) }
        if borderWidth > 0, let color = border, color.alpha > 0 {
            // The border is drawn inside the bounds, centred on a line half the width in.
            let inset = rect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2)
            let path: Path
            if cornerRadius > 0, maskedCorners != .all {
                path = Self.cornerPath(inset, radius: max(0, cornerRadius - borderWidth / 2), corners: maskedCorners, curve: cornerCurve)
            } else if radius > 0 {
                path = Path(roundedRect: inset, cornerRadius: max(0, radius - borderWidth / 2), style: cornerCurve == .continuous ? .continuous : .circular)
            } else {
                path = Path(inset)
            }
            openPart()
            list.append(.strokePath(path, style: StrokeStyle(lineWidth: borderWidth), color))
            closePart()
        }
        for _ in 0..<groups { list.append(.endGroup) }
    }

    /// CoreAnimation's rounded rectangle with a radius past half a side: the quarter arcs are
    /// laid out as if they fit, the straight edges run backwards, and the nonzero fill of the
    /// crossing path is a lens.
    /// What `draw(in:)` drew, at the layer's place; drawn at another size than the bounds have
    /// now, it is stretched to them when the gravity resizes.
    private func paintDrawnContent(_ drawn: (commands: [DisplayCommand], size: CGSize), into list: inout DisplayList, context: PaintContext, rect: CGRect, size: CGSize) {
        let commands = UIView.DrawingCache.translated(drawn.commands, by: context.origin)
        let stretch = contentsGravity == .resize && drawn.size != size && drawn.size.width > 0 && drawn.size.height > 0
        guard stretch else { list.commands.append(contentsOf: commands); return }
        list.append(.save)
        list.append(.concat(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: size.width / drawn.size.width, y: size.height / drawn.size.height)
            .translatedBy(x: -rect.minX, y: -rect.minY)))
        list.commands.append(contentsOf: commands)
        list.append(.restore)
    }

    static func unclampedCornerPath(_ rect: CGRect, radius r: CGFloat) -> Path {
        let k: CGFloat = 0.5522847498 * r
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control1: CGPoint(x: rect.maxX - r + k, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + r - k))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control1: CGPoint(x: rect.maxX, y: rect.maxY - r + k), control2: CGPoint(x: rect.maxX - r + k, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control1: CGPoint(x: rect.minX + r - k, y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.maxY - r + k))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.minY + r - k), control2: CGPoint(x: rect.minX + r - k, y: rect.minY))
        path.closeSubpath()
        return path
    }

    /// A rectangle with only some corners rounded.
    static func cornerPath(_ rect: CGRect, radius: CGFloat, corners: CACornerMask, curve: CALayerCornerCurve) -> Path {
        let r = min(radius, min(rect.width, rect.height) / 2)
        let radii = RectangleCornerRadii(
            topLeading: corners.contains(.layerMinXMinYCorner) ? r : 0,
            bottomLeading: corners.contains(.layerMinXMaxYCorner) ? r : 0,
            bottomTrailing: corners.contains(.layerMaxXMaxYCorner) ? r : 0,
            topTrailing: corners.contains(.layerMaxXMinYCorner) ? r : 0)
        return Path(roundedRect: rect, cornerRadii: radii, style: curve == .continuous ? .continuous : .circular)
    }
}

extension CAShapeLayer {
    /// Fills and strokes the path in the layer's coordinates (absolute through the context).
    /// The stroke window, line width and colours paint as presented: a running animation's
    /// values (a progress ring's `strokeEnd`), else the model's. The fill takes the whole path;
    /// `strokeStart` and `strokeEnd` trim only the stroke, as in Core Animation.
    func paintShape(into list: inout DisplayList, context: PaintContext) {
        let animating = !animatingGroups.isEmpty
        // A running animation's path, else the model's.
        guard let path = animating ? presented(.path, model: .path(self.path)).pathValue : self.path else { return }
        func scalar(_ property: AnimatableProperty, _ model: CGFloat) -> CGFloat {
            animating ? CGFloat(presented(property, model: .scalar(Double(model))).scalar) : model
        }
        func color(_ property: AnimatableProperty, _ model: CGColor?) -> RGBA? {
            let rgba = model.flatMap { RGBA(cgColor: $0) }
            return animating ? presented(property, model: .color(rgba)).color : rgba
        }
        let strokeStart = min(1, max(0, scalar(.strokeStart, self.strokeStart)))
        let strokeEnd = min(1, max(0, scalar(.strokeEnd, self.strokeEnd)))
        let lineWidth = scalar(.lineWidth, self.lineWidth)
        let dashPhase = scalar(.lineDashPhase, lineDashPhase), miterLimit = scalar(.miterLimit, self.miterLimit)
        let modelDash = (lineDashPattern ?? []).map { Double($0) }
        let dash = (animating ? presented(.lineDashPattern, model: .numbers(modelDash)).numbers : modelDash).map { CGFloat(max(0, $0)) }
        let shift = CGAffineTransform(translationX: context.origin.x, y: context.origin.y)
        if let color = color(.fillColor, fillColor), color.alpha > 0 {
            list.append(.fillPath(path.applying(shift), color, eoFill: fillRule == .evenOdd))
        }
        if let color = color(.strokeColor, strokeColor), color.alpha > 0, lineWidth > 0, strokeEnd > strokeStart {
            let stroked = strokeStart > 0 || strokeEnd < 1 ? path.trimmedPath(from: strokeStart, to: strokeEnd) : path
            list.append(.strokePath(stroked.applying(shift), style: StrokeStyle(lineWidth: lineWidth, lineCap: lineCap, lineJoin: lineJoin, miterLimit: miterLimit,
                                                                               dash: dash, dashPhase: dashPhase), color))
        }
    }
}

extension CALayer {
    /// A popover's card with its arrow: the rounded card over `cardHeight` (at the top when the
    /// arrow points down, else under the arrow) and the arrow's triangle, one path.
    static func popoverPath(_ rect: CGRect, arrow: CGRect, pointsDown: Bool, cardHeight: CGFloat, radius: CGFloat) -> Path {
        let card = CGRect(x: rect.minX, y: pointsDown ? rect.minY : rect.minY + (rect.height - cardHeight), width: rect.width, height: cardHeight)
        var path = Path(roundedRect: card, cornerRadius: min(radius, min(card.width, card.height) / 2), style: .continuous)
        let a = CGRect(x: rect.minX + arrow.minX, y: rect.minY + arrow.minY, width: arrow.width, height: arrow.height)
        if pointsDown {
            path.move(to: CGPoint(x: a.minX, y: a.minY - 1))
            path.addLine(to: CGPoint(x: a.midX, y: a.maxY))
            path.addLine(to: CGPoint(x: a.maxX, y: a.minY - 1))
        } else {
            path.move(to: CGPoint(x: a.minX, y: a.maxY + 1))
            path.addLine(to: CGPoint(x: a.midX, y: a.minY))
            path.addLine(to: CGPoint(x: a.maxX, y: a.maxY + 1))
        }
        path.closeSubpath()
        return path
    }
}

extension CATransform3D {
    /// This transform applied about `point`: moved there, transformed, moved back.
    func about(_ point: CGPoint) -> CATransform3D {
        guard !isIdentity else { return self }
        var to = CATransform3D(), back = CATransform3D()
        to.m41 = -point.x; to.m42 = -point.y
        back.m41 = point.x; back.m42 = point.y
        return CATransform3DConcat(CATransform3DConcat(to, self), back)
    }

    /// Where the plane z = 0 lands on the plane it is drawn on, with depth dropped: a point
    /// (x, y, 0, 1) goes to (X, Y, Z, W), and is drawn at (X / W, Y / W).
    var flatProjection: DisplayProjection {
        DisplayProjection(m11: m11, m12: m12, m13: m14, m21: m21, m22: m22, m23: m24, m31: m41, m32: m42, m33: m44)
    }
}

extension DisplayProjection {
    /// Whether the plane is seen from behind: the projection turns its picture over wherever it
    /// is in front of the eye (its determinant is below zero there, as the local scale of a
    /// projection is the determinant over w cubed).
    var showsBack: Bool {
        m11 * (m22 * m33 - m23 * m32) - m12 * (m21 * m33 - m23 * m31) + m13 * (m21 * m32 - m22 * m31) < 0
    }
}

extension CALayer {
    /// The depth siblings are painted in, back to front: the presented zPosition while an
    /// animation moves it, else the model's (issue 1423). Equal depths keep their order.
    var presentedZPosition: CGFloat {
        animatingGroups.isEmpty ? zPosition : CGFloat(presented(.zPosition, model: .scalar(Double(zPosition))).scalar)
    }

    /// A shadow path's shadow with nothing of the path painted: the path moved by the offset in
    /// the shadow's colour, blurred by the radius (as a shadow's, the Gaussian's sigma), so a
    /// layer that isn't opaque still casts its shadow path's shadow, seen through the layer.
    static func pathShadow(_ path: Path, color: RGBA, radius: CGFloat, offset: CGSize) -> [DisplayCommand] {
        guard color.alpha > 0, !path.isEmpty else { return [] }
        let moved = path.applying(CGAffineTransform(translationX: offset.width, y: offset.height))
        guard radius > 0 else { return [.fillPath(moved, color)] }
        return [.beginFilter(.blur(radius: radius, opaque: false), bounds: moved.boundingRect), .fillPath(moved, color), .endGroup]
    }
}
