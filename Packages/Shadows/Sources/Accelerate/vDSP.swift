// Apple's vDSP for wasm: the classic functions over strided Float and Double vectors
// (`vDSP_vadd`, `vDSP_sve`, `vDSP_maxvi` and the rest, with their D forms) and the Swift
// overlay's `vDSP` namespace over arrays and buffers (`vDSP.add`, `vDSP.sum`, `vDSP.ramp`...).
// The arithmetic is WebFoundationFormats' `_VectorDSP`, held to Apple's vDSP by the host tests.
// As in vDSP, `vDSP_vsub` and `vDSP_vdiv` take the subtrahend and the divisor first.
#if os(WASI)
import WebFoundationFormats

/// A count of elements.
public typealias vDSP_Length = UInt
/// The distance from one element to the next, in elements.
public typealias vDSP_Stride = Int

// MARK: Float

/// `C = A + B`, element by element.
public func vDSP_vadd(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 + $1 }
}

/// `C = A - B`, element by element; B comes first, as in vDSP.
public func vDSP_vsub(_ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 - $1 }
}

/// `C = A * B`, element by element.
public func vDSP_vmul(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 * $1 }
}

/// `C = A / B`, element by element; B comes first, as in vDSP.
public func vDSP_vdiv(_ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 / $1 }
}

/// Each element of A plus the scalar B.
public func vDSP_vsadd(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 + scalar }
}

/// Each element of A times the scalar B.
public func vDSP_vsmul(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 * scalar }
}

/// Each element of A divided by the scalar B.
public func vDSP_vsdiv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 / scalar }
}

/// The scalar A divided by each element of B.
public func vDSP_svdiv(_ __A: UnsafePointer<Float>, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __A.pointee
    _VectorDSP.map(__B, __IB, __C, __IC, Int(__N)) { scalar / $0 }
}

/// Each element's absolute value.
public func vDSP_vabs(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { abs($0) }
}

/// Each element's negation.
public func vDSP_vneg(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { -$0 }
}

/// Each element's square.
public func vDSP_vsq(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 * $0 }
}

/// The sum of the elements.
public func vDSP_sve(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0, +)
}

/// The sum of the elements' squares.
public func vDSP_svesq(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 }
}

/// The mean of the elements.
public func vDSP_meanv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0, +) / Float(__N)
}

/// The mean of the elements' squares.
public func vDSP_measqv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 } / Float(__N)
}

/// The root of the mean of the elements' squares.
public func vDSP_rmsqv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = (_VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 } / Float(__N)).squareRoot()
}

/// The largest element (minus infinity when there are none).
public func vDSP_maxv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: false).value
}

/// The smallest element (infinity when there are none).
public func vDSP_minv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: true).value
}

/// The largest magnitude among the elements.
public func vDSP_maxmgv(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { max($0, abs($1)) }
}

/// The largest element, and its index times the stride in I.
public func vDSP_maxvi(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __I: UnsafeMutablePointer<vDSP_Length>, _ __N: vDSP_Length) {
    let found = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: false)
    __C.pointee = found.value
    __I.pointee = vDSP_Length(found.place)
}

/// The smallest element, and its index times the stride in I.
public func vDSP_minvi(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __I: UnsafeMutablePointer<vDSP_Length>, _ __N: vDSP_Length) {
    let found = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: true)
    __C.pointee = found.value
    __I.pointee = vDSP_Length(found.place)
}

/// The sum of the products of A's and B's elements.
public func vDSP_dotpr(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Float>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.dot(__A, __IA, __B, __IB, Int(__N))
}

/// Sets the elements to zero.
public func vDSP_vclr(_ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __C[i * __IC] = 0 }
}

/// Sets the elements to the scalar A.
public func vDSP_vfill(_ __A: UnsafePointer<Float>, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let value = __A.pointee
    for i in 0..<Int(__N) { __C[i * __IC] = value }
}

/// Values from A, each B more than the one before.
public func vDSP_vramp(_ __A: UnsafePointer<Float>, _ __B: UnsafePointer<Float>, _ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.ramp(__A.pointee, __B.pointee, __C, __IC, Int(__N))
}

/// Each element held between the scalars B and C.
public func vDSP_vclip(_ __A: UnsafePointer<Float>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Float>, _ __C: UnsafePointer<Float>, _ __D: UnsafeMutablePointer<Float>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let low = __B.pointee, high = __C.pointee
    _VectorDSP.map(__A, __IA, __D, __ID, Int(__N)) { min(max($0, low), high) }
}

