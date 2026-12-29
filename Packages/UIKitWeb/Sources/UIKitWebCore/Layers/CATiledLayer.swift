// CATiledLayer (Docs/elements/UIKit/Drawing.md): a layer that draws its content tile by tile,
// asking `draw(in:)` (or, as a view's layer, the view's `draw(_:)`) once for each tile with
// the context clipped to that tile, so `ctx.boundingBoxOfClipPath` (or the rect `draw(_:)` is
// given) says which part to draw. Only the tiles that can be seen are drawn: on screen and
// inside every superlayer that masks to its bounds. Tiles that scroll into view are drawn when
// they first show, and kept until `setNeedsDisplay`. Drawing is recorded as vector commands, so
// it stays sharp at every zoom and the tiles are drawn at the screen's scale alone.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@preconcurrency @MainActor
open class CATiledLayer: CALayer {
    /// The tiles' size in pixels (256 by 256 by default); in points it is this over the scale.
    open var tileSize = CGSize(width: 256, height: 256) { didSet { setNeedsDisplay() } }
    /// How many levels of detail the layer keeps for zooming out. Accepted: the vector drawing
    /// needs no lower levels.
    open var levelsOfDetail: Int = 1
    /// How many levels of detail the layer keeps for zooming in. Accepted, as above.
    open var levelsOfDetailBias: Int = 0

    /// How long a newly drawn tile takes to fade in on iOS. Tiles here show at once.
    open class func fadeDuration() -> Double { 0.25 }   // CFTimeInterval, which is Double

    /// A tile's place in the grid, counted from the layer's origin.
    struct Tile: Hashable {
        let column: Int
        let row: Int
    }

    /// The tiles drawn since the drawing last started again.
    var drawnTiles: Set<Tile> = []
    /// The tile size in points those tiles were drawn at. A new scale or tile size makes a new
    /// grid, so what was drawn on the old one is dropped rather than mixed in (issue 1381).
    var drawnTileGrid: CGSize?

    public required init() { super.init() }

    public override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? CATiledLayer {
            tileSize = other.tileSize
            levelsOfDetail = other.levelsOfDetail
            levelsOfDetailBias = other.levelsOfDetailBias
        }
    }

    /// A tile's size in points at `scale`.
    func tilePoints(scale: CGFloat) -> CGSize {
        let s = max(scale, 1)
        return CGSize(width: max(1, tileSize.width / s), height: max(1, tileSize.height / s))
    }

    /// The part of the bounds that can be seen: inside every superlayer that masks to its
    /// bounds and on screen.
    var visibleTileArea: CGRect {
        var visible = bounds
        var ancestor = superlayer
        while let layer = ancestor {
            if layer.masksToBounds { visible = visible.intersection(convert(layer.bounds, from: layer)) }
            ancestor = layer.superlayer
        }
        return visible.intersection(convert(UIScreen.main.bounds, from: nil))
    }

    /// The tiles that cover the visible area, row by row.
    func visibleTiles(scale: CGFloat) -> [(tile: Tile, rect: CGRect)] {
        let area = visibleTileArea
        guard !area.isNull, !area.isEmpty else { return [] }
        let size = tilePoints(scale: scale)
        func span(_ low: CGFloat, _ high: CGFloat, _ length: CGFloat) -> ClosedRange<Int> {
            let first = Int((low / length).rounded(.down))
            return first...max(first, Int((high / length).rounded(.up)) - 1)
        }
        let columns = span(area.minX, area.maxX, size.width)
        let rows = span(area.minY, area.maxY, size.height)
        var tiles: [(tile: Tile, rect: CGRect)] = []
        for row in rows {
            for column in columns {
                let rect = CGRect(x: CGFloat(column) * size.width, y: CGFloat(row) * size.height, width: size.width, height: size.height)
                tiles.append((Tile(column: column, row: row), rect))
            }
        }
        return tiles
    }

    /// Records each visible tile not drawn yet, clipped to it, with `draw` drawing it.
    /// Returns the recorder, nil when every visible tile is already drawn.
    func recordMissingTiles(scale: CGFloat, _ draw: (UIGraphicsRecordingContext, CGRect) -> Void) -> UIGraphicsRecordingContext? {
        drawnTileGrid = tilePoints(scale: scale)
        let missing = visibleTiles(scale: scale).filter { !drawnTiles.contains($0.tile) }
        guard !missing.isEmpty else { return nil }
        let recorder = UIGraphicsRecordingContext(origin: .zero, scale: scale)
        for (tile, rect) in missing {
            recorder.saveGState()
            recorder.clip(to: rect)
            draw(recorder, rect)
            recorder.restoreGState()
            drawnTiles.insert(tile)
        }
        recorder.finish()
        return recorder
    }

    /// A standalone tiled layer draws its visible tiles with `draw(in:)`.
    override func drawContent() {
        guard view == nil else { return }   // a view's tiles are its drawing cache's
        drawnTiles = []
        drawnContent = nil
        drawMissingTiles()
    }

    /// Adds the tiles that have come into view since the last paint (each paint asks).
    func drawMissingTiles() {
        guard view == nil else { return }
        if let grid = drawnTileGrid, grid != tilePoints(scale: contentsScale) {
            drawnTiles = []
            drawnContent = nil
        }
        if drawnContent == nil, needsDisplay() { return }   // the next display draws them all
        if visibleTiles(scale: contentsScale).contains(where: { !drawnTiles.contains($0.tile) }) {
            delegate?.layerWillDraw(self)
        }
        guard let recorder = recordMissingTiles(scale: contentsScale, { ctx, _ in self.draw(in: ctx) }) else {
            if let drawn = drawnContent { drawnContent = (drawn.commands, bounds.size) }
            return
        }
        let earlier = drawnContent?.commands ?? []
        let commands = earlier + recorder.commands
        drawnContent = commands.isEmpty ? nil : (commands: commands, size: bounds.size)
    }
}

extension UIView {
    /// A view whose layer is a `CATiledLayer`: `draw(_:)` runs once per visible tile, given
    /// that tile's rect with the context clipped to it; tiles that come into view later are
    /// added to what is kept.
    func tiledDrawingRecorded(_ tiled: CATiledLayer, scale: CGFloat) -> DrawingCache {
        let style = traitCollection.userInterfaceStyle
        var cache = drawingCache
        if let current = cache, current.scale != scale || current.style != style { cache = nil }
        if let grid = tiled.drawnTileGrid, grid != tiled.tilePoints(scale: scale) { cache = nil }
        if cache == nil { tiled.drawnTiles = [] }
        let traits = UITraitCollection.current
        UITraitCollection.current = traitCollection
        let recorder = tiled.recordMissingTiles(scale: scale) { ctx, rect in
            UIGraphicsPushContext(ctx)
            self.draw(rect)
            UIGraphicsPopContext()
        }
        UITraitCollection.current = traits
        guard let recorder else {
            let kept = cache ?? DrawingCache(commands: [], scale: scale, style: style, usesBlending: false)
            drawingCache = kept
            return kept
        }
        let updated = DrawingCache(commands: (cache?.commands ?? []) + recorder.commands, scale: scale, style: style,
                                   usesBlending: (cache?.usesBlending ?? false) || recorder.usesBlending)
        drawingCache = updated
        return updated
    }
}
