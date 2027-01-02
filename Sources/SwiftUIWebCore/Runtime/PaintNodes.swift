// Nodes that draw: colours, shapes, text, and the modifiers that layer, fade or clip.

/// Node for a shape view (`_ShapeView`, `FillShapeView`, `StrokeShapeView`, …): the view sizes
/// and paints itself.
@MainActor
package final class ShapeNode<V: _ShapePainting>: LeafNode<V> {
    /// The view shown when the running tween started (`presentation.effect` runs 0 to 1).
    private var origin: V?

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        view._shapeSizeThatFits(proposal)
    }

    /// A change of the shape's animatable data, of a stroke's style or from one plain colour
    /// to another under an animation tweens from what is shown, as SwiftUI's shape views do
    /// (`Circle().trim(from: 0, to: progress).stroke(...)`, a filled rounded rectangle whose
    /// radius or colour changes); without one it jumps.
    override package func update(view: V, environment: EnvironmentValues, force: Bool) {
        let previous = self.view
        let shown = presentedView
        super.update(view: view, environment: environment, force: force)
        guard view._shapeAnimates(from: previous, in: environment) else { return }
        if let animation = runtime.effectiveUpdateAnimation(for: self) {
            origin = shown
            let presentation = self.presentation ?? NodePresentation()
            presentation.effect = Tween(from: [0], to: [1], animation: animation, start: runtime.animationClock)
            self.presentation = presentation
            runtime.register(animating: self)
        } else {
            origin = nil
            presentation?.effect = nil
        }
    }

    /// The view to paint: between the tween's origin and the current view while animating.
    package var presentedView: V {
        guard let origin, let amount = presentation?.effect?.value(at: runtime.animationClock).first else { return view }
        return view._shapeInterpolated(from: origin, amount: amount, in: environment)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let view = presentedView
        _withContainerShape(for: self) { view._paintShape(in: absoluteBounds(context), environment: environment, scale: context.scale, into: &list) }
    }
}

/// A modifier whose background or overlay views paint beside its content.
@MainActor
package protocol _LayerHosting: AnyObject {
    /// The layer views among `node`'s painted children (`node` is the modifier or its proxy).
    func layerNodes(under node: ViewNode) -> [ViewNode]
}

