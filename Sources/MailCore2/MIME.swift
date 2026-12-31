// The MIME work behind MailCore2's parser and builder: header folding, encoded words
// (RFC 2047), dates (RFC 5322), multipart bodies, base64 and quoted-printable.
import WebFoundation

enum _MIME {
    // MARK: Text

    /// `text` without its leading and trailing whitespace and newlines.
    static func trim(_ text: some StringProtocol) -> String {
        String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
    }

    /// `text` with each match of `pattern` replaced by `template`.
    static func replace(_ pattern: String, in text: String, with template: String,
                        options: NSRegularExpression.Options = []) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: template)
    }

    static func lastPathComponent(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    static func pathExtension(_ path: String) -> String {
        let name = lastPathComponent(path)
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return String(name[name.index(after: dot)...])
    }

    // MARK: Header

    /// The header fields (unfolded) and the body of a message or part.
    static func splitHeader(_ text: String) -> ([(String, String)], String) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let headerText: Substring, body: String
        if let range = normalized.firstRange(of: "\n\n") {
            headerText = normalized[..<range.lowerBound]
            body = String(normalized[range.upperBound...])
        } else if normalized.hasPrefix("\n") {
            headerText = ""
            body = String(normalized.dropFirst())
        } else {
            headerText = Substring(normalized)
            body = ""
        }
        var fields: [(String, String)] = []
        for line in headerText.split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, first == " " || first == "\t", !fields.isEmpty {
                fields[fields.count - 1].1 += " " + trim(line)
            } else if let colon = line.firstIndex(of: ":") {
                fields.append((trim(line[..<colon]), trim(line[line.index(after: colon)...])))
            }
        }
        return (fields, body)
    }

    static func field(_ fields: [(String, String)], _ name: String) -> String? {
        fields.first { $0.0.lowercased() == name.lowercased() }?.1
    }

    /// A header value's main value and its `key=value` parameters (`text/plain; charset=utf-8`).
    static func parameters(_ value: String) -> (String, [String: String]) {
        var pieces: [String] = []
        var current = "", quoted = false
        for c in value {
            if c == "\"" { quoted.toggle(); continue }
            if c == ";" && !quoted { pieces.append(current); current = ""; continue }
            current.append(c)
        }
        pieces.append(current)
        var params: [String: String] = [:]
        for piece in pieces.dropFirst() {
            let parts = piece.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                params[trim(parts[0]).lowercased()] = trim(parts[1])
            }
        }
        return (trim(pieces[0]).lowercased(), params)
    }

    /// The addresses of a header value, split at commas outside quotes and angle brackets.
    static func splitAddresses(_ value: String) -> [String] {
        var result: [String] = [], current = ""
        var quoted = false, angle = 0
        for c in value {
            switch c {
            case "\"": quoted.toggle()
            case "<" where !quoted: angle += 1
            case ">" where !quoted: angle = max(0, angle - 1)
            case ",", ";":
                if !quoted && angle == 0 {
                    result.append(current)
                    current = ""
                    continue
                }
            default: break
            }
            current.append(c)
        }
        result.append(current)
        return result
    }

    /// The IDs in a `Message-ID`, `In-Reply-To` or `References` value, without angle brackets.
    static func messageIDs(_ value: String) -> [String] {
        var ids: [String] = []
        var rest = Substring(value)
        while let open = rest.firstIndex(of: "<"), let close = rest[open...].firstIndex(of: ">") {
            ids.append(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        if ids.isEmpty {
            ids = value.split(whereSeparator: \.isWhitespace).map(String.init)
        }
        return ids
    }

    // MARK: Encoded words

    /// `=?utf-8?B?...?=` and `=?charset?Q?...?=` words decoded, the space between two words dropped.
    static func decodeWords(_ value: String) -> String {
        guard value.contains("=?") else { return value }
        var result = "", pendingSpace = ""
        var lastWasWord = false
        var i = value.startIndex
        while i < value.endIndex {
            if value[i...].hasPrefix("=?"), let word = encodedWord(in: value, at: i) {
                if !lastWasWord { result += pendingSpace }  // the space between two words goes
                pendingSpace = ""
                result += word.text
                i = word.end
                lastWasWord = true
                continue
            }
            let c = value[i]
            if lastWasWord && c.isWhitespace {
                pendingSpace.append(c)
            } else {
                result += pendingSpace
                pendingSpace = ""
                result.append(c)
                lastWasWord = false
            }
            i = value.index(after: i)
        }
        return result + pendingSpace
    }

    /// The encoded word `=?charset?B|Q?text?=` that starts at `start`, decoded, and where it ends.
    static func encodedWord(in s: String, at start: String.Index) -> (text: String, end: String.Index)? {
        var i = s.index(start, offsetBy: 2)
        guard let charsetEnd = s[i...].firstIndex(of: "?") else { return nil }
        let charset = String(s[i..<charsetEnd])
        i = s.index(after: charsetEnd)
        guard i < s.endIndex else { return nil }
        let kind = s[i].uppercased()
        i = s.index(after: i)
        guard kind == "B" || kind == "Q", i < s.endIndex, s[i] == "?" else { return nil }
        i = s.index(after: i)
        guard let textEnd = s[i...].firstIndex(of: "?") else { return nil }
        let close = s.index(after: textEnd)
        guard close < s.endIndex, s[close] == "=" else { return nil }
        let text = String(s[i..<textEnd])
        let bytes = kind == "B" ? Data(base64Encoded: padded(text)) : quotedPrintable(text, underscoreIsSpace: true)
        guard let bytes, let decoded = String(data: bytes, encoding: encoding(charset)) else { return nil }
        return (decoded, s.index(after: close))
    }

    /// `text` as one UTF-8 base64 encoded word.
    static func encodeWord(_ text: String) -> String {
        "=?utf-8?B?\(Data(text.utf8).base64EncodedString())?="
    }

    static func padded(_ base64: String) -> String {
        let remainder = base64.count % 4
        return remainder == 0 ? base64 : base64 + String(repeating: "=", count: 4 - remainder)
    }

    static func encoding(_ charset: String?) -> String.Encoding {
        switch (charset ?? "utf-8").lowercased() {
        case "us-ascii", "ascii": return .ascii
        case "iso-8859-1", "latin1": return .isoLatin1
        case "iso-8859-2": return .isoLatin2
        case "windows-1252", "cp1252": return .windowsCP1252
        case "utf-16": return .utf16
        default: return .utf8
        }
    }

    // MARK: Bodies

    static func quotedPrintable(_ text: String, underscoreIsSpace: Bool = false) -> Data? {
        var bytes: [UInt8] = []
        let source = Array(text.utf8)
        var i = 0
        func hex(_ b: UInt8) -> UInt8? {
            switch b {
            case 48...57: return b - 48
            case 65...70: return b - 55
            case 97...102: return b - 87
            default: return nil
            }
        }
        while i < source.count {
            let b = source[i]
            if b == UInt8(ascii: "=") {
                if i + 1 < source.count, source[i + 1] == 10 { i += 2; continue }  // soft break
                if i + 2 < source.count, source[i + 1] == 13, source[i + 2] == 10 { i += 3; continue }
                if i + 2 < source.count, let h = hex(source[i + 1]), let l = hex(source[i + 2]) {
                    bytes.append(h << 4 | l)
                    i += 3
                    continue
                }
            }
            bytes.append(underscoreIsSpace && b == UInt8(ascii: "_") ? 32 : b)
            i += 1
        }
        return Data(bytes)
    }

    static func decodeBody(_ body: String, encoding: String?) -> Data {
        switch (encoding ?? "").lowercased() {
        case "base64":
            return Data(base64Encoded: padded(body.filter { !$0.isWhitespace })) ?? Data()
        case "quoted-printable":
            return quotedPrintable(body) ?? Data(body.utf8)
        default:
            return Data(body.utf8)
        }
    }

    static func base64Lines(_ data: Data) -> String {
        let text = data.base64EncodedString()
        var lines: [Substring] = []
        var start = text.startIndex
        while start < text.endIndex {
            let end = text.index(start, offsetBy: 76, limitedBy: text.endIndex) ?? text.endIndex
            lines.append(text[start..<end])
            start = end
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// The part a header and body make: a multipart's parts, a message part, else an attachment.
    static func part(fields: [(String, String)], body: String) -> MCOAbstractPart {
        let (type, params) = parameters(field(fields, "Content-Type") ?? "text/plain; charset=us-ascii")
        let (disposition, dispositionParams) = parameters(field(fields, "Content-Disposition") ?? "")
        if type.hasPrefix("multipart/"), let boundary = params["boundary"] {
            let multipart = MCOAbstractMultipart()
            multipart.mimeType = type
            let marker = "--" + boundary
            var pieces = body.split(separator: marker, omittingEmptySubsequences: false).map(String.init)
            pieces.removeFirst()  // the preamble
            for piece in pieces {
                if piece.hasPrefix("--") { break }  // the closing marker
                let trimmed = piece.hasPrefix("\n") ? String(piece.dropFirst()) : piece
                let (partFields, partBody) = splitHeader(trimmed)
                multipart.parts.append(part(fields: partFields, body: partBody.hasSuffix("\n") ? String(partBody.dropLast()) : partBody))
            }
            return multipart
        }
        if type == "message/rfc822" {
            let message = MCOAbstractMessagePart()
            message.mimeType = type
            let (innerFields, innerBody) = splitHeader(body)
            message.header = MCOMessageHeader()
            message.header.read(innerFields)
            message.mainPart = part(fields: innerFields, body: innerBody)
            return message
        }
        let attachment = MCOAttachment()
        attachment.mimeType = type
        attachment.charset = params["charset"]
        attachment.data = decodeBody(body, encoding: field(fields, "Content-Transfer-Encoding"))
        attachment.filename = (dispositionParams["filename"] ?? params["name"]).map { decodeWords($0) }
        attachment.contentID = field(fields, "Content-ID").flatMap { messageIDs($0).first }
        attachment.isInlineAttachment = disposition == "inline" && attachment.contentID != nil
        attachment.isAttachment = disposition == "attachment" || (!type.hasPrefix("text/") && !attachment.isInlineAttachment)
        return attachment
    }

    static func mimeType(_ filename: String) -> String {
        switch pathExtension(filename).lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "pdf": return "application/pdf"
        case "txt": return "text/plain"
        case "html", "htm": return "text/html"
        case "zip": return "application/zip"
        default: return "application/octet-stream"
        }
    }

    // MARK: Text and HTML

    static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func htmlFromText(_ text: String) -> String {
        escapeHTML(text).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "<br/>")
    }

    static func textFromHTML(_ html: String) -> String {
        var text = replace(#"<(script|style)[^>]*>[\s\S]*?</\1>"#, in: html, with: "", options: [.caseInsensitive])
        text = replace(#"<br\s*/?>|</p>|</div>"#, in: text, with: "\n", options: [.caseInsensitive])
        text = replace("<[^>]+>", in: text, with: "")
        for (entity, char) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: char)
        }
        return trim(text)
    }

    // MARK: Dates

    static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        return formatter.string(from: date)
    }

    static func parseDate(_ value: String) -> Date? {
        let text = replace(#"\s*\([^)]*\)$"#, in: trim(value), with: "")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "EEE, d MMM yy HH:mm:ss Z"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }
}
