// vDSP's complex vectors, biquad filters and discrete Fourier transforms for wasm: the
// split-complex sums, products, quotients, conjugates, negations, copies, fills, phases, dot
// products and multiply-and-add forms (`vDSP_zvadd` to `vDSP_zidotpr`), their forms with a real
// vector (`vDSP_zrvmul` and kin), biquad cascades (`vDSP_biquad` and its setups) and DFT setups
// of lengths f × 2ⁿ (`vDSP_DFT_zop_CreateSetup`, `vDSP_DFT_zrop_CreateSetup`, `vDSP_DFT_Execute`),
// with their D forms; and the Swift overlay's complex `add`, `subtract`, `multiply`, `divide`,
// `conjugate` and `phase`, `vDSP.Biquad` and `vDSP.DFT`. The arithmetic is
// WebFoundationFormats' `_ComplexDSP`, held to Apple's vDSP by the host tests.
#if os(WASI)
import WASILibc
import WebFoundationFormats

/// A split-complex vector of either element type, for the shared bodies below.
public protocol _SplitComplexVector {
    associatedtype Scalar: BinaryFloatingPoint
    var realp: UnsafeMutablePointer<Scalar> { get }
    var imagp: UnsafeMutablePointer<Scalar> { get }
}
extension DSPSplitComplex: _SplitComplexVector {}
extension DSPDoubleSplitComplex: _SplitComplexVector {}

func _zz<S: _SplitComplexVector>(_ a: UnsafePointer<S>, _ ia: vDSP_Stride, _ b: UnsafePointer<S>, _ ib: vDSP_Stride,
                                 _ c: UnsafePointer<S>, _ ic: vDSP_Stride, _ n: vDSP_Length,
                                 _ f: ((Double, Double), (Double, Double)) -> (Double, Double)) {
    let x = a.pointee, y = b.pointee, z = c.pointee
    _ComplexDSP.zip(x.realp, x.imagp, ia, y.realp, y.imagp, ib, z.realp, z.imagp, ic, Int(n), f)
}

func _z<S: _SplitComplexVector>(_ a: UnsafePointer<S>, _ ia: vDSP_Stride, _ c: UnsafePointer<S>, _ ic: vDSP_Stride, _ n: vDSP_Length,
                                _ f: ((Double, Double)) -> (Double, Double)) {
    let x = a.pointee, z = c.pointee
    _ComplexDSP.map(x.realp, x.imagp, ia, z.realp, z.imagp, ic, Int(n), f)
}

func _zr<S: _SplitComplexVector>(_ a: UnsafePointer<S>, _ ia: vDSP_Stride, _ b: UnsafePointer<S.Scalar>, _ ib: vDSP_Stride,
                                 _ c: UnsafePointer<S>, _ ic: vDSP_Stride, _ n: vDSP_Length,
                                 _ f: ((Double, Double), Double) -> (Double, Double)) {
    let x = a.pointee, z = c.pointee
    _ComplexDSP.zipReal(x.realp, x.imagp, ia, b, ib, z.realp, z.imagp, ic, Int(n), f)
}

func _scalar<S: _SplitComplexVector>(_ b: UnsafePointer<S>) -> (Double, Double) {
    (Double(b.pointee.realp[0]), Double(b.pointee.imagp[0]))
}

// MARK: Complex vector arithmetic

/// `C = A + B`.
public func vDSP_zvadd(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.add)
}
public func vDSP_zvaddD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.add)
}

/// `C = A − B`.
public func vDSP_zvsub(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.subtract)
}
public func vDSP_zvsubD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.subtract)
}

/// `C = A × B`, or `conj(A) × B` when `Conjugate` is −1.
public func vDSP_zvmul(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __Conjugate: Int32) {
    let conjugate = __Conjugate == -1
    _zz(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in _ComplexDSP.multiply(conjugate ? _ComplexDSP.conjugate(a) : a, b) }
}
public func vDSP_zvmulD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length, _ __Conjugate: Int32) {
    let conjugate = __Conjugate == -1
    _zz(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in _ComplexDSP.multiply(conjugate ? _ComplexDSP.conjugate(a) : a, b) }
}

/// `C = conj(A) × B`.
public func vDSP_zvcmul(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in _ComplexDSP.multiply(_ComplexDSP.conjugate(a), b) }
}
public func vDSP_zvcmulD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in _ComplexDSP.multiply(_ComplexDSP.conjugate(a), b) }
}

