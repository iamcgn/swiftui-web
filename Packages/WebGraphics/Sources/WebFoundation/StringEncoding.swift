// Foundation's string encodings on wasm (pf-web-foundation-gaps): FoundationEssentials'
// `String.Encoding` with the conversions between strings and WebFoundation's `Data` that apps
// write through `String(data:encoding:)` and `data(using:)`.
// `_TextEncoding` is the platform-neutral core, held to Foundation on macOS: UTF-8, ASCII,
// ISO Latin 1, Windows-1252, UTF-16 and UTF-32 in both byte orders and with a byte-order
// mark, and the single-byte Mac OS Roman, ISO Latin 2 and Windows-1250, 1251, 1253 and 1254.
// Text in the East Asian legacy encodings (Shift JIS, Japanese EUC, ISO-2022-JP, and by their
// Core Foundation numbers GB 18030, GBK, Big5, Korean EUC and KOI8-R) reads through the
// browser's TextDecoder, whose WHATWG tables the page's host has; writing them, and the other
// Mac encodings, gives nil, as Foundation gives nil for text an encoding cannot hold.

#if !os(WASI)
import Foundation
#endif

package enum _TextEncoding: Hashable, Sendable {
    /// The host's decoder for an encoding the core doesn't carry: bytes and a WHATWG label
    /// ("shift_jis"); nil for bytes that aren't valid in it.
    nonisolated(unsafe) package static var hostDecode: ((_ bytes: [UInt8], _ label: String) -> String?)?

    /// The WHATWG label of a legacy encoding the host can read, by its NSString encoding number.
    package static func hostLabel(_ rawValue: UInt) -> String? {
        switch rawValue {
        case 8: return "shift_jis"
        case 3: return "euc-jp"
        case 21: return "iso-2022-jp"
        case 0x8000_0632: return "gb18030"
        case 0x8000_0631: return "gbk"
        case 0x8000_0A03: return "big5"
        case 0x8000_0940: return "euc-kr"
        case 0x8000_0A02: return "koi8-r"
        default: return nil
        }
    }

    /// The text of `bytes` in a legacy encoding through the host, nil without one.
    package static func decodeThroughHost(_ bytes: [UInt8], rawValue: UInt) -> String? {
        guard let label = hostLabel(rawValue), let decode = hostDecode else { return nil }
        return decode(bytes, label)
    }

    case utf8, ascii, isoLatin1, windows1252, utf16, utf16BigEndian, utf16LittleEndian, utf32, utf32BigEndian, utf32LittleEndian
    /// The single-byte encodings that keep ASCII and give each of 0x80–0xFF one character:
    /// Mac OS Roman, ISO Latin 2 and the Windows Central European, Cyrillic, Greek and Turkish
    /// code pages.
    case macOSRoman, isoLatin2, windows1250, windows1251, windows1253, windows1254
    /// ASCII that keeps every character: a backslash doubled, Latin 1's upper half as a
    /// backslash and three octal digits ("\\351"), and the rest as "\\u" and four hex digits
    /// per UTF-16 unit.
    case nonLossyASCII

    /// A single-byte encoding's characters for 0x80–0xFF (0xFFFD where a code is unassigned).
    private var highTable: [UInt32]? {
        switch self {
        case .macOSRoman: return Self.macOSRomanHigh
        case .isoLatin2: return Self.isoLatin2High
        case .windows1250: return Self.windows1250High
        case .windows1251: return Self.windows1251High
        case .windows1253: return Self.windows1253High
        case .windows1254: return Self.windows1254High
        default: return nil
        }
    }

    /// Whether every character takes one byte.
    package var isSingleByte: Bool {
        switch self {
        case .ascii, .isoLatin1, .windows1252, .macOSRoman, .isoLatin2, .windows1250, .windows1251, .windows1253, .windows1254: return true
        default: return false
        }
    }

    /// The bytes of `text`, nil when a character has no code in the encoding. `utf16` and
    /// `utf32` write a byte-order mark and little-endian units, as Foundation writes them.
    package static func encode(_ text: String, as encoding: _TextEncoding, lossy: Bool = false) -> [UInt8]? {
        switch encoding {
        case .utf8: return Array(text.utf8)
        case .ascii:
            var bytes: [UInt8] = []
            for scalar in text.unicodeScalars {
                if scalar.value < 0x80 { bytes.append(UInt8(scalar.value)) } else if lossy { bytes.append(asciiStandIn(scalar)) } else { return nil }
            }
            return bytes
        case .isoLatin1:
            var bytes: [UInt8] = []
            for scalar in text.unicodeScalars {
                if scalar.value < 0x100 { bytes.append(UInt8(scalar.value)) } else if lossy { bytes += questionMarks(scalar) } else { return nil }
            }
            return bytes
        case .windows1252:
            var bytes: [UInt8] = []
            for scalar in text.unicodeScalars {
                if scalar.value < 0x80 || (scalar.value >= 0xA0 && scalar.value < 0x100) {
                    bytes.append(UInt8(scalar.value))
                } else if let index = windows1252High.firstIndex(of: scalar.value), windows1252High[index] != 0xFFFD {
                    bytes.append(UInt8(0x80 + index))
                } else if lossy { bytes += questionMarks(scalar) } else { return nil }
            }
            return bytes
        case .macOSRoman, .isoLatin2, .windows1250, .windows1251, .windows1253, .windows1254:
            let high = encoding.highTable ?? []
            var bytes: [UInt8] = []
            for scalar in text.unicodeScalars {
                if scalar.value < 0x80 {
                    bytes.append(UInt8(scalar.value))
                } else if scalar.value != 0xFFFD, let index = high.firstIndex(of: scalar.value) {
                    bytes.append(UInt8(0x80 + index))
                } else if lossy { bytes += questionMarks(scalar) } else { return nil }
            }
            return bytes
        case .nonLossyASCII:
            var bytes: [UInt8] = []
            for unit in text.utf16 {
                if unit == 0x5C {
                    bytes += [0x5C, 0x5C]
                } else if unit >= 0x20, unit < 0x7F {
                    bytes.append(UInt8(unit))
                } else if unit < 0x100 {
                    // Control characters and the Latin-1 upper half as three octal digits.
                    bytes += Array("\\" + String(repeating: "0", count: 3 - String(unit, radix: 8).count) + String(unit, radix: 8)).compactMap(\.asciiValue)
                } else {
                    let hex = String(unit, radix: 16)
                    bytes += Array("\\u" + String(repeating: "0", count: 4 - hex.count) + hex).compactMap(\.asciiValue)
                }
            }
            return bytes
        case .utf16, .utf16LittleEndian, .utf16BigEndian:
            var bytes: [UInt8] = encoding == .utf16 ? [0xFF, 0xFE] : []
            let little = encoding != .utf16BigEndian
            for unit in text.utf16 {
                let high = UInt8(unit >> 8), low = UInt8(unit & 0xFF)
                bytes += little ? [low, high] : [high, low]
            }
            return bytes
        case .utf32, .utf32LittleEndian, .utf32BigEndian:
            var bytes: [UInt8] = encoding == .utf32 ? [0xFF, 0xFE, 0x00, 0x00] : []
            let little = encoding != .utf32BigEndian
            for scalar in text.unicodeScalars {
                let v = scalar.value
                let parts = [UInt8(v >> 24), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]
                bytes += little ? parts.reversed() : parts
            }
            return bytes
        }
    }

    /// A lossy stand-in: one question mark per UTF-16 unit, as Foundation writes for a
    /// character outside Latin 1 or Windows-1252 (ASCII gets one per character, and a Latin
    /// letter with marks loses them, `asciiStandIn(_:)`).
    private static func questionMarks(_ scalar: Unicode.Scalar) -> [UInt8] { Array(repeating: 0x3F, count: scalar.utf16.count) }

    /// A Latin letter with marks as its plain letter ("é" as "e"), as Foundation's lossy ASCII
    /// writes it; anything else as a question mark.
    private static func asciiStandIn(_ scalar: Unicode.Scalar) -> UInt8 {
        guard (0xC0...0x24F).contains(scalar.value), let base = String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars.first,
              base.isASCII, base.properties.isAlphabetic else { return 0x3F }
        return UInt8(base.value)
    }

    /// The text of `bytes`, nil when they are not valid in the encoding. `utf16` and `utf32`
    /// read a byte-order mark and default to big-endian without one, as Foundation reads them.
    package static func decode(_ bytes: [UInt8], as encoding: _TextEncoding) -> String? {
        switch encoding {
        case .utf8:
            var decoder = UTF8()
            var iterator = bytes.makeIterator()
            var scalars = String.UnicodeScalarView()
            loop: while true {
                switch decoder.decode(&iterator) {
                case .scalarValue(let scalar): scalars.append(scalar)
                case .emptyInput: break loop
                case .error: return nil
                }
            }
            return String(scalars)
        case .ascii:
            guard bytes.allSatisfy({ $0 < 0x80 }) else { return nil }
            return String(decoding: bytes, as: UTF8.self)
        case .isoLatin1:
            var scalars = String.UnicodeScalarView()
            for byte in bytes { scalars.append(Unicode.Scalar(byte)) }
            return String(scalars)
        case .windows1252:
            var scalars = String.UnicodeScalarView()
            for byte in bytes {
                if byte >= 0x80, byte < 0xA0 {
                    let value = windows1252High[Int(byte - 0x80)]
                    guard value != 0xFFFD, let scalar = Unicode.Scalar(value) else { return nil }
                    scalars.append(scalar)
                } else {
                    scalars.append(Unicode.Scalar(byte))
                }
            }
            return String(scalars)
        case .macOSRoman, .isoLatin2, .windows1250, .windows1251, .windows1253, .windows1254:
            let high = encoding.highTable ?? []
            var scalars = String.UnicodeScalarView()
            for byte in bytes {
                if byte < 0x80 {
                    scalars.append(Unicode.Scalar(byte))
                } else {
                    let value = high[Int(byte - 0x80)]
                    guard value != 0xFFFD, let scalar = Unicode.Scalar(value) else { return nil }
                    scalars.append(scalar)
                }
            }
            return String(scalars)
        case .nonLossyASCII:
            // Foundation's reading on Apple's platforms keeps the escapes as written: the bytes
            // read as ASCII text ("caf\351" stays "caf\351"), and any byte past ASCII fails.
            guard bytes.allSatisfy({ $0 < 0x80 }) else { return nil }
            return String(decoding: bytes, as: UTF8.self)
        case .utf16, .utf16LittleEndian, .utf16BigEndian:
            var little = encoding == .utf16LittleEndian
            var start = 0
            if encoding == .utf16, bytes.count >= 2 {
                if bytes[0] == 0xFF, bytes[1] == 0xFE { little = true; start = 2 } else if bytes[0] == 0xFE, bytes[1] == 0xFF { start = 2 }
            }
            guard (bytes.count - start) % 2 == 0 else { return nil }
            var units: [UInt16] = []
            units.reserveCapacity((bytes.count - start) / 2)
            var index = start
            while index < bytes.count {
                let a = UInt16(bytes[index]), b = UInt16(bytes[index + 1])
                units.append(little ? b << 8 | a : a << 8 | b)
                index += 2
            }
            var decoder = UTF16()
            var iterator = units.makeIterator()
            var scalars = String.UnicodeScalarView()
            loop: while true {
                switch decoder.decode(&iterator) {
                case .scalarValue(let scalar): scalars.append(scalar)
                case .emptyInput: break loop
                case .error: return nil
                }
            }
            return String(scalars)
        case .utf32, .utf32LittleEndian, .utf32BigEndian:
            var little = encoding == .utf32LittleEndian
            var start = 0
            if encoding == .utf32, bytes.count >= 4 {
                if bytes[0] == 0xFF, bytes[1] == 0xFE, bytes[2] == 0, bytes[3] == 0 { little = true; start = 4 }
                else if bytes[0] == 0, bytes[1] == 0, bytes[2] == 0xFE, bytes[3] == 0xFF { start = 4 }
            }
            guard (bytes.count - start) % 4 == 0 else { return nil }
            var scalars = String.UnicodeScalarView()
            var index = start
            while index < bytes.count {
                let b = bytes[index..<(index + 4)].map(UInt32.init)
                let value = little ? b[3] << 24 | b[2] << 16 | b[1] << 8 | b[0] : b[0] << 24 | b[1] << 16 | b[2] << 8 | b[3]
                guard let scalar = Unicode.Scalar(value) else { return nil }
                scalars.append(scalar)
                index += 4
            }
            return String(scalars)
        }
    }

    /// Mac OS Roman's 0x80–0xFF, with the euro at 0xDB and the Apple logo (a private-use
    /// character) at 0xF0, as Apple's table has them.
    private static let macOSRomanHigh: [UInt32] = [
        0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1, 0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
        0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3, 0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
        0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF, 0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
        0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211, 0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
        0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB, 0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
        0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA, 0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
        0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1, 0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
        0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC, 0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7,
    ]
    /// ISO 8859-2's 0x80–0xFF.
    private static let isoLatin2High: [UInt32] = [
        0x0080, 0x0081, 0x0082, 0x0083, 0x0084, 0x0085, 0x0086, 0x0087, 0x0088, 0x0089, 0x008A, 0x008B, 0x008C, 0x008D, 0x008E, 0x008F,
        0x0090, 0x0091, 0x0092, 0x0093, 0x0094, 0x0095, 0x0096, 0x0097, 0x0098, 0x0099, 0x009A, 0x009B, 0x009C, 0x009D, 0x009E, 0x009F,
        0x00A0, 0x0104, 0x02D8, 0x0141, 0x00A4, 0x013D, 0x015A, 0x00A7, 0x00A8, 0x0160, 0x015E, 0x0164, 0x0179, 0x00AD, 0x017D, 0x017B,
        0x00B0, 0x0105, 0x02DB, 0x0142, 0x00B4, 0x013E, 0x015B, 0x02C7, 0x00B8, 0x0161, 0x015F, 0x0165, 0x017A, 0x02DD, 0x017E, 0x017C,
        0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7, 0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
        0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7, 0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
        0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7, 0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
        0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7, 0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
    ]
    /// Windows-1250's 0x80–0xFF.
    private static let windows1250High: [UInt32] = [
        0x20AC, 0xFFFD, 0x201A, 0xFFFD, 0x201E, 0x2026, 0x2020, 0x2021, 0xFFFD, 0x2030, 0x0160, 0x2039, 0x015A, 0x0164, 0x017D, 0x0179,
        0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0xFFFD, 0x2122, 0x0161, 0x203A, 0x015B, 0x0165, 0x017E, 0x017A,
        0x00A0, 0x02C7, 0x02D8, 0x0141, 0x00A4, 0x0104, 0x00A6, 0x00A7, 0x00A8, 0x00A9, 0x015E, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x017B,
        0x00B0, 0x00B1, 0x02DB, 0x0142, 0x00B4, 0x00B5, 0x00B6, 0x00B7, 0x00B8, 0x0105, 0x015F, 0x00BB, 0x013D, 0x02DD, 0x013E, 0x017C,
        0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7, 0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
        0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7, 0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
        0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7, 0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
        0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7, 0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
    ]
    /// Windows-1251's 0x80–0xFF.
    private static let windows1251High: [UInt32] = [
        0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021, 0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
        0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0xFFFD, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
        0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7, 0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
        0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7, 0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
        0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417, 0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
        0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427, 0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
        0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437, 0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
        0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447, 0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F,
    ]
    /// Windows-1253's 0x80–0xFF.
    private static let windows1253High: [UInt32] = [
        0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0xFFFD, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
        0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0xFFFD, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
        0x00A0, 0x0385, 0x0386, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7, 0x00A8, 0x00A9, 0xFFFD, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x2015,
        0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x0384, 0x00B5, 0x00B6, 0x00B7, 0x0388, 0x0389, 0x038A, 0x00BB, 0x038C, 0x00BD, 0x038E, 0x038F,
        0x0390, 0x0391, 0x0392, 0x0393, 0x0394, 0x0395, 0x0396, 0x0397, 0x0398, 0x0399, 0x039A, 0x039B, 0x039C, 0x039D, 0x039E, 0x039F,
        0x03A0, 0x03A1, 0xFFFD, 0x03A3, 0x03A4, 0x03A5, 0x03A6, 0x03A7, 0x03A8, 0x03A9, 0x03AA, 0x03AB, 0x03AC, 0x03AD, 0x03AE, 0x03AF,
        0x03B0, 0x03B1, 0x03B2, 0x03B3, 0x03B4, 0x03B5, 0x03B6, 0x03B7, 0x03B8, 0x03B9, 0x03BA, 0x03BB, 0x03BC, 0x03BD, 0x03BE, 0x03BF,
        0x03C0, 0x03C1, 0x03C2, 0x03C3, 0x03C4, 0x03C5, 0x03C6, 0x03C7, 0x03C8, 0x03C9, 0x03CA, 0x03CB, 0x03CC, 0x03CD, 0x03CE, 0xFFFD,
    ]
    /// Windows-1254's 0x80–0xFF.
    private static let windows1254High: [UInt32] = [
        0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0xFFFD, 0xFFFD,
        0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0xFFFD, 0x0178,
        0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7, 0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
        0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7, 0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
        0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7, 0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
        0x011E, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7, 0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0130, 0x015E, 0x00DF,
        0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7, 0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
        0x011F, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7, 0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0131, 0x015F, 0x00FF,
    ]

    /// Windows-1252's 0x80–0x9F (0xFFFD where the code is unassigned).
    private static let windows1252High: [UInt32] = [
        0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD,
        0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178,
    ]
}