/// Background / overlay: a second subtree laid out against the content's size. When the content
/// is a list, every element gets its own layer instance (`Group { A; B }.background(...)` draws
/// two backgrounds), created when the element is first placed and dropped when it goes away.
@MainActor
package final class LayeredNode<Content: View, Modifier: ViewModifier, Layer: View>: UnaryLayoutModifierNode<Content, Modifier>, _LayerHosting {
    private struct Slot {
        weak var target: ViewNode?
        let layer: TypedNode<Layer>
    }

    package enum Mode { case background, overlay, mask }

    private var slots: [ObjectIdentifier: Slot] = [:]
    private let layerPath: KeyPath<ModifiedContent<Content, Modifier>, Layer>
    private let alignmentPath: KeyPath<ModifiedContent<Content, Modifier>, Alignment>
    private let mode: Mode

    package init(_ context: _NodeContext<ModifiedContent<Content, Modifier>>,
                 layer: KeyPath<ModifiedContent<Content, Modifier>, Layer>,
                 alignment: KeyPath<ModifiedContent<Content, Modifier>, Alignment>, mode: Mode) {
        layerPath = layer
        alignmentPath = alignment
        self.mode = mode
        super.init(context)
        for target in targets { _ = self.layer(for: target) }
    }

    package convenience init(_ context: _NodeContext<ModifiedContent<Content, Modifier>>,
                             layer: KeyPath<ModifiedContent<Content, Modifier>, Layer>,
                             alignment: KeyPath<ModifiedContent<Content, Modifier>, Alignment>, isOverlay: Bool) {
        self.init(context, layer: layer, alignment: alignment, mode: isOverlay ? .overlay : .background)
    }

    /// The layer subtree for one element, in target order.
    package var layers: [TypedNode<Layer>] { targets.compactMap { slots[ObjectIdentifier($0)]?.layer } }

    /// For tests: the single layer of a non-list content.
    package var layer: TypedNode<Layer>! { layers.first }

    /// The environment the layer sees: a mask draws with an opaque black foreground (the
    /// label colour's 85 % alpha would otherwise fade the masked content).
    private var layerEnvironment: EnvironmentValues {
        guard mode == .mask else { return environment }
        var masked = environment
        masked.foregroundColor = .black
        masked.foregroundGradient = nil
        return masked
    }

    private func layer(for target: ViewNode) -> TypedNode<Layer> {
        let key = ObjectIdentifier(target)
        if let slot = slots[key], slot.target === target { return slot.layer }
        let node = Layer._makeNode(_NodeContext(view: view[keyPath: layerPath], parent: self, environment: layerEnvironment))
        slots[key] = Slot(target: target, layer: node)
        return node
    }

    override package func update(view: ModifiedContent<Content, Modifier>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        let live = Set(targets.map(ObjectIdentifier.init))
        for (key, slot) in slots where !live.contains(key) || slot.target == nil {
            slot.layer.unmount()
            slots[key] = nil
        }
        let layerEnvironment = layerEnvironment
        for target in targets {
            layer(for: target).update(view: view[keyPath: layerPath], environment: layerEnvironment, force: force)
        }
    }

    override package func unmount() {
        for slot in slots.values { slot.layer.unmount() }
        slots.removeAll()
        super.unmount()
    }

    override package func placeTarget(_ target: ViewNode, in bounds: CGRect, proposal: ProposedViewSize, by placer: ViewNode) {
        super.placeTarget(target, in: bounds, proposal: proposal, by: placer)
        // The layer is proposed the content's size and aligned within it.
        let alignment = view[keyPath: alignmentPath]
        // The content answers with the guides it sets itself (a view with a centre guide of its
        // own has its background hung from that guide, not from its middle).
        let own = target.dimensions(in: proposal)
        let container = ViewDimensions(size: bounds.size, explicit: own.explicit, resolver: own.resolver)
        let nodes = layer(for: target).layoutChildren
        if mode == .mask, nodes.count > 1 {
            placeMaskStack(nodes, in: bounds, container: container, alignment: alignment, by: placer)
        } else {
            placer.placeLayerGroup(nodes, in: bounds, container: container, alignment: alignment)
        }
    }

    /// Several views in one mask are a column, not a pile: one under the other at the default
    /// spacing, centred on each other, sharing the content's height as a `VStack`'s children
    /// do, and the column's box is what is aligned (measured, effects/mask-forms).
    private func placeMaskStack(_ nodes: [ViewNode], in bounds: CGRect, container: ViewDimensions, alignment: Alignment, by placer: ViewNode) {
        for node in nodes { node.stackOrientation = .vertical }
        let subviews = LayoutSubviews(nodes.enumerated().map { LayoutSubview(node: $1, container: placer, index: $0) },
                                      layoutDirection: environment.layoutDirection)
        let gaps = StackLayoutEngine.spacings(subviews, axis: .vertical, explicit: nil)
        let sizes = StackLayoutEngine.distribute(subviews, axis: .vertical, available: bounds.height - gaps.reduce(0, +), crossProposal: bounds.width)
        let proposals = sizes.map { ProposedViewSize(width: bounds.width, height: $0.height) }
        let all = zip(nodes, proposals).map { $0.dimensions(in: $1) }
        let column = CGSize(width: all.map(\.width).max() ?? 0, height: all.reduce(0) { $0 + $1.height } + gaps.reduce(0, +))
        let columnDimensions = ViewDimensions(size: column)
        var y = bounds.minY + container[alignment.vertical] - columnDimensions[alignment.vertical]
        let x = bounds.minX + container[alignment.horizontal] - columnDimensions[alignment.horizontal]
        for (index, node) in nodes.enumerated() {
            node.place(at: CGPoint(x: x + (column.width - all[index].width) / 2, y: y), anchor: .topLeading, proposal: proposals[index], by: placer)
            y += all[index].height + (index < gaps.count ? gaps[index] : 0)
        }
    }

    /// A background's or overlay's views are painted, hit tested and exposed beside their target,
    /// behind it or in front of it: a button in an overlay takes presses and reads to assistive
    /// technology (the floating button over a list). A mask is only painted, with the target.
    override package func paintedChildren(of target: ViewNode) -> [ViewNode] {
        let own = super.paintedChildren(of: target)
        guard mode != .mask, !own.isEmpty else { return own }
        let layerNodes = layer(for: target).layoutChildren
        return mode == .background ? layerNodes + own : own + layerNodes
    }

    package func layerNodes(under node: ViewNode) -> [ViewNode] {
        guard mode != .mask else { return [] }
        if let proxy = node as? LayoutModifierProxy { return layer(for: proxy.target).layoutChildren }
        return targets.flatMap { layer(for: $0).layoutChildren }
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        switch mode {
        case .background, .overlay:
            // The layer's views come through `paintedChildren(of:)` in their order; each, like
            // the target, paints at its frame.
            super.paintTarget(target, in: node, into: &list, context: context)
        case .mask:
            let layerNodes = layer(for: target).layoutChildren
            // The mask draws free of the distributed effects (they act on the masked result);
            // the content keeps them.
            var maskContext = context
            maskContext.effects = []
            maskContext.elementMasks = []
            maskContext.elementClips = []
            // A shadow or a blur set outside the mask works on the masked view (measured,
            // effects/mask-forms): opened around the content inside the mask, the mask would
            // cut the shadow off.
            let spreads = context.effects.contains {
                switch $0 {
                case .shadow: return true
                case .filter(let filter): if case .blur = filter { return true } else { return false }
                default: return false
                }
            }
            let bounds = context.absoluteRect(target.presentedFrame)
            if spreads, environment.platformProfile.isIOS {
                // On an iPhone the masked view is one layer: a shadow or a blur outside the
                // mask works on the masked whole (iOS 27.2, `ios/drawing/mask-effects`: the
                // halves of a masked stack cast one shadow and blur into each other).
                var inner = context
                inner.effects = []
                inner.elementMasks = []
                inner.elementClips = []
                context.withEffects(bounds, into: &list, composite: true) { list in
                    list.append(.beginMask(bounds: bounds))
                    for layerNode in layerNodes { layerNode.paint(into: &list, context: maskContext.child(at: layerNode.presentedFrame)) }
                    list.append(.beginMasked)
                    super.paintTarget(target, in: node, into: &list, context: inner)
                    list.append(.endGroup)
                }
            } else if spreads {
                // Each element of the content is masked on its own, inside its effects: the
                // halves of a masked stack each cast a shadow, the later one's over the
                // earlier half (measured, `effects/mask-effects`).
                var mask = DisplayList()
                for layerNode in layerNodes { layerNode.paint(into: &mask, context: maskContext.child(at: layerNode.presentedFrame)) }
                var inner = context
                inner.elementMasks.append(ElementMask(bounds: bounds, commands: mask.commands))
                super.paintTarget(target, in: node, into: &list, context: inner)
            } else {
                list.append(.beginMask(bounds: bounds))
                for layerNode in layerNodes { layerNode.paint(into: &list, context: maskContext.child(at: layerNode.presentedFrame)) }
                list.append(.beginMasked)
                super.paintTarget(target, in: node, into: &list, context: context)
                list.append(.endGroup)
            }
        }
    }

    override package var structuralChildren: [ViewNode] { [child] + layers }
    override package var nodeDescription: String {
        switch mode {
        case .background: return "Background"
        case .overlay: return "Overlay"
        case .mask: return "Mask"
        }
    }
}