/// `C = A / B`, the divisor first.
public func vDSP_zvdiv(_ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.divide)
}
public func vDSP_zvdivD(_ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zz(__A, __IA, __B, __IB, __C, __IC, __N, _ComplexDSP.divide)
}

public func vDSP_zvconj(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N, _ComplexDSP.conjugate)
}
public func vDSP_zvconjD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N, _ComplexDSP.conjugate)
}
public func vDSP_zvneg(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N) { (-$0.0, -$0.1) }
}
public func vDSP_zvnegD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N) { (-$0.0, -$0.1) }
}
public func vDSP_zvmov(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N) { $0 }
}
public func vDSP_zvmovD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _z(__A, __IA, __C, __IC, __N) { $0 }
}

/// Every element of `C` set to the one complex value at `A`.
public func vDSP_zvfill(_ __A: UnsafePointer<DSPSplitComplex>, _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let value = _scalar(__A)
    _z(__C, __IC, __C, __IC, __N) { _ in value }
}
public func vDSP_zvfillD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let value = _scalar(__A)
    _z(__C, __IC, __C, __IC, __N) { _ in value }
}

/// `C = A × b`, with `b` the one complex value at `B`.
public func vDSP_zvzsml(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let b = _scalar(__B)
    _z(__A, __IA, __C, __IC, __N) { _ComplexDSP.multiply($0, b) }
}
public func vDSP_zvzsmlD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let b = _scalar(__B)
    _z(__A, __IA, __C, __IC, __N) { _ComplexDSP.multiply($0, b) }
}

/// `D = A × B + C`.
public func vDSP_zvma(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                      _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee, c = __C.pointee, d = __D.pointee
    _ComplexDSP.multiplyAdd(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, c.realp, c.imagp, __IC, d.realp, d.imagp, __ID, Int(__N), conjugateA: false)
}
public func vDSP_zvmaD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPDoubleSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee, c = __C.pointee, d = __D.pointee
    _ComplexDSP.multiplyAdd(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, c.realp, c.imagp, __IC, d.realp, d.imagp, __ID, Int(__N), conjugateA: false)
}

/// `D = conj(A) × B + C`.
public func vDSP_zvcma(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee, c = __C.pointee, d = __D.pointee
    _ComplexDSP.multiplyAdd(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, c.realp, c.imagp, __IC, d.realp, d.imagp, __ID, Int(__N), conjugateA: true)
}
public func vDSP_zvcmaD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPDoubleSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee, c = __C.pointee, d = __D.pointee
    _ComplexDSP.multiplyAdd(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, c.realp, c.imagp, __IC, d.realp, d.imagp, __ID, Int(__N), conjugateA: true)
}

/// `D = A × b + C`, with `b` the one complex value at `B`.
public func vDSP_zvsma(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>,
                       _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = _scalar(__B)
    _zz(__A, __IA, __C, __IC, __D, __ID, __N) { a, c in _ComplexDSP.add(_ComplexDSP.multiply(a, b), c) }
}
public func vDSP_zvsmaD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>,
                        _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __D: UnsafePointer<DSPDoubleSplitComplex>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let b = _scalar(__B)
    _zz(__A, __IA, __C, __IC, __D, __ID, __N) { a, c in _ComplexDSP.add(_ComplexDSP.multiply(a, b), c) }
}

/// `C = Σ A × B`, one complex value.
public func vDSP_zdotpr(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee
    let sum = _ComplexDSP.dot(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, Int(__N), conjugateA: false)
    __C.pointee.realp[0] = sum.0
    __C.pointee.imagp[0] = sum.1
}
public func vDSP_zdotprD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee
    let sum = _ComplexDSP.dot(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, Int(__N), conjugateA: false)
    __C.pointee.realp[0] = sum.0
    __C.pointee.imagp[0] = sum.1
}

/// `C = Σ conj(A) × B`, the inner product.
public func vDSP_zidotpr(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPSplitComplex>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPSplitComplex>, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee
    let sum = _ComplexDSP.dot(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, Int(__N), conjugateA: true)
    __C.pointee.realp[0] = sum.0
    __C.pointee.imagp[0] = sum.1
}
public func vDSP_zidotprD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<DSPDoubleSplitComplex>, _ __IB: vDSP_Stride,
                          _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __N: vDSP_Length) {
    let a = __A.pointee, b = __B.pointee
    let sum = _ComplexDSP.dot(a.realp, a.imagp, __IA, b.realp, b.imagp, __IB, Int(__N), conjugateA: true)
    __C.pointee.realp[0] = sum.0
    __C.pointee.imagp[0] = sum.1
}

