/// A resolved colour in sRGB with straight alpha, components 0…1.
public struct RGBA: Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// 8-bit components, as in a PNG or a CSS `rgb()`.
    public init(r: Int, g: Int, b: Int, a: Double = 1) {
        self.init(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, alpha: a)
    }

    public static let clear = RGBA(red: 0, green: 0, blue: 0, alpha: 0)
    public static let black = RGBA(red: 0, green: 0, blue: 0)
    public static let white = RGBA(red: 1, green: 1, blue: 1)

    public func multiplyingAlpha(by factor: Double) -> RGBA {
        var copy = self
        copy.alpha *= factor
        return copy
    }
}

/// Font description a painter needs (no environment left to resolve).
public struct DisplayFont: Hashable, Sendable {
    public var family: String
    public var size: CGFloat
    public var weight: Int
    public var italic: Bool
    /// Extra advance after every character, in points (`kerning`/`tracking`).
    public var letterSpacing: CGFloat = 0
    /// Tabular figures: digits on one fixed advance.
    public var tabularDigits = false

    public init(_ font: ResolvedFont, letterSpacing: CGFloat = 0) {
        family = font.family
        size = font.size
        weight = font.weight.value
        italic = font.italic
        self.letterSpacing = letterSpacing
        tabularDigits = font.tabularDigits
    }
}

/// A 3D scene a host draws itself (SceneKit through WebGL): its meshes, materials, lights and
/// camera packed as numbers, and the image files its textures name. The layout is the SceneKit
/// module's and its renderer's (Sources/SceneKit/MeshScript.swift); a host that has no renderer
/// for it paints nothing.
public struct DisplayMesh: Equatable, Sendable {
    public var values: [Double]
    public var files: [String]
    public init(values: [Double], files: [String] = []) { self.values = values; self.files = files }
    /// Whether this host draws meshes (set by the browser host); otherwise SceneKit draws its
    /// triangles as paths.
    nonisolated(unsafe) public static var hostRenders = false
    /// The renderer's JavaScript, set by the module that makes meshes; the browser host runs it
    /// once before it paints the first mesh.
    nonisolated(unsafe) public static var script: String?
}

/// A bitmap drawn by value: `width × height` straight-alpha RGBA pixels, row-major (a mesh
/// gradient rasterised at the paint scale). Equality compares the pixels.
public struct DisplayBitmap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

/// One image draw: a catalog file scaled (or tiled, or nine-part stretched) into `rect`.
public struct ImageDraw: Equatable, Sendable {
    /// Path of the variant, relative to the manifest base.
    public var file: String
    /// Pixels per point of the file, and its pixel size.
    public var scale: CGFloat
    public var pixelSize: CGSize
    public var rect: CGRect
    /// Rigid border of a nine-part draw, in points; zero draws the whole image at once.
    public var capInsets = EdgeInsets()
    /// Tile the stretched parts (edges and centre of a nine-part draw, or the whole image).
    public var tiles = false
    /// Resample smoothly (`false` is nearest neighbour).
    public var smoothing = true
    /// Fill the image's alpha with this colour (template rendering).
    public var tint: RGBA?
    /// Fill the image's alpha with this gradient instead (a template image under a gradient
    /// foreground style); `tint` must be set too.
    public var tintGradient: DisplayGradient?

    public init(file: String, scale: CGFloat, pixelSize: CGSize, rect: CGRect) {
        self.file = file
        self.scale = scale
        self.pixelSize = pixelSize
        self.rect = rect
    }
}

