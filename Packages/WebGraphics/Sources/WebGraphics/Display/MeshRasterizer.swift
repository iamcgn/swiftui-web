// A mesh gradient rasterised into a bitmap (SwiftUI's `MeshGradient`): a grid of positioned
// colours joined by bicubic patches whose tangents come from the neighbouring points, the
// colours interpolated bicubically (smooth) or bilinearly, in device sRGB or Oklab; a cell
// with straight, evenly walked sides is two flat triangles
// (`Docs/elements/Gradient.md`). Painters draw the result as a `drawBitmap`.

public struct MeshDescription: Equatable, Sendable {
    public var width: Int
    public var height: Int
    /// Row-major positions in unit space (0…1 across the painted bounds).
    public var points: [CGPoint]
    /// Row-major straight-alpha colours.
    public var colors: [RGBA]
    public var background: RGBA
    public var smoothsColors: Bool
    /// Interpolate colours in Oklab rather than sRGB components.
    public var perceptual: Bool
    /// Whether a cell with straight, evenly walked sides is divided like any other (an
    /// iPhone's renderer, where an even cell's colours are bilinear or eased) or drawn as two
    /// flat triangles (a Mac's).
    public var dividesEvenCells: Bool

    public init(width: Int, height: Int, points: [CGPoint], colors: [RGBA], background: RGBA, smoothsColors: Bool, perceptual: Bool, dividesEvenCells: Bool = false) {
        self.dividesEvenCells = dividesEvenCells
        self.width = width
        self.height = height
        self.points = points
        self.colors = colors
        self.background = background
        self.smoothsColors = smoothsColors
        self.perceptual = perceptual
    }
}

public enum MeshRasterizer {
    /// The mesh over `size` points at `scale` pixels per point.
    public static func rasterize(_ mesh: MeshDescription, size: CGSize, scale: CGFloat) -> DisplayBitmap {
        let pixelWidth = max(1, Int((size.width * scale).rounded(.up)))
        let pixelHeight = max(1, Int((size.height * scale).rounded(.up)))
        var raster = Raster(width: pixelWidth, height: pixelHeight, background: mesh.background)
        guard mesh.width >= 2, mesh.height >= 2, mesh.points.count == mesh.width * mesh.height, mesh.colors.count == mesh.points.count else {
            return raster.bitmap
        }
        let grid = Grid(mesh, size: size, scale: scale)
        for row in 0..<(mesh.height - 1) {
            for column in 0..<(mesh.width - 1) {
                grid.rasterize(cell: (column, row), into: &raster)
            }
        }
        return raster.bitmap
    }

    /// A colour as four interpolable channels (sRGB components or Oklab plus alpha).
    struct Channels {
        var a, b, c, alpha: Double
        static func + (l: Channels, r: Channels) -> Channels { Channels(a: l.a + r.a, b: l.b + r.b, c: l.c + r.c, alpha: l.alpha + r.alpha) }
        static func - (l: Channels, r: Channels) -> Channels { Channels(a: l.a - r.a, b: l.b - r.b, c: l.c - r.c, alpha: l.alpha - r.alpha) }
        static func * (l: Channels, s: Double) -> Channels { Channels(a: l.a * s, b: l.b * s, c: l.c * s, alpha: l.alpha * s) }
    }

    /// The mesh in pixel space with its tangents.
    struct Grid {
        let width: Int, height: Int
        let points: [CGPoint]
        let channels: [Channels]
        let smooth: Bool
        let perceptual: Bool
        let dividesEvenCells: Bool

        init(_ mesh: MeshDescription, size: CGSize, scale: CGFloat) {
            width = mesh.width
            height = mesh.height
            points = mesh.points.map { CGPoint(x: $0.x * size.width * scale, y: $0.y * size.height * scale) }
            perceptual = mesh.perceptual
            channels = mesh.colors.map { Grid.channels($0, perceptual: mesh.perceptual) }
            smooth = mesh.smoothsColors
            dividesEvenCells = mesh.dividesEvenCells
        }

        static func channels(_ color: RGBA, perceptual: Bool) -> Channels {
            if perceptual {
                let lab = _Oklab(color)
                return Channels(a: lab.L, b: lab.a, c: lab.b, alpha: color.alpha)
            }
            return Channels(a: color.red, b: color.green, c: color.blue, alpha: color.alpha)
        }

