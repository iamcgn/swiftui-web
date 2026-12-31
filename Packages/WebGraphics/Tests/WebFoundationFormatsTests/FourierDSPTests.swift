// The Fourier transforms the `Accelerate` shadow's FFT calls run (WebFoundationFormats'
// FourierDSP.swift): sine and cosine, the complex FFT, vDSP's packed real FFT and its scale,
// magnitudes and windows; and on macOS, where Apple's vDSP is at hand, the same answers as its.
import Testing
@testable import WebFoundationFormats
import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

@Suite struct FourierDSPTests {
    /// Eight samples: a constant, a cosine at bin 1 and a sine at bin 3.
    static let signal: [Double] = (0..<8).map { (n: Int) -> Double in
        let turn: Double = Double(n) / 8
        let cosine: Double = cos(2 * Double.pi * turn)
        let sine: Double = sin(6 * Double.pi * turn)
        return 1 + cosine + 0.5 * sine
    }

    @Test func sineAndCosineAreLibms() {
        for i in -40...40 {
            let turns = Double(i) * 0.0731
            let (c, s) = _FourierDSP.cosSin(turns: turns)
            let angle: Double = 2 * Double.pi * turns
            let cosError: Double = abs(c - cos(angle)), sinError: Double = abs(s - sin(angle))
            #expect(cosError < 1e-14 && sinError < 1e-14, "\(turns)")
        }
        #expect(_FourierDSP.cosSin(turns: 0.25).cos.magnitude < 1e-15 && _FourierDSP.cosSin(turns: 0.5).cos == -1)
    }

