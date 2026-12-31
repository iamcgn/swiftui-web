// Apple's vForce for wasm: the element-wise math functions over Float and Double arrays
// (`vvsqrtf`, `vvexpf`, `vvlogf`, `vvsinf`, `vvpowf` and the rest, the D forms without the f),
// whose count is passed by pointer, and the Swift overlay's `vForce` namespace over arrays and
// buffers. Each element is the C library's answer for it, which Apple's vForce matches to within
// its last bit or two.
#if os(WASI)
import WASILibc

/// Applies `f` to the `count` elements of `x`, writing `y`.
@usableFromInline
func _vvMap<T>(_ y: UnsafeMutablePointer<T>, _ x: UnsafePointer<T>, _ n: UnsafePointer<Int32>, _ f: (T) -> T) {
    for i in 0..<Int(max(n.pointee, 0)) { y[i] = f(x[i]) }
}

/// Applies `f` to the pairs of elements of `a` and `b`, writing `z`.
@usableFromInline
func _vvZip<T>(_ z: UnsafeMutablePointer<T>, _ a: UnsafePointer<T>, _ b: UnsafePointer<T>, _ n: UnsafePointer<Int32>, _ f: (T, T) -> T) {
    for i in 0..<Int(max(n.pointee, 0)) { z[i] = f(a[i], b[i]) }
}

// MARK: Float

public func vvsqrtf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sqrtf($0) } }
public func vvrsqrtf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { 1 / sqrtf($0) } }
public func vvrecf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { 1 / $0 } }
public func vvexpf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { expf($0) } }
public func vvexp2f(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { exp2f($0) } }
public func vvexpm1f(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { expm1f($0) } }
public func vvlogf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { logf($0) } }
public func vvlog2f(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log2f($0) } }
public func vvlog10f(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log10f($0) } }
public func vvlog1pf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log1pf($0) } }
public func vvsinf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sinf($0) } }
public func vvcosf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { cosf($0) } }
public func vvtanf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { tanf($0) } }
public func vvasinf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { asinf($0) } }
public func vvacosf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { acosf($0) } }
public func vvatanf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { atanf($0) } }
public func vvsinhf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sinhf($0) } }
public func vvcoshf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { coshf($0) } }
public func vvtanhf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { tanhf($0) } }
public func vvfabsf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { fabsf($0) } }
public func vvfloorf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { floorf($0) } }
public func vvceilf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { ceilf($0) } }
/// Each element cut toward zero.
public func vvintf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { truncf($0) } }
/// Each element rounded to the nearest integer, halves to even.
public func vvnintf(_ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { $0.rounded(.toNearestOrEven) } }
/// `z = x^y`: the bases are `x`, the exponents `y`.
public func vvpowf(_ z: UnsafeMutablePointer<Float>, _ y: UnsafePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvZip(z, x, y, n) { powf($0, $1) } }
/// `z = atan2(y, x)`.
public func vvatan2f(_ z: UnsafeMutablePointer<Float>, _ y: UnsafePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvZip(z, y, x, n) { atan2f($0, $1) } }
/// The remainder of `y / x` with the quotient cut toward zero.
public func vvfmodf(_ z: UnsafeMutablePointer<Float>, _ y: UnsafePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) { _vvZip(z, y, x, n) { fmodf($0, $1) } }
/// The sines into `z` and the cosines into `y`.
public func vvsincosf(_ z: UnsafeMutablePointer<Float>, _ y: UnsafeMutablePointer<Float>, _ x: UnsafePointer<Float>, _ n: UnsafePointer<Int32>) {
    for i in 0..<Int(max(n.pointee, 0)) {
        let value = x[i]
        z[i] = sinf(value)
        y[i] = cosf(value)
    }
}

// MARK: Double

public func vvsqrt(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sqrt($0) } }
public func vvrsqrt(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { 1 / sqrt($0) } }
public func vvrec(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { 1 / $0 } }
public func vvexp(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { exp($0) } }
public func vvexp2(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { exp2($0) } }
public func vvexpm1(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { expm1($0) } }
public func vvlog(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log($0) } }
public func vvlog2(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log2($0) } }
public func vvlog10(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log10($0) } }
public func vvlog1p(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { log1p($0) } }
public func vvsin(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sin($0) } }
public func vvcos(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { cos($0) } }
public func vvtan(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { tan($0) } }
public func vvasin(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { asin($0) } }
public func vvacos(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { acos($0) } }
public func vvatan(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { atan($0) } }
public func vvsinh(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { sinh($0) } }
public func vvcosh(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { cosh($0) } }
public func vvtanh(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { tanh($0) } }
public func vvfabs(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { fabs($0) } }
public func vvfloor(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { floor($0) } }
public func vvceil(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { ceil($0) } }
public func vvint(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { trunc($0) } }
public func vvnint(_ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvMap(y, x, n) { $0.rounded(.toNearestOrEven) } }
public func vvpow(_ z: UnsafeMutablePointer<Double>, _ y: UnsafePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvZip(z, x, y, n) { pow($0, $1) } }
public func vvatan2(_ z: UnsafeMutablePointer<Double>, _ y: UnsafePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvZip(z, y, x, n) { atan2($0, $1) } }
public func vvfmod(_ z: UnsafeMutablePointer<Double>, _ y: UnsafePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) { _vvZip(z, y, x, n) { fmod($0, $1) } }
public func vvsincos(_ z: UnsafeMutablePointer<Double>, _ y: UnsafeMutablePointer<Double>, _ x: UnsafePointer<Double>, _ n: UnsafePointer<Int32>) {
    for i in 0..<Int(max(n.pointee, 0)) {
        let value = x[i]
        z[i] = sin(value)
        y[i] = cos(value)
    }
}