        func color(_ channels: Channels) -> RGBA {
            if perceptual { return _Oklab(L: channels.a, a: channels.b, b: channels.c).rgba(alpha: min(max(channels.alpha, 0), 1)) }
            return RGBA(red: min(max(channels.a, 0), 1), green: min(max(channels.b, 0), 1), blue: min(max(channels.c, 0), 1), alpha: min(max(channels.alpha, 0), 1))
        }

        func point(_ column: Int, _ row: Int) -> CGPoint { points[row * width + column] }
        func channel(_ column: Int, _ row: Int) -> Channels { channels[row * width + column] }

        /// The surface's derivative along a line of the grid at the vertex `at`, on the side of
        /// `toward` (the next vertex of the line, or the one before): at the line's end the
        /// segment itself; inside it the direction halfway between the two segments' with the
        /// length of that side's segment, so a straight line of points is walked evenly and a
        /// bent one turns smoothly (measured, `gradient/mesh-forms`).
        func tangent(before: CGPoint?, at point: CGPoint, after: CGPoint?, forward: Bool) -> CGPoint {
            guard let before, let after else {
                if let after { return CGPoint(x: after.x - point.x, y: after.y - point.y) }
                if let before { return CGPoint(x: point.x - before.x, y: point.y - before.y) }
                return .zero
            }
            let a = CGPoint(x: point.x - before.x, y: point.y - before.y), b = CGPoint(x: after.x - point.x, y: after.y - point.y)
            let la = (a.x * a.x + a.y * a.y).squareRoot(), lb = (b.x * b.x + b.y * b.y).squareRoot()
            guard la > 0, lb > 0 else { return forward ? b : a }
            var d = CGPoint(x: a.x / la + b.x / lb, y: a.y / la + b.y / lb)
            let ld = (d.x * d.x + d.y * d.y).squareRoot()
            guard ld > 1e-9 else { return forward ? b : a }
            d = CGPoint(x: d.x / ld, y: d.y / ld)
            let length = forward ? lb : la
            return CGPoint(x: d.x * length, y: d.y * length)
        }
        func optionalPoint(_ column: Int, _ row: Int) -> CGPoint? {
            column >= 0 && column < width && row >= 0 && row < height ? point(column, row) : nil
        }
        func tangentU(_ column: Int, _ row: Int, forward: Bool) -> CGPoint {
            tangent(before: optionalPoint(column - 1, row), at: point(column, row), after: optionalPoint(column + 1, row), forward: forward)
        }
        func tangentV(_ column: Int, _ row: Int, forward: Bool) -> CGPoint {
            tangent(before: optionalPoint(column, row - 1), at: point(column, row), after: optionalPoint(column, row + 1), forward: forward)
        }
        /// A smooth colour's slope at a vertex along a line of the grid, channel by channel:
        /// none at the line's ends and none where the colour turns back (black, black, white
        /// and black, white, black both ease in and out of every vertex); otherwise the mean
        /// of the two differences, held to three times the smaller one (measured,
        /// `gradient/mesh-forms`, `gradient/corners`).
        static func slope(_ before: Double, _ after: Double) -> Double {
            guard before * after > 0 else { return 0 }
            let mean = (before + after) / 2, limit = 3 * min(abs(before), abs(after))
            return abs(mean) > limit ? (mean < 0 ? -limit : limit) : mean
        }
        static func slope(_ before: Channels, _ at: Channels, _ after: Channels) -> Channels {
            Channels(a: slope(at.a - before.a, after.a - at.a), b: slope(at.b - before.b, after.b - at.b),
                     c: slope(at.c - before.c, after.c - at.c), alpha: slope(at.alpha - before.alpha, after.alpha - at.alpha))
        }
        func colorTangentU(_ column: Int, _ row: Int) -> Channels {
            guard column > 0, column < width - 1 else { return Channels(a: 0, b: 0, c: 0, alpha: 0) }
            return Grid.slope(channel(column - 1, row), channel(column, row), channel(column + 1, row))
        }
        func colorTangentV(_ column: Int, _ row: Int) -> Channels {
            guard row > 0, row < height - 1 else { return Channels(a: 0, b: 0, c: 0, alpha: 0) }
            return Grid.slope(channel(column, row - 1), channel(column, row), channel(column, row + 1))
        }

        /// Hermite basis.
        @inline(__always) static func hermite(_ t: Double) -> (Double, Double, Double, Double) {
            let t2 = t * t, t3 = t2 * t
            return (2 * t3 - 3 * t2 + 1, -2 * t3 + 3 * t2, t3 - 2 * t2 + t, t3 - t2)
        }

