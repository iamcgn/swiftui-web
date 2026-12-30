// A text layer draws an attributed string's runs in their own fonts and colours
// (Layers/CALayer.swift, CATextLayer): a run with no colour takes the layer's foreground colour,
// colours can be UIColors or CGColors, and mixed runs share the tallest font's line. Modelled
// on Core Animation's documented behaviour, not measured. Underlined and struck-through runs draw
// the same lines as string drawing (Drawing/StringDrawing.swift).
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TextLayerAttributedTests {
    private func texts(_ build: (CALayer) -> Void) -> [(text: String, size: CGFloat, origin: CGPoint, color: RGBA)] {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.makeKeyAndVisible()
        let view = UIView(frame: window.bounds)
        window.addSubview(view)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        build(view.layer)
        CATransaction.commit()
        scene.layout(in: CGSize(width: 320, height: 200))
        return scene.render(scale: 2, background: false).commands.compactMap { command in
            if case .drawText(let text, let font, let origin, let color) = command { return (text, font.size, origin, color) }
            return nil
        }
    }

    @Test func runsKeepTheirFontsAndColours() {
        let drawn = texts { root in
            let layer = CATextLayer()
            layer.frame = CGRect(x: 10, y: 10, width: 300, height: 60)
            layer.fontSize = 12
            layer.foregroundColor = UIColor.black.cgColor
            let string = NSMutableAttributedString(string: "Plain ")
            string.append(NSAttributedString(string: "Big", attributes: [.font: UIFont.systemFont(ofSize: 24), .foregroundColor: UIColor.red]))
            string.append(NSAttributedString(string: " blue", attributes: [.foregroundColor: UIColor.blue.cgColor]))
            layer.string = string
            root.addSublayer(layer)
        }
        guard let plain = drawn.first(where: { $0.text.contains("Plain") }),
              let big = drawn.first(where: { $0.text.contains("Big") }),
              let blue = drawn.first(where: { $0.text.contains("blue") }) else {
            Issue.record("missing runs: \(drawn.map(\.text))"); return
        }
        // The plain run is in the layer's font and colour; the others keep their own.
        #expect(plain.size == 12 && plain.color.red < 0.1 && plain.color.blue < 0.1)
        #expect(big.size == 24 && big.color.red > 0.9 && big.color.blue < 0.1)
        #expect(blue.size == 12 && blue.color.blue > 0.9 && blue.color.red < 0.1)
        // One baseline: the tallest font's ascender below the top edge, and runs follow on.
        #expect(plain.origin.y == big.origin.y && big.origin.y == blue.origin.y)
        let big24 = UIFont.systemFont(ofSize: 24)
        #expect(abs(plain.origin.y - (10 + big24.ascender)) < 0.5, "\(plain.origin.y)")
        #expect(plain.origin.x < big.origin.x && big.origin.x < blue.origin.x)
    }

    @Test func aRunWithAColourDrawsWithoutALayerColour() {
        let drawn = texts { root in
            let layer = CATextLayer()
            layer.frame = CGRect(x: 10, y: 10, width: 300, height: 40)
            layer.foregroundColor = nil
            let string = NSMutableAttributedString(string: "unseen ")
            string.append(NSAttributedString(string: "seen", attributes: [.foregroundColor: UIColor.green]))
            layer.string = string
            root.addSublayer(layer)
        }
        #expect(drawn.map(\.text).joined().contains("seen"))
        #expect(!drawn.contains { $0.text.contains("unseen") })
    }

    @Test func aPlainStringIsUnchanged() {
        let drawn = texts { root in
            let layer = CATextLayer()
            layer.frame = CGRect(x: 10, y: 10, width: 300, height: 40)
            layer.string = "Hello"
            layer.fontSize = 18
            layer.foregroundColor = UIColor.black.cgColor
            root.addSublayer(layer)
        }
        #expect(drawn.count == 1 && drawn.first?.text == "Hello" && drawn.first?.size == 18)
        #expect(drawn.first?.origin.x == 10)
    }

    private func rects(_ build: (CALayer) -> Void) -> [(rect: CGRect, color: RGBA)] {
        _ = texts { _ in }
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.makeKeyAndVisible()
        let view = UIView(frame: window.bounds)
        window.addSubview(view)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        build(view.layer)
        CATransaction.commit()
        scene.layout(in: CGSize(width: 320, height: 200))
        return scene.render(scale: 2, background: false).commands.compactMap { command in
            if case .fillRect(let rect, let color) = command, rect.height < 4 { return (rect, color) }
            return nil
        }
    }

    @Test func underlinedAndStruckRunsDrawTheirLines() {
        let font = UIFont.systemFont(ofSize: 17)
        let layer = CATextLayer()
        let drawn = rects { root in
            layer.frame = CGRect(x: 10, y: 10, width: 300, height: 40)
            layer.font = font
            layer.fontSize = 17
            layer.foregroundColor = UIColor.black.cgColor
            let string = NSMutableAttributedString(string: "plain ")
            string.append(NSAttributedString(string: "under", attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue]))
            string.append(NSAttributedString(string: " struck", attributes: [.strikethroughStyle: 1, .strikethroughColor: UIColor.red]))
            layer.string = string
            root.addSublayer(layer)
        }
        #expect(drawn.count == 2, "\(drawn)")
        guard drawn.count == 2 else { return }
        let baseline = 10 + font.ascender
        let metrics = SystemFontMetricsTables.textDecorationMetrics(for: font.resolved)
        // The underline in the text's black, under the baseline, at least a point thick.
        let under = drawn[0]
        #expect(under.color.red < 0.1 && under.color.alpha > 0.9)
        #expect(under.rect.minY > baseline && under.rect.height >= 1)
        #expect(abs(under.rect.minY - (baseline + (metrics.underlineOffset - max(1, metrics.thickness) / 2).rounded())) < 0.01)
        // The strikethrough in its own red, through the middle of the lowercase letters.
        let struck = drawn[1]
        #expect(struck.color.red > 0.9 && struck.color.green < 0.1)
        #expect(struck.rect.maxY < baseline && struck.rect.minY > baseline - metrics.xHeight)
        // Each line spans its own run only: the underline ends where the strikethrough starts.
        #expect(under.rect.minX > 10 && under.rect.maxX <= struck.rect.minX + 0.5)
    }
}