extension ViewNode {
    /// Places a background's or overlay's views against `bounds`, as their placer: the views
    /// are one group, centred on each other whatever the alignment, and the group is what is
    /// aligned to the content's guides (measured, paint/layer-forms, position/anchor-forms). A
    /// lone view's guides are the group's; a group of several answers with its box.
    package func placeLayerGroup(_ nodes: [ViewNode], in bounds: CGRect, container: ViewDimensions, alignment: Alignment) {
        let layerProposal = ProposedViewSize(bounds.size)
        let all = nodes.map { $0.dimensions(in: layerProposal) }
        // Several views pile up as a `ZStack`'s do, on their centre guides (a view whose centre
        // guide is its leading edge starts at the others' middle), and the pile's box is what
        // is aligned (measured, paint/layer-guides).
        let lefts = all.map { -$0[HorizontalAlignment.center] }, tops = all.map { -$0[VerticalAlignment.center] }
        let minX = lefts.min() ?? 0, minY = tops.min() ?? 0
        let maxX = zip(lefts, all).map { $0 + $1.width }.max() ?? 0, maxY = zip(tops, all).map { $0 + $1.height }.max() ?? 0
        let groupDimensions = ViewDimensions(size: CGSize(width: maxX - minX, height: maxY - minY))
        func guide(_ key: AlignmentKey) -> CGFloat { all.count == 1 ? all[0][key] : groupDimensions[key] }
        let groupOrigin = CGPoint(x: bounds.minX + container[alignment.horizontal] - guide(alignment.horizontal.key),
                                  y: bounds.minY + container[alignment.vertical] - guide(alignment.vertical.key))
        for index in nodes.indices {
            let origin = all.count == 1 ? groupOrigin : CGPoint(x: groupOrigin.x + lefts[index] - minX, y: groupOrigin.y + tops[index] - minY)
            nodes[index].place(at: origin, anchor: .topLeading, proposal: layerProposal, by: self)
        }
    }
}

