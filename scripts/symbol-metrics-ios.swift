// Prints the layout size and descent of SF Symbols on iOS at one variant of
// `SystemSymbolMetricsTable`. `scripts/symbol-metrics-ios.py` compiles and runs it in a simulator:
//
//     symbol-metrics-ios <names file> <point size> <weight or -> <small|medium|large>
//
// One line per symbol: name, width, height and how far the frame's bottom sits below the baseline,
// as a `Layout` reads them from the subview's dimensions.
import SwiftUI
import UIKit

nonisolated(unsafe) var measured: [String: String] = [:]

struct Ask: Layout {
    let names: [String]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        for (name, subview) in zip(names, subviews) {
            let d = subview.dimensions(in: .unspecified)
            measured[name] = [d.width, d.height, d.height - d[VerticalAlignment.firstTextBaseline]].map { String(format: "%g", Double($0)) }.joined(separator: " ")
        }
        return CGSize(width: 10, height: 10)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

let arguments = CommandLine.arguments
let names = try! String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n").map(String.init)
let weights: [String: Font.Weight] = ["light": .light, "medium": .medium, "semibold": .semibold, "bold": .bold, "heavy": .heavy]
let scales: [String: Image.Scale] = ["small": .small, "medium": .medium, "large": .large]

MainActor.assumeIsolated {
    for start in stride(from: 0, to: names.count, by: 60) {
        let part = Array(names[start..<min(start + 60, names.count)])
        let view = Ask(names: part) { ForEach(part, id: \.self) { Image(systemName: $0) } }
            .font(.system(size: Double(arguments[2])!)).fontWeight(weights[arguments[3]]).imageScale(scales[arguments[4]]!)
            .environment(\.displayScale, 2)
        _ = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 500, height: 500))
    }
    for name in names { print(name, measured[name] ?? "-") }
}
