// Where a stand-in glyph is drawn in its symbol's frame: fitted to the part of the frame the
// SF Symbol's ink covers (`SystemSymbolInk`, measured by scripts/symbol-ink.swift), stroked as
// heavily as SF Symbols are at that size and weight. Pixels against SwiftUI are in
// NativePixelTests (symbol/ink).
import Testing
import SwiftUI
import SwiftUIWebCore
import WebGraphics

#if !os(WASI)
@Suite @MainActor struct SymbolInkTests {
    private func placement(_ name: String, in bounds: CGRect, weight: Int = 400) -> (ink: CGRect, lineWidth: CGFloat, scale: CGSize, origin: CGPoint)? {
        SystemSymbolGlyphs.glyph(named: name).map { _SymbolPainter.placement(of: $0, in: bounds, weight: weight) }
    }

    private func close(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 0.01) -> Bool { abs(a - b) <= tolerance }

    @Test func theTableHoldsTheMeasuredInk() {
        // A star at 52 pt is 67 × 63.5 with its ink from (5.5, 4.5) to (61.5, 58.5).
        #expect(SystemSymbolInk.ink(named: "star") == SymbolInk(width: 67, height: 63.5, left: 5.5, top: 4.5, right: 61.5, bottom: 58.5))
        #expect(SystemSymbolInk.ink(named: "minus") == SymbolInk(width: 55, height: 14, left: 6.5, top: 4.5, right: 48.5, bottom: 9))
        #expect(SystemSymbolInk.ink(named: "not.a.symbol") == nil)
        #expect(SystemSymbolInk.count > 1500)
        // The glyph lookup carries it.
        #expect(SystemSymbolGlyphs.glyph(named: "star")?.0.ink == SystemSymbolInk.ink(named: "star"))
    }

    @Test func aGlyphIsFittedToTheInkNotTheFrame() throws {
        // The 13 pt star's 16.5 × 16 frame: the ink is the measured share of it.
        let frame = CGRect(x: 100, y: 50, width: 16.5, height: 16)
        let star = try #require(placement("star", in: frame))
        #expect(close(star.ink.minX, 100 + 16.5 * 5.5 / 67) && close(star.ink.maxX, 100 + 16.5 * 61.5 / 67))
        #expect(close(star.ink.minY, 50 + 16 * 4.5 / 63.5) && close(star.ink.maxY, 50 + 16 * 58.5 / 63.5))
        // The stroke: 4.4 pt at 52 pt, so about a quarter of that here (the frame is a quarter the size).
        #expect(close(star.lineWidth, 4.4 * (16.5 / 67 * 16 / 63.5).squareRoot(), 0.001))
        // The outline's centre lines, half a stroke inside the ink on every side; the star is
        // stretched (under the limit) to reach all four.
        let outline = try #require(SystemSymbolGlyphs.glyph(named: "star")).1.bounds
        let left = star.origin.x + CGFloat(outline.0 + 1) * star.scale.width, right = star.origin.x + CGFloat(outline.2 - 1) * star.scale.width
        let top = star.origin.y + CGFloat(outline.1 + 1) * star.scale.height, bottom = star.origin.y + CGFloat(outline.3 - 1) * star.scale.height
        #expect(close(left - star.lineWidth / 2, star.ink.minX, 0.02) && close(right + star.lineWidth / 2, star.ink.maxX, 0.02))
        #expect(close(top - star.lineWidth / 2, star.ink.minY, 0.02) && close(bottom + star.lineWidth / 2, star.ink.maxY, 0.02))
        #expect(max(star.scale.width, star.scale.height) / min(star.scale.width, star.scale.height) <= _SymbolPainter.stretchLimit + 1e-9)
    }

    @Test func strokesFollowTheWeightAndTheSize() throws {
        let frame = CGRect(x: 0, y: 0, width: 67, height: 63.5)
        #expect(close(try #require(placement("star", in: frame)).lineWidth, 4.4))
        #expect(close(try #require(placement("star", in: frame, weight: 600)).lineWidth, 4.4 * 1.45))
        #expect(close(try #require(placement("star", in: frame, weight: 700)).lineWidth, 4.4 * 1.7))
        #expect(close(try #require(placement("star", in: frame, weight: 300)).lineWidth, 4.4 * 0.75))
        // Twice the frame, twice the stroke.
        #expect(close(try #require(placement("star", in: CGRect(x: 0, y: 0, width: 134, height: 127))).lineWidth, 8.8))
    }