/// One drawing command. Coordinates are absolute points in the window, already rounded to the
/// pixel grid where SwiftUI rounds (frame edges).
public enum DisplayCommand: Equatable, Sendable {
    case save
    case restore
    case clipRect(CGRect)
    case clipRRect(CGRect, cornerRadius: CGFloat)
    case clipPath(Path, eoFill: Bool = false)
    case beginGroup(opacity: Double)
    /// Starts a group (ended by `endGroup`) whose composite casts a shadow: `radius` is
    /// SwiftUI's blur radius (the Gaussian sigma in points), `offset` in points.
    case beginShadow(RGBA, radius: CGFloat, offset: CGSize)
    /// Starts a group (ended by `endGroup`) whose composite is filtered before it is drawn:
    /// `bounds` is the absolute frame of the filtered content, the area the painters process.
    case beginFilter(DisplayFilter, bounds: CGRect)
    /// Starts a group (ended by `endGroup`) composited with a blend mode; `bounds` as above.
    case beginBlend(BlendMode, bounds: CGRect)
    /// Starts a mask: the commands up to `beginMasked` draw the mask, those up to `endGroup`
    /// the content, which shows through the mask's alpha within `bounds`.
    case beginMask(bounds: CGRect)
    case beginMasked
    /// Starts a group (ended by `endGroup`) drawn through a perspective projection: the group
    /// paints into a layer as if nothing were applied, and the layer is drawn back with every
    /// point `p` at `projection.apply(p)`, in the coordinates current where the group starts.
    /// `bounds` is the area the group paints in (DisplayProjection.swift).
    case beginProjection(DisplayProjection, bounds: CGRect)
    case endGroup
    /// Blurs what has been painted so far within `path` (a Gaussian whose sigma is `radius`
    /// points; the content keeps its alpha) and saturates it by `saturation` (1 leaves it), in
    /// place: a material's ground, which the tint drawn after it sits on. `bounds` is the
    /// path's frame, the area the painters process.
    case backdropBlur(Path, bounds: CGRect, radius: CGFloat, saturation: Double = 1)
    /// Multiplies the current transform (inside save/restore) for Canvas drawing and effects.
    case concat(CGAffineTransform)
    case fillRect(CGRect, RGBA)
    case fillRRect(CGRect, cornerRadius: CGFloat, RGBA)
    case fillPath(Path, RGBA, eoFill: Bool = false)
    case strokePath(Path, style: StrokeStyle, RGBA)
    /// Fills and strokes with a gradient (absolute coordinates).
    case fillGradient(Path, DisplayGradient, eoFill: Bool = false)
    case strokeGradient(Path, style: StrokeStyle, DisplayGradient)
    /// Draws one line of text with its baseline at `origin.y`.
    case drawText(String, DisplayFont, origin: CGPoint, RGBA)
    /// Draws one line of text filled with a gradient (absolute coordinates).
    case drawTextGradient(String, DisplayFont, origin: CGPoint, DisplayGradient)
    case drawImage(ImageDraw)
    /// Draws a bitmap by value stretched into `rect` (absolute coordinates).
    case drawBitmap(DisplayBitmap, rect: CGRect)
    /// A 3D scene drawn by the host into `rect` (the view's bounds).
    case drawMesh(DisplayMesh, rect: CGRect)
}

/// The flat command list a painter consumes for one frame (decision 0002).
public struct DisplayList: Equatable, Sendable {
    public var commands: [DisplayCommand] = []

    public init() {}

    public mutating func append(_ command: DisplayCommand) {
        commands.append(command)
    }

    /// The box the commands from `start` on paint into: fills and clips by their geometry,
    /// strokes padded by their width, images and bitmaps by their rects; text is left to the
    /// caller's frame (its ink is not known here). `CGRect.null` when nothing paints geometry.
    public func paintedExtent(from start: Int = 0) -> CGRect {
        var extent = CGRect.null
        func add(_ rect: CGRect) { if !rect.isNull, !rect.isEmpty || !extent.isNull { extent = extent.union(rect) } }
        for command in commands[min(start, commands.count)...] {
            switch command {
            case .fillRect(let rect, _), .fillRRect(let rect, _, _): add(rect)
            case .fillPath(let path, _, _), .fillGradient(let path, _, _): add(path.boundingRect)
            case .strokePath(let path, let style, _), .strokeGradient(let path, let style, _):
                add(path.strokedPath(style).boundingRect)
            case .drawImage(let draw): add(draw.rect)
            case .drawBitmap(_, let rect), .drawMesh(_, let rect): add(rect)
            case .backdropBlur(_, let bounds, _, _): add(bounds)
            default: break
            }
        }
        return extent
    }

    /// Runs `body` between `save` and `restore`.
    public mutating func withSavedState(_ body: (inout DisplayList) -> Void) {
        commands.append(.save)
        body(&self)
        commands.append(.restore)
    }

    public var isEmpty: Bool { commands.isEmpty }
}

/// Formats a number for display-list descriptions: integers without a fraction.
public func _displayFormat(_ v: CGFloat) -> String { v == v.rounded() ? "\(Int(v))" : "\(v)" }