#if os(WASI)
import FoundationEssentials
import WASILibc

extension String.Encoding {
    /// The core's encoding, nil for the legacy ones the bundle does not carry.
    var _core: _TextEncoding? {
        switch self {
        case .utf8: return .utf8
        case .ascii: return .ascii
        case .nonLossyASCII: return .nonLossyASCII
        case .isoLatin1: return .isoLatin1
        case .windowsCP1252: return .windows1252
        case .utf16: return .utf16
        case .utf16BigEndian: return .utf16BigEndian
        case .utf16LittleEndian: return .utf16LittleEndian
        case .utf32: return .utf32
        case .utf32BigEndian: return .utf32BigEndian
        case .utf32LittleEndian: return .utf32LittleEndian
        case .macOSRoman: return .macOSRoman
        case .isoLatin2: return .isoLatin2
        case .windowsCP1250: return .windows1250
        case .windowsCP1251: return .windows1251
        case .windowsCP1253: return .windows1253
        case .windowsCP1254: return .windows1254
        default: return nil
        }
    }

    /// The text of `bytes` in this encoding: the core's, else the host's for a legacy encoding it
    /// can read.
    func _decoded(_ bytes: [UInt8]) -> String? {
        if let core = _core { return _TextEncoding.decode(bytes, as: core) }
        return _TextEncoding.decodeThroughHost(bytes, rawValue: rawValue)
    }