    @Test func flatAndUnmeasuredGlyphs() throws {
        // A minus is one line: nothing to fit vertically, and its stroke is the ink's height at most.
        let minus = try #require(placement("minus", in: CGRect(x: 0, y: 0, width: 55, height: 14)))
        #expect(close(minus.ink.height, 4.5) && minus.lineWidth <= 4.5 && minus.lineWidth > 4)
        #expect(close(try #require(placement("minus", in: CGRect(x: 0, y: 0, width: 55, height: 14), weight: 700)).lineWidth, 4.4 * 1.7))   // not held to the regular ink's 4.5
        #expect(close(minus.ink.minX + minus.lineWidth / 2, minus.origin.x + CGFloat(try #require(SystemSymbolGlyphs.glyph(named: "minus")).1.bounds.0 + 1) * minus.scale.width))
        // A resizable symbol's own size is its ink's, up to the next half point; its ink is
        // centred in that, stretched with the frame however far, its stroke growing with the area.
        let star = try #require(SystemSymbolInk.ink(named: "star"))
        func own(_ name: String, _ pointSize: Double) -> CGSize? {
            SystemSymbolInk.ink(named: name).map { CGSize(width: $0.resizableSize(pointSize: pointSize).width, height: $0.resizableSize(pointSize: pointSize).height) }
        }
        #expect(own("star", 13) == CGSize(width: 14.5, height: 14))
        #expect(own("star", 26) == CGSize(width: 28.5, height: 27.5))
        #expect(own("chevron.right", 13) == CGSize(width: 6.5, height: 11.5))
        #expect(own("ellipsis", 13) == CGSize(width: 12, height: 2.5))
        var resizable = try #require(SystemSymbolGlyphs.glyph(named: "star"))
        resizable.0.ink = star.resizable(pointSize: 13)
        let stretched = _SymbolPainter.placement(of: resizable, in: CGRect(x: 10, y: 20, width: 60, height: 30), weight: 400)
        #expect(close(stretched.ink.width, 60 * 14 / 14.5) && close(stretched.ink.height, 30 * 13.5 / 14) && close(stretched.ink.midX, 40) && close(stretched.ink.midY, 35))
        #expect(close(stretched.lineWidth, 4.4 * (stretched.ink.width / 56 * stretched.ink.height / 54).squareRoot(), 0.001))
        #expect(stretched.scale.width / stretched.scale.height > 1.8)
        // A stand-in whose symbol was not measured takes the commonest margins.
        var glyph = try #require(SystemSymbolGlyphs.glyph(named: "star"))
        glyph.0.ink = nil
        let typical = _SymbolPainter.placement(of: glyph, in: CGRect(x: 0, y: 0, width: 64, height: 62), weight: 400)
        #expect(typical.ink == CGRect(x: 6.5, y: 4.5, width: 50.5, height: 52.5))
        // A stand-in far from its symbol's shape keeps its own, centred: a chevron in a square.
        let chevron = try #require(placement("chevron.right", in: CGRect(x: 0, y: 0, width: 37.5, height: 53.5)))
        let wide = _SymbolPainter.placement(of: (SymbolGlyph(icon: "x", mode: 0, ink: SymbolInk(width: 60, height: 60, left: 5, top: 5, right: 55, bottom: 55)), try #require(SystemSymbolGlyphs.glyph(named: "chevron.right")).1),
                                            in: CGRect(x: 0, y: 0, width: 60, height: 60), weight: 400)
        #expect(close(wide.scale.width / wide.scale.height, _SymbolPainter.stretchLimit))
        #expect(chevron.scale.width > 0 && chevron.scale.height > 0)
    }

    @Test func theDisplayListStrokesAtTheMeasuredWidth() {
        let runtime = Runtime()
        runtime.mount(Image(systemName: "circle").font(.system(size: 52)))
        runtime.layout(in: CGSize(width: 200, height: 100))
        let widths = runtime.render(scale: 1).commands.compactMap { command -> CGFloat? in
            if case .strokePath(_, let style, _) = command { return style.lineWidth }
            return nil
        }
        #expect(widths.count == 1 && abs((widths.first ?? 0) - 4.4) < 0.1, "\(widths)")
        // Resizable: the outline nearly reaches the frame (a 13 pt circle is inked 13 of its own 13.5).
        let resized = Runtime()
        resized.mount(Image(systemName: "circle").resizable().frame(width: 40, height: 40))
        resized.layout(in: CGSize(width: 40, height: 40))
        let boxes = resized.render(scale: 1).commands.compactMap { command -> CGRect? in
            if case .strokePath(let path, let style, _) = command { return path.boundingRect.insetBy(dx: -style.lineWidth / 2, dy: -style.lineWidth / 2) }
            return nil
        }
        #expect(boxes.count == 1 && abs((boxes.first?.width ?? 0) - 40 * 13 / 13.5) < 0.1 && abs((boxes.first?.midX ?? 0) - 20) < 0.05, "\(boxes)")
        // Its own size, and the shape `scaledToFit` keeps, are the ink's.
        let fitted = Runtime()
        fitted.mount(HStack(spacing: 0) {
            Image(systemName: "chevron.right").resizable().fixedSize()._probe("own")
            Image(systemName: "chevron.right").resizable().scaledToFit()._probe("fitted").frame(width: 50, height: 40)
            Image(systemName: "chevron.right")._probe("plain")
        })
        fitted.layout(in: CGSize(width: 200, height: 100))
        #expect(fitted.probeFrames["own"]?.size == CGSize(width: 6.5, height: 11.5))
        #expect(abs((fitted.probeFrames["fitted"]?.width ?? 0) - 40 * 6.5 / 11.5) < 0.001 && fitted.probeFrames["fitted"]?.height == 40)
        #expect(fitted.probeFrames["plain"]?.size == CGSize(width: 10, height: 13.5))
    }
}
#endif
