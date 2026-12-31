// Code 128 barcodes (WebFoundationFormats' Code128.swift): the code sets the encoder picks, the
// check symbol, the bars read back through the symbol table, and on macOS, where Apple's Core
// Image is at hand, the same bars as `CICode128BarcodeGenerator` draws.
import Testing
@testable import WebFoundationFormats
#if canImport(CoreImage)
import CoreImage
import CoreGraphics
#endif

@Suite struct Code128Tests {
    /// The symbol values that `modules` reads back, through the pattern table.
    static func read(_ modules: [Bool]) -> [Int] {
        var widths: [Int] = []
        var run = 0
        for (k, dark) in modules.enumerated() {
            run += 1
            if k + 1 == modules.count || modules[k + 1] != dark {
                widths.append(run)
                run = 0
            }
        }
        var values: [Int] = []
        var k = 0
        while k + 6 <= widths.count - 7 {
            let pattern = widths[k..<(k + 6)].map(String.init).joined()
            values.append(_Code128.patterns.firstIndex(of: pattern) ?? -1)
            k += 6
        }
        return values
    }

    @Test func theCodeSets() throws {
        // Digits only: pairs in code set C.
        let digits = try #require(_Code128.values(Array("123456".utf8)))
        let digitsExpected: [Int] = [105, 12, 34, 56]
        #expect(Array(digits.dropLast()) == digitsExpected)
        // Letters and a short digit run: code set B throughout.
        let mixed = try #require(_Code128.values(Array("AB12".utf8)))
        let mixedExpected: [Int] = [104, 33, 34, 17, 18]
        #expect(Array(mixed.dropLast()) == mixedExpected)
        // A long run of digits after letters switches to C, and back to B after it.
        let switching = try #require(_Code128.values(Array("X123456Y".utf8)))
        let switchingExpected: [Int] = [104, 56, 99, 12, 34, 56, 100, 57]
        #expect(Array(switching.dropLast()) == switchingExpected)
        // A control character starts code set A.
        let control = try #require(_Code128.values([9, 65]))
        let controlExpected: [Int] = [103, 73, 33]
        #expect(Array(control.dropLast()) == controlExpected)
        // An odd run of digits at the start: one digit in B, then pairs.
        let odd = try #require(_Code128.values(Array("12345".utf8)))
        let oddExpected: [Int] = [104, 17, 99, 23, 45]
        #expect(Array(odd.dropLast()) == oddExpected)
        let empty: [UInt8] = [], wide: [UInt8] = [200]
        #expect(_Code128.values(empty) == nil)
        #expect(_Code128.values(wide) == nil)
    }

    @Test func theCheckSymbolAndTheBars() throws {
        let values = try #require(_Code128.values(Array("AB12".utf8)))
        // (104 + 33 + 2 × 34 + 3 × 17 + 4 × 18) mod 103.
        let weighted: Int = 104 + 33 + 2 * 34 + 3 * 17 + 4 * 18
        #expect(values.last == weighted % 103)
        let modules = try #require(_Code128.modules(Array("AB12".utf8)))
        let expectedCount: Int = values.count * 11 + 13
        #expect(modules.count == expectedCount)
        #expect(modules.first == true)
        #expect(modules.last == true)
        #expect(Self.read(modules) == values)
        // Every symbol is 11 modules with an even number of them dark.
        for pattern in _Code128.patterns {
            let widths: [Int] = pattern.map { (c: Character) -> Int in Int(String(c))! }
            let total: Int = widths.reduce(0, +)
            let bars: Int = widths[0] + widths[2] + widths[4]
            #expect(total == 11, "\(pattern)")
            #expect(bars % 2 == 0, "\(pattern)")
        }
        #expect(Set(_Code128.patterns).count == 106)
    }

    #if canImport(CoreImage)
    /// The dark pixels across the middle row of Apple's barcode, and the image's size.
    static func applesBars(_ message: String) throws -> (dark: [Bool], width: Int, height: Int) {
        let made: CIFilter? = CIFilter(name: "CICode128BarcodeGenerator")
        let filter = try #require(made)
        filter.setValue(Data(message.utf8), forKey: "inputMessage")
        let output: CIImage? = filter.outputImage
        let image = try #require(output)
        let width = Int(image.extent.width), height = Int(image.extent.height)
        let drawn: CGImage? = CIContext().createCGImage(image, from: image.extent)
        let picture = try #require(drawn)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let info: UInt32 = CGImageAlphaInfo.premultipliedLast.rawValue
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: info)
            context?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let row = height / 2
        let dark: [Bool] = (0..<width).map { (x: Int) -> Bool in bytes[(row * width + x) * 4] < 128 }
        return (dark, width, height)
    }

    @Test(arguments: ["AB12", "Hello, World!", "1234567890", "X123456Y", "abc123def4567", "0", "SKU-00042-7"])
    func theBarsAreCoreImages(_ message: String) throws {
        let apple = try Self.applesBars(message)
        let ours = try #require(_Code128.modules(Array(message.utf8)))
        let first = try #require(apple.dark.firstIndex(of: true)), last = try #require(apple.dark.lastIndex(of: true))
        let theirs = Array(apple.dark[first...last])
        #expect(theirs == ours, "\(message): Apple's values \(Self.read(theirs)), ours \(Self.read(ours))")
        // The default quiet space of 7 on each side and the default 32-pixel bar height.
        let ourWidth: Int = ours.count + 14
        #expect(first == 7, "\(message): bars from \(first)")
        #expect(apple.width == ourWidth, "\(message): \(apple.width) × \(apple.height)")
        #expect(apple.height == 46, "\(message): \(apple.width) × \(apple.height)")
    }
    #endif
}
