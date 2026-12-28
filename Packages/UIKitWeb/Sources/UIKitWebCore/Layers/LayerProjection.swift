// Converting points through layers drawn in perspective (Layers/LayerPainting.swift draws a
// layer whose transform turns it in depth, or whose superlayer's sublayerTransform gives it
// perspective, through a projection). Points and rects between layers, and hit testing, go
// through the same projection, so a touch lands on what is drawn under it: on a card turned
// 60° about y under perspective, the near edge is taller and takes touches the far edge, now
// shorter, no longer does. A point the eye sees behind a layer's plane (or past its horizon)
// is on no part of that layer.

extension CALayer {
    /// Whether going between this layer and its superlayer needs a projection: its transform
    /// has depth or perspective terms, or the superlayer has a sublayer transform.
    var projectsToSuperlayer: Bool {
        !CATransform3DIsAffine(transform) || (superlayer.map { !$0.sublayerTransform.isIdentity } ?? false)
    }

    /// Whether any layer from this one up to the root needs a projection.
    var projectsToRoot: Bool {
        var layer: CALayer? = self
        while let current = layer {
            if current.projectsToSuperlayer { return true }
            layer = current.superlayer
        }
        return false
    }

    /// The projection from this layer's coordinates to its superlayer's, as the layer is drawn:
    /// its transform (and zPosition) about its position, then the superlayer's sublayer
    /// transform about its anchor, multiplied in depth and then flattened onto the superlayer.
    var projectionToSuperlayer: DisplayProjection { matrixToSuperlayer.flatProjection }

    /// The same step in depth, before it is flattened: the move from the layer's bounds to its
    /// place in the superlayer, then its whole transform there. Steps into a transform layer
    /// are multiplied as they are, since a transform layer keeps its sublayers in 3D.
    var matrixToSuperlayer: CATransform3D {
        let origin = CGPoint(x: position.x - bounds.width * anchorPoint.x - bounds.minX,
                             y: position.y - bounds.height * anchorPoint.y - bounds.minY)
        var own = transform
        if zPosition != 0 { own = CATransform3DConcat(own, CATransform3DMakeTranslation(0, 0, zPosition)) }
        var whole = own.about(position)
        if let superlayer, !superlayer.sublayerTransform.isIdentity {
            let b = superlayer.bounds
            let anchor = CGPoint(x: b.minX + b.width * superlayer.anchorPoint.x, y: b.minY + b.height * superlayer.anchorPoint.y)
            whole = CATransform3DConcat(whole, superlayer.sublayerTransform.about(anchor))
        }
        return CATransform3DConcat(CATransform3DMakeTranslation(origin.x, origin.y, 0), whole)
    }

    /// The projections from this layer up to the root, nearest first. Under a transform layer
    /// the steps are multiplied in depth up to the first layer that flattens (one that isn't a
    /// transform layer), as painting multiplies them, so a sublayer's depth meets the
    /// perspective above the transform layer.
    private var projectionsToRoot: [DisplayProjection] {
        // The root's own position and transform count too, as transformToRoot's do.
        var result: [DisplayProjection] = []
        var layer: CALayer? = self
        var pending: CATransform3D?
        while let current = layer {
            let step = pending.map { CATransform3DConcat($0, current.matrixToSuperlayer) } ?? current.matrixToSuperlayer
            if current.superlayer is CATransformLayer {
                pending = step
            } else {
                result.append(step.flatProjection)
                pending = nil
            }
            layer = current.superlayer
        }
        return result
    }

    /// A point in this layer's coordinates in the root layer's, through any projection.
    func projectToRoot(_ point: CGPoint) -> CGPoint? {
        var p = point
        for projection in projectionsToRoot {
            guard projection.w(at: p) > 1e-6 else { return nil }
            p = projection.apply(p)
        }
        return p
    }

    /// The point in this layer's coordinates that lands on `point` in the root layer's, or nil
    /// where the eye sees no part of this layer's plane there.
    func unprojectFromRoot(_ point: CGPoint) -> CGPoint? {
        var p = point
        for projection in projectionsToRoot.reversed() {
            guard let inverse = projection.inverse else { return nil }
            let local = inverse.apply(p)
            guard local.x.isFinite, local.y.isFinite, projection.w(at: local) > 1e-6 else { return nil }
            p = local
        }
        return p
    }

    /// A point in the superlayer's coordinates in this layer's, through its projection; nil
    /// where the eye sees no part of this layer's plane.
    func unprojectFromSuperlayer(_ point: CGPoint) -> CGPoint? { unproject(point, through: projectionToSuperlayer) }

    /// A point taken back through `projection` into this layer's coordinates; nil where the eye
    /// sees no part of this layer's plane.
    func unproject(_ point: CGPoint, through projection: DisplayProjection) -> CGPoint? {
        guard let inverse = projection.inverse else { return nil }
        let local = inverse.apply(point)
        guard local.x.isFinite, local.y.isFinite, projection.w(at: local) > 1e-6 else { return nil }
        return local
    }

    /// Whether the layer, turned away with `isDoubleSided` off or wholly behind the eye, draws
    /// nothing, and so takes no touch.
    var isProjectedAway: Bool {
        guard projectsToSuperlayer else { return false }
        return isProjectedAway(through: projectionToSuperlayer)
    }

    /// Whether the layer draws nothing through `projection` (turned away with `isDoubleSided`
    /// off, or wholly behind the eye).
    func isProjectedAway(through projection: DisplayProjection) -> Bool {
        let corners = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
                       CGPoint(x: bounds.maxX, y: bounds.maxY), CGPoint(x: bounds.minX, y: bounds.maxY)]
        if !corners.contains(where: { projection.w(at: $0) > 1e-6 }) { return true }
        return !isDoubleSided && projection.showsBack
    }
}

extension CALayer {
    /// A rect's corners taken through `convert`, and the box around those that land (a rect
    /// through a projection comes back as its bounding box).
    func projectedBox(_ rect: CGRect, _ convert: (CGPoint) -> CGPoint) -> CGRect {
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                       CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)].map(convert).filter { $0 != unreachablePoint }
        guard let first = corners.first else { return .null }
        var box = CGRect(origin: first, size: .zero)
        for corner in corners.dropFirst() { box = box.union(CGRect(origin: corner, size: .zero)) }
        return box
    }
}

/// Where a point maps no layer to: far outside any bounds, so nothing contains it.
let unreachablePoint = CGPoint(x: -1e12, y: -1e12)

extension DisplayProjection {
    /// The inverse projection, or nil when there is none.
    var inverse: DisplayProjection? {
        let c11 = m22 * m33 - m23 * m32, c12 = m13 * m32 - m12 * m33, c13 = m12 * m23 - m13 * m22
        let c21 = m23 * m31 - m21 * m33, c22 = m11 * m33 - m13 * m31, c23 = m13 * m21 - m11 * m23
        let c31 = m21 * m32 - m22 * m31, c32 = m12 * m31 - m11 * m32, c33 = m11 * m22 - m12 * m21
        let det = m11 * c11 + m12 * c21 + m13 * c31
        guard det != 0, det.isFinite else { return nil }
        return DisplayProjection(m11: c11 / det, m12: c12 / det, m13: c13 / det,
                                 m21: c21 / det, m22: c22 / det, m23: c23 / det,
                                 m31: c31 / det, m32: c32 / det, m33: c33 / det)
    }
}
