// Geometry effect nodes: identity for layout; painting wraps the target in save/concat/restore
// with the effect's transform about its anchor (in absolute coordinates). Parameters tween
// under an animation like opacity does.

@MainActor
package protocol _EffectParameters: AnyObject {
    /// The effect's animatable parameters as a vector.
    var effectParameters: [Double] { get }
}

extension ViewNode {
    /// Records a tween from the previous effect parameters when they change under an animation.
    package func tweenEffect(from old: [Double], to new: [Double]) {
        guard old != new else { return }
        if let animation = runtime.effectiveUpdateAnimation(for: self) {
            let presentation = self.presentation ?? NodePresentation()
            presentation.effect = Tween(from: old, to: new, animation: animation, start: runtime.animationClock,
                                        velocity: runtime.takeVelocity(of: self, .effect))
            self.presentation = presentation
            runtime.register(animating: self)
        } else {
            presentation?.effect = nil
            runtime.trackVelocity(of: self, .effect, value: new)
        }
    }

    /// The parameters to paint with: the tween's while animating, else the current ones.
    package func presentedEffect(_ current: [Double]) -> [Double] {
        presentation?.effect?.value(at: runtime.animationClock) ?? current
    }

    /// A geometry effect of a view `width` wide, given in the view's own coordinates, as this
    /// node's layout direction has it. In a right-to-left layout SwiftUI applies every geometry
    /// effect in mirrored coordinates: an offset moves the other way, a rotation turns the
    /// other way, and an anchor or an origin is measured from the right edge. The view itself
    /// is not flipped (Docs/elements/Transform.md, "Right to left").
    package func directed(_ transform: CGAffineTransform, width: CGFloat) -> CGAffineTransform {
        guard environment.layoutDirection == .rightToLeft, transform != .identity else { return transform }
        let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
        return mirror.concatenating(transform).concatenating(mirror)
    }

    package func directed(_ projection: ProjectionTransform, width: CGFloat) -> ProjectionTransform {
        guard environment.layoutDirection == .rightToLeft else { return projection }
        let mirror = ProjectionTransform(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0))
        return mirror.concatenating(projection).concatenating(mirror)
    }

    /// Paints `body` inside a transform about the node's frame.
    package func paintTransformed(_ transform: CGAffineTransform, into list: inout DisplayList, body: (inout DisplayList) -> Void) {
        if transform == .identity { body(&list); return }
        list.append(.save)
        list.append(.concat(transform))
        body(&list)
        list.append(.restore)
    }
}

/// A transform of `local` (about the node's origin) applied around `anchor` in absolute space.
private func aboutAnchor(_ local: CGAffineTransform, origin: CGPoint, size: CGSize, anchor: UnitPoint) -> CGAffineTransform {
    let p = CGPoint(x: origin.x + size.width * anchor.x, y: origin.y + size.height * anchor.y)
    return CGAffineTransform(translationX: -p.x, y: -p.y).concatenating(local).concatenating(CGAffineTransform(translationX: p.x, y: p.y))
}

@MainActor
package final class OffsetNode<Content: View>: UnaryLayoutModifierNode<Content, _OffsetEffect> {
    override package var paintsOutsideFrame: Bool { true }
    private var current: [Double] { [modifier.offset.width, modifier.offset.height] }

    override package func update(view: ModifiedContent<Content, _OffsetEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    private var presentedOffset: CGSize {
        let v = presentedEffect(current)
        return CGSize(width: v[0], height: v[1])
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let offset = hitTestOffset
        var moved = context
        moved.elementOffset = CGPoint(x: context.elementOffset.x + offset.x, y: context.elementOffset.y + offset.y)
        paintTransformed(CGAffineTransform(translationX: offset.x, y: offset.y), into: &list) { list in
            super.paintTarget(target, in: node, into: &list, context: moved)
        }
    }

    /// Where the content is drawn and hit: the offset, along x the other way in a
    /// right-to-left layout.
    override package var hitTestOffset: CGPoint {
        let offset = presentedOffset
        return CGPoint(x: environment.layoutDirection == .rightToLeft ? -offset.width : offset.width, y: offset.height)
    }
}

@MainActor
package final class RotationNode<Content: View>: UnaryLayoutModifierNode<Content, _RotationEffect> {
    private var current: [Double] { [modifier.angle.radians] }

    override package func update(view: ModifiedContent<Content, _RotationEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let transform = aboutAnchor(local(size: node.presentedFrame.size), origin: context.origin, size: .zero, anchor: .topLeading)
        paintTransformed(transform, into: &list) { list in super.paintTarget(target, in: node, into: &list, context: context) }
    }

    /// The turn in the coordinates of a view of `size`.
    private func local(size: CGSize) -> CGAffineTransform {
        directed(aboutAnchor(CGAffineTransform(rotationAngle: CGFloat(presentedEffect(current)[0])), origin: .zero, size: size, anchor: modifier.anchor), width: size.width)
    }

    override package var hitTestTransform: CGAffineTransform { local(size: frame.size) }
}

@MainActor
package final class ScaleNode<Content: View>: UnaryLayoutModifierNode<Content, _ScaleEffect> {
    private var current: [Double] { [modifier.scale.width, modifier.scale.height] }

    override package func update(view: ModifiedContent<Content, _ScaleEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let transform = aboutAnchor(local(size: node.presentedFrame.size), origin: context.origin, size: .zero, anchor: .topLeading)
        paintTransformed(transform, into: &list) { list in super.paintTarget(target, in: node, into: &list, context: context) }
    }

    /// The scale in the coordinates of a view of `size`.
    private func local(size: CGSize) -> CGAffineTransform {
        let v = presentedEffect(current)
        return directed(aboutAnchor(CGAffineTransform(scaleX: CGFloat(v[0]), y: CGFloat(v[1])), origin: .zero, size: size, anchor: modifier.anchor), width: size.width)
    }

    override package var hitTestTransform: CGAffineTransform { local(size: frame.size) }
}

@MainActor
package final class TransformNode<Content: View>: UnaryLayoutModifierNode<Content, _TransformEffect> {
    override package var paintsOutsideFrame: Bool { true }
    private var current: [Double] { let t = modifier.transform; return [t.a, t.b, t.c, t.d, t.tx, t.ty] }

    override package func update(view: ModifiedContent<Content, _TransformEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        // Applied in the view's local space: about its origin.
        let transform = aboutAnchor(local(width: node.presentedFrame.width), origin: context.origin, size: .zero, anchor: .topLeading)
        paintTransformed(transform, into: &list) { list in super.paintTarget(target, in: node, into: &list, context: context) }
    }

    private func local(width: CGFloat) -> CGAffineTransform {
        let v = presentedEffect(current)
        return directed(CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5]), width: width)
    }

    override package var hitTestTransform: CGAffineTransform { local(width: frame.width) }
}