extension DisplayCommand: CustomStringConvertible {
    public var description: String {
        func f(_ v: CGFloat) -> String { v == v.rounded() ? "\(Int(v))" : "\(v)" }
        func r(_ rect: CGRect) -> String { "(\(f(rect.minX)), \(f(rect.minY)), \(f(rect.width)), \(f(rect.height)))" }
        func c(_ color: RGBA) -> String {
            let hex = String(Int((color.red * 255).rounded()), radix: 16, uppercase: true).leftPadded(2)
                + String(Int((color.green * 255).rounded()), radix: 16, uppercase: true).leftPadded(2)
                + String(Int((color.blue * 255).rounded()), radix: 16, uppercase: true).leftPadded(2)
            return color.alpha == 1 ? "#\(hex)" : "#\(hex)@\(color.alpha)"
        }
        switch self {
        case .save: return "save"
        case .restore: return "restore"
        case .clipRect(let rect): return "clipRect\(r(rect))"
        case .clipRRect(let rect, let radius): return "clipRRect\(r(rect)) r=\(f(radius))"
        case .clipPath(let path, let eo): return "clipPath(\(path.elements.count) elements)\(eo ? " eo" : "")"
        case .beginGroup(let opacity): return "beginGroup(opacity: \(opacity))"
        case .beginShadow(let color, let radius, let offset): return "beginShadow(\(c(color)) r=\(f(radius)) dx=\(f(offset.width)) dy=\(f(offset.height)))"
        case .beginFilter(let filter, let bounds): return "beginFilter(\(filter)\(r(bounds)))"
        case .beginBlend(let mode, let bounds): return "beginBlend(\(mode)\(r(bounds)))"
        case .beginMask(let bounds): return "beginMask\(r(bounds))"
        case .beginMasked: return "beginMasked"
        case .beginProjection(let projection, let bounds): return "beginProjection(\(projection.values.map(f).joined(separator: ", "))\(r(bounds)))"
        case .endGroup: return "endGroup"
        case .backdropBlur(let path, let bounds, let radius, let saturation): return "backdropBlur(\(path.elements.count) elements\(r(bounds)) r=\(f(radius))\(saturation == 1 ? "" : " sat=\(f(saturation))"))"
        case .concat(let t): return "concat(\(f(t.a)), \(f(t.b)), \(f(t.c)), \(f(t.d)), \(f(t.tx)), \(f(t.ty)))"
        case .fillRect(let rect, let color): return "fillRect\(r(rect)) \(c(color))"
        case .fillRRect(let rect, let radius, let color): return "fillRRect\(r(rect)) r=\(f(radius)) \(c(color))"
        case .fillPath(let path, let color, let eo): return "fillPath(\(path.elements.count) elements)\(eo ? " eo" : "") \(c(color))"
        case .fillGradient(let path, let gradient, let eo): return "fillGradient(\(path.elements.count) elements)\(eo ? " eo" : "") \(gradient.summary)"
        case .strokeGradient(let path, let style, let gradient): return "strokeGradient(\(path.elements.count) elements) w=\(f(style.lineWidth)) \(gradient.summary)"
        case .strokePath(let path, let style, let color):
            var text = "strokePath(\(path.elements.count) elements) w=\(f(style.lineWidth))"
            if style.lineCap != .butt { text += " cap=\(style.lineCap == .round ? "round" : "square")" }
            if style.lineJoin != .miter { text += " join=\(style.lineJoin == .round ? "round" : "bevel")" }
            if style.miterLimit != 10 { text += " miter=\(f(style.miterLimit))" }
            if !style.dash.isEmpty { text += " dash=[\(style.dash.map(f).joined(separator: ","))]" + (style.dashPhase != 0 ? " phase=\(f(style.dashPhase))" : "") }
            return text + " \(c(color))"
        case .drawText(let text, let font, let origin, let color):
            return "drawText(\"\(text)\" \(font.family) \(f(font.size)) w\(font.weight) at \(f(origin.x)),\(f(origin.y)) \(c(color)))"
        case .drawTextGradient(let text, let font, let origin, let gradient):
            return "drawText(\"\(text)\" \(font.family) \(f(font.size)) w\(font.weight) at \(f(origin.x)),\(f(origin.y)) \(gradient.summary))"
        case .drawImage(let draw):
            var text = "drawImage(\(draw.file) @\(f(draw.scale))x \(r(draw.rect))"
            if draw.capInsets != EdgeInsets() { text += " insets=\(f(draw.capInsets.top)),\(f(draw.capInsets.leading)),\(f(draw.capInsets.bottom)),\(f(draw.capInsets.trailing))" }
            if draw.tiles { text += " tile" }
            if !draw.smoothing { text += " nearest" }
            if let tint = draw.tint { text += " tint=\(c(tint))" }
            if let gradient = draw.tintGradient { text += " tint=\(gradient.summary)" }
            return text + ")"
        case .drawBitmap(let bitmap, let rect):
            return "drawBitmap(\(bitmap.width)x\(bitmap.height) \(r(rect)))"
        case .drawMesh(let mesh, let rect):
            return "drawMesh(\(mesh.values.count) values \(r(rect)))"
        }
    }
}