@MainActor
package final class OpacityNode<Content: View>: UnaryLayoutModifierNode<Content, _OpacityEffect> {
    override package func update(view: ModifiedContent<Content, _OpacityEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedOpacity
        let changed = modifier.opacity != view.modifier.opacity
        super.update(view: view, environment: environment, force: force)
        if changed {
            // A change under `tracksVelocity` (a drag's `onChanged`) is tracked, and a spring
            // ending the interaction starts with its velocity, as frames and effects do.
            if let animation = runtime.effectiveUpdateAnimation(for: self) {
                let presentation = self.presentation ?? NodePresentation()
                presentation.opacity = Tween(from: [old], to: [view.modifier.opacity], animation: animation, start: runtime.animationClock,
                                             velocity: runtime.takeVelocity(of: self, .opacity))
                self.presentation = presentation
                runtime.register(animating: self)
            } else {
                presentation?.opacity = nil
                runtime.trackVelocity(of: self, .opacity, value: [view.modifier.opacity])
            }
        }
    }

    /// The opacity to paint with: the tween's value while animating.
    package var presentedOpacity: Double {
        presentation?.opacity?.value(at: runtime.animationClock).first ?? modifier.opacity
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let opacity = presentedOpacity
        guard opacity > 0 else { return }
        if opacity >= 1 {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        var context = context
        context.effects.append(.opacity(opacity))
        super.paintTarget(target, in: node, into: &list, context: context)
    }
}

/// `shadow`: every element of the target paints into a group whose composite casts the shadow
/// (the painters blur the group's alpha), as SwiftUI does without a compositing group. Layout is
/// untouched and the shadow reaches outside the frame.
@MainActor
package final class ShadowNode<Content: View>: UnaryLayoutModifierNode<Content, _ShadowEffect> {
    override package var paintsOutsideFrame: Bool { true }

    private func values(_ modifier: _ShadowEffect, in environment: EnvironmentValues) -> [Double] {
        let c = modifier.color.resolve(in: environment)
        return [c.red, c.green, c.blue, c.alpha, max(0, modifier.radius), modifier.offset.width, modifier.offset.height]
    }

    override package func update(view: ModifiedContent<Content, _ShadowEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedValues
        let new = values(view.modifier, in: environment)
        super.update(view: view, environment: environment, force: force)
        _tweenEffect(from: old, to: new)
    }

    /// The shadow's colour, radius and offset: the tween's values while animating.
    private var presentedValues: [Double] {
        presentation?.effect?.value(at: runtime.animationClock) ?? values(modifier, in: environment)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let v = presentedValues
        let color = RGBA(red: v[0], green: v[1], blue: v[2], alpha: v[3])
        guard color.alpha > 0 else {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        var context = context
        context.effects.append(.shadow(color, radius: v[4], offset: CGSize(width: v[5], height: v[6])))
        if environment.platformProfile.isIOS { context.punchesShadows = true }
        super.paintTarget(target, in: node, into: &list, context: context)
    }
}

extension ViewNode {
    /// Starts (or drops) a tween of an effect's values on a change under an animation
    /// (`presentation.effect`, the slot layouts use for their animatable data).
    package func _tweenEffect(from old: [Double], to new: [Double]) {
        guard old.count == new.count, old != new else {
            if old.count != new.count { presentation?.effect = nil }
            return
        }
        if let animation = runtime.effectiveUpdateAnimation(for: self) {
            let presentation = self.presentation ?? NodePresentation()
            presentation.effect = Tween(from: old, to: new, animation: animation, start: runtime.animationClock)
            self.presentation = presentation
            runtime.register(animating: self)
        } else {
            presentation?.effect = nil
        }
    }
}

/// Colour effects: the target paints into a group the painters filter with the modifier's
/// matrix over the target's frame before compositing it.
@MainActor
package final class ColorMatrixNode<Content: View>: UnaryLayoutModifierNode<Content, _ColorMatrixEffect> {
    override package func update(view: ModifiedContent<Content, _ColorMatrixEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedValues
        let sameKind = modifier.sameKind(as: view.modifier)
        super.update(view: view, environment: environment, force: force)
        if sameKind {
            _tweenEffect(from: old, to: view.modifier.values(in: environment))
        } else {
            presentation?.effect = nil
        }
    }

    private var presentedValues: [Double] {
        presentation?.effect?.value(at: runtime.animationClock) ?? modifier.values(in: environment)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let matrix = _ColorMatrixEffect.matrix(kind: modifier.kind, values: presentedValues)
        guard matrix != .identity else {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        var context = context
        context.effects.append(.filter(.colorMatrix(matrix)))
        super.paintTarget(target, in: node, into: &list, context: context)
    }
}

/// `blur`: the target paints into a group the painters blur; a soft blur spreads outside the
/// frame, an opaque one keeps the edges.
@MainActor
package final class BlurNode<Content: View>: UnaryLayoutModifierNode<Content, _BlurEffect> {
    override package var paintsOutsideFrame: Bool { !modifier.isOpaque }

    override package func update(view: ModifiedContent<Content, _BlurEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedRadius
        super.update(view: view, environment: environment, force: force)
        _tweenEffect(from: [old], to: [view.modifier.radius])
    }

    private var presentedRadius: CGFloat {
        presentation?.effect?.value(at: runtime.animationClock).first ?? modifier.radius
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let radius = presentedRadius
        guard radius > 0 else {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        var context = context
        context.effects.append(.filter(.blur(radius: radius, opaque: modifier.isOpaque)))
        super.paintTarget(target, in: node, into: &list, context: context)
    }
}

/// `colorEffect`, `distortionEffect` and `layerEffect`: the target paints into one group, as in
/// a compositing group, that the WebGL painter runs the shader over.
@MainActor
package final class ShaderEffectNode<Content: View>: UnaryLayoutModifierNode<Content, _ShaderEffect> {
    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        guard modifier.isEnabled,
              let shader = modifier.shader._display(as: modifier.usage, maxSampleOffset: modifier.maxSampleOffset,
                                                    size: target.presentedFrame.size, environment: environment)
        else {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        context.withShader(shader, frame: context.absoluteRect(target.presentedFrame), into: &list) { list, inner in
            super.paintTarget(target, in: node, into: &list, context: inner)
        }
    }
}

extension PaintContext {
    /// Paints `body` into one group the painters run `shader` over, inside the pending effects:
    /// the effects outside act on the shaded composite, as SwiftUI's do on a shaded layer.
    func withShader(_ shader: DisplayShader, frame: CGRect, into list: inout DisplayList, _ body: (inout DisplayList, PaintContext) -> Void) {
        var inner = self
        inner.effects = []
        withEffects(frame, into: &list, composite: true) { list in
            let mark = list.commands.count
            body(&list, inner)
            guard list.commands.count > mark else { return }
            list.commands.insert(.beginFilter(.shader(shader), bounds: frame), at: mark)
            list.append(.endGroup)
        }
    }
}

/// `blendMode`: the target paints into a group composited with the mode.
@MainActor
package final class BlendModeNode<Content: View>: UnaryLayoutModifierNode<Content, _BlendModeEffect> {
    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        guard modifier.blendMode != .normal else {
            super.paintTarget(target, in: node, into: &list, context: context)
            return
        }
        var context = context
        context.effects.append(.blend(modifier.blendMode))
        super.paintTarget(target, in: node, into: &list, context: context)
    }
}

/// `compositingGroup` / `drawingGroup`: the pending effects open once around the whole target
/// instead of around each of its elements.
@MainActor
package final class CompositingGroupNode<Content: View>: UnaryLayoutModifierNode<Content, _CompositingGroupEffect> {
    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        var inner = context
        inner.effects = []
        inner.elementMasks = []
        inner.elementClips = []
        let bounds = context.absoluteRect(target.presentedFrame)
        guard modifier.rasterizes else {
            return context.withEffects(bounds, into: &list, composite: true) { list in super.paintTarget(target, in: node, into: &list, context: inner) }
        }
        // A drawing group is an image of the view's bounds, drawn by SwiftUI's renderer: the
        // content is cut off there.
        // (The Mac's renderer blurs a simple shape's shadow half as wide; an iPhone's does
        // not: iOS 27.2, `ios/drawing/shadow-rings`, `ios/drawing/canvas-shadow`.)
        inner.rasterized = !environment.platformProfile.isIOS
        context.withEffects(bounds, into: &list, composite: true) { list in
            let mark = list.commands.count
            list.append(.save)
            list.append(.clipRect(bounds))
            // An opaque group's image has no alpha: on an iPhone what the content leaves
            // clear is black (iOS 27.2, `ios/drawing/effect-corners`).
            if modifier.opaque, environment.platformProfile.isIOS { list.append(.fillRect(bounds, RGBA(r: 0, g: 0, b: 0))) }
            let content = list.commands.count
            super.paintTarget(target, in: node, into: &list, context: inner)
            if list.commands.count == content, !(modifier.opaque && environment.platformProfile.isIOS) { list.commands.removeSubrange(mark...) } else { list.append(.restore) }
        }
    }
}

/// `zIndex`: transparent to layout and painting; the value surfaces as the node's trait.
@MainActor
package final class ZIndexNode<Content: View>: UnaryLayoutModifierNode<Content, _ZIndexEffect> {
    override package func zIndex(of target: ViewNode) -> Double { modifier.value }
}

/// `hidden`: the target keeps its layout but is neither painted, hit tested nor exposed.
@MainActor
package final class HiddenNode<Content: View>: UnaryLayoutModifierNode<Content, _HiddenModifier> {
    override package var hidesTargets: Bool { true }
    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {}
}

@MainActor
package final class ClipNode<Content: View, S: Shape>: UnaryLayoutModifierNode<Content, _ClipEffect<S>> {
    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        // A shadow or a blur set outside the clip is each element's own, clipped inside it: the
        // halves of a clipped stack each cast a shadow, the later one's over the earlier half,
        // and each blurs on its own (measured, `effects/mask-effects`; a lone element's shadow
        // is the clip shape's, `paint/clipping-forms`). Opened around each element inside one
        // clip, the clip would cut the shadow off.
        let spreads = context.effects.contains {
            switch $0 {
            case .shadow: return true
            case .filter(let filter): if case .blur = filter { return true } else { return false }
            default: return false
            }
        }
        if spreads, environment.platformProfile.isIOS {
            // On an iPhone the clipped view is one layer, and the shadow or blur is the
            // clipped whole's (iOS 27.2, `ios/drawing/mask-effects`).
            var inner = context
            inner.effects = []
            inner.elementMasks = []
            inner.elementClips = []
            let bounds = context.absoluteRect(CGRect(origin: .zero, size: node.frame.size))
            context.withEffects(bounds, into: &list, composite: true) { list in
                list.append(.save)
                list.append(_withContainerShape(for: node) { _clipCommand(modifier.shape, in: bounds, fillStyle: modifier.style, direction: node.environment.layoutDirection) })
                super.paintTarget(target, in: node, into: &list, context: inner)
                list.append(.restore)
            }
            return
        }
        if spreads {
            var inner = context
            let bounds = context.absoluteRect(CGRect(origin: .zero, size: node.frame.size))
            inner.elementClips.append(_withContainerShape(for: node) { _clipCommand(modifier.shape, in: bounds, fillStyle: modifier.style, direction: node.environment.layoutDirection) })
            super.paintTarget(target, in: node, into: &list, context: inner)
            return
        }
        list.append(.save)
        list.append(_withContainerShape(for: node) { _clipCommand(modifier.shape, in: context.absoluteRect(CGRect(origin: .zero, size: node.frame.size)), fillStyle: modifier.style, direction: node.environment.layoutDirection) })
        super.paintTarget(target, in: node, into: &list, context: context)
        list.append(.restore)
    }
}