/// Reverses the elements in place.
public func vDSP_vrvrs(_ __C: UnsafeMutablePointer<Float>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.reverse(__C, __IC, Int(__N))
}

// MARK: Double

/// `C = A + B`, element by element.
public func vDSP_vaddD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 + $1 }
}

/// `C = A - B`, element by element; B comes first, as in vDSP.
public func vDSP_vsubD(_ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 - $1 }
}

/// `C = A * B`, element by element.
public func vDSP_vmulD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 * $1 }
}

/// `C = A / B`, element by element; B comes first, as in vDSP.
public func vDSP_vdivD(_ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.zip(__A, __IA, __B, __IB, __C, __IC, Int(__N)) { $0 / $1 }
}

/// Each element of A plus the scalar B.
public func vDSP_vsaddD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 + scalar }
}

/// Each element of A times the scalar B.
public func vDSP_vsmulD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 * scalar }
}

/// Each element of A divided by the scalar B.
public func vDSP_vsdivD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __B.pointee
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 / scalar }
}

/// The scalar A divided by each element of B.
public func vDSP_svdivD(_ __A: UnsafePointer<Double>, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let scalar = __A.pointee
    _VectorDSP.map(__B, __IB, __C, __IC, Int(__N)) { scalar / $0 }
}

/// Each element's absolute value.
public func vDSP_vabsD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { abs($0) }
}

/// Each element's negation.
public func vDSP_vnegD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { -$0 }
}

/// Each element's square.
public func vDSP_vsqD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.map(__A, __IA, __C, __IC, Int(__N)) { $0 * $0 }
}

/// The sum of the elements.
public func vDSP_sveD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0, +)
}

/// The sum of the elements' squares.
public func vDSP_svesqD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 }
}

/// The mean of the elements.
public func vDSP_meanvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0, +) / Double(__N)
}

/// The mean of the elements' squares.
public func vDSP_measqvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 } / Double(__N)
}

/// The root of the mean of the elements' squares.
public func vDSP_rmsqvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = (_VectorDSP.reduce(__A, __IA, Int(__N), 0) { $0 + $1 * $1 } / Double(__N)).squareRoot()
}

/// The largest element (minus infinity when there are none).
public func vDSP_maxvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: false).value
}

/// The smallest element (infinity when there are none).
public func vDSP_minvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: true).value
}

/// The largest magnitude among the elements.
public func vDSP_maxmgvD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.reduce(__A, __IA, Int(__N), 0) { max($0, abs($1)) }
}

/// The largest element, and its index times the stride in I.
public func vDSP_maxviD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __I: UnsafeMutablePointer<vDSP_Length>, _ __N: vDSP_Length) {
    let found = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: false)
    __C.pointee = found.value
    __I.pointee = vDSP_Length(found.place)
}

/// The smallest element, and its index times the stride in I.
public func vDSP_minviD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __I: UnsafeMutablePointer<vDSP_Length>, _ __N: vDSP_Length) {
    let found = _VectorDSP.extreme(__A, __IA, Int(__N), smallest: true)
    __C.pointee = found.value
    __I.pointee = vDSP_Length(found.place)
}

/// The sum of the products of A's and B's elements.
public func vDSP_dotprD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __IB: vDSP_Stride, _ __C: UnsafeMutablePointer<Double>, _ __N: vDSP_Length) {
    __C.pointee = _VectorDSP.dot(__A, __IA, __B, __IB, Int(__N))
}

/// Sets the elements to zero.
public func vDSP_vclrD(_ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    for i in 0..<Int(__N) { __C[i * __IC] = 0 }
}

/// Sets the elements to the scalar A.
public func vDSP_vfillD(_ __A: UnsafePointer<Double>, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    let value = __A.pointee
    for i in 0..<Int(__N) { __C[i * __IC] = value }
}

/// Values from A, each B more than the one before.
public func vDSP_vrampD(_ __A: UnsafePointer<Double>, _ __B: UnsafePointer<Double>, _ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.ramp(__A.pointee, __B.pointee, __C, __IC, Int(__N))
}

/// Each element held between the scalars B and C.
public func vDSP_vclipD(_ __A: UnsafePointer<Double>, _ __IA: vDSP_Stride, _ __B: UnsafePointer<Double>, _ __C: UnsafePointer<Double>, _ __D: UnsafeMutablePointer<Double>, _ __ID: vDSP_Stride, _ __N: vDSP_Length) {
    let low = __B.pointee, high = __C.pointee
    _VectorDSP.map(__A, __IA, __D, __ID, Int(__N)) { min(max($0, low), high) }
}

