// A perspective projection of a group, for painters that only have affine transforms.
//
// The group is painted into a layer, and the layer is drawn back in strips. A projection divides
// each point by `w`, which is constant along one family of parallel lines; those lines map to
// parallel lines too, and along each of them the projection is affine. So a strip one device
// pixel thick, lying along those lines where the layer lands, is drawn through the affine
// transform that agrees with the projection on the strip's middle line. Strips are added
// together (a pixel two strips share gets each one's part of it), so no seam shows between
// them, also in translucent content.

/// A 3 × 3 projection with row vectors: `(x, y, 1) · M`, divided through by the third component.
public struct DisplayProjection: Equatable, Sendable {
    public var m11: CGFloat, m12: CGFloat, m13: CGFloat
    public var m21: CGFloat, m22: CGFloat, m23: CGFloat
    public var m31: CGFloat, m32: CGFloat, m33: CGFloat

    public init(m11: CGFloat, m12: CGFloat, m13: CGFloat, m21: CGFloat, m22: CGFloat, m23: CGFloat, m31: CGFloat, m32: CGFloat, m33: CGFloat) {
        self.m11 = m11; self.m12 = m12; self.m13 = m13
        self.m21 = m21; self.m22 = m22; self.m23 = m23
        self.m31 = m31; self.m32 = m32; self.m33 = m33
    }

    public init(_ t: CGAffineTransform) {
        self.init(m11: t.a, m12: t.b, m13: 0, m21: t.c, m22: t.d, m23: 0, m31: t.tx, m32: t.ty, m33: 1)
    }

    /// Row-major.
    public var values: [CGFloat] { [m11, m12, m13, m21, m22, m23, m31, m32, m33] }

    public func w(at p: CGPoint) -> CGFloat { p.x * m13 + p.y * m23 + m33 }

    public func apply(_ p: CGPoint) -> CGPoint {
        let w = w(at: p)
        return CGPoint(x: (p.x * m11 + p.y * m21 + m31) / w, y: (p.x * m12 + p.y * m22 + m32) / w)
    }

    /// This, then `other`.
    public func concatenating(_ o: DisplayProjection) -> DisplayProjection {
        DisplayProjection(m11: m11 * o.m11 + m12 * o.m21 + m13 * o.m31, m12: m11 * o.m12 + m12 * o.m22 + m13 * o.m32, m13: m11 * o.m13 + m12 * o.m23 + m13 * o.m33,
                          m21: m21 * o.m11 + m22 * o.m21 + m23 * o.m31, m22: m21 * o.m12 + m22 * o.m22 + m23 * o.m32, m23: m21 * o.m13 + m22 * o.m23 + m23 * o.m33,
                          m31: m31 * o.m11 + m32 * o.m21 + m33 * o.m31, m32: m31 * o.m12 + m32 * o.m22 + m33 * o.m32, m33: m31 * o.m13 + m32 * o.m23 + m33 * o.m33)
    }

    /// The projection between device coordinates, when this one is between the coordinates
    /// `transform` takes to the device: back through `transform`, this, then `transform`.
    public func conjugated(by transform: CGAffineTransform) -> DisplayProjection {
        DisplayProjection(transform.inverted()).concatenating(self).concatenating(DisplayProjection(transform))
    }

    /// One strip: the four corners of the band it covers where the layer lands, and the affine
    /// transform the layer is drawn through inside it.
    public struct Strip: Equatable, Sendable {
        public var quad: [CGPoint]
        public var transform: CGAffineTransform
    }

