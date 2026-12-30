// The vector arithmetic Accelerate's vDSP runs, for the `Accelerate` shadow (Packages/Shadows):
// element-wise operations over strided vectors, and the reductions (sum, mean, extremes and
// their places, sums of squares, dot products). A stride counts elements, as vDSP's do, and the
// place of an extreme is its element's index times the stride, as vDSP reports it. Sums run in
// order, so the last bits of a long float sum can differ from vDSP's vector order. Not limited to
// wasm, so the host tests hold the results to Apple's vDSP.

public enum _VectorDSP {
    /// `c[i * ic] = f(a[i * ia])` for the `n` elements.
    @inlinable
    public static func map<T>(_ a: UnsafePointer<T>, _ ia: Int, _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int, _ f: (T) -> T) {
        // Read before writing, so an operation in place sees each input once.
        for i in 0..<max(n, 0) { c[i * ic] = f(a[i * ia]) }
    }

    /// `c[i * ic] = f(a[i * ia], b[i * ib])` for the `n` elements.
    @inlinable
    public static func zip<T>(_ a: UnsafePointer<T>, _ ia: Int, _ b: UnsafePointer<T>, _ ib: Int,
                              _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int, _ f: (T, T) -> T) {
        for i in 0..<max(n, 0) { c[i * ic] = f(a[i * ia], b[i * ib]) }
    }

    /// The `n` elements' values combined in order from `initial`.
    @inlinable
    public static func reduce<T, R>(_ a: UnsafePointer<T>, _ ia: Int, _ n: Int, _ initial: R, _ f: (R, T) -> R) -> R {
        var result = initial
        for i in 0..<max(n, 0) { result = f(result, a[i * ia]) }
        return result
    }

    /// The largest (or with `smallest`, the smallest) of the `n` elements and its place (its
    /// index times `ia`): the first of equal ones; minus (plus) infinity at place 0 when `n` is 0.
    @inlinable
    public static func extreme<T: FloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ n: Int, smallest: Bool) -> (value: T, place: Int) {
        var best = smallest ? T.infinity : -T.infinity
        var place = 0
        for i in 0..<max(n, 0) {
            let value = a[i * ia]
            if smallest ? value < best : value > best {
                best = value
                place = i * ia
            }
        }
        return (best, place)
    }

    /// The sum of the products of the `n` pairs of elements.
    @inlinable
    public static func dot<T: FloatingPoint>(_ a: UnsafePointer<T>, _ ia: Int, _ b: UnsafePointer<T>, _ ib: Int, _ n: Int) -> T {
        var sum: T = 0
        for i in 0..<max(n, 0) { sum += a[i * ia] * b[i * ib] }
        return sum
    }

    /// `n` values from `start`, each `step` more than the one before.
    @inlinable
    public static func ramp<T: FloatingPoint>(_ start: T, _ step: T, _ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int) {
        for i in 0..<max(n, 0) { c[i * ic] = start + T(i) * step }
    }

    /// Reverses the `n` elements in place.
    @inlinable
    public static func reverse<T>(_ c: UnsafeMutablePointer<T>, _ ic: Int, _ n: Int) {
        var low = 0, high = n - 1
        while low < high {
            let value = c[low * ic]
            c[low * ic] = c[high * ic]
            c[high * ic] = value
            low += 1
            high -= 1
        }
    }
}
