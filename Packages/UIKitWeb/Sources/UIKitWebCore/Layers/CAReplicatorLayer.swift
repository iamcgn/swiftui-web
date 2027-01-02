// CAReplicatorLayer (Docs/elements/UIKit/Animation.md, "Replicator layers"): a layer that
// draws its sublayers several times over. Instance 0 is the sublayers as they are; each
// instance after it takes the one before through `instanceTransform`, about the replicator's
// centre, so a turn of a twelfth of a circle and a count of 12 rings a spinner's spokes round
// the middle. Each instance's colour multiplies what it draws: `instanceColor` for the first,
// and the red, green, blue and alpha offsets added once more for each instance after it
// (clamped to 0…1), so an alpha offset of -1/12 fades the spokes out round the ring. Each
// instance shows its sublayers' animations `instanceDelay` seconds later than the one before,
// on the replicator's clock: before an instance's time reaches an animation's start, that
// instance shows the model (or the first frame, filling backwards). The instances are drawn
// only: hit testing and the layer tree hold the sublayers once. With `preservesDepth` the
// copies stay in the replicator's 3D space, as a transform layer's sublayers do: every copy of
// every sublayer is drawn farthest first by the depth its position lands at, so a ring of
// copies turned about the y axis passes behind and in front of itself.

/// A layer that draws copies of its sublayers, each transformed, tinted and delayed a step
/// further than the one before.
open class CAReplicatorLayer: CALayer {
    /// How many times the sublayers are drawn (none at 0 or below).
    open var instanceCount: Int = 1 { didSet { changed() } }
    /// Seconds each instance runs behind the one before, on the replicator's clock.
    open var instanceDelay: Double = 0 {
        didSet { record(.instanceDelay, .scalar(oldValue), .scalar(instanceDelay)) }
    }
    /// Takes each instance to the next, about the centre of the replicator's bounds.
    open var instanceTransform: CATransform3D = CATransform3DIdentity {
        didSet {
            if !CATransform3DEqualToTransform(oldValue, instanceTransform) {
                record(.instanceTransform, .layerTransform(oldValue), .layerTransform(instanceTransform))
            } else { changed() }
        }
    }
    /// The first instance's colour, which multiplies what it draws (white leaves it as it is).
    open var instanceColor: CGColor? = CGColor(red: 1, green: 1, blue: 1, alpha: 1) {
        didSet {
            record(.instanceColor, .color(oldValue.flatMap { RGBA(cgColor: $0) } ?? Self.white),
                   .color(instanceColor.flatMap { RGBA(cgColor: $0) } ?? Self.white))
        }
    }
    open var instanceRedOffset: Float = 0 {
        didSet { record(.instanceRedOffset, .scalar(Double(oldValue)), .scalar(Double(instanceRedOffset))) }
    }
    open var instanceGreenOffset: Float = 0 {
        didSet { record(.instanceGreenOffset, .scalar(Double(oldValue)), .scalar(Double(instanceGreenOffset))) }
    }
    open var instanceBlueOffset: Float = 0 {
        didSet { record(.instanceBlueOffset, .scalar(Double(oldValue)), .scalar(Double(instanceBlueOffset))) }
    }
    open var instanceAlphaOffset: Float = 0 {
        didSet { record(.instanceAlphaOffset, .scalar(Double(oldValue)), .scalar(Double(instanceAlphaOffset))) }
    }
    /// Whether the copies are drawn by depth (farthest first) rather than in order, last on top.
    open var preservesDepth = false { didSet { changed() } }

