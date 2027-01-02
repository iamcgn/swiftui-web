// The complex-vector arithmetic, biquad filters and discrete Fourier transforms Accelerate's
// vDSP runs, for the `Accelerate` shadow (Packages/Shadows): element-wise sums, products and
// quotients of split-complex vectors (`vDSP_zvadd`, `vDSP_zvmul`, `vDSP_zvdiv` and the rest),
// their mixed forms with a real vector, dot products, phases; cascades of biquad sections
// (`vDSP_biquad`) whose delay elements carry the state from one call to the next; and DFTs of
// lengths `f × 2ⁿ` with `f` one of 1, 3, 5 or 15 (`vDSP_DFT_zop`, `vDSP_DFT_zrop`). Arithmetic
// runs in Double whatever the element type. Not limited to wasm, so the host tests hold the
// results to Apple's vDSP.

public enum _ComplexDSP {
    // MARK: Element-wise arithmetic

    /// `c[i] = f(a[i], b[i])` over split-complex vectors with element strides, reading each
    /// pair before writing, so an operation in place sees its inputs.
    public static func zip<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                   _ br: UnsafePointer<T>, _ bi: UnsafePointer<T>, _ ib: Int,
                                                   _ cr: UnsafeMutablePointer<T>, _ ci: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int,
                                                   _ f: (_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double)) {
        for i in 0..<max(n, 0) {
            let a: (Double, Double) = (Double(ar[i * ia]), Double(ai[i * ia]))
            let b: (Double, Double) = (Double(br[i * ib]), Double(bi[i * ib]))
            let c = f(a, b)
            cr[i * ic] = T(c.0)
            ci[i * ic] = T(c.1)
        }
    }

    /// `c[i] = f(a[i])` over one split-complex vector.
    public static func map<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                   _ cr: UnsafeMutablePointer<T>, _ ci: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int,
                                                   _ f: (_ a: (Double, Double)) -> (Double, Double)) {
        for i in 0..<max(n, 0) {
            let a: (Double, Double) = (Double(ar[i * ia]), Double(ai[i * ia]))
            let c = f(a)
            cr[i * ic] = T(c.0)
            ci[i * ic] = T(c.1)
        }
    }

    /// `c[i] = f(a[i], b[i])` with `b` a real vector.
    public static func zipReal<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                       _ b: UnsafePointer<T>, _ ib: Int,
                                                       _ cr: UnsafeMutablePointer<T>, _ ci: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int,
                                                       _ f: (_ a: (Double, Double), _ b: Double) -> (Double, Double)) {
        for i in 0..<max(n, 0) {
            let a: (Double, Double) = (Double(ar[i * ia]), Double(ai[i * ia]))
            let c = f(a, Double(b[i * ib]))
            cr[i * ic] = T(c.0)
            ci[i * ic] = T(c.1)
        }
    }

    public static func add(_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) { (a.0 + b.0, a.1 + b.1) }
    public static func subtract(_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) { (a.0 - b.0, a.1 - b.1) }
    public static func multiply(_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) {
        (a.0 * b.0 - a.1 * b.1, a.0 * b.1 + a.1 * b.0)
    }
    public static func conjugate(_ a: (Double, Double)) -> (Double, Double) { (a.0, -a.1) }
    /// `a / b`.
    public static func divide(_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) {
        let d: Double = b.0 * b.0 + b.1 * b.1
        let re: Double = (a.0 * b.0 + a.1 * b.1) / d
        let im: Double = (a.1 * b.0 - a.0 * b.1) / d
        return (re, im)
    }

    /// `d[i] = f(a[i], b[i]) + c[i]`, the multiply-and-add forms (`vDSP_zvma`, `vDSP_zvcma`).
    public static func multiplyAdd<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                           _ br: UnsafePointer<T>, _ bi: UnsafePointer<T>, _ ib: Int,
                                                           _ cr: UnsafePointer<T>, _ ci: UnsafePointer<T>, _ ic: Int,
                                                           _ dr: UnsafeMutablePointer<T>, _ di: UnsafeMutablePointer<T>, _ id: Int, _ n: Int,
                                                           conjugateA: Bool) {
        for i in 0..<max(n, 0) {
            var a: (Double, Double) = (Double(ar[i * ia]), Double(ai[i * ia]))
            if conjugateA { a = conjugate(a) }
            let b: (Double, Double) = (Double(br[i * ib]), Double(bi[i * ib]))
            let p = multiply(a, b)
            let re: Double = p.0 + Double(cr[i * ic])
            let im: Double = p.1 + Double(ci[i * ic])
            dr[i * id] = T(re)
            di[i * id] = T(im)
        }
    }

    /// `Σ f(a[i]) × b[i]`: the dot product, or with `conjugateA` the inner product.
    public static func dot<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                   _ br: UnsafePointer<T>, _ bi: UnsafePointer<T>, _ ib: Int,
                                                   _ n: Int, conjugateA: Bool) -> (T, T) {
        var re = 0.0, im = 0.0
        for i in 0..<max(n, 0) {
            var a: (Double, Double) = (Double(ar[i * ia]), Double(ai[i * ia]))
            if conjugateA { a = conjugate(a) }
            let b: (Double, Double) = (Double(br[i * ib]), Double(bi[i * ib]))
            let p = multiply(a, b)
            re += p.0
            im += p.1
        }
        return (T(re), T(im))
    }

    /// `c[i] = atan2(imag, real)` of each element, with the caller's arc tangent.
    public static func phase<T: BinaryFloatingPoint>(_ ar: UnsafePointer<T>, _ ai: UnsafePointer<T>, _ ia: Int,
                                                     _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int,
                                                     atan2: (_ y: Double, _ x: Double) -> Double) {
        for i in 0..<max(n, 0) {
            let y = Double(ai[i * ia]), x = Double(ar[i * ia])
            c[i * ic] = T(atan2(y, x))
        }
    }

    // MARK: Biquad filters

    /// A cascade of `sections` biquad sections, five coefficients each in the order b0, b1, b2,
    /// a1, a2: `y[n] = b0·x[n] + b1·x[n−1] + b2·x[n−2] − a1·y[n−1] − a2·y[n−2]`, each
    /// section's output the next one's input. `delay` holds `2 × sections + 2` values: the first
    /// section's two last inputs, then each section's two last outputs, the older of each pair
    /// first; it is read as the state before the first sample and left as the state after the
    /// last.
    public static func biquad<T: BinaryFloatingPoint>(_ coefficients: [Double], _ sections: Int, _ delay: UnsafeMutablePointer<T>,
                                                      _ x: UnsafePointer<T>, _ ix: Int, _ y: UnsafeMutablePointer<T>, _ iy: Int, _ n: Int) {
        guard sections > 0, coefficients.count >= 5 * sections else { return }
        var state = (0..<(2 * sections + 2)).map { Double(delay[$0]) }
        for i in 0..<max(n, 0) {
            var input = Double(x[i * ix])
            for s in 0..<sections {
                let c = 5 * s
                // state[2s] is x[n−2] and state[2s+1] x[n−1]; the pair after it y[n−2], y[n−1].
                let x2 = state[2 * s], x1 = state[2 * s + 1]
                let y2 = state[2 * s + 2], y1 = state[2 * s + 3]
                let feedForward: Double = coefficients[c] * input + coefficients[c + 1] * x1 + coefficients[c + 2] * x2
                let feedBack: Double = coefficients[c + 3] * y1 + coefficients[c + 4] * y2
                let output: Double = feedForward - feedBack
                state[2 * s] = x1
                state[2 * s + 1] = input
                if s == sections - 1 {
                    state[2 * s + 2] = y1
                    state[2 * s + 3] = output
                }
                input = output
            }
            y[i * iy] = T(input)
        }
        for k in state.indices { delay[k] = T(state[k]) }
    }

    // MARK: Discrete Fourier transforms

    /// Whether vDSP makes a DFT setup for `count` elements: `f × 2ⁿ` with `f` one of 1, 3, 5
    /// or 15, and `2ⁿ` at least 8 for a complex transform or 16 for a real one, plus the
    /// further lengths macOS 27's vDSP was measured to accept from 1 to 520 (ComplexDSPTests).
    public static func dftSupports(_ count: Int, real: Bool) -> Bool {
        guard count > 0 else { return false }
        if (real ? [2, 4, 8, 120, 180, 360] : [1, 2, 4, 60, 90, 180]).contains(count) { return true }
        var rest = count, power = 1
        while rest % 2 == 0 {
            rest /= 2
            power *= 2
        }
        guard [1, 3, 5, 15].contains(rest) else { return false }
        return power >= (real ? 16 : 8)
    }

    /// The complex DFT of any length, not scaled: `forward` sums with e^(−2πikn/N), else
    /// with e^(+2πikn/N). Factors of 2, 3 and 5 split the sum; what is left is summed directly.
    public static func dft(_ re: [Double], _ im: [Double], forward: Bool) -> (re: [Double], im: [Double]) {
        let n = re.count
        guard n > 1 else { return (re, im) }
        let factor = n % 2 == 0 ? 2 : n % 3 == 0 ? 3 : n % 5 == 0 ? 5 : n
        let sign: Double = forward ? -1 : 1
        if factor == n {
            var outRe = [Double](repeating: 0, count: n), outIm = outRe
            for k in 0..<n {
                var sr = 0.0, si = 0.0
                for j in 0..<n {
                    let w = _FourierDSP.cosSin(turns: sign * Double((k * j) % n) / Double(n))
                    sr += re[j] * w.cos - im[j] * w.sin
                    si += re[j] * w.sin + im[j] * w.cos
                }
                outRe[k] = sr
                outIm[k] = si
            }
            return (outRe, outIm)
        }
        // Decimation in time: the sub-sequences x[m·factor + r] transformed alone, then joined.
        let m = n / factor
        var parts: [(re: [Double], im: [Double])] = []
        for r in 0..<factor {
            let subRe = (0..<m).map { re[$0 * factor + r] }
            let subIm = (0..<m).map { im[$0 * factor + r] }
            parts.append(dft(subRe, subIm, forward: forward))
        }
        var outRe = [Double](repeating: 0, count: n), outIm = outRe
        for k in 0..<n {
            var sr = 0.0, si = 0.0
            for r in 0..<factor {
                let w = _FourierDSP.cosSin(turns: sign * Double((r * k) % n) / Double(n))
                let pr = parts[r].re[k % m], pi = parts[r].im[k % m]
                sr += pr * w.cos - pi * w.sin
                si += pr * w.sin + pi * w.cos
            }
            outRe[k] = sr
            outIm[k] = si
        }
        return (outRe, outIm)
    }

    /// `vDSP_DFT_Execute` with a complex setup (`vDSP_DFT_zop`): `count` elements out of place.
    public static func dftComplex<T: BinaryFloatingPoint>(_ ir: UnsafePointer<T>, _ ii: UnsafePointer<T>,
                                                          _ or: UnsafeMutablePointer<T>, _ oi: UnsafeMutablePointer<T>,
                                                          _ count: Int, forward: Bool) {
        let re = (0..<count).map { Double(ir[$0]) }
        let im = (0..<count).map { Double(ii[$0]) }
        let out = dft(re, im, forward: forward)
        for k in 0..<count {
            or[k] = T(out.re[k])
            oi[k] = T(out.im[k])
        }
    }

    /// `vDSP_DFT_Execute` with a real setup (`vDSP_DFT_zrop`) of `count` real values, packed as
    /// `vDSP_fft_zrop` packs them: the even values in the real parts and the odd ones in the
    /// imaginary parts. Forward, the result is twice the DFT's first half, with the DC term in
    /// `or[0]` and the Nyquist term in `oi[0]`; inverse, that packing is the whole
    /// conjugate-symmetric spectrum, summed back to real values packed the same way.
    public static func dftReal<T: BinaryFloatingPoint>(_ ir: UnsafePointer<T>, _ ii: UnsafePointer<T>,
                                                       _ or: UnsafeMutablePointer<T>, _ oi: UnsafeMutablePointer<T>,
                                                       _ count: Int, forward: Bool) {
        let half = count / 2
        guard half > 0 else { return }
        var re = [Double](repeating: 0, count: count), im = re
        if forward {
            for k in 0..<half {
                re[2 * k] = Double(ir[k])
                re[2 * k + 1] = Double(ii[k])
            }
            let out = dft(re, im, forward: true)
            or[0] = T(2 * out.re[0])
            oi[0] = T(2 * out.re[half])
            for k in 1..<max(half, 1) where k < half {
                or[k] = T(2 * out.re[k])
                oi[k] = T(2 * out.im[k])
            }
        } else {
            re[0] = Double(ir[0])
            re[half] = Double(ii[0])
            for k in 1..<max(half, 1) where k < half {
                re[k] = Double(ir[k])
                im[k] = Double(ii[k])
                re[count - k] = re[k]
                im[count - k] = -im[k]
            }
            let out = dft(re, im, forward: false)
            for k in 0..<half {
                or[k] = T(out.re[2 * k])
                oi[k] = T(out.re[2 * k + 1])
            }
        }
    }
}
