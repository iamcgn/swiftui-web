// Measures where the ink of every SF Symbol with a stand-in glyph (the names of
// `SystemSymbolGlyphs.swift`) sits inside its layout frame: each is rendered by SwiftUI's
// `ImageRenderer` at 52 pt (four times the 13 pt body size, so the half-point rounding of the
// frame hardly counts) and 2×, at the regular, semibold and bold weights, and the bounds of the
// pixels with any ink are read back. Writes `Fixtures/Goldens/symbol/ink.txt`: one line per
// symbol, `name`, then per weight `width height left top right bottom coverage`: the frame in
// points, the ink's edges in points from the frame's left and top, and the share of the frame's
// area that is inked (alpha summed), in thousandths.
//
//     xcrun swiftc -O scripts/symbol-ink.swift -o .build/symbol-ink && .build/symbol-ink
import AppKit
import SwiftUI

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let source = try! String(contentsOf: root.appendingPathComponent("Packages/WebGraphics/Sources/WebGraphics/Text/SystemSymbolGlyphs.swift"), encoding: .utf8)
var names: [String] = []
for line in source.split(separator: "\n") {
    let parts = line.split(separator: "|")
    if parts.count == 3, Int(parts[2]) != nil, !parts[0].contains(" ") { names.append(String(parts[0])) }
}

let pointSize: CGFloat = 52
let weights: [Font.Weight] = [.regular, .semibold, .bold]

@MainActor func measure(_ name: String, _ weight: Font.Weight) -> [Double]? {
    guard NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil else { return nil }
    let renderer = ImageRenderer(content: Image(systemName: name).font(.system(size: pointSize, weight: weight)).foregroundStyle(.black))
    renderer.scale = 2
    guard let image = renderer.cgImage, image.width > 0, image.height > 0 else { return nil }
    let width = image.width, height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    var x0 = width, y0 = height, x1 = -1, y1 = -1, sum = 0
    for y in 0..<height {
        for x in 0..<width {
            let alpha = Int(pixels[(y * width + x) * 4 + 3])
            sum += alpha
            // Half covered or more: the edge of the ink, not its antialiasing.
            guard alpha >= 128 else { continue }
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        }
    }
    guard x1 >= x0 else { return nil }
    return [Double(width) / 2, Double(height) / 2, Double(x0) / 2, Double(y0) / 2, Double(x1 + 1) / 2, Double(y1 + 1) / 2,
            (Double(sum) / 255 / Double(width * height) * 1000).rounded()]
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
Task { @MainActor in
    var lines: [String] = []
    var missing: [String] = []
    func fmt(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%g", v) }
    for name in names {
        var values: [Double] = []
        for weight in weights {
            guard let m = measure(name, weight) else { values = []; break }
            values += m
        }
        if values.isEmpty { missing.append(name) } else { lines.append(([name] + values.map(fmt)).joined(separator: " ")) }
    }
    let out = root.appendingPathComponent("Fixtures/Goldens/symbol/ink.txt")
    try! (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
    print("wrote \(lines.count) symbols to \(out.path); \(missing.count) of \(names.count) names are not symbols of this system")
    exit(0)
}
app.run()
