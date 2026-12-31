// The Fourier transforms Accelerate's vDSP runs, for the `Accelerate` shadow (Packages/Shadows):
// radix-2 complex FFTs in place (`vDSP_fft_zip`), the packed real FFT (`vDSP_fft_zrip`, whose
// forward transform is twice the mathematical DFT and whose inverse is the unscaled sum, so a
// round trip is 2N times the input), squared and plain magnitudes, and the Hann, Hamming and
// Blackman windows. The arithmetic runs in Double whatever the element type, with its own sine
// and cosine (wasm's libm is not at hand here). Not limited to wasm, so the host tests hold the
// results to Apple's vDSP.

public enum _FourierDSP {
    // MARK: Sine and cosine

    /// The cosine and sine of `turns` whole turns (2π radians a turn), to Double precision.
    public static func cosSin(turns: Double) -> (cos: Double, sin: Double) {
        // Reduce to an eighth of a turn about one of the four axes.
        var t = turns - (turns).rounded(.down)
        if t < 0 { t += 1 }
        let quarter = (t * 4).rounded()
        let x = (t - quarter / 4) * 2 * Double.pi
        let x2 = x * x
        // Taylor series to the 17th power: past 1e-17 for |x| ≤ π/4.
        var s = x, c = 1.0, term = x, cterm = 1.0
        for k in 1...8 {
            term *= -x2 / Double((2 * k) * (2 * k + 1))
            s += term
            cterm *= -x2 / Double((2 * k - 1) * (2 * k))
            c += cterm
        }
        switch Int(quarter) & 3 {
        case 0: return (c, s)
        case 1: return (-s, c)
        case 2: return (-c, -s)
        default: return (s, -c)
        }
    }

    // MARK: Complex FFT

    /// The complex DFT of `re` and `im` in place, of a power-of-two count: `forward` sums with
    /// e^(−2πikn/N), else with e^(+2πikn/N); neither is scaled.
    public static func complex(_ re: inout [Double], _ im: inout [Double], forward: Bool) {
        let n = re.count
        guard n > 1, n & (n - 1) == 0, im.count == n else { return }
        // Bit reversal.
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j |= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        let sign: Double = forward ? -1 : 1
        var length = 2
        while length <= n {
            let half = length / 2
            for k in 0..<half {
                let (c, s) = cosSin(turns: Double(k) / Double(length))
                let wr = c, wi = sign * s
                var start = 0
                while start < n {
                    let a = start + k, b = a + half
                    let tr = re[b] * wr - im[b] * wi
                    let ti = re[b] * wi + im[b] * wr
                    re[b] = re[a] - tr; im[b] = im[a] - ti
                    re[a] += tr; im[a] += ti
                    start += length
                }
            }
            length <<= 1
        }
    }

    /// `vDSP_fft_zip`: the `1 << log2n` complex elements at `realp` and `imagp` (`stride` apart)
    /// transformed in place.
    public static func zip<T: BinaryFloatingPoint>(_ realp: UnsafeMutablePointer<T>, _ imagp: UnsafeMutablePointer<T>, _ stride: Int,
                                                   _ log2n: Int, forward: Bool) {
        guard log2n >= 0, log2n < 30 else { return }
        let n = 1 << log2n
        var re = (0..<n).map { Double(realp[$0 * stride]) }
        var im = (0..<n).map { Double(imagp[$0 * stride]) }
        complex(&re, &im, forward: forward)
        for i in 0..<n {
            realp[i * stride] = T(re[i])
            imagp[i * stride] = T(im[i])
        }
    }

    /// `vDSP_fft_zrip`: `1 << log2n` real values packed as half as many complex ones (the even
    /// ones in `realp`, the odd ones in `imagp`) transformed in place. Forward, the result is
    /// twice the DFT's first half: `realp[0]` holds the DC term and `imagp[0]` the Nyquist term,
    /// both real. Inverse, that packing is expanded to the whole conjugate-symmetric spectrum
    /// and summed back to real values, packed the same way.
    public static func realPacked<T: BinaryFloatingPoint>(_ realp: UnsafeMutablePointer<T>, _ imagp: UnsafeMutablePointer<T>, _ stride: Int,
                                                          _ log2n: Int, forward: Bool) {
        guard log2n >= 1, log2n < 30 else { return }
        let n = 1 << log2n, half = n / 2
        if forward {
            var re = [Double](repeating: 0, count: n), im = re
            for k in 0..<half {
                re[2 * k] = Double(realp[k * stride])
                re[2 * k + 1] = Double(imagp[k * stride])
            }
            complex(&re, &im, forward: true)
            realp[0] = T(2 * re[0])
            imagp[0] = T(2 * re[half])
            for k in 1..<max(half, 1) where k < half {
                realp[k * stride] = T(2 * re[k])
                imagp[k * stride] = T(2 * im[k])
            }
        } else {
            var re = [Double](repeating: 0, count: n), im = re
            re[0] = Double(realp[0])
            re[half] = Double(imagp[0])
            for k in 1..<max(half, 1) where k < half {
                re[k] = Double(realp[k * stride])
                im[k] = Double(imagp[k * stride])
                re[n - k] = re[k]
                im[n - k] = -im[k]
            }
            complex(&re, &im, forward: false)
            for k in 0..<half {
                realp[k * stride] = T(re[2 * k])
                imagp[k * stride] = T(re[2 * k + 1])
            }
        }
    }

    // MARK: Magnitudes

    /// `c[i * ic] = re² + im²` (`squared`) or its square root, for the `n` complex elements.
    public static func magnitudes<T: BinaryFloatingPoint>(_ realp: UnsafePointer<T>, _ imagp: UnsafePointer<T>, _ ia: Int,
                                                          _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int, squared: Bool) {
        for i in 0..<max(n, 0) {
            let r = realp[i * ia], m = imagp[i * ia]
            let sum = r * r + m * m
            c[i * ic] = squared ? sum : sum.squareRoot()
        }
    }

    // MARK: Windows

    public enum Window {
        case hann(normalized: Bool)
        case hamming
        case blackman
    }

    /// The window's first `count` values (or first half, rounded up), of a period of `count`.
    public static func window<T: BinaryFloatingPoint>(_ window: Window, _ c: UnsafeMutablePointer<T>, _ count: Int, half: Bool) {
        guard count > 0 else { return }
        let filled = half ? (count + 1) / 2 : count
        for i in 0..<filled {
            let one = cosSin(turns: Double(i) / Double(count)).cos
            let value: Double
            switch window {
            case .hann(let normalized):
                value = normalized ? (2.0 / 3.0).squareRoot() * (1 - one) : 0.5 * (1 - one)
            case .hamming:
                value = 0.54 - 0.46 * one
            case .blackman:
                let two = cosSin(turns: 2 * Double(i) / Double(count)).cos
                value = 0.42 - 0.5 * one + 0.08 * two
            }
            c[i] = T(value)
        }
    }
}