    @Test func theComplexFFTIsTheDFT() {
        var re = Self.signal, im = [Double](repeating: 0, count: 8)
        _FourierDSP.complex(&re, &im, forward: true)
        // A constant of 1 is 8 at bin 0, the cosine 4 at bins 1 and 7, the sine ∓2i at bins 3 and 5.
        let expected: [(Double, Double)] = [(8, 0), (4, 0), (0, 0), (0, -2), (0, 0), (0, 2), (0, 0), (4, 0)]
        for k in 0..<8 { #expect(abs(re[k] - expected[k].0) < 1e-12 && abs(im[k] - expected[k].1) < 1e-12, "\(k)") }
        // The inverse sums back to 8 times the signal.
        _FourierDSP.complex(&re, &im, forward: false)
        for n in 0..<8 { #expect(abs(re[n] / 8 - Self.signal[n]) < 1e-12 && abs(im[n]) < 1e-12) }
    }

    @Test func thePackedRealFFTIsTwiceTheDFTAndRoundTripsTo2N() {
        var realp = (0..<4).map { Float(Self.signal[2 * $0]) }
        var imagp = (0..<4).map { Float(Self.signal[2 * $0 + 1]) }
        realp.withUnsafeMutableBufferPointer { r in
            imagp.withUnsafeMutableBufferPointer { i in
                _FourierDSP.realPacked(r.baseAddress!, i.baseAddress!, 1, 3, forward: true)
            }
        }
        // DC 2·8 and Nyquist 0 share the first element; bins 1 to 3 follow, doubled.
        let expected: [(Float, Float)] = [(16, 0), (8, 0), (0, 0), (0, -4)]
        for k in 0..<4 { #expect(abs(realp[k] - expected[k].0) < 1e-5 && abs(imagp[k] - expected[k].1) < 1e-5, "\(k)") }
        realp.withUnsafeMutableBufferPointer { r in
            imagp.withUnsafeMutableBufferPointer { i in
                _FourierDSP.realPacked(r.baseAddress!, i.baseAddress!, 1, 3, forward: false)
            }
        }
        for k in 0..<4 {
            #expect(abs(realp[k] / 16 - Float(Self.signal[2 * k])) < 1e-5 && abs(imagp[k] / 16 - Float(Self.signal[2 * k + 1])) < 1e-5)
        }
    }

    @Test func magnitudesAndWindows() {
        let re: [Float] = [3, 0, -1], im: [Float] = [4, 2, 0]
        var squared = [Float](repeating: 0, count: 3), plain = squared
        re.withUnsafeBufferPointer { r in
            im.withUnsafeBufferPointer { i in
                squared.withUnsafeMutableBufferPointer { _FourierDSP.magnitudes(r.baseAddress!, i.baseAddress!, 1, $0.baseAddress!, 1, 3, squared: true) }
                plain.withUnsafeMutableBufferPointer { _FourierDSP.magnitudes(r.baseAddress!, i.baseAddress!, 1, $0.baseAddress!, 1, 3, squared: false) }
            }
        }
        #expect(squared == [25, 4, 1] && plain == [5, 2, 1])
        var hann = [Double](repeating: -1, count: 8)
        hann.withUnsafeMutableBufferPointer { _FourierDSP.window(.hann(normalized: false), $0.baseAddress!, 8, half: false) }
        let expected: [Double] = (0..<8).map { (i: Int) -> Double in
            let c: Double = cos(2 * Double.pi * Double(i) / 8)
            return 0.5 * (1 - c)
        }
        #expect(zip(hann, expected).allSatisfy { abs($0 - $1) < 1e-14 })
        // Half a window fills the first (8 + 1) / 2 values and leaves the rest.
        var half = [Double](repeating: -1, count: 8)
        half.withUnsafeMutableBufferPointer { _FourierDSP.window(.hamming, $0.baseAddress!, 8, half: true) }
        #expect(abs(half[0] - 0.08) < 1e-14 && half[4] == -1)
    }

    #if canImport(Accelerate)
    @Test func theAnswersAreVDSPs() throws {
        let n = 64, log2n = vDSP_Length(6)
        let samples: [Float] = (0..<n).map { (i: Int) -> Float in
            let x = Double(i)
            let wave: Double = sin(x * 0.7) + 0.25 * cos(x * 2.1)
            return Float(wave)
        }
        // Ours.
        var ourReal = (0..<n / 2).map { samples[2 * $0] }, ourImag = (0..<n / 2).map { samples[2 * $0 + 1] }
        ourReal.withUnsafeMutableBufferPointer { r in
            ourImag.withUnsafeMutableBufferPointer { i in _FourierDSP.realPacked(r.baseAddress!, i.baseAddress!, 1, 6, forward: true) }
        }
        // Apple's.
        var real = [Float](repeating: 0, count: n / 2), imag = real
        let setup = try #require(vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)))
        defer { vDSP_destroy_fftsetup(setup) }
        real.withUnsafeMutableBufferPointer { r in
            imag.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                samples.withUnsafeBufferPointer { s in
                    s.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { vDSP_ctoz($0, 2, &split, 1, vDSP_Length(n / 2)) }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
            }
        }
        for k in 0..<n / 2 {
            #expect(abs(ourReal[k] - real[k]) < 1e-3 && abs(ourImag[k] - imag[k]) < 1e-3, "bin \(k): \(ourReal[k]) \(ourImag[k]) vs \(real[k]) \(imag[k])")
        }
        // The inverse.
        real.withUnsafeMutableBufferPointer { r in
            imag.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Inverse))
            }
        }
        ourReal.withUnsafeMutableBufferPointer { r in
            ourImag.withUnsafeMutableBufferPointer { i in _FourierDSP.realPacked(r.baseAddress!, i.baseAddress!, 1, 6, forward: false) }
        }
        for k in 0..<n / 2 { #expect(abs(ourReal[k] - real[k]) < 1e-2 && abs(ourImag[k] - imag[k]) < 1e-2, "sample \(k)") }
        // The complex FFT.
        var zr = samples, zi = samples.reversed().map { $0 }, ourR = zr.map(Double.init), ourI = zi.map(Double.init)
        zr.withUnsafeMutableBufferPointer { r in
            zi.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft_zip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
            }
        }
        _FourierDSP.complex(&ourR, &ourI, forward: true)
        for k in 0..<n { #expect(abs(Float(ourR[k]) - zr[k]) < 1e-3 && abs(Float(ourI[k]) - zi[k]) < 1e-3, "complex bin \(k)") }
        // The windows.
        let hanns: [(Int32, _FourierDSP.Window)] = [(Int32(vDSP_HANN_DENORM), .hann(normalized: false)), (Int32(vDSP_HANN_NORM), .hann(normalized: true))]
        for (flag, kind) in hanns {
            var theirs = [Float](repeating: 0, count: 10), ours = theirs
            vDSP_hann_window(&theirs, 10, flag)
            ours.withUnsafeMutableBufferPointer { _FourierDSP.window(kind, $0.baseAddress!, 10, half: false) }
            #expect(zip(ours, theirs).allSatisfy { abs($0 - $1) < 1e-5 }, "\(theirs)")
        }
        var hamming = [Float](repeating: 0, count: 10), ourHamming = hamming
        vDSP_hamm_window(&hamming, 10, 0)
        ourHamming.withUnsafeMutableBufferPointer { _FourierDSP.window(.hamming, $0.baseAddress!, 10, half: false) }
        #expect(zip(ourHamming, hamming).allSatisfy { abs($0 - $1) < 1e-5 }, "\(hamming)")
        var blackman = [Float](repeating: 0, count: 10), ourBlackman = blackman
        vDSP_blkman_window(&blackman, 10, 0)
        ourBlackman.withUnsafeMutableBufferPointer { _FourierDSP.window(.blackman, $0.baseAddress!, 10, half: false) }
        #expect(zip(ourBlackman, blackman).allSatisfy { abs($0 - $1) < 1e-5 }, "\(blackman)")
    }
    #endif
}
