// vDSP's Fourier transforms for wasm: FFT setups, the in-place complex and packed real FFTs
// (`vDSP_fft_zip`, `vDSP_fft_zrip`, `vDSP_fft_zrop`), the split-complex conversions, magnitudes
// and the Hann, Hamming and Blackman windows, with their D forms, and the Swift overlay's
// `vDSP.FFT`, `vDSP.window` and magnitudes. Radix 2 only: a setup asked for radix 3 or 5 is nil,
// as Apple's is for a length it can't do. The arithmetic is WebFoundationFormats'
// `_FourierDSP`, held to Apple's vDSP by the host tests.
#if os(WASI)
import WebFoundationFormats

/// A complex vector as two arrays: the real parts and the imaginary parts.
public struct DSPSplitComplex {
    public var realp: UnsafeMutablePointer<Float>
    public var imagp: UnsafeMutablePointer<Float>
    public init(realp: UnsafeMutablePointer<Float>, imagp: UnsafeMutablePointer<Float>) {
        self.realp = realp
        self.imagp = imagp
    }
}

public struct DSPDoubleSplitComplex {
    public var realp: UnsafeMutablePointer<Double>
    public var imagp: UnsafeMutablePointer<Double>
    public init(realp: UnsafeMutablePointer<Double>, imagp: UnsafeMutablePointer<Double>) {
        self.realp = realp
        self.imagp = imagp
    }
}

/// One complex number, real part first, as interleaved vectors hold them.
public struct DSPComplex {
    public var real: Float
    public var imag: Float
    public init() { real = 0; imag = 0 }
    public init(real: Float, imag: Float) {
        self.real = real
        self.imag = imag
    }
}

public struct DSPDoubleComplex {
    public var real: Double
    public var imag: Double
    public init() { real = 0; imag = 0 }
    public init(real: Double, imag: Double) {
        self.real = real
        self.imag = imag
    }
}

public typealias FFTDirection = Int32
public typealias FFTRadix = Int32
public let kFFTDirection_Forward: FFTDirection = 1
public let kFFTDirection_Inverse: FFTDirection = -1
public let FFT_FORWARD: FFTDirection = 1
public let FFT_INVERSE: FFTDirection = -1
public let kFFTRadix2: FFTRadix = 0
public let kFFTRadix3: FFTRadix = 1
public let kFFTRadix5: FFTRadix = 2
public let FFT_RADIX2: FFTRadix = 0
public let FFT_RADIX3: FFTRadix = 1
public let FFT_RADIX5: FFTRadix = 2

/// The window flags: normalised or not, and the whole window or its first half.
public let vDSP_HANN_DENORM: Int32 = 0
public let vDSP_HALF_WINDOW: Int32 = 1
public let vDSP_HANN_NORM: Int32 = 2

/// A setup for transforms up to `1 << log2n` elements.
public typealias FFTSetup = OpaquePointer
public typealias FFTSetupD = OpaquePointer

/// What a setup holds: the largest length it was made for.
final class _FFTSetupBox {
    let log2n: Int
    init(log2n: Int) { self.log2n = log2n }
}

func _makeSetup(_ log2n: vDSP_Length, _ radix: FFTRadix) -> OpaquePointer? {
    guard radix == kFFTRadix2, log2n < 30 else { return nil }
    return OpaquePointer(Unmanaged.passRetained(_FFTSetupBox(log2n: Int(log2n))).toOpaque())
}

func _releaseSetup(_ setup: OpaquePointer?) {
    guard let setup else { return }
    Unmanaged<_FFTSetupBox>.fromOpaque(UnsafeRawPointer(setup)).release()
}

func _fits(_ setup: OpaquePointer, _ log2n: vDSP_Length) -> Bool {
    Int(log2n) <= Unmanaged<_FFTSetupBox>.fromOpaque(UnsafeRawPointer(setup)).takeUnretainedValue().log2n
}

public func vDSP_create_fftsetup(_ __Log2n: vDSP_Length, _ __Radix: FFTRadix) -> FFTSetup? { _makeSetup(__Log2n, __Radix) }
public func vDSP_create_fftsetupD(_ __Log2n: vDSP_Length, _ __Radix: FFTRadix) -> FFTSetupD? { _makeSetup(__Log2n, __Radix) }
public func vDSP_destroy_fftsetup(_ __setup: FFTSetup?) { _releaseSetup(__setup) }
public func vDSP_destroy_fftsetupD(_ __setup: FFTSetupD?) { _releaseSetup(__setup) }