    /// Foundation's names for the encodings.
    public var _name: String {
        switch self {
        case .utf8: return "Unicode (UTF-8)"
        case .ascii: return "Western (ASCII)"
        case .isoLatin1: return "Western (ISO Latin 1)"
        case .windowsCP1252: return "Western (Windows Latin 1)"
        case .utf16: return "Unicode (UTF-16)"
        case .utf16BigEndian: return "Unicode (UTF-16BE)"
        case .utf16LittleEndian: return "Unicode (UTF-16LE)"
        case .utf32: return "Unicode (UTF-32)"
        case .utf32BigEndian: return "Unicode (UTF-32BE)"
        case .utf32LittleEndian: return "Unicode (UTF-32LE)"
        case .macOSRoman: return "Western (Mac OS Roman)"
        case .nonLossyASCII: return "Non-lossy ASCII"
        case .isoLatin2: return "Central European (ISO Latin 2)"
        case .windowsCP1250: return "Central European (Windows Latin 2)"
        case .windowsCP1251: return "Cyrillic (Windows)"
        case .windowsCP1253: return "Greek (Windows)"
        case .windowsCP1254: return "Turkish (Windows Latin 5)"
        default: return "String.Encoding(rawValue: \(rawValue))"
        }
    }
}

extension String {
    public static var defaultCStringEncoding: Encoding { .utf8 }
    public static var availableStringEncodings: [Encoding] { [.utf8, .ascii, .isoLatin1, .windowsCP1252, .utf16, .utf16BigEndian, .utf16LittleEndian, .utf32, .utf32BigEndian, .utf32LittleEndian,
                                                                .macOSRoman, .isoLatin2, .windowsCP1250, .windowsCP1251, .windowsCP1253, .windowsCP1254, .nonLossyASCII] }

