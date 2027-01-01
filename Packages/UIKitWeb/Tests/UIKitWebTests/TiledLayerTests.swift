// CATiledLayer (Layers/CATiledLayer.swift): content drawn tile by tile, each call clipped to
// its tile (`boundingBoxOfClipPath`, or the rect a view's `draw(_:)` is given); only tiles that
// can be seen are drawn, tiles that come into view are added, and `setNeedsDisplay` starts over.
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
    host.clipsToBounds = true
    window.addSubview(host)
    return host
}

@MainActor private func render() {
    UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
    _ = UIKitScene.shared.render(scale: 2, background: false)
}

/// Notes the tile each draw is clipped to.
private final class NotingTiledLayer: CATiledLayer {
    var tiles: [CGRect] = []
    override func draw(in ctx: UIGraphicsRecordingContext) {
        let tile = ctx.boundingBoxOfClipPath
        tiles.append(tile)
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(tile)
    }
}

/// A view backed by a tiled layer, noting the rects `draw(_:)` is given.
private final class TiledView: UIView {
    var rects: [CGRect] = []
    override class var layerClass: AnyClass { CATiledLayer.self }
    override func draw(_ rect: CGRect) { rects.append(rect) }
}

private func sorted(_ rects: [CGRect]) -> [CGRect] {
    rects.sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
}

@Suite @MainActor struct TiledLayerDrawingTests {
    /// A 200 by 200 layer at scale 2 with 200 pixel tiles draws four 100 point tiles, each
    /// call clipped to its own.
    @Test func eachDrawIsClippedToItsTile() {
        let host = hostWindow()
        let tiled = NotingTiledLayer()
        tiled.contentsScale = 2
        tiled.tileSize = CGSize(width: 200, height: 200)
        tiled.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        host.layer.addSublayer(tiled)
        render()
        #expect(sorted(tiled.tiles) == [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 100, y: 0, width: 100, height: 100),
                                        CGRect(x: 0, y: 100, width: 100, height: 100), CGRect(x: 100, y: 100, width: 100, height: 100)])
        render()
        #expect(tiled.tiles.count == 4, "kept tiles are not drawn again")
    }

    /// A new contentsScale makes a new grid: every tile is drawn again at the new size and
    /// nothing drawn on the old grid is kept (issue 1381).
    @Test func aNewScaleDrawsANewGrid() {
        let host = hostWindow()
        let tiled = NotingTiledLayer()
        tiled.contentsScale = 1
        tiled.tileSize = CGSize(width: 200, height: 200)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tiled.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        host.layer.addSublayer(tiled)
        CATransaction.commit()
        render()
        #expect(tiled.tiles == [CGRect(x: 0, y: 0, width: 200, height: 200)])
        tiled.contentsScale = 2
        render()
        #expect(sorted(Array(tiled.tiles.dropFirst())) == [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 100, y: 0, width: 100, height: 100),
                                                         CGRect(x: 0, y: 100, width: 100, height: 100), CGRect(x: 100, y: 100, width: 100, height: 100)])
        // What is kept is the four new tiles alone, each clipped to the same size.
        let clips = (tiled.drawnContent?.commands ?? []).compactMap { command -> CGSize? in
            if case .clipPath(let path, _) = command { return path.boundingRect.size }
            return nil
        }
        #expect(clips.count == 4 && Set(clips.map { "\($0)" }).count == 1, "\(clips)")
    }

    /// Only the tiles inside the clipping host are drawn; scrolling the host brings others
    /// into view, which are added while the drawn ones are kept; setNeedsDisplay draws the
    /// visible ones again.
    @Test func onlyVisibleTilesAreDrawn() {
        let host = hostWindow()
        let tiled = NotingTiledLayer()
        tiled.contentsScale = 2
        tiled.tileSize = CGSize(width: 200, height: 200)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tiled.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.layer.addSublayer(tiled)
        CATransaction.commit()
        render()
        #expect(tiled.tiles.count == 4, "\(tiled.tiles)")
        host.bounds = CGRect(x: 0, y: 100, width: 200, height: 200)   // scrolled down by one row
        render()
        #expect(sorted(Array(tiled.tiles.dropFirst(4))) == [CGRect(x: 0, y: 200, width: 100, height: 100), CGRect(x: 100, y: 200, width: 100, height: 100)])
        tiled.setNeedsDisplay()
        render()
        #expect(tiled.tiles.count == 10, "the four visible tiles are drawn again")
    }

    /// A view whose layer is a tiled layer gets one `draw(_:)` per tile, given the tile.
    @Test func aTiledViewDrawsEachTile() {
        let host = hostWindow()
        let view = TiledView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        (view.layer as? CATiledLayer)?.tileSize = CGSize(width: 200, height: 200)
        host.addSubview(view)
        render()
        #expect(sorted(view.rects) == [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 100, y: 0, width: 100, height: 100)])
        #expect(CATiledLayer.fadeDuration() == 0.25)
    }
}

/// A tiled layer whose tiles show at once, as apps that override `fadeDuration()` get.
private final class UnfadedTiledLayer: CATiledLayer {
    override class func fadeDuration() -> Double { 0 }
    override func draw(in ctx: UIGraphicsRecordingContext) {
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        ctx.fill(ctx.boundingBoxOfClipPath)
    }
}

