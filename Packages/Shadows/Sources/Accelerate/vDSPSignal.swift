// Apple's vDSP signal functions for wasm: convolution and correlation (`vDSP_conv`), filtered
// decimation (`vDSP_desamp`), decibels (`vDSP_vdbcon`), interpolation (`vDSP_vintb`), thresholds
// and limits, the multiply-and-add forms and the conversions between integer, Float and Double
// elements, with their D forms; and the Swift overlay's `vDSP.convolve`, `correlate`,
// `downsample`, `amplitudeToDecibels`, `powerToDecibels`, `linearInterpolate`, `threshold`,
// `limit` and the element conversions. The arithmetic is WebFoundationFormats'
// `_SignalDSP`, held to Apple's vDSP by the host tests.
#if os(WASI)
import WebFoundationFormats

// MARK: Convolution and decimation

/// Correlation of `A` with the `P` elements of `F` (or with `IF` below zero, from the filter's
/// last element backwards, convolution), for `N` outputs.
public func vDSP_conv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __F: UnsafePointer<Float>, _ __IF: vDSP_Stride,
                      _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __P: vDSP_Length) {
    _SignalDSP.convolve(__A, __IA, __F, __IF, __C, __IC, Int(__N), Int(__P))
}
public func vDSP_convD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __F: UnsafePointer<Double>, _ __IF: vDSP_Stride,
                       _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __P: vDSP_Length) {
    _SignalDSP.convolve(__A, __IA, __F, __IF, __C, __IC, Int(__N), Int(__P))
}

/// `A` filtered by the `P` elements of `F`, keeping every `DF`th output.
public func vDSP_desamp(_ __A: UnsafePointer<Float>, _ __DF: vDSP_Stride, _ __F: UnsafePointer<Float>,
                        _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length, _ __P: vDSP_Length) {
    _SignalDSP.decimate(__A, __DF, __F, __C, Int(__N), Int(__P))
}
public func vDSP_desampD(_ __A: UnsafePointer<Double>, _ __DF: vDSP_Stride, _ __F: UnsafePointer<Double>,
                         _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length, _ __P: vDSP_Length) {
    _SignalDSP.decimate(__A, __DF, __F, __C, Int(__N), Int(__P))
}

// MARK: Decibels, interpolation, thresholds

/// Each element in decibels against `B`: powers with `F` 0, amplitudes with `F` 1.
public func vDSP_vdbcon(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>,
                        _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __F: UInt32) {
    _SignalDSP.decibels(__A, __IA, __B.pointee, __C, __IC, Int(__N), amplitude: __F != 0)
}
public func vDSP_vdbconD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>,
                         _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __F: UInt32) {
    _SignalDSP.decibels(__A, __IA, __B.pointee, __C, __IC, Int(__N), amplitude: __F != 0)
}

/// `D = A + C × (B − A)`.
public func vDSP_vintb(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<Float>, _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.interpolate(__A, __IA, __B, __IB, __C.pointee, __D, __ID, Int(__N))
}
public func vDSP_vintbD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<Double>, _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.interpolate(__A, __IA, __B, __IB, __C.pointee, __D, __ID, Int(__N))
}

/// Each element at least `B` kept, the rest made `B`.
public func vDSP_vthr(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>,
                      _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .clamp, __C, __IC, Int(__N))
}
public func vDSP_vthrD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>,
                       _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .clamp, __C, __IC, Int(__N))
}

/// Each element at least `B` kept, the rest made zero.
public func vDSP_vthres(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>,
                        _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .zero, __C, __IC, Int(__N))
}
public func vDSP_vthresD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>,
                         _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .zero, __C, __IC, Int(__N))
}

/// `C` for each element at least `B`, `−C` for the rest.
public func vDSP_vthrsc(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafePointer<Float>,
                        _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .signedConstant(__C.pointee), __D, __ID, Int(__N))
}
public func vDSP_vthrscD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafePointer<Double>,
                         _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .signedConstant(__C.pointee), __D, __ID, Int(__N))
}