/// Each element's phase, `atan2(imag, real)`.
public func vDSP_zvphas(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _ComplexDSP.phase(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N)) { WASILibc.atan2($0, $1) }
}
public func vDSP_zvphasD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _ComplexDSP.phase(__A.pointee.realp, __A.pointee.imagp, __IA, __C, __IC, Int(__N)) { WASILibc.atan2($0, $1) }
}

// MARK: Complex with real vectors

/// `C = A × B`, `B` real.
public func vDSP_zrvmul(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 * b, a.1 * b) }
}
public func vDSP_zrvmulD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 * b, a.1 * b) }
}

/// `C = A / B`, `B` real.
public func vDSP_zrvdiv(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 / b, a.1 / b) }
}
public func vDSP_zrvdivD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 / b, a.1 / b) }
}

/// `C = A + B`, `B` real.
public func vDSP_zrvadd(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 + b, a.1) }
}
public func vDSP_zrvaddD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 + b, a.1) }
}

/// `C = A − B`, `B` real.
public func vDSP_zrvsub(_ __A: UnsafePointer<DSPSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride,
                        _ __C: UnsafePointer<DSPSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 - b, a.1) }
}
public func vDSP_zrvsubD(_ __A: UnsafePointer<DSPDoubleSplitComplex>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride,
                         _ __C: UnsafePointer<DSPDoubleSplitComplex>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _zr(__A, __IA, __B, __IB, __C, __IC, __N) { a, b in (a.0 - b, a.1) }
}

// MARK: Biquad filters

/// A cascade's coefficients: five for each section (b0, b1, b2, a1, a2).
public typealias vDSP_biquad_Setup = OpaquePointer
public typealias vDSP_biquad_SetupD = OpaquePointer

final class _BiquadSetupBox {
    let coefficients: [Double]
    let sections: Int
    init(coefficients: [Double], sections: Int) {
        self.coefficients = coefficients
        self.sections = sections
    }
}

func _makeBiquadSetup(_ coefficients: UnsafePointer<Double>, _ sections: vDSP_Length) -> OpaquePointer? {
    guard sections > 0 else { return nil }
    let count = 5 * Int(sections)
    let values = (0..<count).map { coefficients[$0] }
    return OpaquePointer(Unmanaged.passRetained(_BiquadSetupBox(coefficients: values, sections: Int(sections))).toOpaque())
}

func _biquadSetup(_ setup: OpaquePointer) -> _BiquadSetupBox {
    Unmanaged<_BiquadSetupBox>.fromOpaque(UnsafeRawPointer(setup)).takeUnretainedValue()
}

public func vDSP_biquad_CreateSetup(_ __Coefficients: UnsafePointer<Double>, _ __M: vDSP_Length) -> vDSP_biquad_Setup? {
    _makeBiquadSetup(__Coefficients, __M)
}
public func vDSP_biquad_CreateSetupD(_ __Coefficients: UnsafePointer<Double>, _ __M: vDSP_Length) -> vDSP_biquad_SetupD? {
    _makeBiquadSetup(__Coefficients, __M)
}
public func vDSP_biquad_DestroySetup(_ __setup: vDSP_biquad_Setup) {
    Unmanaged<_BiquadSetupBox>.fromOpaque(UnsafeRawPointer(__setup)).release()
}
public func vDSP_biquad_DestroySetupD(_ __setup: vDSP_biquad_SetupD) {
    Unmanaged<_BiquadSetupBox>.fromOpaque(UnsafeRawPointer(__setup)).release()
}

/// `X` through the setup's sections into `Y`, `Delay` (2M + 2 values) carrying the state.
public func vDSP_biquad(_ __Setup: vDSP_biquad_Setup, _ __Delay: UnsafeMutablePointer<Float>, _ __X: UnsafePointer<Float>, _ __IX: vDSP_Stride,
                        _ __Y: UnsafeMutablePointer<Float>, _ __IY: vDSP_Stride, _ __N: vDSP_Length) {
    let box = _biquadSetup(__Setup)
    _ComplexDSP.biquad(box.coefficients, box.sections, __Delay, __X, __IX, __Y, __IY, Int(__N))
}
public func vDSP_biquadD(_ __Setup: vDSP_biquad_SetupD, _ __Delay: UnsafeMutablePointer<Double>, _ __X: UnsafePointer<Double>, _ __IX: vDSP_Stride,
                         _ __Y: UnsafeMutablePointer<Double>, _ __IY: vDSP_Stride, _ __N: vDSP_Length) {
    let box = _biquadSetup(__Setup)
    _ComplexDSP.biquad(box.coefficients, box.sections, __Delay, __X, __IX, __Y, __IY, Int(__N))
}

