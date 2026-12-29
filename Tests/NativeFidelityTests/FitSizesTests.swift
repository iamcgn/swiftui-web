#if canImport(AppKit)
import CoreGraphics
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebNative

/// The size `minimumScaleFactor` settles on, with Core Text's widths: a 61-character line asked of
/// SwiftUI on macOS 27.0.1 (two agreeing captures, 2026-12-28; Docs/elements/Text.md, which also
/// lists the two rows cut at their minimum, whose widths differ here).
@Suite @MainActor struct FitSizesTests {
    @Test func fittedWidthsAreSwiftUIs() {
        let string = "The quick brown fox jumps over the lazy dog and runs far away"
        // Frame width, font size, minimum scale, and SwiftUI's width and height.
        let cases: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (380, 13, 0.1, 374.5, 15), (340, 13, 0.1, 336.5, 14), (300, 13, 0.1, 297, 12),
            (260, 13, 0.1, 256.5, 10), (200, 13, 0.1, 200, 8), (140, 13, 0.1, 136.5, 5),
            (100, 13, 0.1, 96.5, 4), (300, 13.1, 0.1, 297, 12), (300, 20.4, 0.1, 297, 12),
            (300, 13, 0.75, 297, 12), (300, 13, 0.5, 297, 12),
        ]
        let engine = CoreTextEngine()
        for (frame, size, minimum, width, height) in cases {
            let font = ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: nil)
            let layout = engine.layout([StyledRun(string, font: font)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: minimum), width: frame)
            #expect(layout.size == CGSize(width: width, height: height), "\(size) pt in \(frame), minimum \(minimum)")
        }
    }
}
#endif