// MARK: The Swift overlay

/// vForce's Swift functions over arrays and buffers.
public enum vForce {
    @usableFromInline
    static func _map<T, U: AccelerateBuffer>(_ x: U, _ f: (T) -> T) -> [T] where U.Element == T {
        x.withUnsafeBufferPointer { a in
            [T](unsafeUninitializedCapacity: a.count) { out, written in
                for i in 0..<a.count { out[i] = f(a[i]) }
                written = a.count
            }
        }
    }
    @usableFromInline
    static func _map<T, U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ x: U, _ result: inout V, _ f: (T) -> T) where U.Element == T, V.Element == T {
        x.withUnsafeBufferPointer { a in
            result.withUnsafeMutableBufferPointer { out in
                for i in 0..<min(a.count, out.count) { out[i] = f(a[i]) }
            }
        }
    }
    @usableFromInline
    static func _zip<T, U: AccelerateBuffer, V: AccelerateBuffer>(_ x: U, _ y: V, _ f: (T, T) -> T) -> [T] where U.Element == T, V.Element == T {
        x.withUnsafeBufferPointer { a in
            y.withUnsafeBufferPointer { b in
                let n = min(a.count, b.count)
                return [T](unsafeUninitializedCapacity: n) { out, written in
                    for i in 0..<n { out[i] = f(a[i], b[i]) }
                    written = n
                }
            }
        }
    }

    // MARK: Float

    public static func sqrt<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { sqrtf($0) } }
    public static func sqrt<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { sqrtf($0) } }
    public static func rsqrt<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { 1 / sqrtf($0) } }
    public static func reciprocal<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { 1 / $0 } }
    public static func exp<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { expf($0) } }
    public static func exp<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { expf($0) } }
    public static func exp2<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { exp2f($0) } }
    public static func expm1<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { expm1f($0) } }
    public static func log<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { logf($0) } }
    public static func log<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { logf($0) } }
    public static func log2<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { log2f($0) } }
    public static func log10<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { log10f($0) } }
    public static func log10<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { log10f($0) } }
    public static func log1p<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { log1pf($0) } }
    public static func sin<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { sinf($0) } }
    public static func sin<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { sinf($0) } }
    public static func cos<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { cosf($0) } }
    public static func cos<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Float, V.Element == Float { _map(vector, &result) { cosf($0) } }
    public static func tan<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { tanf($0) } }
    public static func asin<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { asinf($0) } }
    public static func acos<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { acosf($0) } }
    public static func atan<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { atanf($0) } }
    public static func sinh<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { sinhf($0) } }
    public static func cosh<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { coshf($0) } }
    public static func tanh<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { tanhf($0) } }
    public static func floor<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { floorf($0) } }
    public static func ceil<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { ceilf($0) } }
    public static func trunc<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { truncf($0) } }
    public static func nearestInteger<U: AccelerateBuffer>(_ vector: U) -> [Float] where U.Element == Float { _map(vector) { $0.rounded(.toNearestOrEven) } }
    /// Each base raised to its exponent.
    public static func pow<U: AccelerateBuffer, V: AccelerateBuffer>(bases: U, exponents: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(bases, exponents) { powf($0, $1) } }
    /// The angle of each point `(x, y)`.
    public static func atan2<U: AccelerateBuffer, V: AccelerateBuffer>(x: U, y: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(y, x) { atan2f($0, $1) } }
    /// Each numerator's remainder after division by its denominator.
    public static func truncatingRemainder<U: AccelerateBuffer, V: AccelerateBuffer>(dividends: U, divisors: V) -> [Float] where U.Element == Float, V.Element == Float { _zip(dividends, divisors) { fmodf($0, $1) } }

    // MARK: Double

    public static func sqrt<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.sqrt($0) } }
    public static func sqrt<U: AccelerateBuffer, V: AccelerateMutableBuffer>(_ vector: U, result: inout V) where U.Element == Double, V.Element == Double { _map(vector, &result) { WASILibc.sqrt($0) } }
    public static func rsqrt<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { 1 / WASILibc.sqrt($0) } }
    public static func reciprocal<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { 1 / $0 } }
    public static func exp<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.exp($0) } }
    public static func exp2<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.exp2($0) } }
    public static func expm1<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.expm1($0) } }
    public static func log<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.log($0) } }
    public static func log2<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.log2($0) } }
    public static func log10<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.log10($0) } }
    public static func log1p<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.log1p($0) } }
    public static func sin<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.sin($0) } }
    public static func cos<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.cos($0) } }
    public static func tan<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.tan($0) } }
    public static func asin<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.asin($0) } }
    public static func acos<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.acos($0) } }
    public static func atan<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.atan($0) } }
    public static func sinh<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.sinh($0) } }
    public static func cosh<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.cosh($0) } }
    public static func tanh<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.tanh($0) } }
    public static func floor<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.floor($0) } }
    public static func ceil<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.ceil($0) } }
    public static func trunc<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { WASILibc.trunc($0) } }
    public static func nearestInteger<U: AccelerateBuffer>(_ vector: U) -> [Double] where U.Element == Double { _map(vector) { $0.rounded(.toNearestOrEven) } }
    public static func pow<U: AccelerateBuffer, V: AccelerateBuffer>(bases: U, exponents: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(bases, exponents) { WASILibc.pow($0, $1) } }
    public static func atan2<U: AccelerateBuffer, V: AccelerateBuffer>(x: U, y: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(y, x) { WASILibc.atan2($0, $1) } }
    public static func truncatingRemainder<U: AccelerateBuffer, V: AccelerateBuffer>(dividends: U, divisors: V) -> [Double] where U.Element == Double, V.Element == Double { _zip(dividends, divisors) { WASILibc.fmod($0, $1) } }
}
#endif
