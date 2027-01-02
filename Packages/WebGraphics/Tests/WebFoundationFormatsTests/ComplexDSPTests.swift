// The complex-vector arithmetic, biquad cascades and DFTs the `Accelerate` shadow runs
// (WebFoundationFormats' ComplexDSP.swift): known answers everywhere, and on macOS, where
// Apple's vDSP is at hand, the same answers as its, with a line for each that differs.
import Testing
@testable import WebFoundationFormats
import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// A split-complex vector of Floats that owns its memory.
final class SplitFloats {
    let re: UnsafeMutablePointer<Float>
    let im: UnsafeMutablePointer<Float>
    let count: Int

    init(_ real: [Float], _ imaginary: [Float]) {
        count = real.count
        re = .allocate(capacity: max(count, 1))
        im = .allocate(capacity: max(count, 1))
        for i in 0..<count {
            re[i] = real[i]
            im[i] = imaginary[i]
        }
    }

    convenience init(zeros count: Int) {
        let zero = [Float](repeating: 0, count: count)
        self.init(zero, zero)
    }

    deinit {
        re.deallocate()
        im.deallocate()
    }

    var real: [Float] { (0..<count).map { re[$0] } }
    var imaginary: [Float] { (0..<count).map { im[$0] } }
}

@Suite struct ComplexDSPTests {
    static let aReal: [Float] = [1, -2, 0.5, 3, -0.25, 4, 2, -1]
    static let aImag: [Float] = [2, 1, -1.5, 0, 0.75, -3, 1, 2]
    static let bReal: [Float] = [0.5, 3, -2, 1, 1.5, -0.5, 2, 4]
    static let bImag: [Float] = [-1, 0.25, 2, -3, 0.5, 1, -2, 0]

    static func close(_ x: Float, _ y: Float) -> Bool {
        let scale: Float = max(1, abs(x), abs(y))
        return abs(x - y) <= 1e-5 * scale
    }

