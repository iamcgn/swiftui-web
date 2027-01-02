// A layer that draws itself (Layers/CALayer.swift, LayerPainting.swift): a CALayer subclass's
// draw(in:) and a delegate's draw(_:in:) are painted as the layer's content in its bounds (a
// delegate's display(_:) replaces both drawing callbacks), kept
// and stretched when only the size changes (drawn again with needsDisplayOnBoundsChange), and
// a standalone layer lays out its sublayers (layoutSublayers, the delegate's
// layoutSublayers(of:)) before it paints, when its size or sublayers change or it is told to.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func hostWindow() -> UIView {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    return host
}

@MainActor private func render() -> [DisplayCommand] {
    UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
    return UIKitScene.shared.render(scale: 2, background: false).commands
}

/// The boxes of the red fills, in drawing order, through the transforms in force.
private func redBoxes(_ commands: [DisplayCommand]) -> [CGRect] {
    var current = CGAffineTransform.identity
    var saved: [CGAffineTransform] = []
    var boxes: [CGRect] = []
    func red(_ color: RGBA) -> Bool { color.red == 1 && color.green == 0 && color.blue == 0 }
    for command in commands {
        switch command {
        case .save: saved.append(current)
        case .restore: current = saved.popLast() ?? .identity
        case .concat(let transform): current = transform.concatenating(current)
        case .fillRect(let rect, let color) where red(color): boxes.append(rect.applying(current))
        case .fillPath(let path, let color, _) where red(color): boxes.append(path.boundingRect.applying(current))
        default: break
        }
    }
    return boxes
}

private func near(_ a: [CGRect], _ b: [CGRect]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy {
        abs($0.minX - $1.minX) < 0.01 && abs($0.minY - $1.minY) < 0.01 && abs($0.width - $1.width) < 0.01 && abs($0.height - $1.height) < 0.01
    }
}

/// Fills its whole bounds red as they were when it drew, counting its draws.
private final class FillingLayer: CALayer {
    var draws = 0
    override func draw(in ctx: UIGraphicsRecordingContext) {
        draws += 1
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(origin: .zero, size: bounds.size))
    }
}

@MainActor private final class Painter: CALayerDelegate {
    var willDraw = 0
    func layerWillDraw(_ layer: CALayer) { willDraw += 1 }
    func draw(_ layer: CALayer, in ctx: UIGraphicsRecordingContext) {
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 10, y: 10, width: 20, height: 20))
    }
}

/// A delegate that implements all three display callbacks.
@MainActor private final class Displayer: CALayerDelegate {
    var displays = 0, wills = 0, draws = 0
    func display(_ layer: CALayer) { displays += 1 }
    func layerWillDraw(_ layer: CALayer) { wills += 1 }
    func draw(_ layer: CALayer, in ctx: UIGraphicsRecordingContext) {
        draws += 1
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 10, y: 10, width: 20, height: 20))
    }
}

private func isBlue(_ command: DisplayCommand) -> Bool {
    switch command {
    case .fillRect(_, let c), .fillPath(_, let c, _): return c.blue == 1 && c.red == 0 && c.green == 0
    default: return false
    }
}

/// Draws a blue dot at each point it has, in the order given, and notes the clip it drew in.
private final class DotLayer: CALayer {
    var dots: [CGPoint] = []
    var clips: [CGRect] = []
    override func draw(in ctx: UIGraphicsRecordingContext) {
        clips.append(ctx.boundingBoxOfClipPath)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        for dot in dots { ctx.fill(CGRect(x: dot.x - 2, y: dot.y - 2, width: 4, height: 4)) }
    }
}

@MainActor private func resize(_ layer: CALayer, to size: CGSize) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.bounds.size = size
    CATransaction.commit()
}

@Suite @MainActor struct CustomLayerDrawingTests {
    @Test func aSubclassDrawsInItsBounds() {
        let host = hostWindow()
        let layer = FillingLayer()
        layer.frame = CGRect(x: 50, y: 40, width: 100, height: 60)
        host.layer.addSublayer(layer)
        #expect(near(redBoxes(render()), [CGRect(x: 50, y: 40, width: 100, height: 60)]), "\(redBoxes(render()))")
        #expect(layer.draws == 1)
        // A paint with nothing changed draws nothing again.
        _ = render()
        #expect(layer.draws == 1)
        layer.setNeedsDisplay()
        _ = render()
        #expect(layer.draws == 2)
    }

