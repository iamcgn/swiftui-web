// The coverage of a PNG's pixels, for the `CoreText` shadow's glyph outlines (Packages/Shadows):
// the page draws a glyph into an image, and the shape the glyph covers is read back from the
// image's alpha. Reads 8-bit, non-interlaced PNGs of any colour type but palettes (a canvas
// writes 8-bit RGBA), undoing each row's filter; a type without alpha covers every pixel.

/// How much of each pixel of a PNG is covered, row by row from the top (0 to 255).
public struct _PNGAlphaMask: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let alpha: [UInt8]

    public init(width: Int, height: Int, alpha: [UInt8]) {
        self.width = width
        self.height = height
        self.alpha = alpha
    }

    /// The mask of `png`, or nil for a file this does not read (not a PNG, a palette, 16-bit
    /// channels, interlacing, a damaged stream).
    public init?(png: [UInt8]) {
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard png.count > 8, Array(png[0..<8]) == signature else { return nil }
        var offset = 8
        var width = 0, height = 0, colorType = -1
        var compressed: [UInt8] = []
        func uint32(_ at: Int) -> Int {
            Int(png[at]) << 24 | Int(png[at + 1]) << 16 | Int(png[at + 2]) << 8 | Int(png[at + 3])
        }
        while offset + 8 <= png.count {
            let length = uint32(offset)
            let type = Array(png[(offset + 4)..<(offset + 8)])
            let start = offset + 8
            guard length >= 0, start + length <= png.count else { return nil }
            if type == Array("IHDR".utf8) {
                guard length >= 13 else { return nil }
                width = uint32(start)
                height = uint32(start + 4)
                let depth = png[start + 8], interlace = png[start + 12]
                colorType = Int(png[start + 9])
                guard depth == 8, interlace == 0, [0, 2, 4, 6].contains(colorType) else { return nil }
            } else if type == Array("IDAT".utf8) {
                compressed += png[start..<(start + length)]
            } else if type == Array("IEND".utf8) {
                break
            }
            offset = start + length + 4  // the chunk's CRC
        }
        guard width > 0, height > 0, colorType >= 0,
              let raw = try? _zlibDecode(compressed, wrapper: .zlib).output else { return nil }
        let channels = [0: 1, 2: 3, 4: 2, 6: 4][colorType] ?? 4
        let stride = width * channels
        guard raw.count >= height * (stride + 1) else { return nil }
        var previous = [UInt8](repeating: 0, count: stride)
        var row = [UInt8](repeating: 0, count: stride)
        var alpha = [UInt8](repeating: 255, count: width * height)
        for y in 0..<height {
            let base = y * (stride + 1)
            let filter = raw[base]
            for x in 0..<stride {
                let value = raw[base + 1 + x]
                let left = x >= channels ? row[x - channels] : 0
                let up = previous[x]
                let upLeft = x >= channels ? previous[x - channels] : 0
                switch filter {
                case 0: row[x] = value
                case 1: row[x] = value &+ left
                case 2: row[x] = value &+ up
                case 3: row[x] = value &+ UInt8((Int(left) + Int(up)) / 2)
                case 4: row[x] = value &+ Self.paeth(left, up, upLeft)
                default: return nil
                }
            }
            if colorType == 4 || colorType == 6 {
                for x in 0..<width { alpha[y * width + x] = row[x * channels + channels - 1] }
            }
            swap(&previous, &row)
        }
        self.init(width: width, height: height, alpha: alpha)
    }

    /// PNG's Paeth predictor: whichever of left, up and up-left is nearest to left + up - up-left.
    public static func paeth(_ a: UInt8, _ b: UInt8, _ c: UInt8) -> UInt8 {
        let p = Int(a) + Int(b) - Int(c)
        let pa = abs(p - Int(a)), pb = abs(p - Int(b)), pc = abs(p - Int(c))
        if pa <= pb && pa <= pc { return a }
        return pb <= pc ? b : c
    }

    /// The covered stretches of each row: pixels whose alpha is at least `threshold`, as
    /// (row, first column, column past the last), top row first.
    public func coveredRuns(threshold: UInt8 = 128) -> [(row: Int, start: Int, end: Int)] {
        var runs: [(row: Int, start: Int, end: Int)] = []
        for y in 0..<height {
            var x = 0
            while x < width {
                guard alpha[y * width + x] >= threshold else { x += 1; continue }
                let start = x
                while x < width && alpha[y * width + x] >= threshold { x += 1 }
                runs.append((row: y, start: start, end: x))
            }
        }
        return runs
    }
}