    @Test func elementWiseArithmetic() {
        let a = SplitFloats(Self.aReal, Self.aImag), b = SplitFloats(Self.bReal, Self.bImag)
        let c = SplitFloats(zeros: 8)
        _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.multiply)
        // (1 + 2i)(0.5 − i) = 0.5 − i + i − 2i² = 2.5 + 0i.
        #expect(c.re[0] == 2.5 && c.im[0] == 0)
        _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.divide)
        // (1 + 2i) / (0.5 − i) = (1 + 2i)(0.5 + i) / 1.25 = (−1.5 + 2i) / 1.25.
        #expect(Self.close(c.re[0], -1.2) && Self.close(c.im[0], 1.6))
        _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.subtract)
        #expect(c.re[1] == -5 && c.im[1] == 0.75)
        // In place, every other element.
        _ComplexDSP.map(a.re, a.im, 2, a.re, a.im, 2, 4, _ComplexDSP.conjugate)
        #expect(a.imaginary == [-2, 1, 1.5, 0, -0.75, -3, -1, 2])
        let dot = _ComplexDSP.dot(b.re, b.im, 1, b.re, b.im, 1, 1, conjugateA: true)
        #expect(dot.0 == 1.25 && dot.1 == 0)
        var phases = [Float](repeating: 0, count: 2)
        phases.withUnsafeMutableBufferPointer { p in _ComplexDSP.phase(b.re + 3, b.im + 3, 1, p.baseAddress!, 1, 2, atan2: { atan2($0, $1) }) }
        #expect(Self.close(phases[0], Float(atan2(-3.0, 1.0))) && Self.close(phases[1], Float(atan2(0.5, 1.5))))
    }

    @Test func aBiquadCascadeKeepsItsState() {
        // A one-pole low pass in the first section and a gain of 2 in the second.
        let coefficients: [Double] = [0.5, 0, 0, -0.5, 0, 2, 0, 0, 0, 0]
        let x: [Float] = [1, 0, 0, 0, 1, 1]
        var delay = [Float](repeating: 0, count: 6)
        var y = [Float](repeating: 0, count: 6)
        x.withUnsafeBufferPointer { xs in
            y.withUnsafeMutableBufferPointer { ys in
                delay.withUnsafeMutableBufferPointer { d in
                    _ComplexDSP.biquad(coefficients, 2, d.baseAddress!, xs.baseAddress!, 1, ys.baseAddress!, 1, 3)
                    _ComplexDSP.biquad(coefficients, 2, d.baseAddress!, xs.baseAddress! + 3, 1, ys.baseAddress! + 3, 1, 3)
                }
            }
        }
        // y1[n] = 0.5 x[n] + 0.5 y1[n−1]: 0.5, 0.25, 0.125, 0.0625, 0.53125, 0.765625; doubled.
        let expected: [Float] = [1, 0.5, 0.25, 0.125, 1.0625, 1.53125]
        #expect(y == expected, "\(y)")
        // Older value first: x[n−2], x[n−1], then each section's y[n−2], y[n−1].
        #expect(delay == [1, 1, 0.53125, 0.765625, 1.0625, 1.53125], "\(delay)")
    }

    static func naiveDFT(_ re: [Double], _ im: [Double], forward: Bool) -> (re: [Double], im: [Double]) {
        let n = re.count
        var outRe = [Double](repeating: 0, count: n), outIm = outRe
        let sign: Double = forward ? -1 : 1
        for k in 0..<n {
            for j in 0..<n {
                let angle: Double = sign * 2 * Double.pi * Double(k * j) / Double(n)
                outRe[k] += re[j] * cos(angle) - im[j] * sin(angle)
                outIm[k] += re[j] * sin(angle) + im[j] * cos(angle)
            }
        }
        return (outRe, outIm)
    }

    @Test func theMixedRadixDFTIsTheDFT() {
        for n in [1, 2, 3, 5, 7, 12, 24, 40, 45, 60, 120] {
            let re: [Double] = (0..<n).map { (i: Int) -> Double in sin(Double(i) * 0.37) + 0.5 }
            let im: [Double] = (0..<n).map { (i: Int) -> Double in cos(Double(i) * 1.3) }
            for forward in [true, false] {
                let ours = _ComplexDSP.dft(re, im, forward: forward)
                let theirs = Self.naiveDFT(re, im, forward: forward)
                let worst: Double = (0..<n).map { (k: Int) -> Double in max(abs(ours.re[k] - theirs.re[k]), abs(ours.im[k] - theirs.im[k])) }.max() ?? 0
                #expect(worst < 1e-10, "\(n) \(forward): \(worst)")
            }
        }
        #expect(_ComplexDSP.dftSupports(8, real: false) && _ComplexDSP.dftSupports(120, real: false) && _ComplexDSP.dftSupports(48, real: true))
        #expect(_ComplexDSP.dftSupports(4, real: false) && _ComplexDSP.dftSupports(8, real: true))
        #expect(!_ComplexDSP.dftSupports(3, real: false) && !_ComplexDSP.dftSupports(360, real: false) && !_ComplexDSP.dftSupports(56, real: false))
    }

    @Test func theRealDFTIsPackedAsTheRealFFT() {
        let n = 48, half = 24
        let signal: [Double] = (0..<n).map { (i: Int) -> Double in 1 + cos(2 * Double.pi * 3 * Double(i) / 48) }
        let even = SplitFloats((0..<half).map { Float(signal[2 * $0]) }, (0..<half).map { Float(signal[2 * $0 + 1]) })
        let out = SplitFloats(zeros: half)
        _ComplexDSP.dftReal(even.re, even.im, out.re, out.im, n, forward: true)
        // DC 2·48 with Nyquist 0 in the first element; the cosine 2·24 at bin 3.
        #expect(Self.close(out.re[0], 96) && abs(out.im[0]) < 1e-4 && Self.close(out.re[3], 48) && abs(out.im[3]) < 1e-4)
        let back = SplitFloats(zeros: half)
        _ComplexDSP.dftReal(out.re, out.im, back.re, back.im, n, forward: false)
        for k in 0..<half {
            let r: Float = back.re[k] / Float(2 * n), i: Float = back.im[k] / Float(2 * n)
            #expect(Self.close(r, Float(signal[2 * k])) && Self.close(i, Float(signal[2 * k + 1])), "\(k)")
        }
    }

    #if canImport(Accelerate)
    /// Ours and Apple's for one operation, each a closure over fresh inputs `a`, `b` and `c`.
    static func compare(_ name: String, _ ours: (SplitFloats, SplitFloats, SplitFloats) -> Void,
                        _ apples: (inout DSPSplitComplex, inout DSPSplitComplex, inout DSPSplitComplex) -> Void) -> [String] {
        let a1 = SplitFloats(aReal, aImag), b1 = SplitFloats(bReal, bImag), c1 = SplitFloats(zeros: 8)
        ours(a1, b1, c1)
        let a2 = SplitFloats(aReal, aImag), b2 = SplitFloats(bReal, bImag), c2 = SplitFloats(zeros: 8)
        var sa = DSPSplitComplex(realp: a2.re, imagp: a2.im), sb = DSPSplitComplex(realp: b2.re, imagp: b2.im)
        var sc = DSPSplitComplex(realp: c2.re, imagp: c2.im)
        apples(&sa, &sb, &sc)
        var lines: [String] = []
        for i in 0..<8 where !close(c1.re[i], c2.re[i]) || !close(c1.im[i], c2.im[i]) {
            lines.append("ZCOMPARE \(name) [\(i)] ours \(c1.re[i]) \(c1.im[i]) Apple's \(c2.re[i]) \(c2.im[i])")
        }
        return lines
    }

    @Test func theComplexArithmeticIsVDSPs() {
        var lines: [String] = []
        lines += Self.compare("zvadd", { a, b, c in _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.add) },
                              { a, b, c in vDSP_zvadd(&a, 1, &b, 1, &c, 1, 8) })
        lines += Self.compare("zvsub", { a, b, c in _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.subtract) },
                              { a, b, c in vDSP_zvsub(&a, 1, &b, 1, &c, 1, 8) })
        lines += Self.compare("zvmul", { a, b, c in _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.multiply) },
                              { a, b, c in vDSP_zvmul(&a, 1, &b, 1, &c, 1, 8, 1) })
        lines += Self.compare("zvmul conjugate", { a, b, c in
            _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8) { x, y in _ComplexDSP.multiply(_ComplexDSP.conjugate(x), y) }
        }, { a, b, c in vDSP_zvmul(&a, 1, &b, 1, &c, 1, 8, -1) })
        lines += Self.compare("zvcmul", { a, b, c in
            _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8) { x, y in _ComplexDSP.multiply(_ComplexDSP.conjugate(x), y) }
        }, { a, b, c in vDSP_zvcmul(&a, 1, &b, 1, &c, 1, 8) })
        // vDSP_zvdiv takes the divisor first: this is a / b.
        lines += Self.compare("zvdiv", { a, b, c in _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, _ComplexDSP.divide) },
                              { a, b, c in vDSP_zvdiv(&b, 1, &a, 1, &c, 1, 8) })
        lines += Self.compare("zvconj", { a, _, c in _ComplexDSP.map(a.re, a.im, 1, c.re, c.im, 1, 8, _ComplexDSP.conjugate) },
                              { a, _, c in vDSP_zvconj(&a, 1, &c, 1, 8) })
        lines += Self.compare("zvneg strided", { a, _, c in _ComplexDSP.map(a.re, a.im, 2, c.re, c.im, 2, 4) { (-$0.0, -$0.1) } },
                              { a, _, c in vDSP_zvneg(&a, 2, &c, 2, 4) })
        lines += Self.compare("zvma", { a, b, c in
            _ComplexDSP.multiplyAdd(a.re, a.im, 1, b.re, b.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, conjugateA: false)
        }, { a, b, c in
            var addend = b
            vDSP_zvma(&a, 1, &b, 1, &addend, 1, &c, 1, 8)
        })
        lines += Self.compare("zvcma", { a, b, c in
            _ComplexDSP.multiplyAdd(a.re, a.im, 1, b.re, b.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8, conjugateA: true)
        }, { a, b, c in
            var addend = b
            vDSP_zvcma(&a, 1, &b, 1, &addend, 1, &c, 1, 8)
        })
        // The scalar forms take the first element of b.
        lines += Self.compare("zvzsml", { a, b, c in
            let s: (Double, Double) = (Double(b.re[0]), Double(b.im[0]))
            _ComplexDSP.map(a.re, a.im, 1, c.re, c.im, 1, 8) { _ComplexDSP.multiply($0, s) }
        }, { a, b, c in vDSP_zvzsml(&a, 1, &b, &c, 1, 8) })
        lines += Self.compare("zvsma", { a, b, c in
            let s: (Double, Double) = (Double(b.re[0]), Double(b.im[0]))
            _ComplexDSP.zip(a.re, a.im, 1, b.re, b.im, 1, c.re, c.im, 1, 8) { x, y in _ComplexDSP.add(_ComplexDSP.multiply(x, s), y) }
        }, { a, b, c in
            var addend = b
            vDSP_zvsma(&a, 1, &b, &addend, 1, &c, 1, 8)
        })
        lines += Self.compare("zrvmul", { a, b, c in _ComplexDSP.zipReal(a.re, a.im, 1, b.re, 1, c.re, c.im, 1, 8) { x, y in (x.0 * y, x.1 * y) } },
                              { a, b, c in vDSP_zrvmul(&a, 1, b.realp, 1, &c, 1, 8) })
        lines += Self.compare("zrvdiv", { a, b, c in _ComplexDSP.zipReal(a.re, a.im, 1, b.re, 1, c.re, c.im, 1, 8) { x, y in (x.0 / y, x.1 / y) } },
                              { a, b, c in vDSP_zrvdiv(&a, 1, b.realp, 1, &c, 1, 8) })
        lines += Self.compare("zrvadd", { a, b, c in _ComplexDSP.zipReal(a.re, a.im, 1, b.re, 1, c.re, c.im, 1, 8) { x, y in (x.0 + y, x.1) } },
                              { a, b, c in vDSP_zrvadd(&a, 1, b.realp, 1, &c, 1, 8) })
        lines += Self.compare("zrvsub", { a, b, c in _ComplexDSP.zipReal(a.re, a.im, 1, b.re, 1, c.re, c.im, 1, 8) { x, y in (x.0 - y, x.1) } },
                              { a, b, c in vDSP_zrvsub(&a, 1, b.realp, 1, &c, 1, 8) })
        lines += Self.compare("zdotpr", { a, b, c in
            let s = _ComplexDSP.dot(a.re, a.im, 1, b.re, b.im, 1, 8, conjugateA: false)
            c.re[0] = s.0
            c.im[0] = s.1
        }, { a, b, c in vDSP_zdotpr(&a, 1, &b, 1, &c, 8) })
        lines += Self.compare("zidotpr", { a, b, c in
            let s = _ComplexDSP.dot(a.re, a.im, 1, b.re, b.im, 1, 8, conjugateA: true)
            c.re[0] = s.0
            c.im[0] = s.1
        }, { a, b, c in vDSP_zidotpr(&a, 1, &b, 1, &c, 8) })
        lines += Self.compare("zvphas", { a, _, c in _ComplexDSP.phase(a.re, a.im, 1, c.re, 1, 8, atan2: { atan2($0, $1) }) },
                              { a, _, c in vDSP_zvphas(&a, 1, c.realp, 1, 8) })
        for line in lines { print(line) }
        #expect(lines.isEmpty)
    }

    @Test func theSupportedDFTLengthsAreVDSPs() {
        var lines: [String] = []
        for n in 1...520 {
            for real in [false, true] {
                let setup = real ? vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(n), .FORWARD) : vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(n), .FORWARD)
                let apples = setup != nil
                if let setup { vDSP_DFT_DestroySetup(setup) }
                if apples != _ComplexDSP.dftSupports(n, real: real) { lines.append("DFTLEN \(real ? "zrop" : "zop") \(n) Apple's \(apples)") }
            }
        }
        for line in lines { print(line) }
        #expect(lines.isEmpty)
    }

    @Test func theDFTsAreVDSPs() throws {
        var lines: [String] = []
        for n in [8, 12, 16, 24, 40, 48, 96, 120, 240, 480] {
            for real in [false, true] where _ComplexDSP.dftSupports(n, real: real) {
                for direction in [vDSP_DFT_Direction.FORWARD, .INVERSE] {
                    let m = real ? n / 2 : n
                    let inRe: [Float] = (0..<m).map { (i: Int) -> Float in Float(sin(Double(i) * 0.61) + 0.3) }
                    let inIm: [Float] = (0..<m).map { (i: Int) -> Float in Float(cos(Double(i) * 0.23)) }
                    let input = SplitFloats(inRe, inIm)
                    let ours = SplitFloats(zeros: m), apples = SplitFloats(zeros: m)
                    let forward = direction == .FORWARD
                    if real {
                        _ComplexDSP.dftReal(input.re, input.im, ours.re, ours.im, n, forward: forward)
                    } else {
                        _ComplexDSP.dftComplex(input.re, input.im, ours.re, ours.im, n, forward: forward)
                    }
                    let made = real ? vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(n), direction) : vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(n), direction)
                    let setup = try #require(made)
                    vDSP_DFT_Execute(setup, input.re, input.im, apples.re, apples.im)
                    vDSP_DFT_DestroySetup(setup)
                    let scale: Float = (0..<m).map { (k: Int) -> Float in max(abs(apples.re[k]), abs(apples.im[k])) }.max() ?? 1
                    for k in 0..<m {
                        let dr: Float = abs(ours.re[k] - apples.re[k]), di: Float = abs(ours.im[k] - apples.im[k])
                        if max(dr, di) > 1e-4 * max(scale, 1) {
                            lines.append("DFT \(real ? "zrop" : "zop") \(n) \(forward ? "forward" : "inverse") [\(k)] ours \(ours.re[k]) \(ours.im[k]) Apple's \(apples.re[k]) \(apples.im[k])")
                        }
                    }
                }
            }
        }
        for line in lines.prefix(60) { print(line) }
        #expect(lines.isEmpty, "\(lines.count) differ")
    }

    @Test func theBiquadIsVDSPs() throws {
        // Two stable sections (a low pass and a peak), 64 samples in two calls.
        let coefficients: [Double] = [0.2, 0.4, 0.2, -0.6, 0.2, 1.1, -0.9, 0.5, -0.9, 0.6]
        let x: [Float] = (0..<64).map { (i: Int) -> Float in Float(sin(Double(i) * 0.5) + (i % 7 == 0 ? 1 : 0)) }
        var ours = [Float](repeating: 0, count: 64), apples = ours
        var ourDelay = [Float](repeating: 0, count: 6), appleDelay = ourDelay
        x.withUnsafeBufferPointer { xs in
            ours.withUnsafeMutableBufferPointer { ys in
                ourDelay.withUnsafeMutableBufferPointer { d in
                    _ComplexDSP.biquad(coefficients, 2, d.baseAddress!, xs.baseAddress!, 1, ys.baseAddress!, 1, 40)
                    _ComplexDSP.biquad(coefficients, 2, d.baseAddress!, xs.baseAddress! + 40, 1, ys.baseAddress! + 40, 1, 24)
                }
            }
        }
        let setup = try #require(vDSP_biquad_CreateSetup(coefficients, 2))
        x.withUnsafeBufferPointer { xs in
            apples.withUnsafeMutableBufferPointer { ys in
                appleDelay.withUnsafeMutableBufferPointer { d in
                    vDSP_biquad(setup, d.baseAddress!, xs.baseAddress!, 1, ys.baseAddress!, 1, 40)
                    vDSP_biquad(setup, d.baseAddress!, xs.baseAddress! + 40, 1, ys.baseAddress! + 40, 1, 24)
                }
            }
        }
        vDSP_biquad_DestroySetup(setup)
        let outputs = (0..<64).filter { !Self.close(ours[$0], apples[$0]) }
        if !outputs.isEmpty { print("BIQUAD outputs differ at \(outputs): ours \(ours) Apple's \(apples)") }
        let delays = zip(ourDelay, appleDelay).allSatisfy { Self.close($0, $1) }
        if !delays { print("BIQUAD delay ours \(ourDelay) Apple's \(appleDelay)") }
        #expect(outputs.isEmpty && delays)
    }
    #endif
}
