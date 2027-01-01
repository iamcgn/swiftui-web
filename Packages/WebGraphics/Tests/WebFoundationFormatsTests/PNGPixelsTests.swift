// A PNG's pixels (PNGPixels.swift), for images drawn into caller memory: RGBA through every
// filter comes back premultiplied, grey and 16-bit channels scale to 8 bits, a 2-bit palette
// with its transparency reads, and what this can't read is nil.
import Testing
@testable import WebFoundationFormats

@Suite struct PNGPixelsTests {
    @Test func rgbaReadsBackPremultipliedThroughEveryFilter() throws {
        let width = 7, height = 10
        var pixels: [UInt8] = []
        var expected: [UInt8] = []
        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b, a) = (x * 30, y * 20, (x + y) * 9, (x * 37 + y * 53) % 256)
                pixels += [UInt8(r), UInt8(g), UInt8(b), UInt8(a)]
                expected += [UInt8((r * a + 127) / 255), UInt8((g * a + 127) / 255), UInt8((b * a + 127) / 255), UInt8(a)]
            }
        }
        let file = PNGAlphaTests.png(width: width, height: height, colorType: 6, channels: 4, pixels: pixels, filters: [0, 1, 2, 3, 4])
        let read = try #require(_PNGPixels(png: file))
        #expect(read == _PNGPixels(width: width, height: height, rgba: expected))
    }

    @Test func greyIsOpaqueGrey() throws {
        let file = PNGAlphaTests.png(width: 2, height: 2, colorType: 0, channels: 1, pixels: [10, 20, 30, 40], filters: [0, 2])
        let read = try #require(_PNGPixels(png: file))
        #expect(read.rgba == [10, 10, 10, 255, 20, 20, 20, 255, 30, 30, 30, 255, 40, 40, 40, 255])
    }

    /// Three pixels of a 2-bit palette (red, green, blue) whose green is half transparent.
    @Test func aPaletteReadsWithItsTransparency() throws {
        let file: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 3, 0, 0, 0, 1, 2, 3, 0, 0, 0,
            102, 142, 252, 39, 0, 0, 0, 9, 80, 76, 84, 69, 255, 0, 0, 0, 255, 0, 0, 0, 255, 45, 74, 205, 138, 0, 0, 0, 2, 116, 82,
            78, 83, 255, 128, 8, 15, 179, 106, 0, 0, 0, 10, 73, 68, 65, 84, 120, 156, 99, 144, 0, 0, 0, 26, 0, 25, 45, 136, 244, 54,
            0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130]
        let read = try #require(_PNGPixels(png: file))
        #expect(read.width == 3 && read.height == 1)
        #expect(read.rgba == [255, 0, 0, 255, 0, 128, 0, 128, 0, 0, 255, 255])
    }

    @Test func whatItCantReadIsNil() {
        #expect(_PNGPixels(png: [1, 2, 3]) == nil)
        var interlaced = PNGAlphaTests.png(width: 1, height: 1, colorType: 0, channels: 1, pixels: [0], filters: [0])
        interlaced[28] = 1  // IHDR's interlace byte
        #expect(_PNGPixels(png: interlaced) == nil)
    }
}