extension String {
    fileprivate func leftPadded(_ width: Int) -> String {
        count >= width ? self : String(repeating: "0", count: width - count) + self
    }
}

extension DisplayGradient {
    /// A short description for logs and tests.
    public var summary: String {
        func p(_ point: CGPoint) -> String { "\(point.x),\(point.y)" }
        let kindText: String
        switch kind {
        case .linear(let start, let end): kindText = "linear \(p(start))→\(p(end))"
        case .radial(let center, let r0, let r1): kindText = "radial \(p(center)) r\(r0)→\(r1)"
        case .focalRadial(let start, let r0, let end, let r1): kindText = "radial \(p(start)) r\(r0)→\(p(end)) r\(r1)"
        case .angular(let center, let angle): kindText = "angular \(p(center)) a\(angle)"
        case .elliptical(let center, let r0, let r1, let aspect): kindText = "elliptical \(p(center)) r\(r0)→\(r1) ×\(aspect)"
        }
        func hex(_ value: Double) -> String {
            let byte = Int((value * 255).rounded())
            let digits = String(byte, radix: 16, uppercase: true)
            return byte < 16 ? "0" + digits : digits
        }
        let stopsText = stops.map { "\($0.location):\(hex($0.color.red))\(hex($0.color.green))\(hex($0.color.blue))" }.joined(separator: " ")
        return "\(kindText) [\(stopsText)]"
    }
}

/// A filter a painter applies to a group's composite before drawing it.
public enum DisplayFilter: Equatable, Sendable {
    /// A 4 × 5 colour matrix over straight-alpha sRGB components in 0…1, row-major: each of
    /// the red, green, blue and alpha rows holds the red, green, blue and alpha factors and an
    /// offset (the SVG `feColorMatrix` convention). Results are clamped to 0…1.
    case colorMatrix(ColorMatrix)
    /// A Gaussian blur whose sigma is `radius` points. `opaque` keeps the content's own alpha
    /// (hard edges) and blurs only the colours inside it.
    case blur(radius: CGFloat, opaque: Bool)
    /// One of an app's shader functions, translated to GLSL, run over the group's composite
    /// (SwiftUI's colour, distortion and layer effects). Only the WebGL painter runs it; the
    /// others draw the group as it is.
    case shader(DisplayShader)
}

/// A shader effect for `DisplayFilter.shader`: a GLSL function (from the MetalShaders build
/// plugin) and the values it is called with. Positions are in the group's own points, with
/// (0, 0) at the corner of its bounds; colours are premultiplied sRGB.
public struct DisplayShader: Equatable, Sendable {
    /// What the function does with a pixel.
    public enum Kind: Int, Sendable {
        /// Takes the pixel's position and colour, returns its new colour (`colorEffect`).
        case color = 0
        /// Takes the pixel's position, returns where to take its colour from (`distortionEffect`).
        case distortion = 1
        /// Takes the pixel's position and samples the layer itself (`layerEffect`).
        case layer = 2
    }
    /// One value the function receives after its position (and colour), or an array it reads.
    public enum Value: Equatable, Sendable {
        /// A float, float2, float3 or float4, by its count.
        case float([Double])
        case int(Int)
        /// A float array: the function reads it as a uniform array and its count.
        case floatArray([Double])
        /// A colour array, four premultiplied components each.
        case colorArray([Double])
    }
    public var kind: Kind
    /// The GLSL name of the function.
    public var entry: String
    /// The function with its helpers and the uniforms its arrays read.
    public var glsl: String
    public var values: [Value]
    /// How far a distortion or layer effect samples outside the group's bounds, in points.
    public var maxSampleOffset: CGSize

    /// What an encoded shader's GLSL string starts with, so a painter can tell a frame that
    /// holds a shader from its string table alone.
    public static let glslMark = "\u{1}"