/// `rotation3DEffect`: the turned view in perspective (Docs/elements/Transform.md).
@MainActor
package final class Rotation3DNode<Content: View>: UnaryLayoutModifierNode<Content, _Rotation3DEffect> {
    override package var paintsOutsideFrame: Bool { true }
    private var current: [Double] { [modifier.angle.radians] }

    override package func update(view: ModifiedContent<Content, _Rotation3DEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    private func projection(size: CGSize) -> ProjectionTransform {
        directed(_Rotation3DEffect.projection(radians: presentedEffect(current)[0], axis: modifier.axis, anchor: modifier.anchor, anchorZ: modifier.anchorZ,
                                              perspective: modifier.perspective, size: size), width: size.width)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let size = node.presentedFrame.size
        paintProjected(projection(size: size), origin: context.origin, size: size, into: &list) { list in
            super.paintTarget(target, in: node, into: &list, context: context)
        }
    }

    override package var hitTestProjection: ProjectionTransform? { projection(size: frame.size) }
}

/// `projectionEffect`: the projection about the view's origin.
@MainActor
package final class ProjectionNode<Content: View>: UnaryLayoutModifierNode<Content, _ProjectionEffect> {
    override package var paintsOutsideFrame: Bool { true }
    private var current: [Double] { modifier.transform.values }

    override package func update(view: ModifiedContent<Content, _ProjectionEffect>, environment: EnvironmentValues, force: Bool) {
        let old = presentedEffect(current)
        super.update(view: view, environment: environment, force: force)
        tweenEffect(from: old, to: current)
    }

    private var local: ProjectionTransform { ProjectionTransform(values: presentedEffect(current)) }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let size = node.presentedFrame.size
        paintProjected(directed(local, width: size.width), origin: context.origin, size: size, into: &list) { list in
            super.paintTarget(target, in: node, into: &list, context: context)
        }
    }

    override package var hitTestProjection: ProjectionTransform? { directed(local, width: frame.width) }
}

/// A custom `GeometryEffect`: its projection at the view's size, about the origin; its
/// animatable data tweens under an animation and the effect is re-evaluated at the
/// tweened value while painting.
@MainActor
package final class GeometryEffectNode<Content: View, Effect: GeometryEffect>: UnaryLayoutModifierNode<Content, _GeometryEffectModifier<Effect>> {
    override package var paintsOutsideFrame: Bool { true }
    /// The animatable data a running tween goes from and to; the `effect` presentation slot
    /// carries the tween's progress (0 to 1).
    private var tweenFrom: Effect.AnimatableData?
    private var tweenTo: Effect.AnimatableData?

    override package func update(view: ModifiedContent<Content, _GeometryEffectModifier<Effect>>, environment: EnvironmentValues, force: Bool) {
        let old = presentedData
        let changed = (old - view.modifier.effect.animatableData).magnitudeSquared > 0
        super.update(view: view, environment: environment, force: force)
        if changed {
            tweenFrom = old
            tweenTo = view.modifier.effect.animatableData
            tweenEffect(from: [0], to: [1])
        }
    }

    /// The animatable data to paint with: interpolated while a tween runs.
    private var presentedData: Effect.AnimatableData {
        guard let tweenFrom, let tweenTo, let progress = presentation?.effect?.value(at: runtime.animationClock).first else { return modifier.effect.animatableData }
        return tweenFrom.interpolated(towards: tweenTo, amount: progress)
    }

    /// The effect at the presented animatable data.
    private var presentedTransform: ProjectionTransform {
        var effect = modifier.effect
        effect.animatableData = presentedData
        return directed(effect.effectValue(size: frame.size), width: frame.width)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        paintProjected(presentedTransform, origin: context.origin, size: node.presentedFrame.size, into: &list) { list in
            super.paintTarget(target, in: node, into: &list, context: context)
        }
    }

    override package var hitTestProjection: ProjectionTransform? { presentedTransform }
}