        /// Rasterises one cell as a lattice of small quads with the surface and colours evaluated
        /// at the lattice points (a Coons patch over the cell's four sides).
        func rasterize(cell: (Int, Int), into raster: inout Raster) {
            let (column, row) = cell
            let corners = [(column, row), (column + 1, row), (column, row + 1), (column + 1, row + 1)]
            let p = corners.map { point($0.0, $0.1) }
            let c = corners.map { channel($0.0, $0.1) }
            let cu = corners.map { colorTangentU($0.0, $0.1) }
            let cv = corners.map { colorTangentV($0.0, $0.1) }
            let tu = corners.map { tangentU($0.0, $0.1, forward: $0.0 == column) }
            let tv = corners.map { tangentV($0.0, $0.1, forward: $0.1 == row) }
            // A cell whose four sides are straight and evenly walked is not divided on a Mac:
            // SwiftUI draws it there as two triangles, cut from its first corner to its last, the colours
            // going straight from corner to corner whether they are smoothed or not (measured:
            // black, white, black over an even grid is a straight ramp; a 2 × 2 mesh is the
            // mean of its first and last colours at its centre).
            func straight(_ tangent: CGPoint, _ from: CGPoint, _ to: CGPoint) -> Bool {
                abs(tangent.x - (to.x - from.x)) < 1e-6 && abs(tangent.y - (to.y - from.y)) < 1e-6
            }
            // (An iPhone divides it like any cell: iOS 27.2, `ios/drawing/mesh-forms`.)
            if !dividesEvenCells, straight(tu[0], p[0], p[1]), straight(tu[1], p[0], p[1]), straight(tu[2], p[2], p[3]), straight(tu[3], p[2], p[3]),
               straight(tv[0], p[0], p[2]), straight(tv[2], p[0], p[2]), straight(tv[1], p[1], p[3]), straight(tv[3], p[1], p[3]) {
                raster.triangle(p[0], p[1], p[3], c[0], c[1], c[3], grid: self)
                raster.triangle(p[0], p[3], p[2], c[0], c[3], c[2], grid: self)
                return
            }
            // Subdivisions from the cell's extent in pixels, two pixels a step.
            let extent = max(abs(p[1].x - p[0].x), abs(p[3].x - p[2].x), abs(p[2].y - p[0].y), abs(p[3].y - p[1].y), abs(p[3].x - p[0].x), abs(p[3].y - p[0].y))
            let steps = max(4, min(64, Int((extent / 2).rounded(.up))))
            var positions = [CGPoint](repeating: .zero, count: (steps + 1) * (steps + 1))
            var colors = [Channels](repeating: Channels(a: 0, b: 0, c: 0, alpha: 0), count: positions.count)
            for j in 0...steps {
                let v = Double(j) / Double(steps)
                let (hv0, hv1, hv2, hv3) = Self.hermite(v)
                for i in 0...steps {
                    let u = Double(i) / Double(steps)
                    let (hu0, hu1, hu2, hu3) = Self.hermite(u)
                    // A Coons patch: the two pairs of facing sides, each a Hermite curve,
                    // blended straight across, less the corners' bilinear blend (measured:
                    // within a third of a pixel of SwiftUI's surface, where the surface with
                    // the tangents blended as cubics is 0.7 off).
                    let bu0 = 1 - u, bu1 = u, bv0 = 1 - v, bv1 = v
                    func surface(_ f: (Int) -> CGFloat, _ fu: (Int) -> CGFloat, _ fv: (Int) -> CGFloat) -> CGFloat {
                        let top = hu0 * f(0) + hu1 * f(1) + hu2 * fu(0) + hu3 * fu(1)
                        let bottom = hu0 * f(2) + hu1 * f(3) + hu2 * fu(2) + hu3 * fu(3)
                        let left = hv0 * f(0) + hv1 * f(2) + hv2 * fv(0) + hv3 * fv(2)
                        let right = hv0 * f(1) + hv1 * f(3) + hv2 * fv(1) + hv3 * fv(3)
                        let corners = (bu0 * f(0) + bu1 * f(1)) * bv0 + (bu0 * f(2) + bu1 * f(3)) * bv1
                        return bv0 * top + bv1 * bottom + bu0 * left + bu1 * right - corners
                    }
                    let x = surface({ p[$0].x }, { tu[$0].x }, { tv[$0].x })
                    let y = surface({ p[$0].y }, { tu[$0].y }, { tv[$0].y })
                    positions[j * (steps + 1) + i] = CGPoint(x: x, y: y)
                    let flat = (c[0] * bu0 + c[1] * bu1) * bv0 + (c[2] * bu0 + c[3] * bu1) * bv1
                    let color: Channels
                    if smooth {
                        let top = c[0] * hu0 + c[1] * hu1 + cu[0] * hu2 + cu[1] * hu3
                        let bottom = c[2] * hu0 + c[3] * hu1 + cu[2] * hu2 + cu[3] * hu3
                        let left = c[0] * hv0 + c[2] * hv1 + cv[0] * hv2 + cv[2] * hv3
                        let right = c[1] * hv0 + c[3] * hv1 + cv[1] * hv2 + cv[3] * hv3
                        color = top * bv0 + bottom * bv1 + left * bu0 + right * bu1 - flat
                    } else {
                        color = flat
                    }
                    colors[j * (steps + 1) + i] = color
                }
            }
            for j in 0..<steps {
                for i in 0..<steps {
                    let a = j * (steps + 1) + i, b = a + 1, d = a + steps + 1, e = d + 1
                    raster.triangle(positions[a], positions[b], positions[d], colors[a], colors[b], colors[d], grid: self)
                    raster.triangle(positions[b], positions[e], positions[d], colors[b], colors[e], colors[d], grid: self)
                }
            }
        }
    }

