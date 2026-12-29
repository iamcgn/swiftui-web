// CATransformLayer (Docs/elements/UIKit/Animation.md, "Perspective"): a layer that draws
// nothing of its own and keeps its sublayers in 3D. A plain layer flattens what it holds onto
// its own plane; a transform layer passes its whole transform (and its sublayer transform) on,
// so each sublayer meets the perspective above on its own and they are drawn back to front by
// depth, as a box built of six faces is.

/// A layer whose sublayers live in its 3D space rather than being flattened into its plane.
/// Its background, border, contents, shadow and mask are not drawn, as Core Animation ignores
/// them on a transform layer.
open class CATransformLayer: CALayer {
    /// A point is in a transform layer when it is in one of its sublayers: it has no area of its
    /// own. Each sublayer is found where it is drawn, through its step and the transform layer's
    /// multiplied in depth, nearest first.
    override open func hitTest(_ point: CGPoint) -> CALayer? {
        guard !isHidden, opacity > 0 else { return nil }
        return hitSublayersInDepth(point, above: matrixToSuperlayer)
    }

    /// The nearest sublayer (or one of its own) under `point`, a point in the space that
    /// `above` takes this layer's coordinates to.
    func hitSublayersInDepth(_ point: CGPoint, above: CATransform3D) -> CALayer? {
        let ordered = (sublayers ?? []).enumerated().map { index, layer -> (index: Int, depth: CGFloat, layer: CALayer, m: CATransform3D) in
            let m = CATransform3DConcat(layer.matrixToSuperlayer, above)
            let b = layer.bounds
            let at = CGPoint(x: b.minX + b.width * layer.anchorPoint.x, y: b.minY + b.height * layer.anchorPoint.y)
            return (index, at.x * m.m13 + at.y * m.m23 + m.m43, layer, m)
        }.sorted { $0.depth != $1.depth ? $0.depth > $1.depth : $0.index > $1.index }
        for entry in ordered where !entry.layer.isHidden && entry.layer.opacity > 0 {
            if let nested = entry.layer as? CATransformLayer {
                if let hit = nested.hitSublayersInDepth(point, above: entry.m) { return hit }
                continue
            }
            let projection = entry.m.flatProjection
            guard !entry.layer.isProjectedAway(through: projection), let local = entry.layer.unproject(point, through: projection) else { continue }
            if let hit = entry.layer.hitTest(local: local) { return hit }
        }
        return nil
    }

    /// Paints the sublayers in the transform layer's space: each with the transform layer's
    /// whole transform (and its sublayer transform about its anchor) after its own, farthest
    /// first by the depth of its position, keeping their order where depths tie. A sublayer
    /// that is itself a transform layer draws its own sublayers sorted among themselves.
    /// Its opacity is not one group over them all: each sublayer takes it on (times its own),
    /// so overlapping faces each show through.
    func paintSublayersInDepth(into list: inout DisplayList, context: PaintContext, rect: CGRect, whole: CATransform3D, opacity: Float, style: UIUserInterfaceStyle) {
        var forSublayers = whole
        if !sublayerTransform.isIdentity {
            let anchor = CGPoint(x: rect.minX + rect.width * anchorPoint.x, y: rect.minY + rect.height * anchorPoint.y)
            forSublayers = CATransform3DConcat(sublayerTransform.about(anchor), whole)
        }
        let ordered = (sublayers ?? []).enumerated().map { index, layer -> (index: Int, depth: CGFloat, layer: CALayer) in
            let at = CGPoint(x: context.origin.x + layer.position.x, y: context.origin.y + layer.position.y)
            var own = layer.transform
            if layer.zPosition != 0 { own = CATransform3DConcat(own, CATransform3DMakeTranslation(0, 0, layer.zPosition)) }
            let m = CATransform3DConcat(own.about(at), forSublayers)
            // The z its position lands at (perspective changes only w, so this is its depth).
            return (index, at.x * m.m13 + at.y * m.m23 + m.m43, layer)
        }.sorted { $0.depth != $1.depth ? $0.depth < $1.depth : $0.index < $1.index }
        for entry in ordered {
            entry.layer.paint(into: &list, context: context, style: style, sublayerTransform: forSublayers, inheritedOpacity: opacity)
        }
    }
}
