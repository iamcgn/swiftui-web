// Underline, strikethrough and letter spacing across UIKit's text: a label's attributed text
// draws its runs' underlines and strikethroughs as string drawing does (Drawing/StringDrawing.swift,
// TextDecorationGeometry), and the `.kern` its runs agree on spaces every character in labels,
// string drawing and text layers. Modelled on UIKit's documented attributes; the line positions
// are string drawing's measured ones (uikit/draw/text). Synthetic text engine: each character is
// half its font size wide.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TextAttributeLinesTests {
    private func render(_ build: (UIView) -> Void) -> DisplayList {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.overrideUserInterfaceStyle = .light
        window.makeKeyAndVisible()
        let view = UIView(frame: window.bounds)
        window.addSubview(view)
        build(view)
        scene.layout(in: CGSize(width: 320, height: 200))
        return scene.render(scale: 2, background: false)
    }

    private func thinRects(_ list: DisplayList) -> [(rect: CGRect, color: RGBA)] {
        list.commands.compactMap { command in
            if case .fillRect(let rect, let color) = command, rect.height < 4 { return (rect, color) }
            return nil
        }
    }

    @Test func labelRunsDrawTheirUnderlinesAndStrikethroughs() {
        let font = UIFont.systemFont(ofSize: 17)
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 300, height: 40))
        let list = render { root in
            let text = NSMutableAttributedString(string: "plain ", attributes: [.font: font])
            text.append(NSAttributedString(string: "under", attributes: [.font: font, .underlineStyle: NSUnderlineStyle.single.rawValue]))
            text.append(NSAttributedString(string: " was $9", attributes: [.font: font, .strikethroughStyle: NSUnderlineStyle.single.rawValue, .strikethroughColor: UIColor.red]))
            label.attributedText = text
            label.textColor = .black
            root.addSubview(label)
        }
        let lines = thinRects(list)
        #expect(lines.count == 2, "\(lines)")
        guard lines.count == 2 else { return }
        let baseline: CGFloat? = list.commands.lazy.compactMap { command -> CGFloat? in
            if case .drawText(let text, _, let origin, _) = command, text.contains("plain") { return origin.y }
            return nil
        }.first
        guard let baseline else { Issue.record("no text drawn"); return }
        let under = TextDecorationGeometry.underline(for: font.resolved, baseline: baseline)
        let struck = TextDecorationGeometry.strikethrough(for: font.resolved, baseline: baseline)
        // The underline under its own run, in the run's colour (the label's black).
        #expect(abs(lines[0].rect.minY - under.top) < 0.01 && lines[0].rect.height == under.height)
        #expect(abs(lines[0].rect.minX - 6 * 8.5) < 0.01 && abs(lines[0].rect.width - 5 * 8.5) < 0.01)
        #expect(lines[0].color.red < 0.1 && lines[0].color.alpha > 0.9)
        // The strikethrough through its own run, in its own red.
        #expect(abs(lines[1].rect.minY - struck.top) < 0.01 && lines[1].rect.maxY < baseline)
        #expect(abs(lines[1].rect.minX - 11 * 8.5) < 0.01)
        #expect(lines[1].color.red > 0.9 && lines[1].color.green < 0.1)
    }

    @Test func aPlainLabelDrawsNoLines() {
        let list = render { root in
            let label = UILabel(frame: CGRect(x: 0, y: 0, width: 300, height: 40))
            label.text = "Nothing under"
            root.addSubview(label)
        }
        #expect(thinRects(list).isEmpty)
    }

    @Test func kernSpacesEveryCharacter() {
        _ = render { _ in }
        let font = UIFont.systemFont(ofSize: 10)
        // String drawing: "Hello" is 25 wide, 2 pt after each of its five characters adds 10.
        #expect("Hello".size(withAttributes: [.font: font]).width == 25)
        #expect("Hello".size(withAttributes: [.font: font, .kern: 2]).width == 35)
        #expect(NSAttributedString(string: "Hello", attributes: [.font: font, .kern: CGFloat(2)]).size().width == 35)
        // A kerned range that leaves the last character out still spaces the whole string.
        let mostly = NSMutableAttributedString(string: "Hello", attributes: [.font: font])
        mostly.addAttribute(.kern, value: 2.0, range: NSRange(location: 0, length: 4))
        #expect(mostly.agreedKern == 2)
        // Runs that disagree are not spaced.
        let mixed = NSMutableAttributedString(string: "Hello", attributes: [.font: font, .kern: 1])
        mixed.addAttribute(.kern, value: 3, range: NSRange(location: 0, length: 2))
        #expect(mixed.agreedKern == 0)
        // A label measures and draws with the spacing.
        let label = UILabel()
        label.attributedText = NSAttributedString(string: "Hello", attributes: [.font: font, .kern: 2])
        #expect(label.intrinsicContentSize.width == 35)
        label.frame = CGRect(x: 0, y: 0, width: 100, height: 20)
        let list = render { $0.addSubview(label) }
        let spacing: CGFloat? = list.commands.lazy.compactMap { command -> CGFloat? in
            if case .drawText(_, let font, _, _) = command { return font.letterSpacing }
            return nil
        }.first
        #expect(spacing == 2)
    }

    @Test func textLayersSpaceAKernedString() {
        let layer = CATextLayer()
        let list = render { root in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
            layer.fontSize = 10
            layer.foregroundColor = UIColor.black.cgColor
            layer.alignmentMode = .right
            layer.string = NSAttributedString(string: "Hello", attributes: [.font: UIFont.systemFont(ofSize: 10), .kern: 2])
            root.layer.addSublayer(layer)
            CATransaction.commit()
        }
        let drawn: (x: CGFloat, spacing: CGFloat)? = list.commands.lazy.compactMap { command -> (x: CGFloat, spacing: CGFloat)? in
            if case .drawText(_, let font, let origin, _) = command { return (origin.x, font.letterSpacing) }
            return nil
        }.first
        // Right-aligned by its spaced width: 35, so it starts at 165.
        #expect(drawn?.spacing == 2)
        #expect(drawn.map { abs($0.x - 165) < 0.01 } == true, "\(String(describing: drawn))")
    }
}
