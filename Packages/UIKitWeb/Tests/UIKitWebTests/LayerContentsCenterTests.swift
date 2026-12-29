// A layer's contents scaled in nine parts by contentsCenter, sampled by its filters, its
// opacity applied part by part when group opacity is off, preferredFrameSize, and
// needsDisplay(forKey:) (Drawing/CGImageDrawing.swift, Layers/CALayer.swift,
// Layers/LayerPainting.swift). Modelled on Core Animation's documented behaviour, not measured.
#if !canImport(CoreGraphics) || os(WASI)
import Testing
import UIKit
@testable import UIKitWebCore
import WebGraphics
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@MainActor private func bitmapImage(width: Int, height: Int) -> CGImage {
    CGImage(_content: .bitmap(DisplayBitmap(width: width, height: height, pixels: [UInt8](repeating: 255, count: width * height * 4))))
}

@MainActor private func fileImage(width: Int, height: Int) throws -> CGImage {
    let png = _PNGEncoder.encode(width: width, height: height, rgba: [UInt8](repeating: 255, count: width * height * 4))
    let source = try #require(CGDataProvider(data: Data(png)))
    return try #require(CGImage(pngDataProviderSource: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
}

/// The rectangles each part is clipped to, in drawing order.
private func partRects(_ commands: [DisplayCommand]) -> [CGRect] {
    commands.compactMap { command in
        if case .clipRect(let rect) = command { return rect }
        return nil
    }
}

/// A window holding `layer` in a plain view, laid out and painted once.
@MainActor private func render(_ layer: CALayer) -> [DisplayCommand] {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    host.layer.addSublayer(layer)
    CATransaction.commit()
    scene.layout(in: CGSize(width: 200, height: 200))
    return scene.render(scale: 2, background: false).commands
}

@Suite @MainActor struct LayerContentsCenterTests {
    @Test func theMiddleStretchesAndTheCornersKeepTheirSize() {
        var list = DisplayList()
        CALayer.paintNinePart(bitmapImage(width: 30, height: 30), center: CGRect(x: 1.0 / 3, y: 1.0 / 3, width: 1.0 / 3, height: 1.0 / 3),
                              natural: CGSize(width: 30, height: 30), in: CGRect(x: 0, y: 0, width: 90, height: 60), into: &list)
        let rects = partRects(list.commands)
        #expect(rects.count == 9)
        #expect(rects.first == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(rects[1] == CGRect(x: 10, y: 0, width: 70, height: 10))
        #expect(rects[4] == CGRect(x: 10, y: 10, width: 70, height: 40))
        #expect(rects.last == CGRect(x: 80, y: 50, width: 10, height: 10))
    }

    @Test func fixedPartsShrinkWhenTheFrameIsTooSmall() {
        var list = DisplayList()
        CALayer.paintNinePart(bitmapImage(width: 30, height: 30), center: CGRect(x: 1.0 / 3, y: 1.0 / 3, width: 1.0 / 3, height: 1.0 / 3),
                              natural: CGSize(width: 30, height: 30), in: CGRect(x: 0, y: 0, width: 15, height: 60), into: &list)
        let rects = partRects(list.commands)
        // The middle column has no width, so only the left and right columns are drawn.
        #expect(rects.count == 6)
        #expect(rects.first == CGRect(x: 0, y: 0, width: 7.5, height: 10))
        #expect(rects[1] == CGRect(x: 7.5, y: 0, width: 7.5, height: 10))
    }

    @Test func aCentreUnderOnePixelGrowsToOnePixel() {
        // round(0.5 * 30) and round(0.51 * 30) are both 15, which left the middle column with
        // no source pixels and a 60-point gap in the drawing (issue 1387).
        for width in [0.01, 0.0] as [CGFloat] {
            var list = DisplayList()
            CALayer.paintNinePart(bitmapImage(width: 30, height: 30), center: CGRect(x: 0.5, y: 1.0 / 3, width: width, height: 1.0 / 3),
                                  natural: CGSize(width: 30, height: 30), in: CGRect(x: 0, y: 0, width: 90, height: 60), into: &list)
            let rects = partRects(list.commands)
            #expect(rects.count == 9)
            // Columns: 15 fixed pixels, the one stretched pixel, 14 fixed pixels.
            #expect(rects.first == CGRect(x: 0, y: 0, width: 15, height: 10))
            #expect(rects[1] == CGRect(x: 15, y: 0, width: 61, height: 10))
            #expect(rects[2] == CGRect(x: 76, y: 0, width: 14, height: 10))
            // The columns meet edge to edge, so the frame is covered.
            #expect(rects[0].maxX == rects[1].minX && rects[1].maxX == rects[2].minX && rects[2].maxX == 90)
        }
    }

