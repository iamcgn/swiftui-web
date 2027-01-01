// The signal processing Accelerate's vDSP runs beyond plain arithmetic, for the `Accelerate`
// shadow (Packages/Shadows): convolution and correlation over strided vectors (`vDSP_conv`),
// filtered decimation (`vDSP_desamp`), power and amplitude in decibels (`vDSP_vdbcon`), linear
// interpolation between two vectors (`vDSP_vintb`), thresholds and limits (`vDSP_vthr`,
// `vDSP_vthres`, `vDSP_vthrsc`, `vDSP_vlim`) and the conversions between integer and floating
// point elements (`vDSP_vflt16`, `vDSP_vfix16`, `vDSP_vfixr16` and the rest). Sums run in
// Double whatever the element type, and the logarithm is our own, as wasm's libm is not at hand
// here. Not limited to wasm, so the host tests hold the results to Apple's vDSP.

public enum _SignalDSP {
    // MARK: Logarithms

    /// The natural logarithm of `x`: minus infinity at zero, NaN below it, to Double precision.
    public static func log(_ x: Double) -> Double {
        if x.isNaN || x < 0 { return .nan }
        if x == 0 { return -.infinity }
        if x == .infinity { return .infinity }
        // x = m × 2^e with m in [1, 2); ln m = 2 atanh(z) with z = (m − 1) / (m + 1) ≤ 1/3.
        var m = x.significand
        var e = Double(x.exponent)
        // Centre m on 1 (in [√½, √2)) so that z stays under 0.172.
        if m > 2.0.squareRoot() {
            m /= 2
            e += 1
        }
        let z = (m - 1) / (m + 1)
        let z2 = z * z
        var term = z, sum = 0.0
        var k = 1.0
        while k < 60 {
            sum += term / k
            term *= z2
            k += 2
        }
        return 2 * sum + e * 0.693_147_180_559_945_309_417_232_121_458
    }

    /// The base-10 logarithm of `x`.
    public static func log10(_ x: Double) -> Double {
        log(x) * 0.434_294_481_903_251_827_651_128_918_916_605
    }

    // MARK: Convolution

    /// `c[n * ic] = Σ a[(n + p) * ia] × f[p * if]` over the `p` filter elements, for the `n`
    /// outputs. A filter stride below zero walks the filter backwards from `f`, which then
    /// points at its last element: that is convolution, and a stride above zero correlation.
    public static func convolve<T: BinaryFloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ f: UnsafePointer<T>, _ filterStride: Int,
                                                         _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int, _ p: Int) {
        for i in 0..<max(n, 0) {
            var sum = 0.0
            for j in 0..<max(p, 0) { sum += Double(a[(i + j) * ia]) * Double(f[j * filterStride]) }
            c[i * ic] = T(sum)
        }
    }

    /// `c[n] = Σ a[n * df + p] × f[p]` over the `p` filter elements, for the `n` outputs: the
    /// input filtered and kept every `df`th element.
    public static func decimate<T: BinaryFloatingPoint>(_ a: UnsafePointer<T>, _ df: Int, _ f: UnsafePointer<T>,
                                                         _ c: UnsafeMutablePointer<T>, _ n: Int, _ p: Int) {
        for i in 0..<max(n, 0) {
            var sum = 0.0
            for j in 0..<max(p, 0) { sum += Double(a[i * df + j]) * Double(f[j]) }
            c[i] = T(sum)
        }
    }

    // MARK: Decibels

    /// Each element in decibels against `zeroReference`: `10 log10(a / b)` for powers,
    /// `20 log10(a / b)` for amplitudes (a zero is minus infinity).
    public static func decibels<T: BinaryFloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ zeroReference: T,
                                                         _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int, amplitude: Bool) {
        let scale = amplitude ? 20.0 : 10.0
        let reference = Double(zeroReference)
        for i in 0..<max(n, 0) {
            let ratio = Double(a[i * ia]) / reference
            c[i * ic] = T(scale * log10(ratio))
        }
    }

    // MARK: Interpolation, thresholds and limits

    /// `d[n] = a[n] + t × (b[n] − a[n])`: the point a share `t` of the way from `a` to `b`.
    public static func interpolate<T: BinaryFloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ b: UnsafePointer<T>, _ ib: Int, _ t: T,
                                                            _ d: UnsafeMutablePointer<T>, _ id: Int, _ n: Int) {
        for i in 0..<max(n, 0) {
            let x = a[i * ia], y = b[i * ib]
            d[i * id] = x + t * (y - x)
        }
    }

    /// What a threshold leaves of an element below it.
    public enum Threshold<T: BinaryFloatingPoint> {
        /// The threshold itself (`vDSP_vthr`).
        case clamp
        /// Zero (`vDSP_vthres`).
        case zero
        /// The constant, or its negative for an element below the threshold (`vDSP_vthrsc`, `vDSP_vlim`).
        case signedConstant(T)
    }

    /// Each element at or past `threshold` kept (or with a signed constant, the constant), and
    /// the rest replaced as `rule` says.
    public static func threshold<T: BinaryFloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ threshold: T, _ rule: Threshold<T>,
                                                          _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int) {
        for i in 0..<max(n, 0) {
            let x = a[i * ia]
            let kept = x >= threshold
            switch rule {
            case .clamp: c[i * ic] = kept ? x : threshold
            case .zero: c[i * ic] = kept ? x : 0
            case .signedConstant(let constant): c[i * ic] = kept ? constant : -constant
            }
        }
    }

    // MARK: Conversions

    /// Each integer element as a floating point one.
    public static func float<I: BinaryInteger, T: BinaryFloatingPoint>(_ a: UnsafePointer<I>, _ ia: Int, _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int) {
        for i in 0..<max(n, 0) { c[i * ic] = T(a[i * ia]) }
    }

    /// Each floating point element as an integer: cut toward zero, or rounded to the nearest
    /// (half away from zero), and held within the integer type's range (NaN is zero).
    public static func fix<T: BinaryFloatingPoint, I: FixedWidthInteger>(_ a: UnsafePointer<T>, _ ia: Int, _ c: UnsafeMutablePointer<I>, _ ic: Int,
                                                                          _ n: Int, rounded: Bool) {
        for i in 0..<max(n, 0) {
            let x = a[i * ia]
            let whole = rounded ? x.rounded(.toNearestOrAwayFromZero) : x.rounded(.towardZero)
            if whole.isNaN {
                c[i * ic] = 0
            } else if whole >= T(I.max) {
                c[i * ic] = I.max
            } else if whole <= T(I.min) {
                c[i * ic] = I.min
            } else {
                c[i * ic] = I(whole)
            }
        }
    }
}
