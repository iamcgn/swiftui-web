// Core Image's barcode generators beyond QR codes (Docs/elements/CoreImage.md):
// `CICode128BarcodeGenerator` draws WebFoundationFormats' Code 128 modules one pixel wide,
// black on white, `inputBarcodeHeight` tall, with `inputQuietSpace` white pixels all round.
// The bars are held to Apple's by WebFoundationFormatsTests on macOS.

#if !canImport(CoreGraphics) || os(WASI)
import WebFoundation
import WebFoundationFormats
import WebGraphics

extension CIFilter {
    static func barcodeKinds() -> [String: Kind] {
        [
            "CICode128BarcodeGenerator": Kind(category: kCICategoryGenerator, defaults: ["inputQuietSpace": 10.0, "inputBarcodeHeight": 32.0]) { f in
                guard let message = f.value(forKey: "inputMessage") as? Data,
                      let modules = _Code128.modules([UInt8](message)) else { return nil }
                let quiet = max(0, Int(f.number("inputQuietSpace").rounded()))
                let barHeight = max(1, Int(f.number("inputBarcodeHeight").rounded()))
                let width = modules.count + 2 * quiet, height = barHeight + 2 * quiet
                var pixels = [UInt8](repeating: 255, count: width * height * 4)
                for y in quiet..<(quiet + barHeight) {
                    for (x, dark) in modules.enumerated() where dark {
                        let i = (y * width + x + quiet) * 4
                        pixels[i] = 0
                        pixels[i + 1] = 0
                        pixels[i + 2] = 0
                    }
                }
                return CIImage(cgImage: CGImage(_content: .bitmap(DisplayBitmap(width: width, height: height, pixels: pixels))))
            },
        ]
    }
}
#endif