/// `C` for each element at least `B`, `−C` for the rest.
public func vDSP_vlim(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafePointer<Float>,
                      _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .signedConstant(__C.pointee), __D, __ID, Int(__N))
}
public func vDSP_vlimD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafePointer<Double>,
                       _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.threshold(__A, __IA, __B.pointee, .signedConstant(__C.pointee), __D, __ID, Int(__N))
}

// MARK: Multiply and add

/// `D = A × B + C`, with `B` a scalar.
public func vDSP_vsma(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafePointer<Float>, _ __IC: vDSP_Stride,
                      _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = __B.pointee
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * b + __C[i * __IC] }
}
public func vDSP_vsmaD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafePointer<Double>, _ __IC: vDSP_Stride,
                       _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = __B.pointee
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * b + __C[i * __IC] }
}

/// `D = A × B + C`, with `B` and `C` scalars.
public func vDSP_vsmsa(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafePointer<Float>,
                       _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = __B.pointee, c = __C.pointee
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * b + c }
}
public func vDSP_vsmsaD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafePointer<Double>,
                        _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = __B.pointee, c = __C.pointee
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * b + c }
}

/// `D = A × B + C`, all vectors.
public func vDSP_vma(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                     _ __C: UnsafePointer<Float>, _ __IC: vDSP_Stride, _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * __B[i * __IB] + __C[i * __IC] }
}
public func vDSP_vmaD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                      _ __C: UnsafePointer<Double>, _ __IC: vDSP_Stride, _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __D[i * __ID] = __A[i * __IA] * __B[i * __IB] + __C[i * __IC] }
}

// MARK: Conversions

