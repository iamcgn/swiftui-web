// Blend modes for a bitmap context over caller memory (Docs/elements/UIKit/Drawing.md,
// "CGImage"): what the context paints in a mode other than normal is combined with the pixel
// already in the memory by the mode's formula, as CoreGraphics composites into a bitmap. The
// formulas are the W3C compositing ones CoreGraphics's modes share (the separable and
// non-separable blends inside source-over, and the Porter-Duff operators), with Apple's
// plusDarker and plusLighter. Antialiased coverage mixes the result with the pixel as it was.

extension _BitmapMemory {
    /// Paints `source` (premultiplied red, green, blue and alpha in 0…1, at full strength) in
    /// `mode` over the pixel at `x`, `y`, `coverage` (0…1) of the pixel covered.
    func composite(x: Int, y: Int, _ source: (Double, Double, Double, Double), coverage: Double, mode: BlendMode) {
        let d = pixel(x: x, y: y)
        let dest = (Double(d.0) / 255, Double(d.1) / 255, Double(d.2) / 255, Double(d.3) / 255)
        let blended = Self.blend(source, dest, mode)
        let k = max(0, min(1, coverage))
        func byte(_ result: Double, _ was: Double) -> UInt8 { UInt8((max(0, min(1, was + (result - was) * k)) * 255).rounded()) }
        setPixel(x: x, y: y, (byte(blended.0, dest.0), byte(blended.1, dest.1), byte(blended.2, dest.2), byte(blended.3, dest.3)))
    }

    typealias Premultiplied = (Double, Double, Double, Double)

    /// The pixel that `source` in `mode` over `dest` makes (both premultiplied).
    static func blend(_ s: Premultiplied, _ d: Premultiplied, _ mode: BlendMode) -> Premultiplied {
        let sa = s.3, da = d.3
        func porterDuff(_ fs: Double, _ fd: Double) -> Premultiplied {
            (s.0 * fs + d.0 * fd, s.1 * fs + d.1 * fd, s.2 * fs + d.2 * fd, sa * fs + da * fd)
        }
        switch mode {
        case .normal: return porterDuff(1, 1 - sa)
        case .copy: return s
        case .sourceIn: return porterDuff(da, 0)
        case .sourceOut: return porterDuff(1 - da, 0)
        case .sourceAtop: return porterDuff(da, 1 - sa)
        case .destinationOver: return porterDuff(1 - da, 1)
        case .destinationIn: return porterDuff(0, sa)
        case .destinationOut: return porterDuff(0, 1 - sa)
        case .destinationAtop: return porterDuff(1 - da, sa)
        case .xor: return porterDuff(1 - da, 1 - sa)
        case .plusLighter:
            return (min(1, s.0 + d.0), min(1, s.1 + d.1), min(1, s.2 + d.2), min(1, sa + da))
        case .plusDarker:
            // R = max(0, 1 − ((1 − D) + (1 − S))) for opaque pixels; premultiplied, the ones are
            // the alphas.
            let a = min(1, sa + da)
            func channel(_ sc: Double, _ dc: Double) -> Double { max(0, a - ((da - dc) + (sa - sc))) }
            return (channel(s.0, d.0), channel(s.1, d.1), channel(s.2, d.2), a)
        default:
            break
        }
        // A blend inside source-over: where both are there the blend of the two colours (not
        // premultiplied), elsewhere whichever is there.
        func straight(_ p: Premultiplied) -> (Double, Double, Double) {
            p.3 > 0 ? (p.0 / p.3, p.1 / p.3, p.2 / p.3) : (0, 0, 0)
        }
        let cs = straight(s), cb = straight(d)
        let mixed: (Double, Double, Double)
        switch mode {
        case .hue: mixed = setLum(setSat(cs, sat(cb)), lum(cb))
        case .saturation: mixed = setLum(setSat(cb, sat(cs)), lum(cb))
        case .color: mixed = setLum(cs, lum(cb))
        case .luminosity: mixed = setLum(cb, lum(cs))
        default: mixed = (separable(cb.0, cs.0, mode), separable(cb.1, cs.1, mode), separable(cb.2, cs.2, mode))
        }
        let both = sa * da
        func channel(_ sc: Double, _ dc: Double, _ m: Double) -> Double { (1 - da) * sc + (1 - sa) * dc + both * m }
        return (channel(s.0, d.0, mixed.0), channel(s.1, d.1, mixed.1), channel(s.2, d.2, mixed.2), sa + da - both)
    }

    /// One colour channel of a separable blend: `b` the backdrop's, `s` the source's.
    static func separable(_ b: Double, _ s: Double, _ mode: BlendMode) -> Double {
        func hardLight(_ b: Double, _ s: Double) -> Double {
            s <= 0.5 ? b * 2 * s : b + (2 * s - 1) - b * (2 * s - 1)
        }
        switch mode {
        case .multiply: return b * s
        case .screen: return b + s - b * s
        case .overlay: return hardLight(s, b)
        case .darken: return min(b, s)
        case .lighten: return max(b, s)
        case .colorDodge:
            if b == 0 { return 0 }
            return s >= 1 ? 1 : min(1, b / (1 - s))
        case .colorBurn:
            if b >= 1 { return 1 }
            return s <= 0 ? 0 : 1 - min(1, (1 - b) / s)
        case .hardLight: return hardLight(b, s)
        case .softLight:
            if s <= 0.5 { return b - (1 - 2 * s) * b * (1 - b) }
            let dB = b <= 0.25 ? ((16 * b - 12) * b + 4) * b : b.squareRoot()
            return b + (2 * s - 1) * (dB - b)
        case .difference: return abs(b - s)
        case .exclusion: return b + s - 2 * b * s
        default: return s
        }
    }

    typealias Colour = (Double, Double, Double)

    private static func lum(_ c: Colour) -> Double { 0.3 * c.0 + 0.59 * c.1 + 0.11 * c.2 }

    private static func clipColour(_ c: Colour) -> Colour {
        let l = lum(c)
        let n = min(c.0, c.1, c.2), x = max(c.0, c.1, c.2)
        var r = c
        if n < 0, l - n != 0 {
            r = (l + (r.0 - l) * l / (l - n), l + (r.1 - l) * l / (l - n), l + (r.2 - l) * l / (l - n))
        }
        if x > 1, x - l != 0 {
            r = (l + (r.0 - l) * (1 - l) / (x - l), l + (r.1 - l) * (1 - l) / (x - l), l + (r.2 - l) * (1 - l) / (x - l))
        }
        return r
    }

    private static func setLum(_ c: Colour, _ l: Double) -> Colour {
        let delta = l - lum(c)
        return clipColour((c.0 + delta, c.1 + delta, c.2 + delta))
    }

    private static func sat(_ c: Colour) -> Double { max(c.0, c.1, c.2) - min(c.0, c.1, c.2) }

    /// The colour with its saturation (largest minus smallest channel) set to `s`, its hue kept.
    private static func setSat(_ c: Colour, _ s: Double) -> Colour {
        let values = [c.0, c.1, c.2]
        let order = values.indices.sorted { values[$0] < values[$1] }
        let (minI, midI, maxI) = (order[0], order[1], order[2])
        var out = [0.0, 0.0, 0.0]
        if values[maxI] > values[minI] {
            out[midI] = (values[midI] - values[minI]) * s / (values[maxI] - values[minI])
            out[maxI] = s
        }
        return (out[0], out[1], out[2])
    }
}
