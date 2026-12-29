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

    /// The matrix the layer is drawn with. A base that only turns, scales, shears or mirrors
    /// (what decomposing keeps when it can't split a matrix) sits between the turns and the
    /// translation, so the translation stays the matrix's last row as it was in the model
    /// (issue 1358). Any other base, such as one with perspective, comes after the parts.
    var matrix: CATransform3D {
        guard parts != Self.identityParts else { return base }
        var m = CATransform3DMakeScale(CGFloat(parts[3]), CGFloat(parts[4]), CGFloat(parts[5]))
        if parts[0] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[0]), 1, 0, 0)) }
        if parts[1] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[1]), 0, 1, 0)) }
        if parts[2] != 0 { m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(parts[2]), 0, 0, 1)) }
        let linear = base.m14 == 0 && base.m24 == 0 && base.m34 == 0 && base.m44 == 1
            && base.m41 == 0 && base.m42 == 0 && base.m43 == 0
        if linear { m = CATransform3DConcat(m, base) }
        if parts[6] != 0 || parts[7] != 0 || parts[8] != 0 {
            m = CATransform3DConcat(m, CATransform3DMakeTranslation(CGFloat(parts[6]), CGFloat(parts[7]), CGFloat(parts[8])))
        }
        return linear ? m : CATransform3DConcat(m, base)
    }

    /// The transform split into its parts, as Core Animation splits a model transform before a
    /// component key path (`transform.translation.z`, `transform.rotation`) replaces one of
    /// them: the translation is the last row, the scales the lengths of the first three rows,
    /// and the turns about x, y and z those rows' directions. A matrix with perspective keeps
    /// its translation in the parts and the rest in the base; one with shear, a mirror image or
    /// a turn of a right angle about y (where the turns about x and z can't be told apart)
    /// keeps the whole of what it can't split in the base, so it still draws as it is.
    static func decomposing(_ m: CATransform3D) -> LayerTransform {
        let d = { (x: CGFloat) in Double(x) }
        // Only a matrix whose last column is (0, 0, 0, 1) has a translation row to take.
        guard d(m.m14) == 0, d(m.m24) == 0, d(m.m34) == 0, d(m.m44) == 1 else { return LayerTransform(base: m) }
        var parts = identityParts
        parts[translationX] = d(m.m41); parts[translationY] = d(m.m42); parts[translationZ] = d(m.m43)
        var rest = m
        rest.m41 = 0; rest.m42 = 0; rest.m43 = 0
        let rows = [[d(m.m11), d(m.m12), d(m.m13)], [d(m.m21), d(m.m22), d(m.m23)], [d(m.m31), d(m.m32), d(m.m33)]]
        func dot(_ a: [Double], _ b: [Double]) -> Double { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
        let lengths = rows.map { dot($0, $0).squareRoot() }
        let tolerance = 1e-9
        let determinant = dot(rows[0], [rows[1][1] * rows[2][2] - rows[1][2] * rows[2][1],
                                        rows[1][2] * rows[2][0] - rows[1][0] * rows[2][2],
                                        rows[1][0] * rows[2][1] - rows[1][1] * rows[2][0]])
        let orthogonal = lengths.allSatisfy { $0 > tolerance }
            && abs(dot(rows[0], rows[1])) <= tolerance * lengths[0] * lengths[1]
            && abs(dot(rows[0], rows[2])) <= tolerance * lengths[0] * lengths[2]
            && abs(dot(rows[1], rows[2])) <= tolerance * lengths[1] * lengths[2]
        let r = orthogonal ? rows.indices.map { i in rows[i].map { $0 / lengths[i] } } : []
        // The rows of Rx·Ry·Rz: the first is (cy·cz, cy·sz, −sy), the second and third end in
        // sx·cy and cx·cy.
        guard orthogonal, determinant > 0, (r[0][0] * r[0][0] + r[0][1] * r[0][1]).squareRoot() > 1e-6 else {
            return LayerTransform(base: rest, parts: parts)
        }
        parts[scaleX] = lengths[0]; parts[scaleY] = lengths[1]; parts[scaleZ] = lengths[2]
        parts[rotationY] = _atan2(-r[0][2], (r[0][0] * r[0][0] + r[0][1] * r[0][1]).squareRoot())
        parts[rotationX] = _atan2(r[1][2], r[2][2])
        parts[rotationZ] = _atan2(r[0][1], r[0][0])
        for index in [rotationX, rotationY, rotationZ] where abs(parts[index]) < 1e-12 { parts[index] = 0 }
        return LayerTransform(base: CATransform3DIdentity, parts: parts)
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