    /// The string the bytes spell in `encoding`, nil when they are not valid in it.
    public init?(data: Data, encoding: Encoding) {
        guard let text = encoding._decoded(data.bytes) else { return nil }
        self = text
    }
    // FoundationEssentials declares this same initializer; with the same signature (`__shared`
    // included) this one shadows it, where a different one left `String(bytes:encoding:) != nil`
    // ambiguous. The array and slice forms win over the generic one as well.
    public init?<S: Sequence>(bytes: __shared S, encoding: Encoding) where S.Iterator.Element == UInt8 {
        guard let text = encoding._decoded(Array(bytes)) else { return nil }
        self = text
    }
    public init?(bytes: __shared [UInt8], encoding: Encoding) {
        guard let text = encoding._decoded(bytes) else { return nil }
        self = text
    }
    public init?(bytes: __shared ArraySlice<UInt8>, encoding: Encoding) {
        guard let text = encoding._decoded(Array(bytes)) else { return nil }
        self = text
    }
    /// The string the `length` bytes at `bytes` spell in `encoding`. The bytes are copied (a
    /// Swift string owns its storage); with `freeWhenDone` the buffer is freed, as Foundation's
    /// frees it when the string goes (GRDB's collations read SQLite's buffers this way).
    public init?(bytesNoCopy bytes: UnsafeMutableRawPointer, length: Int, encoding: Encoding, freeWhenDone: Bool) {
        let copy = Array(UnsafeRawBufferPointer(start: bytes, count: length))
        if freeWhenDone { WASILibc.free(bytes) }
        guard let text = encoding._decoded(copy) else { return nil }
        self = text
    }
    public init?(cString bytes: [UInt8], encoding: Encoding) {
        guard let text = encoding._decoded(Array(bytes.prefix { $0 != 0 })) else { return nil }
        self = text
    }
    /// The text a NUL-terminated C string's bytes spell in `encoding`, nil when they spell none
    /// (SwiftyBeaver reads the label `__dispatch_queue_get_label` answers this way, issue 564).
    public init?(cString bytes: UnsafePointer<CChar>, encoding: Encoding) {
        let length = Int(strlen(bytes))
        self.init(cString: Array(UnsafeRawBufferPointer(start: bytes, count: length)), encoding: encoding)
    }
    /// A NUL-terminated C string's UTF-8, nil when it is not valid UTF-8 (OpenCC's Swift wrapper,
    /// through EhPanda, reads its converter's output this way).
    public init?(utf8String bytes: UnsafePointer<CChar>) {
        self.init(validatingCString: bytes)
    }
    /// The same from an array, read up to its first NUL.
    public init?(utf8String bytes: [CChar]) {
        self.init(validating: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// The core's bytes for this string (the public forms are ambiguous inside the module).
    private func _bytes(_ encoding: Encoding) -> [UInt8]? {
        encoding._core.flatMap { _TextEncoding.encode(self, as: $0) }
    }

    /// The bytes of the string in `encoding`, nil when a character has no code in it (a
    /// question mark with `allowLossyConversion`).
    public func data(using encoding: Encoding, allowLossyConversion: Bool = false) -> Data? {
        guard let core = encoding._core, let bytes = _TextEncoding.encode(self, as: core, lossy: allowLossyConversion) else { return nil }
        return Data(bytes)
    }
    /// FoundationEssentials' own form, with its signature, so that it shadows that one. The two
    /// differed only in their `Data`, which left a call with nothing to pick the result type
    /// ambiguous, as in KeychainAccess's `guard let data = value.data(using: .utf8,
    /// allowLossyConversion: false)`. Disfavoured, so that such a call picks ours above, while a
    /// context that wants FoundationEssentials' `Data` still gets it, from FoundationEssentials'
    /// own conversion: its `StringProtocol` form, which this one does not shadow. Emitted only
    /// into the code that calls it, as a copy kept in this module would link FoundationEssentials'
    /// `Data` into every app (about 950 KB brotli on Counter).
    @_disfavoredOverload @_alwaysEmitIntoClient
    public func data(using encoding: Encoding, allowLossyConversion: Bool = false) -> FoundationEssentials.Data? {
        Substring(self).data(using: encoding, allowLossyConversion: allowLossyConversion)
    }
    /// The form without the lossy flag. FoundationEssentials' `data(using:allowLossyConversion:)`
    /// answers its own `Data`, so the two never shadow each other and `s.data(using: .utf8)`
    /// with nothing to pick the result type was ambiguous; a call that leaves out the flag picks
    /// this one, as the solver prefers the overload that needs no default argument.
    public func data(using encoding: Encoding) -> Data? {
        data(using: encoding, allowLossyConversion: false)
    }
    public func lengthOfBytes(using encoding: Encoding) -> Int { _bytes(encoding)?.count ?? 0 }
    public func maximumLengthOfBytes(using encoding: Encoding) -> Int {
        switch encoding._core {
        case .utf8: return utf8.count
        case .utf16, .utf16BigEndian, .utf16LittleEndian: return utf16.count * 2 + 2
        case .utf32, .utf32BigEndian, .utf32LittleEndian: return unicodeScalars.count * 4 + 4
        case let core? where core.isSingleByte: return unicodeScalars.count
        case .nonLossyASCII?: return utf16.count * 6
        default: return 0
        }
    }
    public func canBeConverted(to encoding: Encoding) -> Bool { _bytes(encoding) != nil }
    public func cString(using encoding: Encoding) -> [CChar]? {
        _bytes(encoding).map { $0.map { CChar(bitPattern: $0) } + [0] }
    }
    public var fastestEncoding: Encoding { .utf8 }
    public var smallestEncoding: Encoding { unicodeScalars.allSatisfy { $0.value < 0x80 } ? .ascii : .utf8 }
}

// Strings read from and written to the app's files (the in-memory store `Data(contentsOf:)`
// reads, FileManager.swift). These shadow FoundationEssentials' forms, which would go to the WASI
// file system the page does not have. The errors are Foundation's: NSCocoaErrorDomain, 260 for
// a missing file, 261 for bytes the encoding cannot read, 264 when no encoding reads them.
// The path forms carry `__shared` as FoundationEssentials' do: with the same signature these
// shadow them, where a different one left the call ambiguous.
extension String {
    public init(contentsOf url: URL, encoding enc: Encoding) throws {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: enc) else { throw String._readError(261, url) }
        self = text
    }
    public init(contentsOfFile path: __shared String, encoding enc: Encoding) throws {
        try self.init(contentsOf: URL(fileURLWithPath: path), encoding: enc)
    }
    /// The file read in the encoding its bytes are most likely in (a byte-order mark's, else
    /// UTF-8, else Windows Latin 1), which `usedEncoding` is set to.
    public init(contentsOf url: URL, usedEncoding: inout Encoding) throws {
        let data = try Data(contentsOf: url)
        var found: NSString?
        let raw = NSString.stringEncoding(for: data, convertedString: &found, usedLossyConversion: nil)
        guard raw != 0, let found else { throw String._readError(264, url) }
        usedEncoding = Encoding(rawValue: raw)
        self = found.string
    }
    public init(contentsOfFile path: __shared String, usedEncoding: inout Encoding) throws {
        try self.init(contentsOf: URL(fileURLWithPath: path), usedEncoding: &usedEncoding)
    }
    /// The forms without an encoding, which Apple deprecated but still has (SwiftCommonMark's
    /// `Document(contentsOfFile:)`): the encoding is guessed as `usedEncoding` guesses it.
    public init(contentsOf url: URL) throws {
        var encoding = Encoding.utf8
        try self.init(contentsOf: url, usedEncoding: &encoding)
    }
    public init(contentsOfFile path: String) throws {
        var encoding = Encoding.utf8
        try self.init(contentsOf: URL(fileURLWithPath: path), usedEncoding: &encoding)
    }

    /// Writes the string's bytes in the encoding to the file (atomically or not: the store
    /// replaces a file whole either way).
    public func write(to url: URL, atomically useAuxiliaryFile: Bool, encoding enc: Encoding) throws {
        // The core's bytes: `data(using:allowLossyConversion:)` is ambiguous with
        // FoundationEssentials' inside this module.
        guard let data = _bytes(enc).map({ Data($0) }) else {
            throw NSError(domain: NSCocoaErrorDomain, code: 517, userInfo: [NSFilePathErrorKey: url.path])
        }
        try data.write(to: url)
    }
    public func write(toFile path: String, atomically useAuxiliaryFile: Bool, encoding enc: Encoding) throws {
        try write(to: URL(fileURLWithPath: path), atomically: useAuxiliaryFile, encoding: enc)
    }

    static func _readError(_ code: Int, _ url: URL) -> NSError {
        NSError(domain: NSCocoaErrorDomain, code: _MemoryFiles.exists(url) ? code : 260, userInfo: [NSFilePathErrorKey: url.path])
    }
}

extension Substring {
    /// A substring's bytes as this module's `Data`, as `String`'s forms give them.
    /// FoundationEssentials' `StringProtocol` form answers its own `Data`, which a `Data`
    /// parameter here doesn't take (Apollo's `dataString.prefix(upTo: index).data(using: .utf8)`);
    /// a context that wants that `Data` still gets it from that form.
    public func data(using encoding: String.Encoding, allowLossyConversion: Bool = false) -> Data? {
        guard let core = encoding._core, let bytes = _TextEncoding.encode(String(self), as: core, lossy: allowLossyConversion) else { return nil }
        return Data(bytes)
    }
    /// The form without the lossy flag, which a call that leaves it out picks.
    public func data(using encoding: String.Encoding) -> Data? {
        data(using: encoding, allowLossyConversion: false)
    }
}
#endif