    public required init() { super.init() }

    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        guard let other = other as? CAReplicatorLayer else { return }
        instanceCount = other.instanceCount
        instanceDelay = other.instanceDelay
        instanceTransform = other.instanceTransform
        instanceColor = other.instanceColor
        instanceRedOffset = other.instanceRedOffset
        instanceGreenOffset = other.instanceGreenOffset
        instanceBlueOffset = other.instanceBlueOffset
        instanceAlphaOffset = other.instanceAlphaOffset
        preservesDepth = other.preservesDepth
    }

    private static let white = RGBA(red: 1, green: 1, blue: 1)

    #if canImport(ObjectiveC)
    /// The instance properties by their Core Animation keys, as `value(forKey:)` and
    /// `setValue(_:forKey:)` reach them on iOS (key-value coding needs the Objective-C runtime).
    override func layerProperty(forKey key: String) -> Any?? {
        switch key {
        case "instanceCount": return .some(instanceCount)
        case "instanceDelay": return .some(instanceDelay)
        case "instanceTransform": return .some(instanceTransform)
        case "instanceColor": return .some(instanceColor)
        case "instanceRedOffset": return .some(instanceRedOffset)
        case "instanceGreenOffset": return .some(instanceGreenOffset)
        case "instanceBlueOffset": return .some(instanceBlueOffset)
        case "instanceAlphaOffset": return .some(instanceAlphaOffset)
        case "preservesDepth": return .some(preservesDepth)
        default: return super.layerProperty(forKey: key)
        }
    }

    override func setLayerProperty(_ value: Any?, forKey key: String) -> Bool {
        func number() -> Double? { value.flatMap { LayerKeyPath.number($0) } }
        switch key {
        case "instanceCount": if let v = number() { instanceCount = Int(v) }
        case "instanceDelay": if let v = number() { instanceDelay = v }
        case "instanceTransform": if let v = value as? CATransform3D { instanceTransform = v }
        case "instanceColor":
            if let value { if let color = LayerKeyPath.color(value) { instanceColor = color.cgColor } } else { instanceColor = nil }
        case "instanceRedOffset": if let v = number() { instanceRedOffset = Float(v) }
        case "instanceGreenOffset": if let v = number() { instanceGreenOffset = Float(v) }
        case "instanceBlueOffset": if let v = number() { instanceBlueOffset = Float(v) }
        case "instanceAlphaOffset": if let v = number() { instanceAlphaOffset = Float(v) }
        case "preservesDepth":
            if let v = value as? Bool { preservesDepth = v } else if let v = value as? NSNumber { preservesDepth = v.boolValue }
        default: return super.setLayerProperty(value, forKey: key)
        }
        return true
    }
    #endif

    private func changed() {
        setNeedsDisplay()
        UIKitScene.shared.setNeedsFrame()
    }

    /// A change to an animatable instance property joins the open animation block, or animates
    /// implicitly under the current transaction as a standalone layer's does: all of them are
    /// animatable in Core Animation.
    private func record(_ property: AnimatableProperty, _ from: AnimatableValue, _ to: AnimatableValue) {
        UIViewAnimationContext.record(self, property, from: from, to: to)
        changed()
    }

    /// The instance properties as painting shows them now: a running animation's values, else
    /// the model's.
    struct Step {
        var delay: Double
        var transform: CATransform3D
        var color: RGBA
        var red: Double, green: Double, blue: Double, alpha: Double
    }

    var shownStep: Step {
        func scalar(_ property: AnimatableProperty) -> Double { presented(property, model: modelValue(property)).scalar }
        return Step(delay: scalar(.instanceDelay),
                    transform: presented(.instanceTransform, model: modelValue(.instanceTransform)).transform3D,
                    color: presented(.instanceColor, model: modelValue(.instanceColor)).color ?? Self.white,
                    red: scalar(.instanceRedOffset), green: scalar(.instanceGreenOffset),
                    blue: scalar(.instanceBlueOffset), alpha: scalar(.instanceAlphaOffset))
    }

    /// The colour of instance `index`: the first's with the offsets added `index` times.
    func instanceColor(at index: Int) -> RGBA { instanceColor(at: index, step: shownStep) }

    func instanceColor(at index: Int, step: Step) -> RGBA {
        func add(_ value: Double, _ offset: Double) -> Double { min(1, max(0, value + Double(index) * offset)) }
        return RGBA(red: add(step.color.red, step.red), green: add(step.color.green, step.green),
                    blue: add(step.color.blue, step.blue), alpha: add(step.color.alpha, step.alpha))
    }

    /// Paints the sublayers once for each instance, in `rect` (the replicator's bounds, absolute)
    /// with the replicator's own sublayer transform, if any, after each instance's.
    func paintInstances(into list: inout DisplayList, context: PaintContext, rect: CGRect, sublayerTransform: CATransform3D?, style: UIUserInterfaceStyle) {
        let ordered = (sublayers ?? []).sorted { $0.presentedZPosition < $1.presentedZPosition }
        guard instanceCount > 0, !ordered.isEmpty else { return }
        let shown = shownStep
        let step = shown.transform.about(CGPoint(x: rect.midX, y: rect.midY))
        // instanceDelay is in the replicator's time: in the root clock's, for the animations.
        let speed = effectiveSpeed
        let previousLag = UIViewAnimationGroup.instanceLag
        defer { UIViewAnimationGroup.instanceLag = previousLag }
        if preservesDepth {
            paintInstancesInDepth(ordered, into: &list, context: context, step: step, shown: shown, sublayerTransform: sublayerTransform, style: style, lag: previousLag, speed: speed)
            return
        }
        var accumulated = CATransform3DIdentity
        for index in 0..<instanceCount {
            defer { accumulated = CATransform3DConcat(accumulated, step) }
            let color = instanceColor(at: index, step: shown)
            guard color.alpha > 0 else { continue }
            UIViewAnimationGroup.instanceLag = previousLag + (speed != 0 ? Double(index) * shown.delay / speed : 0)
            var transform: CATransform3D? = index == 0 ? nil : accumulated
            if let sublayerTransform { transform = transform.map { CATransform3DConcat($0, sublayerTransform) } ?? sublayerTransform }
            var instance = DisplayList()
            for layer in ordered { layer.paint(into: &instance, context: context, style: style, sublayerTransform: transform) }
            guard !instance.commands.isEmpty else { continue }
            let tinted = color.red < 1 || color.green < 1 || color.blue < 1
            if tinted {
                let bounds = Self.transformedExtent(of: instance.commands) ?? UIScreen.main.bounds.union(rect)
                list.append(.beginFilter(.colorMatrix(.multiply(RGBA(red: color.red, green: color.green, blue: color.blue))), bounds: bounds))
            }
            if color.alpha < 1 { list.append(.beginGroup(opacity: color.alpha)) }
            list.commands.append(contentsOf: instance.commands)
            if color.alpha < 1 { list.append(.endGroup) }
            if tinted { list.append(.endGroup) }
        }
    }

    /// Paints every copy of every sublayer farthest first: the depth of the sublayer's position
    /// through its own transform (and zPosition), the copy's step and the replicator's sublayer
    /// transform, keeping instance and sublayer order where depths tie. Each copy takes its
    /// instance's colour and delay on its own.
    private func paintInstancesInDepth(_ ordered: [CALayer], into list: inout DisplayList, context: PaintContext, step: CATransform3D, shown: Step,
                                       sublayerTransform: CATransform3D?, style: UIUserInterfaceStyle, lag: Double, speed: Double) {
        struct Copy { var index: Int; var order: Int; var depth: CGFloat; var layer: CALayer; var transform: CATransform3D? }
        var copies: [Copy] = []
        var accumulated = CATransform3DIdentity
        for index in 0..<instanceCount {
            defer { accumulated = CATransform3DConcat(accumulated, step) }
            var transform: CATransform3D? = index == 0 ? nil : accumulated
            if let sublayerTransform { transform = transform.map { CATransform3DConcat($0, sublayerTransform) } ?? sublayerTransform }
            for (order, layer) in ordered.enumerated() {
                let at = CGPoint(x: context.origin.x + layer.position.x, y: context.origin.y + layer.position.y)
                var own = layer.transform
                if layer.zPosition != 0 { own = CATransform3DConcat(own, CATransform3DMakeTranslation(0, 0, layer.zPosition)) }
                let m = transform.map { CATransform3DConcat(own.about(at), $0) } ?? own.about(at)
                copies.append(Copy(index: index, order: order, depth: at.x * m.m13 + at.y * m.m23 + m.m43, layer: layer, transform: transform))
            }
        }
        copies.sort { a, b in
            if a.depth != b.depth { return a.depth < b.depth }
            return a.index != b.index ? a.index < b.index : a.order < b.order
        }
        for copy in copies {
            let color = instanceColor(at: copy.index, step: shown)
            guard color.alpha > 0 else { continue }
            UIViewAnimationGroup.instanceLag = lag + (speed != 0 ? Double(copy.index) * shown.delay / speed : 0)
            var drawn = DisplayList()
            copy.layer.paint(into: &drawn, context: context, style: style, sublayerTransform: copy.transform)
            guard !drawn.commands.isEmpty else { continue }
            let tinted = color.red < 1 || color.green < 1 || color.blue < 1
            if tinted {
                let bounds = Self.transformedExtent(of: drawn.commands) ?? UIScreen.main.bounds
                list.append(.beginFilter(.colorMatrix(.multiply(RGBA(red: color.red, green: color.green, blue: color.blue))), bounds: bounds))
            }
            if color.alpha < 1 { list.append(.beginGroup(opacity: color.alpha)) }
            list.commands.append(contentsOf: drawn.commands)
            if color.alpha < 1 { list.append(.endGroup) }
            if tinted { list.append(.endGroup) }
        }
    }

    /// The box `commands` paint into, through the transforms they concatenate (text by a generous
    /// box from its size); nil when they draw through a projection, whose reach isn't followed.
    static func transformedExtent(of commands: [DisplayCommand]) -> CGRect? {
        var extent = CGRect.null
        var current = CGAffineTransform.identity
        var saved: [CGAffineTransform] = []
        var shadowReach: CGFloat = 0
        func add(_ rect: CGRect) { if !rect.isNull { extent = extent.union(rect.applying(current)) } }
        for command in commands {
            switch command {
            case .save: saved.append(current)
            case .restore: current = saved.popLast() ?? .identity
            case .concat(let transform): current = transform.concatenating(current)
            case .beginProjection: return nil
            case .fillRect(let rect, _), .fillRRect(let rect, _, _): add(rect)
            case .fillPath(let path, _, _), .fillGradient(let path, _, _): add(path.boundingRect)
            case .strokePath(let path, let style, _), .strokeGradient(let path, let style, _): add(path.strokedPath(style).boundingRect)
            case .drawText(let text, let font, let origin, _), .drawTextGradient(let text, let font, let origin, _):
                add(CGRect(x: origin.x - font.size, y: origin.y - font.size * 1.5, width: CGFloat(text.count + 2) * font.size, height: font.size * 2.5))
            case .drawImage(let draw): add(draw.rect)
            case .drawBitmap(_, let rect), .drawMesh(_, let rect): add(rect)
            case .backdropBlur(_, let bounds, _, _): add(bounds)
            case .beginShadow(_, let radius, let offset):
                // Room for the shadow round all that is drawn.
                shadowReach = max(shadowReach, 3 * radius + max(abs(offset.width), abs(offset.height)))
            case .beginFilter(.blur(let radius, false), _):
                // A blurred group (a shadow path's shadow on a layer that isn't opaque) reaches
                // three sigma past what it draws.
                shadowReach = max(shadowReach, 3 * radius)
            default: break
            }
        }
        return extent.isNull ? nil : extent.insetBy(dx: -shadowReach, dy: -shadowReach)
    }
}