    public init(kind: Kind, entry: String, glsl: String, values: [Value], maxSampleOffset: CGSize = .zero) {
        self.kind = kind
        self.entry = entry
        self.glsl = glsl
        self.values = values
        self.maxSampleOffset = maxSampleOffset
    }
}

extension DisplayShader: CustomStringConvertible {
    public var description: String {
        let kindText = ["color", "distortion", "layer"][kind.rawValue]
        let valuesText = values.map { value -> String in
            switch value {
            case .float(let v): return v.map { _displayFormat(CGFloat($0)) }.joined(separator: ",")
            case .int(let v): return "\(v)"
            case .floatArray(let v): return "[\(v.map { _displayFormat(CGFloat($0)) }.joined(separator: ","))]"
            case .colorArray(let v): return "colors(\(v.count / 4))"
            }
        }.joined(separator: " ")
        return "shader(\(kindText) \(entry)\(valuesText.isEmpty ? "" : " " + valuesText))"
    }
}

extension DisplayFilter: CustomStringConvertible {
    public var description: String {
        switch self {
        case .colorMatrix(let matrix): return matrix.description
        case .blur(let radius, let opaque): return "blur(\(_displayFormat(radius))\(opaque ? " opaque" : ""))"
        case .shader(let shader): return shader.description
        }
    }
}

/// A colour matrix (see `DisplayFilter.colorMatrix`): 20 values, rows red, green, blue, alpha.
public struct ColorMatrix: Equatable, Sendable {
    public var values: [Double]

    public init(_ values: [Double]) {
        precondition(values.count == 20, "a colour matrix has 4 rows of 5")
        self.values = values
    }

    public static let identity = ColorMatrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0])

    /// The luminance weights SwiftUI's filters share (Rec. 709 primaries).
    public static let luminance = (red: 0.2126, green: 0.7152, blue: 0.0722)

    /// Adds `amount` to every colour component (`brightness`).
    public static func brightness(_ amount: Double) -> ColorMatrix {
        ColorMatrix([1, 0, 0, 0, amount, 0, 1, 0, 0, amount, 0, 0, 1, 0, amount, 0, 0, 0, 1, 0])
    }

    /// Scales the colour components about mid grey (`contrast`).
    public static func contrast(_ amount: Double) -> ColorMatrix {
        let offset = 0.5 - 0.5 * amount
        return ColorMatrix([amount, 0, 0, 0, offset, 0, amount, 0, 0, offset, 0, 0, amount, 0, offset, 0, 0, 0, 1, 0])
    }

    /// Interpolates between luminance grey (0) and the colour itself (1), or beyond (`saturation`;
    /// `grayscale(x)` is `saturation(1 - x)`).
    public static func saturation(_ amount: Double) -> ColorMatrix {
        let (r, g, b) = luminance
        let s = amount
        return ColorMatrix([
            r + (1 - r) * s, g - g * s, b - b * s, 0, 0,
            r - r * s, g + (1 - g) * s, b - b * s, 0, 0,
            r - r * s, g - g * s, b + (1 - b) * s, 0, 0,
            0, 0, 0, 1, 0,
        ])
    }

    /// Rotates hues by `angle` (`hueRotation`), the SVG `hueRotate` matrix.
    public static func hueRotation(_ angle: Angle) -> ColorMatrix {
        let (r, g, b) = luminance
        let c = _cos(angle.radians), s = _sin(angle.radians)
        return ColorMatrix([
            r + c * (1 - r) - s * r, g - c * g - s * g, b - c * b + s * (1 - b), 0, 0,
            r - c * r + s * 0.143, g + c * (1 - g) + s * 0.140, b - c * b - s * 0.283, 0, 0,
            r - c * r - s * (1 - r), g - c * g + s * g, b + c * (1 - b) + s * b, 0, 0,
            0, 0, 0, 1, 0,
        ])
    }

    /// Complements every colour component (`colorInvert`).
    public static let invert = ColorMatrix([-1, 0, 0, 0, 1, 0, -1, 0, 0, 1, 0, 0, -1, 0, 1, 0, 0, 0, 1, 0])

    /// Multiplies the components by a colour's, alpha included (`colorMultiply`).
    public static func multiply(_ color: RGBA) -> ColorMatrix {
        ColorMatrix([color.red, 0, 0, 0, 0, 0, color.green, 0, 0, 0, 0, 0, color.blue, 0, 0, 0, 0, 0, color.alpha, 0])
    }

    /// Black whose alpha is the colour's luminance (`luminanceToAlpha`): the content's own
    /// alpha is replaced, as SwiftUI does.
    public static let luminanceToAlpha = ColorMatrix([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, luminance.red, luminance.green, luminance.blue, 0, 0])

    /// Applies the matrix to one straight-alpha colour, clamping to 0…1.
    public func apply(_ color: RGBA) -> RGBA {
        let input = [color.red, color.green, color.blue, color.alpha]
        var out = [0.0, 0.0, 0.0, 0.0]
        for row in 0..<4 {
            var value = values[row * 5 + 4]
            for column in 0..<4 { value += values[row * 5 + column] * input[column] }
            out[row] = min(1, max(0, value))
        }
        return RGBA(red: out[0], green: out[1], blue: out[2], alpha: out[3])
    }

    /// Applies the matrix in place to premultiplied 8-bit RGBA pixels: each pixel is
    /// un-premultiplied, transformed, clamped, rounded and premultiplied again.
    public func apply(toPremultiplied pixels: UnsafeMutableBufferPointer<UInt8>) {
        let m = values
        var i = 0
        while i + 3 < pixels.count {
            let a8 = pixels[i + 3]
            var r = 0.0, g = 0.0, b = 0.0, a = Double(a8) / 255
            if a8 != 0 {
                r = Double(pixels[i]) / 255 / a
                g = Double(pixels[i + 1]) / 255 / a
                b = Double(pixels[i + 2]) / 255 / a
            }
            let nr = min(1, max(0, m[0] * r + m[1] * g + m[2] * b + m[3] * a + m[4]))
            let ng = min(1, max(0, m[5] * r + m[6] * g + m[7] * b + m[8] * a + m[9]))
            let nb = min(1, max(0, m[10] * r + m[11] * g + m[12] * b + m[13] * a + m[14]))
            let na = min(1, max(0, m[15] * r + m[16] * g + m[17] * b + m[18] * a + m[19]))
            pixels[i] = UInt8((nr * na * 255).rounded())
            pixels[i + 1] = UInt8((ng * na * 255).rounded())
            pixels[i + 2] = UInt8((nb * na * 255).rounded())
            pixels[i + 3] = UInt8((na * 255).rounded())
            i += 4
        }
    }
}

