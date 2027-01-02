// CATiledLayer (Docs/elements/UIKit/Drawing.md): a layer that draws its content tile by tile,
// asking `draw(in:)` (or, as a view's layer, the view's `draw(_:)`) once for each tile with
// the context clipped to that tile, so `ctx.boundingBoxOfClipPath` (or the rect `draw(_:)` is
// given) says which part to draw. Only the tiles that can be seen are drawn: on screen and
// inside every superlayer that masks to its bounds. Tiles that scroll into view are drawn when
// they first show, and kept until `setNeedsDisplay`. Drawing is recorded as vector commands, so
// it stays sharp at every zoom. As on iOS, newly drawn tiles fade in over `fadeDuration()` (a
// subclass that returns 0 shows them at once), and a zoomed layer picks its level of detail
// from its scale on screen, within `levelsOfDetail` and `levelsOfDetailBias`: each level up
// halves the tiles' size in points, so zooming in past the bias keeps the tiles it has and
// zooming in within it draws smaller ones. (Modelled from Apple's documentation, not measured:
// the fade is linear, and the level is the smallest one at least as sharp as the zoom.)
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@preconcurrency @MainActor
open class CATiledLayer: CALayer {
    /// The tiles' size in pixels (256 by 256 by default); in points it is this over the scale.
    open var tileSize = CGSize(width: 256, height: 256) { didSet { setNeedsDisplay() } }
    /// How many levels of detail the layer keeps, each half the resolution of the one above.
    open var levelsOfDetail: Int = 1 { didSet { setNeedsDisplay() } }
    /// How many of those levels are magnified, above the layer's own resolution.
    open var levelsOfDetailBias: Int = 0 { didSet { setNeedsDisplay() } }

    /// How long a newly drawn tile takes to fade in. A subclass returns 0 to show tiles at once.
    open class func fadeDuration() -> Double { 0.25 }   // CFTimeInterval, which is Double

    /// Tiles drawn together, in the order drawn, and how long ago they were drawn.
    struct TileBatch {
        var commands: [DisplayCommand]
        var age: Double
    }
    /// What the tiles drew, batch by batch, since the drawing last started again.
    var tileBatches: [TileBatch] = []

    /// The level of detail the layer draws at: how many times it halves its tiles to match its
    /// scale on screen, kept within the levels it has (0 is its own resolution).
    var detailLevel: Int {
        let t = transformToRoot
        let zoom = max((t.a * t.a + t.b * t.b).squareRoot(), (t.c * t.c + t.d * t.d).squareRoot())
        guard zoom > 0, zoom.isFinite else { return 0 }
        // The power of two at or just above the zoom (log2 rounded up, counted as doubling).
        var wanted = 0
        var reach: CGFloat = 1
        while reach < zoom * (1 - 1e-6), wanted < 30 { reach *= 2; wanted += 1 }
        while reach / 2 >= zoom * (1 - 1e-6), wanted > -30 { reach /= 2; wanted -= 1 }
        let highest = levelsOfDetailBias
        let lowest = levelsOfDetailBias - max(1, levelsOfDetail) + 1
        return min(highest, max(lowest, wanted))
    }

    /// The grid the tiles are drawn on: their size in points at `scale` and the level of detail.
    func tileGrid(scale: CGFloat) -> CGSize {
        let level = detailLevel
        let factor = level >= 0 ? CGFloat(1 << min(level, 30)) : 1 / CGFloat(1 << min(-level, 30))
        let size = CGSize(width: tileSize.width / (max(scale, 1) * factor), height: tileSize.height / (max(scale, 1) * factor))
        return CGSize(width: max(size.width, 1e-3), height: max(size.height, 1e-3))
    }

    /// The tiles' drawing, with each batch still fading in put in a group at its opacity.
    var composedTiles: [DisplayCommand] {
        let fade = type(of: self).fadeDuration()
        var commands: [DisplayCommand] = []
        for batch in tileBatches {
            if fade > 0, batch.age < fade {
                commands.append(.beginGroup(opacity: max(0, batch.age / fade)))
                commands.append(contentsOf: batch.commands)
                commands.append(.endGroup)
            } else {
                commands.append(contentsOf: batch.commands)
            }
        }
        return commands
    }

    /// Whether a batch is still fading in.
    var isFadingIn: Bool {
        let fade = type(of: self).fadeDuration()
        return fade > 0 && tileBatches.contains { $0.age < fade }
    }

    /// Moves the fades on by `elapsed` seconds; true while a batch still fades.
    func advanceFade(elapsed: Double) -> Bool {
        for index in tileBatches.indices { tileBatches[index].age += elapsed }
        if view == nil, !tileBatches.isEmpty { drawnContent = (composedTiles, bounds.size) }
        return isFadingIn
    }

    /// Adds a newly drawn batch, fading in from nothing, and has the scene move its fade on.
    func addBatch(_ commands: [DisplayCommand]) {
        tileBatches.append(TileBatch(commands: commands, age: 0))
        guard type(of: self).fadeDuration() > 0 else { return }
        UIKitScene.shared.addFadingTiles(self)
    }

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

    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        if let other = other as? CATiledLayer {
            tileSize = other.tileSize
            levelsOfDetail = other.levelsOfDetail
            levelsOfDetailBias = other.levelsOfDetailBias
            tileBatches = other.tileBatches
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
        let size = tileGrid(scale: scale)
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
        drawnTileGrid = tileGrid(scale: scale)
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
        tileBatches = []
        drawnContent = nil
        drawMissingTiles()
    }

    /// Adds the tiles that have come into view since the last paint (each paint asks).
    func drawMissingTiles() {
        guard view == nil else { return }
        if let grid = drawnTileGrid, grid != tileGrid(scale: contentsScale) {
            drawnTiles = []
            tileBatches = []
            drawnContent = nil
        }
        if drawnContent == nil, needsDisplay() { return }   // the next display draws them all
        if visibleTiles(scale: contentsScale).contains(where: { !drawnTiles.contains($0.tile) }) {
            delegate?.layerWillDraw(self)
        }
        if let recorder = recordMissingTiles(scale: contentsScale, { ctx, _ in self.draw(in: ctx) }), !recorder.commands.isEmpty {
            addBatch(recorder.commands)
        }
        let commands = composedTiles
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
        if let grid = tiled.drawnTileGrid, grid != tiled.tileGrid(scale: scale) { cache = nil }
        if cache == nil { tiled.drawnTiles = []; tiled.tileBatches = [] }
        let traits = UITraitCollection.current
        UITraitCollection.current = traitCollection
        let recorder = tiled.recordMissingTiles(scale: scale) { ctx, rect in
            UIGraphicsPushContext(ctx)
            self.draw(rect)
            UIGraphicsPopContext()
        }
        UITraitCollection.current = traits
        if let recorder, !recorder.commands.isEmpty { tiled.addBatch(recorder.commands) }
        // A batch still fading draws in a group, which blends like any see-through drawing.
        let updated = DrawingCache(commands: tiled.composedTiles, scale: scale, style: style,
                                   usesBlending: (cache?.usesBlending ?? false) || (recorder?.usesBlending ?? false) || tiled.isFadingIn)
        drawingCache = updated
        return updated
    }
}
