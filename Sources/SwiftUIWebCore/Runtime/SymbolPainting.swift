// Painting an SF Symbol stand-in glyph (`SystemSymbolGlyphs`) into a rectangle, shared by the
// image node and text with inline images (`Text(Image(systemName:))`).

package enum _SymbolPainter {
    /// The stroke of an SF Symbol at `SymbolInk.pointSize` and the regular weight, in points
    /// (measured from the inked area: `minus` and `plus` 4.5 thick at 52 pt, a `circle`'s ring
    /// 4.3), and what the semibold and bold weights multiply it by (`minus` 6.4 and 7.5).
    package static let strokeWidth: CGFloat = 4.4
    package static func strokeFactor(weight: Int) -> CGFloat { weight >= 700 ? 1.7 : weight >= 600 ? 1.45 : weight < 400 ? 0.75 : 1 }

    /// How far a stand-in may be stretched one way to fill the SF Symbol's ink (Lucide's star is
    /// 7 % narrower for its height than SF's); past that it keeps its shape and is centred.
    package static let stretchLimit: CGFloat = 1.15

    /// Where `symbol` is drawn in a frame of `bounds`: the part of the frame SwiftUI's ink
    /// covers (for a resizable symbol nearly all of it: `SymbolInk.resizable`), the stroke's width,
    /// and the scales and origin that put the outline's centre lines half a stroke inside it.
    package static func placement(of symbol: (glyph: SymbolGlyph, outline: SymbolGlyphOutline), in bounds: CGRect, weight: Int) -> (ink: CGRect, lineWidth: CGFloat, scale: CGSize, origin: CGPoint) {
        let measured = symbol.glyph.ink ?? .typical
        let inkWidth = max(CGFloat(measured.right - measured.left), 0.5), inkHeight = max(CGFloat(measured.bottom - measured.top), 0.5)
        let ink = CGRect(x: bounds.minX + bounds.width * CGFloat(measured.left / measured.width), y: bounds.minY + bounds.height * CGFloat(measured.top / measured.height),
                         width: bounds.width * inkWidth / CGFloat(measured.width), height: bounds.height * inkHeight / CGFloat(measured.height))
        // At the measured size first: the outline's centre lines (its bounds less the unit of
        // stroke on each side) inside the measured ink less half a stroke all round.
        let (x0, y0, x1, y1) = symbol.outline.bounds
        // (The ink is the regular weight's: a heavier stroke may be as much thicker than it.)
        let factor = strokeFactor(weight: weight)
        let stroke = min(strokeWidth * factor, min(inkWidth, inkHeight) * max(factor, 1))
        let lineX = CGFloat(x1 - x0) - 2, lineY = CGFloat(y1 - y0) - 2
        let fitX: CGFloat? = lineX > 0.01 ? max((inkWidth - stroke) / lineX, 0) : nil
        let fitY: CGFloat? = lineY > 0.01 ? max((inkHeight - stroke) / lineY, 0) : nil
        let least = min(fitX ?? .infinity, fitY ?? .infinity)
        let uniform = least.isFinite ? least : 1
        // Then to the frame's size: the ink there against the measured ink, each way.
        let across = ink.width / inkWidth, down = ink.height / inkHeight
        let scale = CGSize(width: min(fitX ?? uniform, uniform * stretchLimit) * across, height: min(fitY ?? uniform, uniform * stretchLimit) * down)
        let lineWidth = min(stroke * (across * down).squareRoot(), min(ink.width, ink.height) * max(factor, 1))
        let origin = CGPoint(x: ink.midX - CGFloat(x0 + x1) / 2 * scale.width, y: ink.midY - CGFloat(y0 + y1) / 2 * scale.height)
        return (ink, lineWidth, scale, origin)
    }

    /// Draws `symbol` in a frame of `bounds` (absolute coordinates) in `color`: fitted to the
    /// part of the frame the SF Symbol's ink covers, stroked at the width SF Symbols have at
    /// that size and font weight.
    package static func paint(_ symbol: (glyph: SymbolGlyph, outline: SymbolGlyphOutline), in bounds: CGRect, weight: Int, color: RGBA, gradient: DisplayGradient? = nil, into list: inout DisplayList) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let (_, lineWidth, scale, origin) = placement(of: symbol, in: bounds, weight: weight)
        let ops = symbol.outline.ops
        func path(_ range: Range<Int>) -> Path {
            var path = Path()
            var i = range.lowerBound
            func point() -> CGPoint {
                defer { i += 2 }
                return CGPoint(x: origin.x + CGFloat(ops[i]) * scale.width, y: origin.y + CGFloat(ops[i + 1]) * scale.height)
            }
            while i < range.upperBound {
                let op = ops[i]; i += 1
                switch op {
                case 0: path.move(to: point())
                case 1: path.addLine(to: point())
                case 2: let c1 = point(), c2 = point(), to = point(); path.addCurve(to: to, control1: c1, control2: c2)
                default: path.closeSubpath()
                }
            }
            return path
        }
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        let knockout = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
        // A foreground gradient spans the symbol's frame (as a text's spans its frame).
        func fill(_ path: Path) -> DisplayCommand { gradient.map { .fillGradient(path, $0) } ?? .fillPath(path, color, eoFill: false) }
        func stroke(_ path: Path) -> DisplayCommand { gradient.map { .strokeGradient(path, style: style, $0) } ?? .strokePath(path, style: style, color) }
        switch symbol.glyph.mode {
        case 1:
            let whole = path(0..<ops.count)
            list.append(fill(whole))
            list.append(stroke(whole))
        case 2:
            let first = path(0..<min(symbol.outline.firstElement, ops.count))
            list.append(fill(first))
            list.append(stroke(first))
            if symbol.outline.firstElement < ops.count {
                list.append(.strokePath(path(symbol.outline.firstElement..<ops.count), style: style, knockout))
            }
        default:
            list.append(stroke(path(0..<ops.count)))
        }
    }
}