/// The opacity of each group the tiles' drawing is wrapped in, in order.
@MainActor private func fadeGroups(_ commands: [DisplayCommand]?) -> [Double] {
    (commands ?? []).compactMap { command -> Double? in
        if case .beginGroup(let opacity) = command { return opacity }
        return nil
    }
}

@Suite @MainActor struct TiledLayerFadeAndDetailTests {
    /// New tiles fade in over fadeDuration(), 0.25 s, from nothing; tiles that come into view
    /// later fade on their own, while the earlier ones stay as they are.
    @Test func newTilesFadeIn() {
        let host = hostWindow()
        let tiled = NotingTiledLayer()
        tiled.contentsScale = 2
        tiled.tileSize = CGSize(width: 200, height: 200)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tiled.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.layer.addSublayer(tiled)
        CATransaction.commit()
        render()
        #expect(fadeGroups(tiled.drawnContent?.commands) == [0])
        #expect(UIKitScene.shared.isAnimating, "a fade asks for frames")
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.125)
        #expect(fadeGroups(tiled.drawnContent?.commands) == [0.5])
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.125)
        let shown = fadeGroups(tiled.drawnContent?.commands)
        #expect(shown.isEmpty, "fully shown, no group")
        host.bounds = CGRect(x: 0, y: 100, width: 200, height: 200)   // a new row comes into view
        render()
        #expect(fadeGroups(tiled.drawnContent?.commands) == [0], "only the new row fades")
        #expect(tiled.tileBatches.count == 2)
    }

    /// A subclass whose fadeDuration() is 0 shows its tiles at once and asks for no frames.
    @Test func aZeroFadeDurationShowsTilesAtOnce() {
        let host = hostWindow()
        let tiled = UnfadedTiledLayer()
        tiled.contentsScale = 2
        tiled.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        host.layer.addSublayer(tiled)
        render()
        #expect(tiled.drawnContent != nil)
        let groups = fadeGroups(tiled.drawnContent?.commands)
        #expect(groups.isEmpty)
        #expect(!tiled.isFadingIn)
    }

    /// A tiled view's drawing fades the same way.
    @Test func aTiledViewFadesIn() {
        let host = hostWindow()
        let view = TiledView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        host.addSubview(view)
        render()
        #expect(fadeGroups(view.drawingCache?.commands) == [0])
        _ = UIKitScene.shared.advanceFrame(elapsed: 0.3)
        render()
        let faded = fadeGroups(view.drawingCache?.commands)
        #expect(faded.isEmpty)
    }

    /// Zoomed in four times, a layer with no magnified levels keeps its own tiles (100 points
    /// here); with a bias of 2 it draws at the level that matches, tiles a quarter the size.
    /// Zoomed out by half with two levels, it draws tiles twice the size.
    @Test func theZoomPicksTheLevelOfDetail() {
        func tiles(zoom: CGFloat, levels: Int, bias: Int) -> Set<CGSize> {
            let host = hostWindow()
            let tiled = NotingTiledLayer()
            tiled.contentsScale = 2
            tiled.tileSize = CGSize(width: 200, height: 200)
            tiled.levelsOfDetail = levels
            tiled.levelsOfDetailBias = bias
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tiled.anchorPoint = .zero
            tiled.position = .zero
            tiled.bounds = CGRect(x: 0, y: 0, width: 400, height: 400)
            tiled.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
            host.layer.addSublayer(tiled)
            CATransaction.commit()
            render()
            return Set(tiled.tiles.map(\.size))
        }
        #expect(tiles(zoom: 1, levels: 1, bias: 0) == [CGSize(width: 100, height: 100)])
        #expect(tiles(zoom: 4, levels: 1, bias: 0) == [CGSize(width: 100, height: 100)])
        #expect(tiles(zoom: 4, levels: 3, bias: 2) == [CGSize(width: 25, height: 25)])
        #expect(tiles(zoom: 3, levels: 3, bias: 2) == [CGSize(width: 25, height: 25)], "the sharper level for a zoom between")
        #expect(tiles(zoom: 2, levels: 3, bias: 1) == [CGSize(width: 50, height: 50)])
        #expect(tiles(zoom: 0.5, levels: 2, bias: 0) == [CGSize(width: 200, height: 200)])
        #expect(tiles(zoom: 0.5, levels: 1, bias: 0) == [CGSize(width: 100, height: 100)])
    }
}

@Suite @MainActor struct ClipBoundingBoxTests {
    /// The clip's box comes back in user space, narrowed by each clip and restored with the state.
    @Test func boundingBoxOfClipPathFollowsTheClip() {
        let ctx = UIGraphicsRecordingContext(origin: CGPoint(x: 10, y: 10), scale: 2)
        #expect(ctx.boundingBoxOfClipPath == .infinite)
        ctx.translateBy(x: 5, y: 5)
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: 50, height: 50))
        ctx.clip(to: CGRect(x: 20, y: 20, width: 50, height: 50))
        #expect(ctx.boundingBoxOfClipPath == CGRect(x: 20, y: 20, width: 30, height: 30))
        ctx.restoreGState()
        #expect(ctx.boundingBoxOfClipPath == .infinite)
    }
}