/// Reverses the elements in place.
public func vDSP_vrvrsD(_ __C: UnsafeMutablePointer<Double>, _ __IC: vDSP_Stride, _ __N: vDSP_Length) {
    _VectorDSP.reverse(__C, __IC, Int(__N))
}

// MARK: The Swift overlay

/// A collection of elements that sit together in memory (arrays, slices, buffers).
public protocol AccelerateBuffer<Element> {
    associatedtype Element
    var count: Int { get }
    func withUnsafeBufferPointer<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows -> R
}

/// An `AccelerateBuffer` whose elements can be written.
public protocol AccelerateMutableBuffer<Element>: AccelerateBuffer {
    mutating func withUnsafeMutableBufferPointer<R>(_ body: (inout UnsafeMutableBufferPointer<Element>) throws -> R) rethrows -> R
}

extension Array: AccelerateMutableBuffer {}
extension ContiguousArray: AccelerateMutableBuffer {}
extension ArraySlice: AccelerateMutableBuffer {}
extension UnsafeBufferPointer: AccelerateBuffer {
    public func withUnsafeBufferPointer<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows -> R { try body(self) }
}
extension UnsafeMutableBufferPointer: AccelerateMutableBuffer {
    public func withUnsafeBufferPointer<R>(_ body: (UnsafeBufferPointer<Element>) throws -> R) rethrows -> R { try body(UnsafeBufferPointer(self)) }
    public mutating func withUnsafeMutableBufferPointer<R>(_ body: (inout UnsafeMutableBufferPointer<Element>) throws -> R) rethrows -> R {
        var copy = self
        return try body(&copy)
    }
}