// MARK: Discrete Fourier transforms

public typealias vDSP_DFT_Setup = OpaquePointer
public typealias vDSP_DFT_SetupD = OpaquePointer

public enum vDSP_DFT_Direction: Int32 {
    case FORWARD = 1
    case INVERSE = -1
}

final class _DFTSetupBox {
    let count: Int
    let real: Bool
    let forward: Bool
    init(count: Int, real: Bool, forward: Bool) {
        self.count = count
        self.real = real
        self.forward = forward
    }
}

func _makeDFTSetup(_ length: vDSP_Length, _ direction: vDSP_DFT_Direction, real: Bool) -> OpaquePointer? {
    guard _ComplexDSP.dftSupports(Int(length), real: real) else { return nil }
    let box = _DFTSetupBox(count: Int(length), real: real, forward: direction == .FORWARD)
    return OpaquePointer(Unmanaged.passRetained(box).toOpaque())
}

func _dftSetup(_ setup: OpaquePointer) -> _DFTSetupBox {
    Unmanaged<_DFTSetupBox>.fromOpaque(UnsafeRawPointer(setup)).takeUnretainedValue()
}

/// A complex DFT of `Length` elements (f × 2ⁿ, f one of 1, 3, 5, 15, 2ⁿ at least 8), or nil.
public func vDSP_DFT_zop_CreateSetup(_ __Previous: vDSP_DFT_Setup?, _ __Length: vDSP_Length, _ __Direction: vDSP_DFT_Direction) -> vDSP_DFT_Setup? {
    _makeDFTSetup(__Length, __Direction, real: false)
}
public func vDSP_DFT_zop_CreateSetupD(_ __Previous: vDSP_DFT_SetupD?, _ __Length: vDSP_Length, _ __Direction: vDSP_DFT_Direction) -> vDSP_DFT_SetupD? {
    _makeDFTSetup(__Length, __Direction, real: false)
}
/// A real DFT of `Length` values (f × 2ⁿ, 2ⁿ at least 16), packed as `vDSP_fft_zrop`, or nil.
public func vDSP_DFT_zrop_CreateSetup(_ __Previous: vDSP_DFT_Setup?, _ __Length: vDSP_Length, _ __Direction: vDSP_DFT_Direction) -> vDSP_DFT_Setup? {
    _makeDFTSetup(__Length, __Direction, real: true)
}
public func vDSP_DFT_zrop_CreateSetupD(_ __Previous: vDSP_DFT_SetupD?, _ __Length: vDSP_Length, _ __Direction: vDSP_DFT_Direction) -> vDSP_DFT_SetupD? {
    _makeDFTSetup(__Length, __Direction, real: true)
}
public func vDSP_DFT_DestroySetup(_ __Setup: vDSP_DFT_Setup?) {
    guard let setup = __Setup else { return }
    Unmanaged<_DFTSetupBox>.fromOpaque(UnsafeRawPointer(setup)).release()
}
public func vDSP_DFT_DestroySetupD(_ __Setup: vDSP_DFT_SetupD?) {
    guard let setup = __Setup else { return }
    Unmanaged<_DFTSetupBox>.fromOpaque(UnsafeRawPointer(setup)).release()
}

func _executeDFT<T: BinaryFloatingPoint>(_ setup: OpaquePointer, _ ir: UnsafePointer<T>, _ ii: UnsafePointer<T>,
                                          _ or: UnsafeMutablePointer<T>, _ oi: UnsafeMutablePointer<T>) {
    let box = _dftSetup(setup)
    if box.real {
        _ComplexDSP.dftReal(ir, ii, or, oi, box.count, forward: box.forward)
    } else {
        _ComplexDSP.dftComplex(ir, ii, or, oi, box.count, forward: box.forward)
    }
}

public func vDSP_DFT_Execute(_ __Setup: OpaquePointer, _ __Ir: UnsafePointer<Float>, _ __Ii: UnsafePointer<Float>,
                             _ __Or: UnsafeMutablePointer<Float>, _ __Oi: UnsafeMutablePointer<Float>) {
    _executeDFT(__Setup, __Ir, __Ii, __Or, __Oi)
}
public func vDSP_DFT_ExecuteD(_ __Setup: OpaquePointer, _ __Ir: UnsafePointer<Double>, _ __Ii: UnsafePointer<Double>,
                              _ __Or: UnsafeMutablePointer<Double>, _ __Oi: UnsafeMutablePointer<Double>) {
    _executeDFT(__Setup, __Ir, __Ii, __Or, __Oi)
}