/// The complex FFT of `1 << log2n` elements in place.
public func vDSP_fft_zip(_ __Setup: FFTSetup, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __Log2N: vDSP_Length, _ __Direction: FFTDirection) {
    guard _fits(__Setup, __Log2N) else { return }
    _FourierDSP.zip(__C.pointee.realp, __C.pointee.imagp, __IC, Int(__Log2N), forward: __Direction == kFFTDirection_Forward)
}

public func vDSP_fft_zipD(_ __Setup: FFTSetupD, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __Log2N: vDSP_Length, _ __Direction: FFTDirection) {
    guard _fits(__Setup, __Log2N) else { return }
    _FourierDSP.zip(__C.pointee.realp, __C.pointee.imagp, __IC, Int(__Log2N), forward: __Direction == kFFTDirection_Forward)
}

/// The packed real FFT of `1 << log2n` values in place (forward: twice the DFT's first half).
public func vDSP_fft_zrip(_ __Setup: FFTSetup, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __Log2N: vDSP_Length, _ __Direction: FFTDirection) {
    guard _fits(__Setup, __Log2N) else { return }
    _FourierDSP.realPacked(__C.pointee.realp, __C.pointee.imagp, __IC, Int(__Log2N), forward: __Direction == kFFTDirection_Forward)
}

public func vDSP_fft_zripD(_ __Setup: FFTSetupD, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __Log2N: vDSP_Length, _ __Direction: FFTDirection) {
    guard _fits(__Setup, __Log2N) else { return }
    _FourierDSP.realPacked(__C.pointee.realp, __C.pointee.imagp, __IC, Int(__Log2N), forward: __Direction == kFFTDirection_Forward)
}

/// The packed real FFT out of place: `A`'s values transformed into `C`.
public func vDSP_fft_zrop(_ __Setup: FFTSetup, _ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPSplitComplex>,
                          _ __IC: vDSP_Stride, _ __Log2N: vDSP_Length, _ __Direction: FFTDirection) {
    guard _fits(__Setup, __Log2N), __Log2N >= 1 else { return }
    let half = 1 << (Int(__Log2N) - 1)
    for i in 0..<half {
        __C.pointee.realp[i * __IC] = __A.pointee.realp[i * __IA]
        __C.pointee.imagp[i * __IC] = __A.pointee.imagp[i * __IA]
    }
    _FourierDSP.realPacked(__C.pointee.realp, __C.pointee.imagp, __IC, Int(__Log2N), forward: __Direction == kFFTDirection_Forward)
}

/// Interleaved complex numbers (`IC` is the stride in complex elements, 2 for a packed real
/// vector seen as complex) into split form.
public func vDSP_ctoz(_ __C: UnsafePointer<DSPComplex>, _ __IC: vDSP_Stride, _ __Z: UnsafePointer<DSPSplitComplex>, _ __IZ: vDSP_Stride, _ __N: vDSP_Length) {
    // vDSP's stride for the interleaved side counts Floats in twos: 2 is one complex element.
    let step = __IC / 2
    for i in 0..<Int(__N) {
        __Z.pointee.realp[i * __IZ] = __C[i * step].real
        __Z.pointee.imagp[i * __IZ] = __C[i * step].imag
    }
}

public func vDSP_ctozD(_ __C: UnsafePointer<DSPDoubleComplex>, _ __IC: vDSP_Stride, _ __Z: UnsafePointer<DSPDoubleSplitComplex>, _ __IZ: vDSP_Stride, _ __N: vDSP_Length) {
    let step = __IC / 2
    for i in 0..<Int(__N) {
        __Z.pointee.realp[i * __IZ] = __C[i * step].real
        __Z.pointee.imagp[i * __IZ] = __C[i * step].imag
    }
}

