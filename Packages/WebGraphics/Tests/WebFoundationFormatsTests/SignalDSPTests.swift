// The signal processing the `Accelerate` shadow's vDSP calls run (WebFoundationFormats'
// SignalDSP.swift): the logarithm, convolution and correlation, decimation, decibels,
// interpolation, thresholds and integer conversions; and on macOS, where Apple's vDSP is at
// hand, the same answers as vDSP's.
import Testing
@testable import WebFoundationFormats
#if canImport(Accelerate)
import Accelerate
#endif
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(WASILibc)
import WASILibc
#endif

@Suite struct SignalDSPTests {
    static let signal: [Float] = [1, 2, 3, 4, 5, 6, 7, 8]
    static let kernel: [Float] = [1, 0, -1]

    @Test func theLogarithmIsLibms() {
        let inputs: [Double] = [1e-300, 1e-5, 0.25, 0.7, 1, 1.4, 1.5, 2, 3, 10, 12345.678, 1e300]
        for x in inputs {
            let ours = _SignalDSP.log(x)
            let expected: Double = Self.libmLog(x)
            let error: Double = abs(ours - expected)
            #expect(error <= 1e-15 * max(1, abs(expected)), "\(x)")
        }
        #expect(_SignalDSP.log(0) == -.infinity && _SignalDSP.log(-1).isNaN && _SignalDSP.log(.infinity) == .infinity)
        #expect(abs(_SignalDSP.log10(1000) - 3) < 1e-15)
    }

    /// The platform C library's natural logarithm.
    static func libmLog(_ x: Double) -> Double {
        #if canImport(Darwin)
        return Darwin.log(x)
        #elseif canImport(Glibc)
        return Glibc.log(x)
        #else
        return WASILibc.log(x)
        #endif
    }

    @Test func convolutionAndCorrelation() {
        var correlated = [Float](repeating: 0, count: 6), convolved = correlated
        Self.signal.withUnsafeBufferPointer { a in
            Self.kernel.withUnsafeBufferPointer { f in
                correlated.withUnsafeMutableBufferPointer { c in
                    _SignalDSP.convolve(a.baseAddress!, 1, f.baseAddress!, 1, c.baseAddress!, 1, 6, 3)
                }
                // Backwards from the filter's last element.
                convolved.withUnsafeMutableBufferPointer { c in
                    _SignalDSP.convolve(a.baseAddress!, 1, f.baseAddress! + 2, -1, c.baseAddress!, 1, 6, 3)
                }
            }
        }
        // a[n] − a[n + 2], and its negative.
        #expect(correlated == [-2, -2, -2, -2, -2, -2])
        #expect(convolved == [2, 2, 2, 2, 2, 2])
        var decimated = [Float](repeating: 0, count: 3)
        let average: [Float] = [0.5, 0.5]
        Self.signal.withUnsafeBufferPointer { a in
            average.withUnsafeBufferPointer { f in
                decimated.withUnsafeMutableBufferPointer { _SignalDSP.decimate(a.baseAddress!, 3, f.baseAddress!, $0.baseAddress!, 3, 2) }
            }
        }
        #expect(decimated == [1.5, 4.5, 7.5])
    }

