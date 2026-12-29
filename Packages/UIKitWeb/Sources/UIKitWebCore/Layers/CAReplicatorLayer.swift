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
// only: hit testing and the layer tree hold the sublayers once.

/// A layer that draws copies of its sublayers, each transformed, tinted and delayed a step
/// further than the one before.
open class CAReplicatorLayer: CALayer {
    /// How many times the sublayers are drawn (none at 0 or below).
    open var instanceCount: Int = 1 { didSet { changed() } }
    /// Seconds each instance runs behind the one before, on the replicator's clock.
    open var instanceDelay: Double = 0 { didSet { changed() } }
    /// Takes each instance to the next, about the centre of the replicator's bounds.
    open var instanceTransform: CATransform3D = CATransform3DIdentity { didSet { changed() } }
    /// The first instance's colour, which multiplies what it draws (white leaves it as it is).
    open var instanceColor: CGColor? = CGColor(red: 1, green: 1, blue: 1, alpha: 1) { didSet { changed() } }
    open var instanceRedOffset: Float = 0 { didSet { changed() } }
    open var instanceGreenOffset: Float = 0 { didSet { changed() } }
    open var instanceBlueOffset: Float = 0 { didSet { changed() } }
    open var instanceAlphaOffset: Float = 0 { didSet { changed() } }
    /// Kept: the instances are drawn flat in order, last on top, as with it off.
    open var preservesDepth = false

    public required init() { super.init() }

    public override init(layer: Any) {
        super.init(layer: layer)
        guard let other = layer as? CAReplicatorLayer else { return }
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

    private func changed() {
        setNeedsDisplay()
        UIKitScene.shared.setNeedsFrame()
    }

    /// The colour of instance `index`: the first's with the offsets added `index` times.
    func instanceColor(at index: Int) -> RGBA {
        let base = instanceColor.flatMap { RGBA(cgColor: $0) } ?? RGBA(red: 1, green: 1, blue: 1)
        func step(_ value: Double, _ offset: Float) -> Double { min(1, max(0, value + Double(index) * Double(offset))) }
        return RGBA(red: step(base.red, instanceRedOffset), green: step(base.green, instanceGreenOffset),
                    blue: step(base.blue, instanceBlueOffset), alpha: step(base.alpha, instanceAlphaOffset))
    }

    /// Paints the sublayers once for each instance, in `rect` (the replicator's bounds, absolute)
    /// with the replicator's own sublayer transform, if any, after each instance's.
    func paintInstances(into list: inout DisplayList, context: PaintContext, rect: CGRect, sublayerTransform: CATransform3D?, style: UIUserInterfaceStyle) {
        let ordered = (sublayers ?? []).sorted { $0.presentedZPosition < $1.presentedZPosition }
        guard instanceCount > 0, !ordered.isEmpty else { return }
        let step = instanceTransform.about(CGPoint(x: rect.midX, y: rect.midY))
        // instanceDelay is in the replicator's time: in the root clock's, for the animations.
        let speed = effectiveSpeed
        let previousLag = UIViewAnimationGroup.instanceLag
        defer { UIViewAnimationGroup.instanceLag = previousLag }
        var accumulated = CATransform3DIdentity
        for index in 0..<instanceCount {
            defer { accumulated = CATransform3DConcat(accumulated, step) }
            let color = instanceColor(at: index)
            guard color.alpha > 0 else { continue }
            UIViewAnimationGroup.instanceLag = previousLag + (speed != 0 ? Double(index) * instanceDelay / speed : 0)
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