    /// A straight-alpha RGBA raster with a Gouraud triangle fill.
    struct Raster {
        let width: Int, height: Int
        var pixels: [UInt8]

        init(width: Int, height: Int, background: RGBA) {
            self.width = width
            self.height = height
            pixels = [UInt8](repeating: 0, count: width * height * 4)
            if background.alpha > 0 {
                let bytes = Raster.bytes(background)
                for i in 0..<(width * height) { for k in 0..<4 { pixels[i * 4 + k] = bytes[k] } }
            }
        }

        static func bytes(_ color: RGBA) -> [UInt8] {
            [UInt8((min(max(color.red, 0), 1) * 255).rounded()), UInt8((min(max(color.green, 0), 1) * 255).rounded()),
             UInt8((min(max(color.blue, 0), 1) * 255).rounded()), UInt8((min(max(color.alpha, 0), 1) * 255).rounded())]
        }

        var bitmap: DisplayBitmap { DisplayBitmap(width: width, height: height, pixels: pixels) }

        /// Fills the triangle, pixel centres inside (edges inclusive), colours by barycentre.
        mutating func triangle(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ c0: Channels, _ c1: Channels, _ c2: Channels, grid: Grid) {
            let minX = max(0, Int((min(p0.x, p1.x, p2.x)).rounded(.down))), maxX = min(width - 1, Int((max(p0.x, p1.x, p2.x)).rounded(.up)))
            let minY = max(0, Int((min(p0.y, p1.y, p2.y)).rounded(.down))), maxY = min(height - 1, Int((max(p0.y, p1.y, p2.y)).rounded(.up)))
            guard minX <= maxX, minY <= maxY else { return }
            let area = (p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y)
            guard abs(area) > 1e-12 else { return }
            let inverse = 1 / area
            for y in minY...maxY {
                let py = CGFloat(y) + 0.5
                for x in minX...maxX {
                    let px = CGFloat(x) + 0.5
                    var w0 = ((p1.x - px) * (p2.y - py) - (p2.x - px) * (p1.y - py)) * inverse
                    var w1 = ((p2.x - px) * (p0.y - py) - (p0.x - px) * (p2.y - py)) * inverse
                    var w2 = 1 - w0 - w1
                    // A hair of slack keeps shared edges seamless.
                    guard w0 >= -1e-3, w1 >= -1e-3, w2 >= -1e-3 else { continue }
                    w0 = max(0, w0); w1 = max(0, w1); w2 = max(0, min(1, w2))
                    let channels = c0 * Double(w0) + c1 * Double(w1) + c2 * Double(w2)
                    let bytes = Raster.bytes(grid.color(channels))
                    let index = (y * width + x) * 4
                    pixels[index] = bytes[0]; pixels[index + 1] = bytes[1]; pixels[index + 2] = bytes[2]; pixels[index + 3] = bytes[3]
                }
            }
        }
    }
}