public func vDSP_ztoc(_ __Z: UnsafePointer<DSPSplitComplex>, _ __IZ: vDSP_Stride, _ __C: UnsafeMutablePointer<DSPComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let step = __IC / 2
    for i in 0..<Int(__N) {
        __C[i * step] = DSPComplex(real: __Z.pointee.realp[i * __IZ], imag: __Z.pointee.imagp[i * __IZ])
    }
}

public func vDSP_ztocD(_ __Z: UnsafePointer<DSPDoubleSplitComplex>, _ __IZ: vDSP_Stride, _ __C: UnsafeMutablePointer<DSPDoubleComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let step = __IC / 2
    for i in 0..<Int(__N) {
        __C[i * step] = DSPDoubleComplex(real: __Z.pointee.realp[i * __IZ], imag: __Z.pointee.imagp[i * __IZ])
    }
}

/// `C = re² + im²`, element by element.
public func vDSP_zvmags(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _FourierDSP.magnitudes(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N), squared: true)
}

public func vDSP_zvmagsD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _FourierDSP.magnitudes(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N), squared: true)
}

/// `C = √(re² + im²)`, element by element.
public func vDSP_zvabs(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _FourierDSP.magnitudes(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N), squared: false)
}

public func vDSP_zvabsD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _FourierDSP.magnitudes(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N), squared: false)
}

func _windowFlags(_ flag: Int32, normalizable: Bool) -> (normalized: Bool, half: Bool) {
    (normalizable && flag & vDSP_HANN_NORM != 0, flag & vDSP_HALF_WINDOW != 0)
}

public func vDSP_hann_window(_ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length, _ __Flag: Int32) {
    let f = _windowFlags(__Flag, normalizable: true)
    _FourierDSP.window(.hann(normalized: f.normalized), __C, Int(__N), half: f.half)
}

public func vDSP_hann_windowD(_ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length, _ __Flag: Int32) {
    let f = _windowFlags(__Flag, normalizable: true)
    _FourierDSP.window(.hann(normalized: f.normalized), __C, Int(__N), half: f.half)
}

public func vDSP_hamm_window(_ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length, _ __Flag: Int32) {
    _FourierDSP.window(.hamming, __C, Int(__N), half: _windowFlags(__Flag, normalizable: false).half)
}

public func vDSP_hamm_windowD(_ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length, _ __Flag: Int32) {
    _FourierDSP.window(.hamming, __C, Int(__N), half: _windowFlags(__Flag, normalizable: false).half)
}

public func vDSP_blkman_window(_ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length, _ __Flag: Int32) {
    _FourierDSP.window(.blackman, __C, Int(__N), half: _windowFlags(__Flag, normalizable: false).half)
}

public func vDSP_blkman_windowD(_ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length, _ __Flag: Int32) {
    _FourierDSP.window(.blackman, __C, Int(__N), half: _windowFlags(__Flag, normalizable: false).half)
}

// MARK: The Swift overlay

/// A split-complex type a `vDSP.FFT` transforms: `DSPSplitComplex` or `DSPDoubleSplitComplex`.
public protocol vDSP_FourierTransformable {
    static func _realTransform(_ setup: OpaquePointer, _ input: Self, _ output: Self, _ log2n: vDSP_Length, _ direction: FFTDirection)
}

extension DSPSplitComplex: vDSP_FourierTransformable {
    public static func _realTransform(_ setup: OpaquePointer, _ input: DSPSplitComplex, _ output: DSPSplitComplex, _ log2n: vDSP_Length, _ direction: FFTDirection) {
        var a = input, c = output
        vDSP_fft_zrop(setup, &a, 1, &c, 1, log2n, direction)
    }
}

extension DSPDoubleSplitComplex: vDSP_FourierTransformable {
    public static func _realTransform(_ setup: OpaquePointer, _ input: DSPDoubleSplitComplex, _ output: DSPDoubleSplitComplex, _ log2n: vDSP_Length, _ direction: FFTDirection) {
        guard _fits(setup, log2n), log2n >= 1 else { return }
        let half = 1 << (Int(log2n) - 1)
        for i in 0..<half {
            output.realp[i] = input.realp[i]
            output.imagp[i] = input.imagp[i]
        }
        _FourierDSP.realPacked(output.realp, output.imagp, 1, Int(log2n), forward: direction == kFFTDirection_Forward)
    }
}