extension ColorMatrix: CustomStringConvertible {
    public var description: String { "colorMatrix(" + values.map { _displayFormat($0) }.joined(separator: " ") + ")" }
}

// SwiftUI's named entries: row (r, g, b, a) then column (1 to 5, the last the constant offset).
extension ColorMatrix {
    /// The identity matrix: colours pass through unchanged.
    public init() { self = .identity }

    public var r1: Float { get { Float(values[0]) } set { values[0] = Double(newValue) } }
    public var r2: Float { get { Float(values[1]) } set { values[1] = Double(newValue) } }
    public var r3: Float { get { Float(values[2]) } set { values[2] = Double(newValue) } }
    public var r4: Float { get { Float(values[3]) } set { values[3] = Double(newValue) } }
    public var r5: Float { get { Float(values[4]) } set { values[4] = Double(newValue) } }
    public var g1: Float { get { Float(values[5]) } set { values[5] = Double(newValue) } }
    public var g2: Float { get { Float(values[6]) } set { values[6] = Double(newValue) } }
    public var g3: Float { get { Float(values[7]) } set { values[7] = Double(newValue) } }
    public var g4: Float { get { Float(values[8]) } set { values[8] = Double(newValue) } }
    public var g5: Float { get { Float(values[9]) } set { values[9] = Double(newValue) } }
    public var b1: Float { get { Float(values[10]) } set { values[10] = Double(newValue) } }
    public var b2: Float { get { Float(values[11]) } set { values[11] = Double(newValue) } }
    public var b3: Float { get { Float(values[12]) } set { values[12] = Double(newValue) } }
    public var b4: Float { get { Float(values[13]) } set { values[13] = Double(newValue) } }
    public var b5: Float { get { Float(values[14]) } set { values[14] = Double(newValue) } }
    public var a1: Float { get { Float(values[15]) } set { values[15] = Double(newValue) } }
    public var a2: Float { get { Float(values[16]) } set { values[16] = Double(newValue) } }
    public var a3: Float { get { Float(values[17]) } set { values[17] = Double(newValue) } }
    public var a4: Float { get { Float(values[18]) } set { values[18] = Double(newValue) } }
    public var a5: Float { get { Float(values[19]) } set { values[19] = Double(newValue) } }
}