    /// `setNeedsDisplay(_:)` draws only that rect again: draw(in:) gets a context clipped to it,
    /// and what was drawn elsewhere stays, as the drawing apps that add one stroke at a time
    /// expect; `setNeedsDisplay()` draws everything again.
    @Test func aRectNeedingDisplayDrawsOnlyThere() {
        let host = hostWindow()
        let layer = DotLayer()
        layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        layer.dots = [CGPoint(x: 10, y: 10)]
        host.layer.addSublayer(layer)
        _ = render()
        #expect(layer.clips.last == CGRect(x: 0, y: 0, width: 100, height: 100))
        // The app forgets the first dot and adds a second: only its rect is drawn again.
        layer.dots = [CGPoint(x: 60, y: 60)]
        layer.setNeedsDisplay(CGRect(x: 50, y: 50, width: 20, height: 20))
        let commands = render()
        #expect(layer.clips.count == 2 && layer.clips.last == CGRect(x: 50, y: 50, width: 20, height: 20))
        var clipsOut = 0
        for case .clipPath(_, let eo) in commands where eo { clipsOut += 1 }
        #expect(clipsOut == 1)   // the earlier drawing, kept outside the redrawn rect
        let blues = commands.filter(isBlue).count
        #expect(blues == 2)   // the first dot kept, the second drawn
        // A whole-layer request draws everything again, only the second dot now.
        layer.setNeedsDisplay()
        let again = render()
        #expect(layer.clips.last == CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(again.filter(isBlue).count == 1)
    }

    @Test func theDelegateDraws() {
        let host = hostWindow()
        let painter = Painter()
        let layer = CALayer()
        layer.delegate = painter
        layer.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        host.layer.addSublayer(layer)
        #expect(near(redBoxes(render()), [CGRect(x: 60, y: 60, width: 20, height: 20)]), "\(redBoxes(render()))")
        #expect(painter.willDraw == 1)
    }

    /// A delegate's display(_:) updates the layer in place of drawing: neither drawing callback
    /// runs, as in Core Animation.
    @Test func aDelegateThatDisplaysDoesNotDraw() {
        let host = hostWindow()
        let displayer = Displayer()
        let layer = CALayer()
        layer.delegate = displayer
        layer.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        host.layer.addSublayer(layer)
        #expect(redBoxes(render()).isEmpty)
        layer.setNeedsDisplay()
        _ = render()
        #expect(displayer.displays == 2)
        #expect(displayer.wills == 0 && displayer.draws == 0, "\(displayer.wills) \(displayer.draws)")
    }

    /// A new size keeps the drawing and stretches it to the bounds, unless the layer draws
    /// again on a new size.
    @Test func aNewSizeStretchesTheDrawing() {
        let host = hostWindow()
        let layer = FillingLayer()
        layer.anchorPoint = .zero
        layer.position = CGPoint(x: 20, y: 20)
        layer.bounds = CGRect(x: 0, y: 0, width: 50, height: 50)
        host.layer.addSublayer(layer)
        _ = render()
        resize(layer, to: CGSize(width: 100, height: 25))
        #expect(near(redBoxes(render()), [CGRect(x: 20, y: 20, width: 100, height: 25)]), "\(redBoxes(render()))")
        #expect(layer.draws == 1)
        layer.needsDisplayOnBoundsChange = true
        resize(layer, to: CGSize(width: 150, height: 40))
        #expect(near(redBoxes(render()), [CGRect(x: 20, y: 20, width: 150, height: 40)]), "\(redBoxes(render()))")
        #expect(layer.draws == 2)
    }
}

/// Puts its one sublayer in the middle of its bounds, counting its layouts.
private final class CentringLayer: CALayer {
    var layouts = 0
    override func layoutSublayers() {
        layouts += 1
        sublayers?.first?.position = CGPoint(x: bounds.midX, y: bounds.midY)
    }
}

@MainActor private final class Arranger: CALayerDelegate {
    var layouts = 0
    func layoutSublayers(of layer: CALayer) {
        layouts += 1
        for (index, sublayer) in (layer.sublayers ?? []).enumerated() {
            sublayer.frame = CGRect(x: CGFloat(index) * 30, y: 0, width: 20, height: 20)
        }
    }
}

@Suite @MainActor struct StandaloneLayerLayoutTests {
    @Test func aLayerLaysOutItsSublayersWhenItsSizeChanges() {
        let host = hostWindow()
        let holder = CentringLayer()
        holder.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let dot = CALayer()
        dot.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        holder.addSublayer(dot)
        host.layer.addSublayer(holder)
        _ = render()
        #expect(dot.position == CGPoint(x: 50, y: 50) && holder.layouts == 1)
        _ = render()
        #expect(holder.layouts == 1)
        resize(holder, to: CGSize(width: 160, height: 60))
        _ = render()
        #expect(dot.position == CGPoint(x: 80, y: 30) && holder.layouts == 2)
        holder.setNeedsLayout()
        #expect(holder.needsLayout())
        holder.layoutIfNeeded()
        #expect(!holder.needsLayout() && holder.layouts == 3)
    }

    @Test func theDelegateLaysOutAPlainLayer() {
        let host = hostWindow()
        let arranger = Arranger()
        let row = CALayer()
        row.delegate = arranger
        row.frame = CGRect(x: 0, y: 0, width: 200, height: 20)
        for _ in 0..<3 { row.addSublayer(CALayer()) }
        host.layer.addSublayer(row)
        _ = render()
        #expect(row.sublayers?.map(\.frame.minX) == [0, 30, 60] && arranger.layouts == 1)
        // A sublayer added lays them out again.
        row.addSublayer(CALayer())
        _ = render()
        #expect(row.sublayers?.map(\.frame.minX) == [0, 30, 60, 90] && arranger.layouts == 2)
    }
}
