// The vector arithmetic the `Accelerate` shadow's vDSP calls run (WebFoundationFormats'
// VectorDSP.swift): element-wise operations with strides, reductions, the places of extremes,
// ramps and reversal; and on macOS, where Apple's vDSP is at hand, the same answers as vDSP's.
import Testing
@testable import WebFoundationFormats
#if canImport(Accelerate)
import Accelerate
#endif

@Suite struct VectorDSPTests {
    static let a: [Float] = [3, -1, 4, -1, 5, 9, -2, 6]
    static let b: [Float] = [2, 7, 1, 8, 2, 8, 1, 8]

    @Test func elementWiseWithStrides() {
        var sums = [Float](repeating: 0, count: 4)
        Self.a.withUnsafeBufferPointer { a in
            Self.b.withUnsafeBufferPointer { b in
                sums.withUnsafeMutableBufferPointer { c in
                    // Every other element of each input.
                    _VectorDSP.zip(a.baseAddress!, 2, b.baseAddress!, 2, c.baseAddress!, 1, 4) { $0 + $1 }
                }
            }
        }
        #expect(sums == [5, 5, 7, -1])
        var squares = Self.a
        squares.withUnsafeMutableBufferPointer { c in _VectorDSP.map(UnsafePointer(c.baseAddress!), 1, c.baseAddress!, 1, 8) { $0 * $0 } }
        #expect(squares == [9, 1, 16, 1, 25, 81, 4, 36])
    }

    @Test func reductionsAndExtremes() {
        Self.a.withUnsafeBufferPointer { a in
            let base = a.baseAddress!
            #expect(_VectorDSP.reduce(base, 1, 8, Float(0), +) == 23)
            let largest = _VectorDSP.extreme(base, 1, 8, smallest: false)
            #expect(largest.value == 9 && largest.place == 5)
            // Of elements 1, 3, 5 and 7 the smallest is -1, the first of two, at place 0.
            let smallest = _VectorDSP.extreme(base + 1, 2, 4, smallest: true)
            #expect(smallest.value == -1 && smallest.place == 0)
            let strided = _VectorDSP.extreme(base, 2, 4, smallest: true)
            #expect(strided.value == -2 && strided.place == 6)
            #expect(_VectorDSP.extreme(base, 1, 0, smallest: false).value == -.infinity)
            Self.b.withUnsafeBufferPointer { b in #expect(_VectorDSP.dot(base, 1, b.baseAddress!, 1, 8) == 123) }
        }
    }

    @Test func rampsAndReversal() {
        var values = [Double](repeating: 0, count: 5)
        values.withUnsafeMutableBufferPointer { _VectorDSP.ramp(1.0, 0.5, $0.baseAddress!, 1, 5) }
        #expect(values == [1, 1.5, 2, 2.5, 3])
        values.withUnsafeMutableBufferPointer { _VectorDSP.reverse($0.baseAddress!, 1, 5) }
        #expect(values == [3, 2.5, 2, 1.5, 1])
        values.withUnsafeMutableBufferPointer { _VectorDSP.reverse($0.baseAddress!, 2, 3) }
        #expect(values == [1, 2.5, 2, 1.5, 3])
    }

    #if canImport(Accelerate)
    @Test func theAnswersAreVDSPs() {
        let n = vDSP_Length(Self.a.count)
        var ours = [Float](repeating: 0, count: 8), theirs = ours
        Self.a.withUnsafeBufferPointer { a in
            Self.b.withUnsafeBufferPointer { b in
                ours.withUnsafeMutableBufferPointer { c in _VectorDSP.zip(a.baseAddress!, 1, b.baseAddress!, 1, c.baseAddress!, 1, 8) { $0 - $1 } }
                // vDSP takes the subtrahend first.
                vDSP_vsub(b.baseAddress!, 1, a.baseAddress!, 1, &theirs, 1, n)
            }
        }
        #expect(ours == theirs)
        var value: Float = 0, index: vDSP_Length = 0
        vDSP_maxvi(Self.a, 1, &value, &index, n)
        let found = Self.a.withUnsafeBufferPointer { _VectorDSP.extreme($0.baseAddress!, 1, 8, smallest: false) }
        #expect(found.value == value && found.place == Int(index))
        vDSP_minvi(Self.a, 2, &value, &index, 4)
        let strided = Self.a.withUnsafeBufferPointer { _VectorDSP.extreme($0.baseAddress!, 2, 4, smallest: true) }
        #expect(strided.value == value && strided.place == Int(index))
        vDSP_sve(Self.a, 1, &value, n)
        #expect(Self.a.withUnsafeBufferPointer { _VectorDSP.reduce($0.baseAddress!, 1, 8, Float(0), +) } == value)
        vDSP_dotpr(Self.a, 1, Self.b, 1, &value, n)
        #expect(Self.a.withUnsafeBufferPointer { a in Self.b.withUnsafeBufferPointer { b in _VectorDSP.dot(a.baseAddress!, 1, b.baseAddress!, 1, 8) } } == value)
        var start = 1.0, step = 0.5, ramp = [Double](repeating: 0, count: 5)
        vDSP_vrampD(&start, &step, &ramp, 1, 5)
        #expect(ramp == [1, 1.5, 2, 2.5, 3])
        let overlay = vDSP.indexOfMaximum(Self.a)
        #expect(overlay.0 == 5 && overlay.1 == 9)
    }
    #endif
}
