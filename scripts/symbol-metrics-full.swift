// Measures the layout size of every SF Symbol in the system catalog (CoreGlyphs's
// symbol_order.plist, plus the legacy aliases of name_aliases.strings) at the variants of `SystemSymbolMetricsTable` — the macOS text-style
// point sizes at the regular weight, 13 pt semibold and bold, 13 pt at the small and large image
// scales, then iOS's 20, 28 and 34 pt, the 17 pt weights and image scales, and 36 pt — through SwiftUI in an offscreen `NSHostingView`, the way the `symbol/catalog-*`
// goldens are measured (a mark on each row's first baseline gives the descent). Writes
// `Fixtures/Goldens/symbol/metrics-full.txt`: one line per symbol, `name` then
// `width height descent` per variant, half points.
//
//     xcrun swiftc -O scripts/symbol-metrics-full.swift -o .build/symbol-metrics-full && .build/symbol-metrics-full
import AppKit
import SwiftUI

struct ProbeKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { $1 } }
}

@MainActor final class Collector { var frames: [String: CGRect] = [:] }

extension View {
    func probe(_ name: String) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: ProbeKey.self, value: [name: g.frame(in: .named("root"))]) })
    }
}

struct Variant {
    let key: String
    let size: CGFloat
    let weight: Font.Weight?
    let scale: Image.Scale
}

// The first twelve are the table's original columns; the rest were added for iOS's text styles
// (title3 20, title 28, large title 34) and for the weights and image scales at the 17 pt body.
let variants: [Variant] = [10, 11, 12, 13, 15, 17, 22, 26].map { Variant(key: "\($0)", size: CGFloat($0), weight: nil, scale: .medium) } + [
    Variant(key: "13-semibold", size: 13, weight: .semibold, scale: .medium), Variant(key: "13-bold", size: 13, weight: .bold, scale: .medium),
    Variant(key: "13-small", size: 13, weight: nil, scale: .small), Variant(key: "13-large", size: 13, weight: nil, scale: .large),
] + [20, 28, 34].map { Variant(key: "\($0)", size: CGFloat($0), weight: nil, scale: .medium) } + [
    Variant(key: "17-light", size: 17, weight: .light, scale: .medium), Variant(key: "17-medium", size: 17, weight: .medium, scale: .medium),
    Variant(key: "17-semibold", size: 17, weight: .semibold, scale: .medium), Variant(key: "17-bold", size: 17, weight: .bold, scale: .medium),
    Variant(key: "17-heavy", size: 17, weight: .heavy, scale: .medium),
    Variant(key: "17-small", size: 17, weight: nil, scale: .small), Variant(key: "17-large", size: 17, weight: nil, scale: .large),
    // The icon of macOS's ContentUnavailableView.
    Variant(key: "36", size: 36, weight: nil, scale: .medium),
]

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let glyphs = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/"
// The catalog's names, then the legacy aliases SwiftUI still accepts (`doc` for `document`),
// skipping the hashed internal ones.
let catalog = NSArray(contentsOfFile: glyphs + "symbol_order.plist") as? [String] ?? []
let aliases = (NSDictionary(contentsOfFile: glyphs + "name_aliases.strings") as? [String: String] ?? [:]).keys
    .filter { $0.count < 32 && !$0.hasPrefix("_") && !catalog.contains($0) }.sorted()
let order = catalog + aliases
/// Lays out `names` in rows of ten at `variant` and returns each symbol's (width, height, descent).
@MainActor func measure(_ names: [String], _ variant: Variant) -> [String: (CGFloat, CGFloat, CGFloat)] {
    let collector = Collector()
    let rows = stride(from: 0, to: names.count, by: 10).map { Array(names[$0..<min($0 + 10, names.count)]) }
    let view = AnyView(VStack(alignment: .leading, spacing: 4) {
        ForEach(Array(rows.enumerated()), id: \.offset) { row in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Star")
                // A zero-height mark on the row's first baseline: where the symbols' descent is read from.
                Color.clear.frame(width: 1, height: 0).alignmentGuide(.firstTextBaseline) { _ in 0 }.probe("row\(row.offset)")
                ForEach(row.element, id: \.self) { name in Image(systemName: name).probe(name) }
            }
        }
    }
    .font(.system(size: variant.size))
    .fontWeight(variant.weight)
    .imageScale(variant.scale)
    .coordinateSpace(name: "root")
    .onPreferenceChange(ProbeKey.self) { collector.frames = $0 }
    .environment(\.locale, Locale(identifier: "en_US"))
    .dynamicTypeSize(.large))
    let hosting = NSHostingView(rootView: view)
    hosting.frame = CGRect(x: 0, y: 0, width: 1400, height: 2400)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    var result: [String: (CGFloat, CGFloat, CGFloat)] = [:]
    for (index, row) in rows.enumerated() {
        guard let mark = collector.frames["row\(index)"] else { continue }
        let rowBaseline = mark.minY
        for name in row {
            guard let frame = collector.frames[name] else { continue }
            func half(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
            result[name] = (half(frame.width), half(frame.height), half(frame.maxY - rowBaseline))
        }
    }
    return result
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
Task { @MainActor in
    // One process per variant: SwiftUI's graph does not give back what 9,000 symbols took, and
    // it runs out of room after about seventeen variants in one process.
    if let flag = CommandLine.arguments.firstIndex(of: "--variant"), let index = Int(CommandLine.arguments[flag + 1]) {
        var out = ""
        for start in stride(from: 0, to: order.count, by: 200) {
            let names = Array(order[start..<min(start + 200, order.count)])
            let measured = measure(names, variants[index])
            for name in names {
                guard let m = measured[name] else { continue }
                out += "\(name) \(m.0) \(m.1) \(m.2)\n"
            }
        }
        FileHandle.standardOutput.write(out.data(using: .utf8)!)
        exit(0)
    }
    var table: [String: [CGFloat]] = [:]
    for (index, variant) in variants.enumerated() {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        child.arguments = ["--variant", "\(index)"]
        let pipe = Pipe()
        child.standardOutput = pipe
        try! child.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        child.waitUntilExit()
        guard child.terminationStatus == 0 else { fatalError("variant \(variant.key) failed") }
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 4 else { continue }
            table[String(parts[0]), default: []] += parts.dropFirst().compactMap { Double($0).map { CGFloat($0) } }
        }
        FileHandle.standardError.write("\(variant.key): \(table.count) symbols\n".data(using: .utf8)!)
    }
    func fmt(_ v: CGFloat) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%g", Double(v)) }
    var lines: [String] = []
    for name in order {
        guard let values = table[name], values.count == variants.count * 3 else { continue }
        lines.append(([name] + values.map(fmt)).joined(separator: " "))
    }
    let out = root.appendingPathComponent("Fixtures/Goldens/symbol/metrics-full.txt")
    try! (lines.joined(separator: "\n") + "\n").write(to: out, atomically: true, encoding: .utf8)
    print("wrote \(lines.count) symbols to \(out.path)")
    exit(0)
}
app.run()
