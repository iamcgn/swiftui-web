// Measures how SwiftUI draws every SF Symbol with a stand-in glyph (the names of
// `SystemSymbolGlyphs.swift`) under a variable value: each is rendered by `ImageRenderer` at
// 52 pt and 2×, plain and at the values 0, 0.02 … 1. A symbol whose drawing at 0 equals the
// plain one has no variable layers. For the others the distinct drawings are its levels: what
// is lit at each (the pixels as opaque as in the plain symbol) and how faint the rest is.
// Writes `Fixtures/Goldens/symbol/variable.txt`: one line per variable symbol, `name`, the
// number of variable layers, the alpha of the unlit part in thousandths, then for the levels
// 0 … layers the box of the lit part in thousandths of the plain symbol's ink box
// (`x0 y0 x1 y1`, `-` when nothing is lit), and `!` at the end when a level starts at a value
// other than just above (level − 1) / layers.
//
//     xcrun swiftc -O scripts/symbol-variable.swift -o .build/symbol-variable && .build/symbol-variable
import AppKit
import SwiftUI

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let source = try! String(contentsOf: root.appendingPathComponent("Packages/WebGraphics/Sources/WebGraphics/Text/SystemSymbolGlyphs.swift"), encoding: .utf8)
var names: [String] = []
for line in source.split(separator: "\n") {
    let parts = line.split(separator: "|")
    if parts.count == 3, Int(parts[2]) != nil, !parts[0].contains(" ") { names.append(String(parts[0])) }
}

struct Shot { var width = 0, height = 0, alpha: [UInt8] = [] }

@MainActor func shot(_ name: String, _ value: Double?) -> Shot? {
    let image = value.map { Image(systemName: name, variableValue: $0) } ?? Image(systemName: name)
    let renderer = ImageRenderer(content: image.font(.system(size: 52)).foregroundStyle(.black))
    renderer.scale = 2
    guard let cg = renderer.cgImage, cg.width > 0, cg.height > 0 else { return nil }
    var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
    guard let context = CGContext(data: &pixels, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    return Shot(width: cg.width, height: cg.height, alpha: stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] })
}

/// The box of the pixels half covered or more, as (x0, y0, x1, y1) in pixels, or nil.
func box(_ shot: Shot, where include: (Int) -> Bool) -> (Int, Int, Int, Int)? {
    var x0 = shot.width, y0 = shot.height, x1 = -1, y1 = -1
    for y in 0..<shot.height {
        for x in 0..<shot.width where include(y * shot.width + x) {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        }
    }
    return x1 >= x0 ? (x0, y0, x1 + 1, y1 + 1) : nil
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
Task { @MainActor in
    var lines: [String] = []
    var plainCount = 0
    for name in names {
        guard NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, let full = shot(name, nil), let none = shot(name, 0) else { continue }
        guard none.alpha != full.alpha, none.width == full.width, none.height == full.height else { plainCount += 1; continue }
        guard let ink = box(full, where: { full.alpha[$0] >= 128 }) else { continue }
        // The distinct drawings over the values, with the first value each shows at.
        var levels: [(value: Double, shot: Shot)] = [(0, none)]
        for step in 1...50 {
            let value = Double(step) / 50
            guard let next = shot(name, value), next.width == full.width else { continue }
            if next.alpha != levels[levels.count - 1].shot.alpha { levels.append((value, next)) }
        }
        let layers = levels.count - 1
        guard layers >= 1 else { continue }
        var dim: [Int: Int] = [:]
        for index in 0..<full.alpha.count where full.alpha[index] == 255 && none.alpha[index] < 250 { dim[Int(none.alpha[index]), default: 0] += 1 }
        let faint = dim.max { $0.value < $1.value }?.key ?? 0
        var fields = [name, String(layers), String(Int((Double(faint) / 255 * 1000).rounded()))]
        var regular = true
        for (index, level) in levels.enumerated() {
            if index > 0 {
                // Level k shows from just above (k − 1) / layers: the first step of 0.02 past it.
                let expected = (Double((index - 1) * 50) / Double(layers)).rounded(.down) / 50 + 0.02
                if abs(level.value - expected) > 0.001 { regular = false }
            }
            if let lit = box(level.shot, where: { full.alpha[$0] == 255 && level.shot.alpha[$0] >= 250 }) {
                func share(_ v: Int, _ low: Int, _ high: Int) -> Int { Int((Double(v - low) / Double(max(high - low, 1)) * 1000).rounded()) }
                fields.append("\(share(lit.0, ink.0, ink.2)) \(share(lit.1, ink.1, ink.3)) \(share(lit.2, ink.0, ink.2)) \(share(lit.3, ink.1, ink.3))")
            } else {
                fields.append("-")
            }
        }
        lines.append(fields.joined(separator: " | ") + (regular ? "" : " | !"))
    }
    let out = root.appendingPathComponent("Fixtures/Goldens/symbol/variable.txt")
    try! (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
    print("wrote \(lines.count) variable symbols to \(out.path); \(plainCount) of \(names.count) names draw the same at any value")
    exit(0)
}
app.run()