// MARK: The Swift overlay

public protocol vDSP_FloatingPointBiquadFilterable: BinaryFloatingPoint {}
extension Float: vDSP_FloatingPointBiquadFilterable {}
extension Double: vDSP_FloatingPointBiquadFilterable {}

public protocol vDSP_FloatingPointDiscreteFourierTransformable: BinaryFloatingPoint {}
extension Float: vDSP_FloatingPointDiscreteFourierTransformable {}
extension Double: vDSP_FloatingPointDiscreteFourierTransformable {}

extension vDSP {
    /// `a + b` over `count` elements.
    public static func add(_ splitComplexA: DSPSplitComplex, to splitComplexB: DSPSplitComplex, count: Int, result: inout DSPSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.add)
    }
    public static func add(_ splitComplexA: DSPDoubleSplitComplex, to splitComplexB: DSPDoubleSplitComplex, count: Int, result: inout DSPDoubleSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.add)
    }

    /// `a − b` over `count` elements.
    public static func subtract(_ splitComplexB: DSPSplitComplex, from splitComplexA: DSPSplitComplex, count: Int, result: inout DSPSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.subtract)
    }
    public static func subtract(_ splitComplexB: DSPDoubleSplitComplex, from splitComplexA: DSPDoubleSplitComplex, count: Int, result: inout DSPDoubleSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.subtract)
    }

    /// `a × b`, or `conj(a) × b` with `useConjugate`, over `count` elements.
    public static func multiply(_ splitComplexA: DSPSplitComplex, by splitComplexB: DSPSplitComplex, count: Int, useConjugate: Bool, result: inout DSPSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count) { a, b in _ComplexDSP.multiply(useConjugate ? _ComplexDSP.conjugate(a) : a, b) }
    }
    public static func multiply(_ splitComplexA: DSPDoubleSplitComplex, by splitComplexB: DSPDoubleSplitComplex, count: Int, useConjugate: Bool, result: inout DSPDoubleSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count) { a, b in _ComplexDSP.multiply(useConjugate ? _ComplexDSP.conjugate(a) : a, b) }
    }

    /// `a / b` over `count` elements.
    public static func divide(_ splitComplexA: DSPSplitComplex, by splitComplexB: DSPSplitComplex, count: Int, result: inout DSPSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.divide)
    }
    public static func divide(_ splitComplexA: DSPDoubleSplitComplex, by splitComplexB: DSPDoubleSplitComplex, count: Int, result: inout DSPDoubleSplitComplex) {
        _ComplexDSP.zip(splitComplexA.realp, splitComplexA.imagp, 1, splitComplexB.realp, splitComplexB.imagp, 1,
                        result.realp, result.imagp, 1, count, _ComplexDSP.divide)
    }

    public static func conjugate(_ splitComplexVector: DSPSplitComplex, count: Int, result: inout DSPSplitComplex) {
        _ComplexDSP.map(splitComplexVector.realp, splitComplexVector.imagp, 1, result.realp, result.imagp, 1, count, _ComplexDSP.conjugate)
    }
    public static func conjugate(_ splitComplexVector: DSPDoubleSplitComplex, count: Int, result: inout DSPDoubleSplitComplex) {
        _ComplexDSP.map(splitComplexVector.realp, splitComplexVector.imagp, 1, result.realp, result.imagp, 1, count, _ComplexDSP.conjugate)
    }

    /// Each element's phase into `result`, as many as it holds.
    public static func phase<V: AccelerateMutableBuffer>(_ splitComplex: DSPSplitComplex, result: inout V) where V.Element == Float {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _ComplexDSP.phase(splitComplex.realp, splitComplex.imagp, 1, base, 1, n) { WASILibc.atan2($0, $1) } }
        }
    }
    public static func phase<V: AccelerateMutableBuffer>(_ splitComplex: DSPDoubleSplitComplex, result: inout V) where V.Element == Double {
        let n = result.count
        result.withUnsafeMutableBufferPointer { out in
            if let base = out.baseAddress { _ComplexDSP.phase(splitComplex.realp, splitComplex.imagp, 1, base, 1, n) { WASILibc.atan2($0, $1) } }
        }
    }

    /// A biquad cascade that keeps its state from one `apply` to the next. With more than one
    /// channel, the input is taken as the channels one after another, each `count / channelCount`
    /// long with its own `5 × sectionCount` coefficients and state.
    public struct Biquad<T: vDSP_FloatingPointBiquadFilterable> {
        let coefficients: [Double]
        let channels: Int
        let sections: Int
        var delays: [[T]]

        public init?(coefficients: [Double], channelCount: vDSP_Length, sectionCount: vDSP_Length, ofType: T.Type) {
            let channels = Int(channelCount), sections = Int(sectionCount)
            guard channels > 0, sections > 0, coefficients.count == 5 * sections * channels else { return nil }
            self.coefficients = coefficients
            self.channels = channels
            self.sections = sections
            delays = [[T]](repeating: [T](repeating: 0, count: 2 * sections + 2), count: channels)
        }

        public mutating func apply<U: AccelerateBuffer>(input: U) -> [T] where U.Element == T {
            var output = [T](repeating: 0, count: input.count)
            apply(input: input, output: &output)
            return output
        }

        public mutating func apply<U: AccelerateBuffer, V: AccelerateMutableBuffer>(input: U, output: inout V) where U.Element == T, V.Element == T {
            let n = min(input.count, output.count)
            let perChannel = n / channels
            let channels = self.channels, sections = self.sections, coefficients = self.coefficients
            var delays = self.delays
            input.withUnsafeBufferPointer { x in
                output.withUnsafeMutableBufferPointer { y in
                    guard let xs = x.baseAddress, let ys = y.baseAddress, perChannel > 0 else { return }
                    for c in 0..<channels {
                        let slice = Array(coefficients[(5 * sections * c)..<(5 * sections * (c + 1))])
                        delays[c].withUnsafeMutableBufferPointer { d in
                            _ComplexDSP.biquad(slice, sections, d.baseAddress!, xs + c * perChannel, 1, ys + c * perChannel, 1, perChannel)
                        }
                    }
                }
            }
            self.delays = delays
        }
    }

    public enum FourierTransformDirection {
        case forward, inverse
    }

    public enum DFTTransformType {
        case complexComplex, complexReal
    }

    /// A DFT of `count` elements: complex to complex, or real values packed as
    /// `vDSP_DFT_zrop` packs them.
    public class DFT<T: vDSP_FloatingPointDiscreteFourierTransformable> {
        let count: Int
        let forward: Bool
        let real: Bool

        public init?(previous: DFT<T>? = nil, count: Int, direction: FourierTransformDirection, transformType: DFTTransformType, ofType: T.Type) {
            let real = transformType == .complexReal
            guard _ComplexDSP.dftSupports(count, real: real) else { return nil }
            self.count = count
            self.forward = direction == .forward
            self.real = real
        }

        /// The number of elements each input and output holds: `count`, or half of it for a
        /// real transform.
        var elements: Int { real ? count / 2 : count }

        public func transform<U: AccelerateBuffer, V: AccelerateMutableBuffer>(inputReal: U, inputImaginary: U, outputReal: inout V, outputImaginary: inout V)
            where U.Element == T, V.Element == T {
            let n = elements
            guard inputReal.count >= n, inputImaginary.count >= n, outputReal.count >= n, outputImaginary.count >= n else { return }
            let count = self.count, real = self.real, forward = self.forward
            inputReal.withUnsafeBufferPointer { ir in
                inputImaginary.withUnsafeBufferPointer { ii in
                    outputReal.withUnsafeMutableBufferPointer { or in
                        outputImaginary.withUnsafeMutableBufferPointer { oi in
                            if real {
                                _ComplexDSP.dftReal(ir.baseAddress!, ii.baseAddress!, or.baseAddress!, oi.baseAddress!, count, forward: forward)
                            } else {
                                _ComplexDSP.dftComplex(ir.baseAddress!, ii.baseAddress!, or.baseAddress!, oi.baseAddress!, count, forward: forward)
                            }
                        }
                    }
                }
            }
        }

        public func transform<U: AccelerateBuffer>(inputReal: U, inputImaginary: U) -> (real: [T], imaginary: [T]) where U.Element == T {
            var re = [T](repeating: 0, count: elements), im = re
            transform(inputReal: inputReal, inputImaginary: inputImaginary, outputReal: &re, outputImaginary: &im)
            return (re, im)
        }
    }
}
#endif
