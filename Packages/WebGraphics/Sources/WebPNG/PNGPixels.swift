// The pixels of a PNG, for code that draws a PNG image into its own buffer to read it back
// (`CGContext(data:…)` with `draw(_:in:)`: OscarWeather bakes its made-up radar field into a PNG
// and reads the grey levels out that way). The browser decodes images for the painters, but
// memory a caller reads has to be filled in Swift. Reads non-interlaced PNGs of every colour
// type and bit depth (16-bit channels keep their high byte), with a palette's or a colour key's
// transparency (tRNS).

/// A PNG's pixels as premultiplied RGBA, row by row from the top.
public struct _PNGPixels: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// `width × height × 4` bytes: red, green and blue premultiplied by alpha, then alpha.
    public let rgba: [UInt8]

    public init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    /// The pixels of `png`, or nil for a file this does not read (not a PNG, interlaced, a
    /// damaged stream, a size too large to hold).
    public init?(png: [UInt8]) {
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard png.count > 8, Array(png[0..<8]) == signature else { return nil }
        var offset = 8
        var width = 0, height = 0, depth = 0, colorType = -1
        var compressed: [UInt8] = []
        var palette: [UInt8] = []
        var transparency: [UInt8] = []
        func uint32(_ at: Int) -> Int {
            Int(png[at]) << 24 | Int(png[at + 1]) << 16 | Int(png[at + 2]) << 8 | Int(png[at + 3])
        }
        while offset + 8 <= png.count {
            let length = uint32(offset)
            let type = Array(png[(offset + 4)..<(offset + 8)])
            let start = offset + 8
            guard length >= 0, start + length <= png.count else { return nil }
            let body = png[start..<(start + length)]
            if type == Array("IHDR".utf8) {
                guard length >= 13 else { return nil }
                width = uint32(start)
                height = uint32(start + 4)
                depth = Int(png[start + 8])
                colorType = Int(png[start + 9])
                let interlace = png[start + 12]
                let depths: [Int: [Int]] = [0: [1, 2, 4, 8, 16], 2: [8, 16], 3: [1, 2, 4, 8], 4: [8, 16], 6: [8, 16]]
                guard interlace == 0, depths[colorType]?.contains(depth) == true else { return nil }
            } else if type == Array("PLTE".utf8) {
                palette = Array(body)
            } else if type == Array("tRNS".utf8) {
                transparency = Array(body)
            } else if type == Array("IDAT".utf8) {
                compressed += body
            } else if type == Array("IEND".utf8) {
                break
            }
            offset = start + length + 4  // the chunk's CRC
        }
        guard width > 0, height > 0, width <= 16384, height <= 16384, colorType >= 0,
              colorType != 3 || palette.count >= 3,
              let raw = try? _zlibDecode(compressed, wrapper: .zlib).output else { return nil }
        let channels = [0: 1, 2: 3, 3: 1, 4: 2, 6: 4][colorType] ?? 4
        let bitsPerPixel = channels * depth
        let stride = (width * bitsPerPixel + 7) / 8
        // The filters work on whole bytes, a pixel's worth back (at least one byte).
        let back = max(1, bitsPerPixel / 8)
        guard raw.count >= height * (stride + 1) else { return nil }
        var previous = [UInt8](repeating: 0, count: stride)
        var row = [UInt8](repeating: 0, count: stride)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        // A colour key (tRNS for grey or RGB): the 16-bit sample values that are transparent.
        func key(_ i: Int) -> Int { Int(transparency[2 * i]) << 8 | Int(transparency[2 * i + 1]) }
        for y in 0..<height {
            let base = y * (stride + 1)
            let filter = raw[base]
            for x in 0..<stride {
                let value = raw[base + 1 + x]
                let left = x >= back ? row[x - back] : 0
                let up = previous[x]
                let upLeft = x >= back ? previous[x - back] : 0
                switch filter {
                case 0: row[x] = value
                case 1: row[x] = value &+ left
                case 2: row[x] = value &+ up
                case 3: row[x] = value &+ UInt8((Int(left) + Int(up)) / 2)
                case 4: row[x] = value &+ _PNGAlphaMask.paeth(left, up, upLeft)
                default: return nil
                }
            }
            // Sample `c` of pixel `x`, at its full precision (up to 16 bits).
            func sample(_ x: Int, _ c: Int) -> Int {
                if depth == 16 { let i = (x * channels + c) * 2; return Int(row[i]) << 8 | Int(row[i + 1]) }
                if depth == 8 { return Int(row[x * channels + c]) }
                let bit = (x * channels + c) * depth
                return Int(row[bit / 8] >> UInt8(8 - depth - bit % 8)) & ((1 << depth) - 1)
            }
            // A sample scaled to 8 bits.
            func level(_ v: Int) -> Int { depth == 16 ? v >> 8 : depth == 8 ? v : v * 255 / ((1 << depth) - 1) }
            for x in 0..<width {
                var r = 0, g = 0, b = 0, a = 255
                switch colorType {
                case 0:
                    let v = sample(x, 0)
                    r = level(v); g = r; b = r
                    if transparency.count >= 2, v == key(0) { a = 0 }
                case 2:
                    let (rv, gv, bv) = (sample(x, 0), sample(x, 1), sample(x, 2))
                    r = level(rv); g = level(gv); b = level(bv)
                    if transparency.count >= 6, rv == key(0), gv == key(1), bv == key(2) { a = 0 }
                case 3:
                    let i = sample(x, 0)
                    guard 3 * i + 2 < palette.count else { return nil }
                    r = Int(palette[3 * i]); g = Int(palette[3 * i + 1]); b = Int(palette[3 * i + 2])
                    if i < transparency.count { a = Int(transparency[i]) }
                case 4:
                    r = level(sample(x, 0)); g = r; b = r; a = level(sample(x, 1))
                default:
                    r = level(sample(x, 0)); g = level(sample(x, 1)); b = level(sample(x, 2)); a = level(sample(x, 3))
                }
                let d = (y * width + x) * 4
                rgba[d] = UInt8((r * a + 127) / 255)
                rgba[d + 1] = UInt8((g * a + 127) / 255)
                rgba[d + 2] = UInt8((b * a + 127) / 255)
                rgba[d + 3] = UInt8(a)
            }
            swap(&previous, &row)
        }
        self.init(width: width, height: height, rgba: rgba)
    }
}