/// vDSP's Swift functions over arrays and buffers.
public enum vDSP {
    /// The start of a buffer's elements (any address when it has none, as nothing is read).
    @usableFromInline
    static func _base<T>(_ buffer: UnsafeBufferPointer<T>) -> UnsafePointer<T> {
        buffer.baseAddress ?? UnsafePointer(bitPattern: MemoryLayout<T>.alignment)!
    }
    @usableFromInline
    static func _base<T>(_ buffer: UnsafeMutableBufferPointer<T>) -> UnsafeMutablePointer<T> {
        buffer.baseAddress ?? UnsafeMutablePointer(bitPattern: MemoryLayout<T>.alignment)!
    }
    /// The elements of `a` and `b` combined pairwise, as many as the shorter has.
    @usableFromInline
    static func _zip<T, U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V, _ f: (T, T) -> T) -> [T] where U.Element == T, V.Element == T {
        let n = min(a.count, b.count)
        return a.withUnsafeBufferPointer { x in
            b.withUnsafeBufferPointer { y in
                [T](unsafeUninitializedCapacity: n) { out, count in
                    if n > 0 { _VectorDSP.zip(_base(x), 1, _base(y), 1, _base(out), 1, n, f) }
                    count = n
                }
            }
        }
    }
    @usableFromInline
    static func _map<T, U: AccelerateBuffer>(_ a: U, _ f: (T) -> T) -> [T] where U.Element == T {
        a.withUnsafeBufferPointer { x in
            [T](unsafeUninitializedCapacity: x.count) { out, count in
                if x.count > 0 { _VectorDSP.map(_base(x), 1, _base(out), 1, x.count, f) }
                count = x.count
            }
        }
    }
    @usableFromInline
    static func _reduce<T, R, U: AccelerateBuffer>(_ a: U, _ initial: R, _ f: (R, T) -> R) -> R where U.Element == T {
        a.withUnsafeBufferPointer { _VectorDSP.reduce(_base($0), 1, $0.count, initial, f) }
    }
    @usableFromInline
    static func _extreme<T: FloatingPoint, U: AccelerateBuffer>(_ a: U, smallest: Bool) -> (UInt, T) where U.Element == T {
        a.withUnsafeBufferPointer {
            let found = _VectorDSP.extreme(_base($0), 1, $0.count, smallest: smallest)
            return (UInt(found.place), found.value)
        }
    }

    // MARK: Float

    /// `a + b`, element by element.
    public static func add<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(a, b) { $0 + $1 } }
    /// `a - b`, element by element.
    public static func subtract<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(a, b) { $0 - $1 } }
    /// `a * b`, element by element.
    public static func multiply<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(a, b) { $0 * $1 } }
    /// `a / b`, element by element.
    public static func divide<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(a, b) { $0 / $1 } }
    /// The scalar plus each element.
    public static func add<U: AccelerateBuffer>(_ scalar: Float, _ vector: U) -> [Float] where U.Element == Float { _map(vector) { scalar + $0 } }
    /// The scalar times each element.
    public static func multiply<U: AccelerateBuffer>(_ scalar: Float, _ vector: U) -> [Float] where U.Element == Float { _map(vector) { scalar * $0 } }
    /// Each element divided by the scalar.
    public static func divide<U: AccelerateBuffer>(_ vector: U, _ scalar: Float) -> [Float] where U.Element == Float { _map(vector) { $0 / scalar } }
    /// The scalar divided by each element.
    public static func divide<U: AccelerateBuffer>(_ scalar: Float, _ vector: U) -> [Float] where U.Element == Float { _map(vector) { scalar / $0 } }
    public static func absolute<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { abs($0) } }
    public static func negative<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { -$0 } }
    public static func square<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { $0 * $0 } }
    /// Each element held within the range.
    public static func clip<U: AccelerateBuffer>(_ vector: U, to bounds: ClosedRange<Float>) -> [Float] where U.Element == Float { _map(vector) { min(max($0, bounds.lowerBound), bounds.upperBound) } }
    public static func sum<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { _reduce(vector, 0, +) }
    public static func sumOfSquares<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { _reduce(vector, 0) { $0 + $1 * $1 } }
    public static func mean<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { sum(vector) / Float(vector.count) }
    public static func meanSquare<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { sumOfSquares(vector) / Float(vector.count) }
    public static func rootMeanSquare<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { meanSquare(vector).squareRoot() }
    public static func maximum<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { _extreme(vector, smallest: false).1 }
    public static func minimum<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { _extreme(vector, smallest: true).1 }
    public static func maximumMagnitude<U: AccelerateBuffer>(_ vector: U) -> Float where U.Element == Float { _reduce(vector, 0) { max($0, abs($1)) } }
    /// The largest element's index and value.
    public static func indexOfMaximum<U: AccelerateBuffer>(_ vector: U) -> (UInt, Float) where U.Element == Float { _extreme(vector, smallest: false) }
    /// The smallest element's index and value.
    public static func indexOfMinimum<U: AccelerateBuffer>(_ vector: U) -> (UInt, Float) where U.Element == Float { _extreme(vector, smallest: true) }
    /// The sum of the products of the pairs of elements.
    public static func dot<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> Float where U.Element == Float, V.Element == Float {
        a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { y in _VectorDSP.dot(_base(x), 1, _base(y), 1, min(x.count, y.count)) } }
    }
    /// `count` values evenly spread from the range's start to its end.
    public static func ramp(in range: ClosedRange<Float>, count: Int) -> [Float] {
        let step = count > 1 ? (range.upperBound - range.lowerBound) / Float(count - 1) : 0
        return ramp(withInitialValue: range.lowerBound, increment: step, count: count)
    }
    /// `count` values from `initialValue`, each `increment` more than the one before.
    public static func ramp(withInitialValue initialValue: Float, increment: Float, count: Int) -> [Float] {
        [Float](unsafeUninitializedCapacity: max(count, 0)) { out, written in
            if count > 0 { _VectorDSP.ramp(initialValue, increment, _base(out), 1, count) }
            written = max(count, 0)
        }
    }
    /// Sets every element to `value`.
    public static func fill<V: AccelerateMutableBuffer>(_ vector: inout V, with value: Float) where V.Element == Float {
        vector.withUnsafeMutableBufferPointer { buffer in for i in buffer.indices { buffer[i] = value } }
    }
    /// Sets every element to zero.
    public static func clear<V: AccelerateMutableBuffer>(_ vector: inout V) where V.Element == Float { fill(&vector, with: 0) }
    /// Reverses the elements in place.
    public static func reverse<V: AccelerateMutableBuffer>(_ vector: inout V) where V.Element == Float {
        vector.withUnsafeMutableBufferPointer { buffer in if buffer.count > 1 { _VectorDSP.reverse(_base(buffer), 1, buffer.count) } }
    }

    // MARK: Double

    /// `a + b`, element by element.
    public static func add<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(a, b) { $0 + $1 } }
    /// `a - b`, element by element.
    public static func subtract<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(a, b) { $0 - $1 } }
    /// `a * b`, element by element.
    public static func multiply<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(a, b) { $0 * $1 } }
    /// `a / b`, element by element.
    public static func divide<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(a, b) { $0 / $1 } }
    /// The scalar plus each element.
    public static func add<U: AccelerateBuffer>(_ scalar: Double, _ vector: U) -> [Double] where U.Element == Double { _map(vector) { scalar + $0 } }
    /// The scalar times each element.
    public static func multiply<U: AccelerateBuffer>(_ scalar: Double, _ vector: U) -> [Double] where U.Element == Double { _map(vector) { scalar * $0 } }
    /// Each element divided by the scalar.
    public static func divide<U: AccelerateBuffer>(_ vector: U, _ scalar: Double) -> [Double] where U.Element == Double { _map(vector) { $0 / scalar } }
    /// The scalar divided by each element.
    public static func divide<U: AccelerateBuffer>(_ scalar: Double, _ vector: U) -> [Double] where U.Element == Double { _map(vector) { scalar / $0 } }
    public static func absolute<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { abs($0) } }
    public static func negative<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { -$0 } }
    public static func square<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { $0 * $0 } }
    /// Each element held within the range.
    public static func clip<U: AccelerateBuffer>(_ vector: U, to bounds: ClosedRange<Double>) -> [Double] where U.Element == Double { _map(vector) { min(max($0, bounds.lowerBound), bounds.upperBound) } }
    public static func sum<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { _reduce(vector, 0, +) }
    public static func sumOfSquares<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { _reduce(vector, 0) { $0 + $1 * $1 } }
    public static func mean<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { sum(vector) / Double(vector.count) }
    public static func meanSquare<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { sumOfSquares(vector) / Double(vector.count) }
    public static func rootMeanSquare<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { meanSquare(vector).squareRoot() }
    public static func maximum<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { _extreme(vector, smallest: false).1 }
    public static func minimum<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { _extreme(vector, smallest: true).1 }
    public static func maximumMagnitude<U: AccelerateBuffer>(_ vector: U) -> Double where U.Element == Double { _reduce(vector, 0) { max($0, abs($1)) } }
    /// The largest element's index and value.
    public static func indexOfMaximum<U: AccelerateBuffer>(_ vector: U) -> (UInt, Double) where U.Element == Double { _extreme(vector, smallest: false) }
    /// The smallest element's index and value.
    public static func indexOfMinimum<U: AccelerateBuffer>(_ vector: U) -> (UInt, Double) where U.Element == Double { _extreme(vector, smallest: true) }
    /// The sum of the products of the pairs of elements.
    public static func dot<U: AccelerateBuffer, V: AccelerateBuffer>(_ a: U, _ b: V) -> Double where U.Element == Double, V.Element == Double {
        a.withUnsafeBufferPointer { x in b.withUnsafeBufferPointer { y in _VectorDSP.dot(_base(x), 1, _base(y), 1, min(x.count, y.count)) } }
    }
    /// `count` values evenly spread from the range's start to its end.
    public static func ramp(in range: ClosedRange<Double>, count: Int) -> [Double] {
        let step = count > 1 ? (range.upperBound - range.lowerBound) / Double(count - 1) : 0
        return ramp(withInitialValue: range.lowerBound, increment: step, count: count)
    }
    /// `count` values from `initialValue`, each `increment` more than the one before.
    public static func ramp(withInitialValue initialValue: Double, increment: Double, count: Int) -> [Double] {
        [Double](unsafeUninitializedCapacity: max(count, 0)) { out, written in
            if count > 0 { _VectorDSP.ramp(initialValue, increment, _base(out), 1, count) }
            written = max(count, 0)
        }
    }
    /// Sets every element to `value`.
    public static func fill<V: AccelerateMutableBuffer>(_ vector: inout V, with value: Double) where V.Element == Double {
        vector.withUnsafeMutableBufferPointer { buffer in for i in buffer.indices { buffer[i] = value } }
    }
    /// Sets every element to zero.
    public static func clear<V: AccelerateMutableBuffer>(_ vector: inout V) where V.Element == Double { fill(&vector, with: 0) }
    /// Reverses the elements in place.
    public static func reverse<V: AccelerateMutableBuffer>(_ vector: inout V) where V.Element == Double {
        vector.withUnsafeMutableBufferPointer { buffer in if buffer.count > 1 { _VectorDSP.reverse(_base(buffer), 1, buffer.count) } }
    }

}
#endif