    @Test func aZeroHeightCentreAtTheBottomEdgeKeepsTheLastRow() {
        var list = DisplayList()
        CALayer.paintNinePart(bitmapImage(width: 30, height: 30), center: CGRect(x: 1.0 / 3, y: 1, width: 1.0 / 3, height: 0),
                              natural: CGSize(width: 30, height: 30), in: CGRect(x: 0, y: 0, width: 90, height: 60), into: &list)
        let rects = partRects(list.commands)
        // The last pixel row stretches, the 29 above it stay fixed, and nothing is left below.
        #expect(rects.count == 6)
        #expect(rects.first == CGRect(x: 0, y: 0, width: 10, height: 29))
        #expect(rects[3] == CGRect(x: 0, y: 29, width: 10, height: 31))
        #expect(rects.last?.maxY == 60)
    }

    @Test func aLayerWithACentreDrawsNineParts() {
        let layer = CALayer()
        layer.frame = CGRect(x: 20, y: 20, width: 120, height: 80)
        layer.contents = bitmapImage(width: 30, height: 30)
        layer.contentsScale = 1
        layer.contentsCenter = CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)
        let bitmaps = render(layer).filter { if case .drawBitmap = $0 { return true } else { return false } }
        #expect(bitmaps.count == 9)

        layer.contentsCenter = CGRect(x: 0, y: 0, width: 1, height: 1)
        let whole = render(layer).filter { if case .drawBitmap = $0 { return true } else { return false } }
        #expect(whole.count == 1)
    }

    @Test func theFiltersPickNearestSampling() throws {
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        layer.contents = try fileImage(width: 20, height: 10)
        layer.contentsScale = 1
        func smoothing() -> [Bool] {
            render(layer).compactMap { command in
                if case .drawImage(let draw) = command { return draw.smoothing }
                return nil
            }
        }
        #expect(smoothing() == [true])
        layer.magnificationFilter = .nearest
        #expect(smoothing() == [false])
        // Drawn smaller than its pixels, the minification filter decides.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = CGRect(x: 0, y: 0, width: 5, height: 5)
        CATransaction.commit()
        #expect(smoothing() == [true])
        layer.minificationFilter = .nearest
        #expect(smoothing() == [false])
    }

    @Test func withoutGroupOpacityEachSublayerTakesTheOpacity() {
        let parent = CALayer()
        parent.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        parent.opacity = 0.5
        for x in [0, 30] {
            let child = CALayer()
            child.frame = CGRect(x: CGFloat(x), y: 0, width: 50, height: 50)
            child.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
            parent.addSublayer(child)
        }
        func halves() -> Int {
            render(parent).filter { if case .beginGroup(let opacity) = $0 { return opacity == 0.5 } else { return false } }.count
        }
        #expect(halves() == 1)
        parent.allowsGroupOpacity = false
        #expect(halves() == 2)
    }

    @Test func preferredFrameSizeFollowsTheTransform() {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 10, height: 20)
        #expect(layer.preferredFrameSize() == CGSize(width: 10, height: 20))
        layer.transform = CATransform3DMakeScale(2, 3, 1)
        #expect(layer.preferredFrameSize() == CGSize(width: 20, height: 60))
    }

    @Test func edgeAndAsynchronousFlagsAreKept() {
        let layer = CALayer()
        #expect(!layer.allowsEdgeAntialiasing && !layer.drawsAsynchronously && layer.allowsGroupOpacity)
        #expect(layer.edgeAntialiasingMask == [.layerLeftEdge, .layerRightEdge, .layerBottomEdge, .layerTopEdge])
        layer.edgeAntialiasingMask = [.layerTopEdge]
        #expect(layer.edgeAntialiasingMask.rawValue == 8)
    }

    #if canImport(ObjectiveC)
    @Test func aKeyThatNeedsDisplayMarksTheLayer() {
        final class Dial: CALayer {
            override class func needsDisplay(forKey key: String) -> Bool { key == "level" || super.needsDisplay(forKey: key) }
        }
        let dial = Dial()
        dial.displayIfNeeded()
        #expect(!dial.needsDisplay())
        dial.setValue(0.5, forKey: "other")
        #expect(!dial.needsDisplay())
        dial.setValue(0.5, forKey: "level")
        #expect(dial.needsDisplay())
        #expect(!CALayer.needsDisplay(forKey: "level"))
    }
    #endif
}
#endif
