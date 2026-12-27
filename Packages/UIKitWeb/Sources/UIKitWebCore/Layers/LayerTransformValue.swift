// A layer transform as an animation value (Docs/elements/UIKit/Animation.md): the whole 3D
// matrix, plus the parts a component key path animates (`transform.rotation.y`,
// `transform.scale.x`, `transform.translation.z`, ...). Parts interpolate as numbers, so a
// spinner's `transform.rotation.z` from 0 to 2π turns all the way round and a card's
// `transform.rotation.y` from 0 to π flips through its edge in depth, where mixing the two
// matrices entry by entry would pass through a squashed picture (or, from 0 to 2π, not move).

/// A transform an animation can run: `parts` applied in the layer's own coordinates before
/// `base` (scale, then the turns about x, y and z, then the translation).
struct LayerTransform: Equatable {
    var base: CATransform3D
    /// Turns about x, y and z (radians), scales along x, y and z, and translations along x, y and z.
    var parts: [Double]

    static let identityParts: [Double] = [0, 0, 0, 1, 1, 1, 0, 0, 0]
    static let rotationX = 0, rotationY = 1, rotationZ = 2, scaleX = 3, scaleY = 4, scaleZ = 5
    static let translationX = 6, translationY = 7, translationZ = 8

    init(base: CATransform3D, parts: [Double] = LayerTransform.identityParts) {
        self.base = base
        self.parts = parts
    }

    /// The base with one part set (the rest left as they are).
    func setting(_ index: Int, to value: Double) -> LayerTransform {
        var copy = self
        copy.parts[index] = value
        return copy
    }

    /// The matrix the layer is drawn with.
    var matrix: CATransform3D {
        guard parts != Self.identityParts else { return base }
        var m = CATransform3DMakeScale(CGFloat(parts[3]), CGFloat(parts[4]), CGFloat(parts[5]))
        if parts[0] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[0]), 1, 0, 0)) }
        if parts[1] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[1]), 0, 1, 0)) }
        if parts[2] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[2]), 0, 0, 1)) }
        if parts[6] != 0 || parts[7] != 0 || parts[8] != 0 {
            m = CATransform3DConcat(m, CATransform3DMakeTranslation(CGFloat(parts[6]), CGFloat(parts[7]), CGFloat(parts[8])))
        }
        return CATransform3DConcat(m, base)
    }

    /// The sixteen entries of the base, then the nine parts: the numbers a weighted sum adds.
    var components: [Double] {
        let b = base
        return [b.m11, b.m12, b.m13, b.m14, b.m21, b.m22, b.m23, b.m24,
                b.m31, b.m32, b.m33, b.m34, b.m41, b.m42, b.m43, b.m44].map { Double($0) } + parts
    }

    init(components c: [Double]) {
        var b = CATransform3D()
        b.m11 = CGFloat(c[0]); b.m12 = CGFloat(c[1]); b.m13 = CGFloat(c[2]); b.m14 = CGFloat(c[3])
        b.m21 = CGFloat(c[4]); b.m22 = CGFloat(c[5]); b.m23 = CGFloat(c[6]); b.m24 = CGFloat(c[7])
        b.m31 = CGFloat(c[8]); b.m32 = CGFloat(c[9]); b.m33 = CGFloat(c[10]); b.m34 = CGFloat(c[11])
        b.m41 = CGFloat(c[12]); b.m42 = CGFloat(c[13]); b.m43 = CGFloat(c[14]); b.m44 = CGFloat(c[15])
        self.init(base: b, parts: Array(c[16..<25]))
    }

    /// A fraction `t` of the way to `other`: the bases entry by entry (unchanged when they
    /// agree), the parts as numbers.
    func interpolated(to other: LayerTransform, _ t: Double) -> LayerTransform {
        let a = components, b = other.components
        var mixed = LayerTransform(components: zip(a, b).map { $0 + ($1 - $0) * t })
        if base == other.base { mixed.base = base }
        return mixed
    }

    /// `byValue` and additive animations: the turns and translations add, the scales
    /// multiply, and the bases concatenate.
    func adding(_ other: LayerTransform) -> LayerTransform {
        var parts = self.parts
        for index in [0, 1, 2, 6, 7, 8] { parts[index] += other.parts[index] }
        for index in [3, 4, 5] { parts[index] *= other.parts[index] }
        return LayerTransform(base: CATransform3DConcat(other.base, base), parts: parts)
    }
}

extension AnimatableValue {
    /// A layer's transform as a value: affine ones stay affine (as they always were), others
    /// keep their whole matrix.
    static func layerTransform(_ t: CATransform3D) -> AnimatableValue {
        CATransform3DIsAffine(t) ? .transform(t.affine) : .transform3D(LayerTransform(base: t))
    }

    /// The value as a transform with parts (an affine one has none).
    var layerTransform: LayerTransform? {
        switch self {
        case .transform(let t): return LayerTransform(base: CATransform3D(affine: t))
        case .transform3D(let t): return t
        default: return nil
        }
    }

    /// The whole 3D transform the value stands for.
    var transform3D: CATransform3D {
        switch self {
        case .transform(let t): return CATransform3D(affine: t)
        case .transform3D(let t): return t.matrix
        default: return CATransform3DIdentity
        }
    }
}
