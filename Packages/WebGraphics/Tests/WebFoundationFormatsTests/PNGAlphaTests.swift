// The PNG alpha masks the `CoreText` shadow reads glyph outlines from (PNGAlpha.swift): an RGBA
// image whose rows use each of PNG's five filters reads back to its alpha, a gray image with
// alpha too, an image without alpha is covered everywhere, what this can't read is nil, and the
// covered runs are each row's opaque stretches.
import Testing
@testable import WebFoundationFormats

@Suite struct PNGAlphaTests {
    /// A PNG of `pixels` (rows of `channels`-byte pixels) in `colorType`, row `y` filtered with
    /// filter `filters[y % filters.count]`.
    static func png(width: Int, height: Int, colorType: UInt8, channels: Int, pixels: [UInt8], filters: [UInt8]) -> [UInt8] {
        let stride = width * channels
        var raw: [UInt8] = []
        var previous = [UInt8](repeating: 0, count: stride)
        for y in 0..<height {
            let row = Array(pixels[(y * stride)..<((y + 1) * stride)])
            let filter = filters[y % filters.count]
            raw.append(filter)
            for x in 0..<stride {
                let left = x >= channels ? row[x - channels] : 0
                let up = previous[x]
                let upLeft = x >= channels ? previous[x - channels] : 0
                let predicted: UInt8
                switch filter {
                case 1: predicted = left
                case 2: predicted = up
                case 3: predicted = UInt8((Int(left) + Int(up)) / 2)
                case 4: predicted = _PNGAlphaMask.paeth(left, up, upLeft)
                default: predicted = 0
                }
                raw.append(row[x] &- predicted)
            }
            previous = row
        }
        func be(_ v: Int) -> [UInt8] { [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
        func chunk(_ type: String, _ data: [UInt8]) -> [UInt8] {
            let body = Array(type.utf8) + data
            return be(data.count) + body + be(Int(_zlibCRC32(0, body)))
        }
        return [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            + chunk("IHDR", be(width) + be(height) + [8, colorType, 0, 0, 0])
            + chunk("IDAT", _zlibEncode(raw, wrapper: .zlib))
            + chunk("IEND", [])
    }

    @Test func rgbaReadsBackThroughEveryFilter() throws {
        let width = 7, height = 10
        var pixels: [UInt8] = []
        var alpha: [UInt8] = []
        for y in 0..<height {
            for x in 0..<width {
                let a = UInt8((x * 37 + y * 53) % 256)
                pixels += [UInt8(x * 30), UInt8(y * 20), UInt8((x + y) * 9), a]
                alpha.append(a)
            }
        }
        let file = Self.png(width: width, height: height, colorType: 6, channels: 4, pixels: pixels, filters: [0, 1, 2, 3, 4])
        let mask = try #require(_PNGAlphaMask(png: file))
        #expect(mask == _PNGAlphaMask(width: width, height: height, alpha: alpha))
    }

    @Test func grayWithAlphaAndOpaqueTypes() throws {
        let gray = Self.png(width: 2, height: 2, colorType: 4, channels: 2, pixels: [10, 0, 20, 255, 30, 128, 40, 7], filters: [4, 3])
        #expect(_PNGAlphaMask(png: gray)?.alpha == [0, 255, 128, 7])
        let rgb = Self.png(width: 2, height: 1, colorType: 2, channels: 3, pixels: [1, 2, 3, 4, 5, 6], filters: [1])
        #expect(_PNGAlphaMask(png: rgb)?.alpha == [255, 255])
    }

    @Test func whatItCannotReadIsNil() {
        #expect(_PNGAlphaMask(png: []) == nil)
        #expect(_PNGAlphaMask(png: Array("not a png at all".utf8)) == nil)
        var palette = Self.png(width: 1, height: 1, colorType: 3, channels: 1, pixels: [0], filters: [0])
        #expect(_PNGAlphaMask(png: palette) == nil)
        palette = Self.png(width: 1, height: 1, colorType: 6, channels: 4, pixels: [0, 0, 0, 0], filters: [0])
        #expect(_PNGAlphaMask(png: Array(palette.prefix(40))) == nil)  // the stream cut short
    }

    @Test func coveredRunsAreEachRowsOpaqueStretches() {
        let mask = _PNGAlphaMask(width: 5, height: 2, alpha: [0, 255, 200, 0, 255,
                                                             127, 128, 0, 0, 0])
        let runs = mask.coveredRuns().map { [$0.row, $0.start, $0.end] }
        #expect(runs == [[0, 1, 3], [0, 4, 5], [1, 1, 2]])
    }
}