/// 16-bit integers to Float.
public func vDSP_vflt16(_ __A: UnsafePointer<Int16>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
public func vDSP_vflt16D(_ __A: UnsafePointer<Int16>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
/// 32-bit integers to Float.
public func vDSP_vflt32(_ __A: UnsafePointer<Int32>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
public func vDSP_vflt32D(_ __A: UnsafePointer<Int32>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
/// Bytes to Float.
public func vDSP_vfltu8(_ __A: UnsafePointer<UInt8>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
/// Unsigned 16-bit integers to Float.
public func vDSP_vfltu16(_ __A: UnsafePointer<UInt16>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.float(__A, __IA, __C, __IC, Int(__N))
}
/// Float to 16-bit integers, cut toward zero.
public func vDSP_vfix16(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Int16>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.fix(__A, __IA, __C, __IC, Int(__N), rounded: false)
}
/// Float to 16-bit integers, rounded to the nearest.
public func vDSP_vfixr16(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Int16>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.fix(__A, __IA, __C, __IC, Int(__N), rounded: true)
}
/// Float to 32-bit integers, cut toward zero.
public func vDSP_vfix32(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Int32>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.fix(__A, __IA, __C, __IC, Int(__N), rounded: false)
}
/// Float to 32-bit integers, rounded to the nearest.
public func vDSP_vfixr32(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Int32>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _SignalDSP.fix(__A, __IA, __C, __IC, Int(__N), rounded: true)
}
/// Float to Double.
public func vDSP_vspdp(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __C[i * __IC] = Double(__A[i * __IA]) }
}
/// Double to Float.
public func vDSP_vdpsp(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __C[i * __IC] = Float(__A[i * __IA]) }
}

// MARK: The Swift overlay

extension vDSP {
    /// What a threshold puts in place of an element below it.
    public enum ThresholdRule<T: BinaryFloatingPoint> {
        /// The threshold.
        case clampToThreshold
        /// Zero.
        case zeroFill
        /// The constant for an element at or past the threshold, its negative for the rest.
        case signedConstant(_ constant: T)
    }

    /// How a floating point element becomes an integer.
    public enum RoundingMode {
        case towardZero
        case towardNearestInteger
    }

    /// `count` elements made by `body` from a buffer it fills.
    @usableFromInline
    static func _make<T>(_ count: Int, _ body: (UnsafeMutablePointer<T>) -> Void) -> [T] {
        [T](unsafeUninitializedCapacity: max(count, 0)) { out, written in
            if count > 0 { body(_base(out)) }
            written = max(count, 0)
        }
    }

    // MARK: Float

    /// The vector convolved with the kernel: `vector.count − kernel.count` outputs.
    public static func convolve<T: AccelerateBuffer, U: AccelerateBuffer>(_ vector: T, withKernel kernel: U) -> [Float] where T.Element == Float, U.Element == Float {
        _filter(vector, kernel, backwards: true)
    }
    /// The vector correlated with the kernel: `vector.count − kernel.count` outputs.
    public static func correlate<T: AccelerateBuffer, U: AccelerateBuffer>(_ vector: T, withKernel kernel: U) -> [Float] where T.Element == Float, U.Element == Float {
        _filter(vector, kernel, backwards: false)
    }
    /// The source filtered and kept every `decimationFactor`th output.
    public static func downsample<T: AccelerateBuffer, U: AccelerateBuffer>(_ source: T, decimationFactor: Int, filter: U) -> [Float] where T.Element == Float, U.Element == Float {
        let n = decimationFactor > 0 && source.count >= filter.count ? (source.count - filter.count) / decimationFactor + 1 : 0
        return source.withUnsafeBufferPointer { a in
            filter.withUnsafeBufferPointer { f in _make(n) { _SignalDSP.decimate(_base(a), decimationFactor, _base(f), $0, n, f.count) } }
        }
    }
    /// Amplitudes in decibels against `zeroReference`.
    public static func amplitudeToDecibels<U: AccelerateBuffer>(_ amplitudes: U, zeroReference: Float) -> [Float] where U.Element == Float {
        _decibels(amplitudes, zeroReference, amplitude: true)
    }
    /// Powers in decibels against `zeroReference`.
    public static func powerToDecibels<U: AccelerateBuffer>(_ powers: U, zeroReference: Float) -> [Float] where U.Element == Float {
        _decibels(powers, zeroReference, amplitude: false)
    }
    /// Each element the share `t` of the way from `vectorA` to `vectorB`.
    public static func linearInterpolate<T: AccelerateBuffer, U: AccelerateBuffer>(_ vectorA: T, _ vectorB: U, using interpolationConstant: Float) -> [Float] where T.Element == Float, U.Element == Float {
        let n = min(vectorA.count, vectorB.count)
        return vectorA.withUnsafeBufferPointer { a in
            vectorB.withUnsafeBufferPointer { b in _make(n) { _SignalDSP.interpolate(_base(a), 1, _base(b), 1, interpolationConstant, $0, 1, n) } }
        }
    }
    /// Each element below `lowerBound` replaced as `rule` says.
    public static func threshold<U: AccelerateBuffer>(_ vector: U, to lowerBound: Float, with rule: ThresholdRule<Float>) -> [Float] where U.Element == Float {
        _threshold(vector, lowerBound, rule)
    }
    /// `outputConstant` for each element at least `limit`, its negative for the rest.
    public static func limit<U: AccelerateBuffer>(_ vector: U, limit: Float, withOutputConstant outputConstant: Float) -> [Float] where U.Element == Float {
        _threshold(vector, limit, .signedConstant(outputConstant))
    }
    /// The elements as Doubles.
    public static func floatToDouble<U: AccelerateBuffer>(_ source: U) -> [Double] where U.Element == Float {
        source.withUnsafeBufferPointer { a in _make(a.count) { out in for i in 0..<a.count { out[i] = Double(a[i]) } } }
    }
    /// The elements as Floats.
    public static func doubleToFloat<U: AccelerateBuffer>(_ source: U) -> [Float] where U.Element == Double {
        source.withUnsafeBufferPointer { a in _make(a.count) { out in for i in 0..<a.count { out[i] = Float(a[i]) } } }
    }
    /// The integer elements as Floats.
    public static func integerToFloatingPoint<T: AccelerateBuffer, I: BinaryInteger>(_ vector: T, floatingPointType: Float.Type) -> [Float] where T.Element == I {
        vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.float(_base(a), 1, $0, 1, a.count) } }
    }
    /// The integer elements as Doubles.
    public static func integerToFloatingPoint<T: AccelerateBuffer, I: BinaryInteger>(_ vector: T, floatingPointType: Double.Type) -> [Double] where T.Element == I {
        vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.float(_base(a), 1, $0, 1, a.count) } }
    }
    /// The elements as integers, cut toward zero or rounded to the nearest.
    public static func floatingPointToInteger<T: AccelerateBuffer, I: FixedWidthInteger>(_ vector: T, integerType: I.Type, rounding: RoundingMode) -> [I] where T.Element == Float {
        vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.fix(_base(a), 1, $0, 1, a.count, rounded: rounding == .towardNearestInteger) } }
    }
    /// The elements as integers, cut toward zero or rounded to the nearest.
    public static func floatingPointToInteger<T: AccelerateBuffer, I: FixedWidthInteger>(_ vector: T, integerType: I.Type, rounding: RoundingMode) -> [I] where T.Element == Double {
        vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.fix(_base(a), 1, $0, 1, a.count, rounded: rounding == .towardNearestInteger) } }
    }

    // MARK: Double

    public static func convolve<T: AccelerateBuffer, U: AccelerateBuffer>(_ vector: T, withKernel kernel: U) -> [Double] where T.Element == Double, U.Element == Double {
        _filter(vector, kernel, backwards: true)
    }
    public static func correlate<T: AccelerateBuffer, U: AccelerateBuffer>(_ vector: T, withKernel kernel: U) -> [Double] where T.Element == Double, U.Element == Double {
        _filter(vector, kernel, backwards: false)
    }
    public static func amplitudeToDecibels<U: AccelerateBuffer>(_ amplitudes: U, zeroReference: Double) -> [Double] where U.Element == Double {
        _decibels(amplitudes, zeroReference, amplitude: true)
    }
    public static func powerToDecibels<U: AccelerateBuffer>(_ powers: U, zeroReference: Double) -> [Double] where U.Element == Double {
        _decibels(powers, zeroReference, amplitude: false)
    }
    public static func threshold<U: AccelerateBuffer>(_ vector: U, to lowerBound: Double, with rule: ThresholdRule<Double>) -> [Double] where U.Element == Double {
        _threshold(vector, lowerBound, rule)
    }
    public static func limit<U: AccelerateBuffer>(_ vector: U, limit: Double, withOutputConstant outputConstant: Double) -> [Double] where U.Element == Double {
        _threshold(vector, limit, .signedConstant(outputConstant))
    }

    // MARK: Shared

    @usableFromInline
    static func _filter<E: BinaryFloatingPoint, T: AccelerateBuffer, U: AccelerateBuffer>(_ vector: T, _ kernel: U, backwards: Bool) -> [E] where T.Element == E, U.Element == E {
        let n = max(vector.count - kernel.count, 0)
        return vector.withUnsafeBufferPointer { a in
            kernel.withUnsafeBufferPointer { f in
                let p = f.count
                let start = backwards && p > 0 ? _base(f) + (p - 1) : _base(f)
                return _make(n) { _SignalDSP.convolve(_base(a), 1, start, backwards ? -1 : 1, $0, 1, n, p) }
            }
        }
    }
    @usableFromInline
    static func _decibels<E: BinaryFloatingPoint, U: AccelerateBuffer>(_ vector: U, _ reference: E, amplitude: Bool) -> [E] where U.Element == E {
        vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.decibels(_base(a), 1, reference, $0, 1, a.count, amplitude: amplitude) } }
    }
    @usableFromInline
    static func _threshold<E: BinaryFloatingPoint, U: AccelerateBuffer>(_ vector: U, _ bound: E, _ rule: ThresholdRule<E>) -> [E] where U.Element == E {
        let kind: _SignalDSP.Threshold<E>
        switch rule {
        case .clampToThreshold: kind = .clamp
        case .zeroFill: kind = .zero
        case .signedConstant(let constant): kind = .signedConstant(constant)
        }
        return vector.withUnsafeBufferPointer { a in _make(a.count) { _SignalDSP.threshold(_base(a), 1, bound, kind, $0, 1, a.count) } }
    }
}
#endif