    @Test func decibelsInterpolationAndThresholds() {
        let levels: [Double] = [1, 10, 100, 0.5, 0]
        var power = [Double](repeating: 0, count: 5), amplitude = power
        levels.withUnsafeBufferPointer { a in
            power.withUnsafeMutableBufferPointer { _SignalDSP.decibels(a.baseAddress!, 1, 1, $0.baseAddress!, 1, 5, amplitude: false) }
            amplitude.withUnsafeMutableBufferPointer { _SignalDSP.decibels(a.baseAddress!, 1, 1, $0.baseAddress!, 1, 5, amplitude: true) }
        }
        #expect(abs(power[1] - 10) < 1e-12 && abs(power[2] - 20) < 1e-12 && power[0] == 0 && power[4] == -.infinity)
        #expect(abs(amplitude[2] - 40) < 1e-12 && abs(amplitude[3] + 6.020_599_913_279_624) < 1e-12)
        let from: [Float] = [0, 10, -4], to: [Float] = [10, 20, 4]
        var between = [Float](repeating: 0, count: 3)
        from.withUnsafeBufferPointer { a in
            to.withUnsafeBufferPointer { b in
                between.withUnsafeMutableBufferPointer { _SignalDSP.interpolate(a.baseAddress!, 1, b.baseAddress!, 1, 0.25, $0.baseAddress!, 1, 3) }
            }
        }
        #expect(between == [2.5, 12.5, -2])
        let values: [Float] = [-3, 0.5, 2, -0.25, 5]
        var clamped = values, zeroed = values, signed = values
        values.withUnsafeBufferPointer { a in
            clamped.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, 0.5, .clamp, $0.baseAddress!, 1, 5) }
            zeroed.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, 0.5, .zero, $0.baseAddress!, 1, 5) }
            signed.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, 0, .signedConstant(1), $0.baseAddress!, 1, 5) }
        }
        #expect(clamped == [0.5, 0.5, 2, 0.5, 5])
        #expect(zeroed == [0, 0.5, 2, 0, 5])
        #expect(signed == [-1, 1, 1, -1, 1])
    }

    @Test func integerConversions() {
        let samples: [Int16] = [-32768, -1, 0, 1, 32767]
        var floats = [Float](repeating: 0, count: 5)
        samples.withUnsafeBufferPointer { a in floats.withUnsafeMutableBufferPointer { _SignalDSP.float(a.baseAddress!, 1, $0.baseAddress!, 1, 5) } }
        #expect(floats == [-32768, -1, 0, 1, 32767])
        let reals: [Float] = [-2.7, -1.2, 0.4, 1.6, 40000, -40000]
        var cut = [Int16](repeating: 0, count: 6), rounded = cut
        reals.withUnsafeBufferPointer { a in
            cut.withUnsafeMutableBufferPointer { _SignalDSP.fix(a.baseAddress!, 1, $0.baseAddress!, 1, 6, rounded: false) }
            rounded.withUnsafeMutableBufferPointer { _SignalDSP.fix(a.baseAddress!, 1, $0.baseAddress!, 1, 6, rounded: true) }
        }
        #expect(cut == [-2, -1, 0, 1, 32767, -32768])
        #expect(rounded == [-3, -1, 0, 2, 32767, -32768])
    }

    #if canImport(Accelerate)
    @Test func theAnswersAreVDSPs() {
        let noise: [Float] = (0..<40).map { (i: Int) -> Float in
            let x = Double(i)
            let wave: Double = Darwin.sin(x * 0.9) * 3 + Darwin.cos(x * 0.31)
            return Float(wave)
        }
        let filter: [Float] = [0.25, -0.5, 1, 0.125, 0.75]
        // Correlation and convolution.
        for stride in [1, -1] {
            var ours = [Float](repeating: 0, count: 30), theirs = ours
            noise.withUnsafeBufferPointer { a in
                filter.withUnsafeBufferPointer { f in
                    let start = stride < 0 ? f.baseAddress! + 4 : f.baseAddress!
                    ours.withUnsafeMutableBufferPointer { _SignalDSP.convolve(a.baseAddress!, 1, start, stride, $0.baseAddress!, 1, 30, 5) }
                    vDSP_conv(a.baseAddress!, 1, start, stride, &theirs, 1, 30, 5)
                }
            }
            for i in 0..<30 { #expect(abs(ours[i] - theirs[i]) < 1e-4, "stride \(stride), \(i): \(ours[i]) vs \(theirs[i])") }
        }
        // Decimation.
        var ours = [Float](repeating: 0, count: 12), theirs = ours
        noise.withUnsafeBufferPointer { a in
            filter.withUnsafeBufferPointer { f in
                ours.withUnsafeMutableBufferPointer { _SignalDSP.decimate(a.baseAddress!, 3, f.baseAddress!, $0.baseAddress!, 12, 5) }
                vDSP_desamp(a.baseAddress!, 3, f.baseAddress!, &theirs, 12, 5)
            }
        }
        for i in 0..<12 { #expect(abs(ours[i] - theirs[i]) < 1e-4, "decimated \(i)") }
        // Decibels, as power and as amplitude.
        let magnitudes: [Float] = noise.map { abs($0) + 0.01 }
        var reference: Float = 0.5
        for flag: UInt32 in [0, 1] {
            var ourLevels = [Float](repeating: 0, count: 40), theirLevels = ourLevels
            magnitudes.withUnsafeBufferPointer { a in
                ourLevels.withUnsafeMutableBufferPointer { _SignalDSP.decibels(a.baseAddress!, 1, reference, $0.baseAddress!, 1, 40, amplitude: flag == 1) }
            }
            vDSP_vdbcon(magnitudes, 1, &reference, &theirLevels, 1, 40, flag)
            for i in 0..<40 { #expect(abs(ourLevels[i] - theirLevels[i]) < 1e-3, "dB \(flag) \(i): \(ourLevels[i]) vs \(theirLevels[i])") }
        }
        // Interpolation.
        var share: Float = 0.3
        var ourMix = [Float](repeating: 0, count: 40), theirMix = ourMix
        noise.withUnsafeBufferPointer { a in
            magnitudes.withUnsafeBufferPointer { b in
                ourMix.withUnsafeMutableBufferPointer { _SignalDSP.interpolate(a.baseAddress!, 1, b.baseAddress!, 1, share, $0.baseAddress!, 1, 40) }
            }
        }
        vDSP_vintb(noise, 1, magnitudes, 1, &share, &theirMix, 1, 40)
        for i in 0..<40 { #expect(abs(ourMix[i] - theirMix[i]) < 1e-5, "mix \(i)") }
        // Thresholds and limits.
        var low: Float = 0.5, constant: Float = 2
        var ourClamp = [Float](repeating: 0, count: 40), theirClamp = ourClamp
        var ourZero = ourClamp, theirZero = ourClamp, ourLimit = ourClamp, theirLimit = ourClamp
        noise.withUnsafeBufferPointer { a in
            ourClamp.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, low, .clamp, $0.baseAddress!, 1, 40) }
            ourZero.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, low, .zero, $0.baseAddress!, 1, 40) }
            ourLimit.withUnsafeMutableBufferPointer { _SignalDSP.threshold(a.baseAddress!, 1, low, .signedConstant(constant), $0.baseAddress!, 1, 40) }
        }
        vDSP_vthr(noise, 1, &low, &theirClamp, 1, 40)
        vDSP_vthres(noise, 1, &low, &theirZero, 1, 40)
        vDSP_vlim(noise, 1, &low, &constant, &theirLimit, 1, 40)
        #expect(ourClamp == theirClamp)
        #expect(ourZero == theirZero)
        #expect(ourLimit == theirLimit)
        // Integer conversions (no element half way between two integers).
        let scaled: [Float] = noise.map { $0 * 1000.3 }
        var ourCut = [Int16](repeating: 0, count: 40), theirCut = ourCut, ourRounded = ourCut, theirRounded = ourCut
        scaled.withUnsafeBufferPointer { a in
            ourCut.withUnsafeMutableBufferPointer { _SignalDSP.fix(a.baseAddress!, 1, $0.baseAddress!, 1, 40, rounded: false) }
            ourRounded.withUnsafeMutableBufferPointer { _SignalDSP.fix(a.baseAddress!, 1, $0.baseAddress!, 1, 40, rounded: true) }
        }
        vDSP_vfix16(scaled, 1, &theirCut, 1, 40)
        vDSP_vfixr16(scaled, 1, &theirRounded, 1, 40)
        #expect(ourCut == theirCut)
        #expect(ourRounded == theirRounded)
        var ourFloats = [Float](repeating: 0, count: 40), theirFloats = ourFloats
        theirCut.withUnsafeBufferPointer { a in ourFloats.withUnsafeMutableBufferPointer { _SignalDSP.float(a.baseAddress!, 1, $0.baseAddress!, 1, 40) } }
        vDSP_vflt16(theirCut, 1, &theirFloats, 1, 40)
        #expect(ourFloats == theirFloats)
    }
    #endif
}