extension vDSP {
    public enum FFTRadix {
        case radix2, radix3, radix5
        var value: Int32 {
            switch self {
            case .radix2: kFFTRadix2
            case .radix3: kFFTRadix3
            case .radix5: kFFTRadix5
            }
        }
    }

    public enum FFTDirection {
        case forward, inverse
        var value: Int32 { self == .forward ? kFFTDirection_Forward : kFFTDirection_Inverse }
    }

    /// A packed real FFT of `1 << log2n` values, out of place (`vDSP_fft_zrop`).
    public final class FFT<T: vDSP_FourierTransformable> {
        let setup: OpaquePointer
        let log2n: vDSP_Length

        public init?(log2n: vDSP_Length, radix: FFTRadix, ofType: T.Type) {
            guard let setup = _makeSetup(log2n, radix.value) else { return nil }
            self.setup = setup
            self.log2n = log2n
        }

        deinit { _releaseSetup(setup) }

        public func forward(input: T, output: inout T) { transform(input: input, output: &output, direction: .forward) }
        public func inverse(input: T, output: inout T) { transform(input: input, output: &output, direction: .inverse) }
        public func transform(input: T, output: inout T, direction: FFTDirection) {
            T._realTransform(setup, input, output, log2n, direction.value)
        }
    }

    public enum WindowSequence {
        case hanningNormalized, hanningDenormalized, hamming, blackman
    }

    /// The window's `count` values (the first half, rounded up, when `isHalfWindow`; the rest
    /// zero), as `vDSP_hann_window` and its kin make them.
    public static func window<T: BinaryFloatingPoint>(ofType: T.Type, usingSequence sequence: WindowSequence, count: Int, isHalfWindow: Bool) -> [T] {
        var values = [T](repeating: 0, count: max(count, 0))
        let kind: _FourierDSP.Window
        switch sequence {
        case .hanningNormalized: kind = .hann(normalized: true)
        case .hanningDenormalized: kind = .hann(normalized: false)
        case .hamming: kind = .hamming
        case .blackman: kind = .blackman
        }
        values.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress { _FourierDSP.window(kind, base, count, half: isHalfWindow) }
        }
        return values
    }

    /// The squared magnitudes of a split-complex vector's elements into `result`.
    public static func squareMagnitudes<V: AccelerateMutableBuffer>(_ splitComplex: DSPSplitComplex, result: inout V) where V.Element == Float {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _FourierDSP.magnitudes(splitComplex.realp, splitComplex.imagp, 1, base, 1, n, squared: true) }
        }
    }

    public static func squareMagnitudes<V: AccelerateMutableBuffer>(_ splitComplex: DSPDoubleSplitComplex, result: inout V) where V.Element == Double {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _FourierDSP.magnitudes(splitComplex.realp, splitComplex.imagp, 1, base, 1, n, squared: true) }
        }
    }

    /// The magnitudes of a split-complex vector's elements into `result`.
    public static func absolute<V: AccelerateMutableBuffer>(_ vector: DSPSplitComplex, result: inout V) where V.Element == Float {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _FourierDSP.magnitudes(vector.realp, vector.imagp, 1, base, 1, n, squared: false) }
        }
    }

    public static func absolute<V: AccelerateMutableBuffer>(_ vector: DSPDoubleSplitComplex, result: inout V) where V.Element == Double {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _FourierDSP.magnitudes(vector.realp, vector.imagp, 1, base, 1, n, squared: false) }
        }
    }

    /// Interleaved complex numbers into split form, as `vDSP_ctoz` with unit strides.
    public static func convert(interleavedComplexVector: [DSPComplex], toSplitComplexVector splitComplexVector: inout DSPSplitComplex) {
        for (i, c) in interleavedComplexVector.enumerated() {
            splitComplexVector.realp[i] = c.real
            splitComplexVector.imagp[i] = c.imag
        }
    }

    public static func convert(splitComplexVector: DSPSplitComplex, toInterleavedComplexVector interleavedComplexVector: inout [DSPComplex]) {
        for i in interleavedComplexVector.indices {
            interleavedComplexVector[i] = DSPComplex(real: splitComplexVector.realp[i], imag: splitComplexVector.imagp[i])
        }
    }
}
#endif