    /// The strips that draw the part `source` of a layer through this projection, within
    /// `target` (all in device pixels). At most `limit` strips: a taller picture gets thicker ones.
    /// The JavaScript painter has the same steps (`projectionStrips` in PainterScript.swift).
    public func strips(source: CGRect, target: CGRect, limit: Int = 1024) -> [Strip] {
        guard !source.isEmpty, !target.isEmpty else { return [] }
        let far = 2 * (max(abs(target.minX), abs(target.maxX)) + max(abs(target.minY), abs(target.maxY))) + 4
        let gradient = (m13 * m13 + m23 * m23).squareRoot()
        if gradient < 1e-12 {
            // No perspective: one transform, nothing to cut.
            guard m33 > 0 else { return [] }
            let affine = CGAffineTransform(a: m11 / m33, b: m12 / m33, c: m21 / m33, d: m22 / m33, tx: m31 / m33, ty: m32 / m33)
            return [Strip(quad: [CGPoint(x: -far, y: -far), CGPoint(x: far, y: -far), CGPoint(x: far, y: far), CGPoint(x: -far, y: far)], transform: affine)]
        }
        // `w` grows along `across` and is constant along `along`.
        let ax = m13 / gradient, ay = m23 / gradient
        let lx = -ay, ly = ax
        let corners = [CGPoint(x: source.minX, y: source.minY), CGPoint(x: source.maxX, y: source.minY),
                       CGPoint(x: source.maxX, y: source.maxY), CGPoint(x: source.minX, y: source.maxY)]
        let positions = corners.map { $0.x * ax + $0.y * ay }
        // Nothing nearer the eye than a thousandth of the way to the layer's plane.
        let t0 = max(positions.min()!, (0.001 - m33) / gradient), t1 = positions.max()!
        guard t1 > t0 else { return [] }
        let middle = source.midX * lx + source.midY * ly
        // Lines along land on parallel lines, in the direction (vx, vy); `q` counts device
        // pixels across them.
        var vx = lx * m11 + ly * m21, vy = lx * m12 + ly * m22
        let length = (vx * vx + vy * vy).squareRoot()
        guard length > 1e-12 else { return [] }
        vx /= length; vy /= length
        let nx = -vy, ny = vx
        // Where the line at `t` across lands: q = (a·t + b) / (gradient·t + m33).
        let a = nx * (ax * m11 + ay * m21) + ny * (ax * m12 + ay * m22)
        let b = nx * m31 + ny * m32
        func q(_ t: CGFloat) -> CGFloat { (a * t + b) / (gradient * t + m33) }
        var low = min(q(t0), q(t1)), high = max(q(t0), q(t1))
        let reach = [CGPoint(x: target.minX, y: target.minY), CGPoint(x: target.maxX, y: target.minY),
                     CGPoint(x: target.maxX, y: target.maxY), CGPoint(x: target.minX, y: target.maxY)].map { $0.x * nx + $0.y * ny }
        low = max(low, reach.min()! - 1).rounded(.down)
        high = min(high, reach.max()! + 1).rounded(.up)
        guard high > low else { return [] }
        let thickness = max(1, ((high - low) / CGFloat(max(1, limit))).rounded(.up))
        var strips: [Strip] = []
        var from = low
        while from < high {
            let to = from + thickness
            defer { from = to }
            // The line across that lands in the strip's middle, kept inside the layer.
            let mid = (from + to) / 2
            let denominator = mid * gradient - a
            guard abs(denominator) > 1e-12 else { continue }
            let t = min(max((b - mid * m33) / denominator, t0), t1)
            let p = CGPoint(x: ax * t + lx * middle, y: ay * t + ly * middle)
            let w = gradient * t + m33
            let image = apply(p)
            // The affine transform with the projection's value and first derivative at `p`.
            let ta = (m11 - image.x * m13) / w, tb = (m12 - image.y * m13) / w
            let tc = (m21 - image.x * m23) / w, td = (m22 - image.y * m23) / w
            let transform = CGAffineTransform(a: ta, b: tb, c: tc, d: td, tx: image.x - ta * p.x - tc * p.y, ty: image.y - tb * p.x - td * p.y)
            let quad = [CGPoint(x: nx * from - vx * far, y: ny * from - vy * far), CGPoint(x: nx * from + vx * far, y: ny * from + vy * far),
                        CGPoint(x: nx * to + vx * far, y: ny * to + vy * far), CGPoint(x: nx * to - vx * far, y: ny * to - vy * far)]
            strips.append(Strip(quad: quad, transform: transform))
        }
        return strips
    }
}
