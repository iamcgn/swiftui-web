// The DER and PEM forms CryptoKit's keys and signatures take: a key's SubjectPublicKeyInfo
// (RFC 5480) and its PKCS #8 or SEC 1 private key (RFC 5208, RFC 5915), and an ECDSA signature's
// two integers. Only what those need: sequences, integers, octet and bit strings, object
// identifiers and the explicit tags SEC 1 uses.

/// The errors parsing a DER or PEM document throws.
public enum CryptoKitASN1Error: Error, Equatable, Hashable, Sendable {
    case invalidFieldIdentifier
    case unexpectedFieldType
    case invalidObjectIdentifier
    case invalidASN1Object
    case invalidASN1IntegerEncoding
    case truncatedASN1Field
    case unsupportedFieldLength
    case invalidPEMDocument
}

enum _DER {
    static let sequence: UInt8 = 0x30
    static let integer: UInt8 = 0x02
    static let bitString: UInt8 = 0x03
    static let octetString: UInt8 = 0x04
    static let objectIdentifier: UInt8 = 0x06

    /// id-ecPublicKey, 1.2.840.10045.2.1.
    static let ecPublicKey: [UInt8] = [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01]
    /// prime256v1 (secp256r1), 1.2.840.10045.3.1.7.
    static let prime256v1: [UInt8] = [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07]

    // MARK: Writing

    static func element(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [tag]
        if content.count < 0x80 {
            out.append(UInt8(content.count))
        } else {
            var length: [UInt8] = []
            var count = content.count
            while count > 0 { length.insert(UInt8(count & 0xFF), at: 0); count >>= 8 }
            out.append(0x80 | UInt8(length.count))
            out += length
        }
        return out + content
    }

    /// A non-negative integer from its big-endian bytes: the shortest form, with a zero byte in
    /// front when the top bit is set.
    static func unsignedInteger(_ bytes: [UInt8]) -> [UInt8] {
        var trimmed = Array(bytes.drop(while: { $0 == 0 }))
        if trimmed.isEmpty { trimmed = [0] }
        if trimmed[0] & 0x80 != 0 { trimmed.insert(0, at: 0) }
        return element(integer, trimmed)
    }

    static func algorithm(curve: [UInt8]) -> [UInt8] {
        element(sequence, element(objectIdentifier, ecPublicKey) + element(objectIdentifier, curve))
    }

    /// SubjectPublicKeyInfo for an elliptic-curve point in its X9.63 form.
    static func subjectPublicKeyInfo(curve: [UInt8], x963 point: [UInt8]) -> [UInt8] {
        element(sequence, algorithm(curve: curve) + element(bitString, [0] + point))
    }

    /// PKCS #8 around a SEC 1 key with its public key and without its parameters, as Apple's
    /// (and OpenSSL's) are written.
    static func pkcs8(curve: [UInt8], scalar: [UInt8], x963 point: [UInt8]) -> [UInt8] {
        let sec1 = element(sequence, element(integer, [1]) + element(octetString, scalar)
                           + element(0xA1, element(bitString, [0] + point)))
        return element(sequence, element(integer, [0]) + algorithm(curve: curve) + element(octetString, sec1))
    }

    // MARK: Reading

    struct Node {
        let tag: UInt8
        let content: ArraySlice<UInt8>
    }

    /// The elements one after another in the bytes.
    static func elements(_ bytes: ArraySlice<UInt8>) throws -> [Node] {
        var nodes: [Node] = []
        var index = bytes.startIndex
        while index < bytes.endIndex {
            let tag = bytes[index]
            guard tag & 0x1F != 0x1F else { throw CryptoKitASN1Error.invalidFieldIdentifier }
            index += 1
            guard index < bytes.endIndex else { throw CryptoKitASN1Error.truncatedASN1Field }
            var length = Int(bytes[index])
            index += 1
            if length & 0x80 != 0 {
                let count = length & 0x7F
                guard count > 0, count <= 4 else { throw CryptoKitASN1Error.unsupportedFieldLength }
                guard bytes.endIndex - index >= count else { throw CryptoKitASN1Error.truncatedASN1Field }
                length = 0
                for byte in bytes[index..<(index + count)] { length = length << 8 | Int(byte) }
                guard length >= 0x80 else { throw CryptoKitASN1Error.unsupportedFieldLength }  // DER is minimal
                index += count
            }
            guard bytes.endIndex - index >= length else { throw CryptoKitASN1Error.truncatedASN1Field }
            nodes.append(Node(tag: tag, content: bytes[index..<(index + length)]))
            index += length
        }
        return nodes
    }

    /// The one element the bytes hold, which must have the tag.
    static func single(_ bytes: ArraySlice<UInt8>, tag: UInt8) throws -> ArraySlice<UInt8> {
        let nodes = try elements(bytes)
        guard nodes.count == 1 else { throw CryptoKitASN1Error.invalidASN1Object }
        guard nodes[0].tag == tag else { throw CryptoKitASN1Error.unexpectedFieldType }
        return nodes[0].content
    }

    /// A non-negative integer's big-endian bytes, left-padded or checked to the width.
    static func unsignedInteger(_ node: Node, width: Int) throws -> [UInt8] {
        guard node.tag == integer else { throw CryptoKitASN1Error.unexpectedFieldType }
        let bytes = Array(node.content)
        guard let first = bytes.first else { throw CryptoKitASN1Error.invalidASN1IntegerEncoding }
        guard first & 0x80 == 0 else { throw CryptoKitASN1Error.invalidASN1IntegerEncoding }  // negative
        if bytes.count > 1, first == 0, bytes[1] & 0x80 == 0 { throw CryptoKitASN1Error.invalidASN1IntegerEncoding }
        let value = Array(bytes.drop(while: { $0 == 0 }))
        guard value.count <= width else { throw CryptoKitASN1Error.invalidASN1IntegerEncoding }
        return [UInt8](repeating: 0, count: width - value.count) + value
    }

    static func checkAlgorithm(_ node: Node, curve: [UInt8]) throws {
        guard node.tag == sequence else { throw CryptoKitASN1Error.unexpectedFieldType }
        let parts = try elements(node.content)
        guard parts.count == 2, parts.allSatisfy({ $0.tag == objectIdentifier }) else { throw CryptoKitASN1Error.invalidASN1Object }
        guard Array(parts[0].content) == ecPublicKey, Array(parts[1].content) == curve else {
            throw CryptoKitASN1Error.invalidObjectIdentifier
        }
    }

    /// The point a SubjectPublicKeyInfo holds, in its X9.63 or compressed form.
    static func publicKeyPoint(_ der: [UInt8], curve: [UInt8]) throws -> [UInt8] {
        let parts = try elements(try single(der[...], tag: sequence))
        guard parts.count == 2 else { throw CryptoKitASN1Error.invalidASN1Object }
        try checkAlgorithm(parts[0], curve: curve)
        guard parts[1].tag == bitString else { throw CryptoKitASN1Error.unexpectedFieldType }
        guard parts[1].content.first == 0 else { throw CryptoKitASN1Error.invalidASN1Object }  // whole bytes
        return Array(parts[1].content.dropFirst())
    }

    /// The scalar and, if it's there, the public point of a PKCS #8 or SEC 1 private key.
    static func privateKey(_ der: [UInt8], curve: [UInt8], scalarWidth: Int) throws -> (scalar: [UInt8], point: [UInt8]?) {
        let parts = try elements(try single(der[...], tag: sequence))
        guard let version = parts.first, version.tag == integer else { throw CryptoKitASN1Error.unexpectedFieldType }
        switch Array(version.content) {
        case [0]:  // PKCS #8: version, algorithm, the SEC 1 key in an octet string
            guard parts.count >= 3 else { throw CryptoKitASN1Error.invalidASN1Object }
            try checkAlgorithm(parts[1], curve: curve)
            guard parts[2].tag == octetString else { throw CryptoKitASN1Error.unexpectedFieldType }
            return try sec1(Array(parts[2].content), curve: curve, scalarWidth: scalarWidth)
        case [1]:
            return try sec1(der, curve: curve, scalarWidth: scalarWidth)
        default:
            throw CryptoKitASN1Error.invalidASN1Object
        }
    }

    /// SEC 1's ECPrivateKey: version 1, the scalar, then optional [0] parameters and [1] point.
    static func sec1(_ der: [UInt8], curve: [UInt8], scalarWidth: Int) throws -> (scalar: [UInt8], point: [UInt8]?) {
        let parts = try elements(try single(der[...], tag: sequence))
        guard parts.count >= 2, parts[0].tag == integer, Array(parts[0].content) == [1] else {
            throw CryptoKitASN1Error.invalidASN1Object
        }
        guard parts[1].tag == octetString else { throw CryptoKitASN1Error.unexpectedFieldType }
        let scalar = Array(parts[1].content)
        guard scalar.count == scalarWidth else { throw CryptoKitASN1Error.invalidASN1Object }
        var point: [UInt8]?
        for part in parts.dropFirst(2) {
            switch part.tag {
            case 0xA0:
                let oid = try single(part.content, tag: objectIdentifier)
                guard Array(oid) == curve else { throw CryptoKitASN1Error.invalidObjectIdentifier }
            case 0xA1:
                let bits = try single(part.content, tag: bitString)
                guard bits.first == 0 else { throw CryptoKitASN1Error.invalidASN1Object }
                point = Array(bits.dropFirst())
            default:
                throw CryptoKitASN1Error.unexpectedFieldType
            }
        }
        return (scalar, point)
    }

    // MARK: PEM

    /// A PEM document with the label, its base64 in 64-character lines.
    static func pem(_ label: String, _ der: [UInt8]) -> String {
        let base64 = Data(der).base64EncodedString()
        var lines: [String] = ["-----BEGIN \(label)-----"]
        var index = base64.startIndex
        while index < base64.endIndex {
            let end = base64.index(index, offsetBy: 64, limitedBy: base64.endIndex) ?? base64.endIndex
            lines.append(String(base64[index..<end]))
            index = end
        }
        lines.append("-----END \(label)-----")
        return lines.joined(separator: "\n")
    }

    /// The DER bytes of the PEM document, and its label.
    static func der(fromPEM document: String) throws -> (label: String, der: [UInt8]) {
        let lines = document.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { String($0.drop(while: { $0.isWhitespace }).reversed().drop(while: { $0.isWhitespace }).reversed()) }
            .filter { !$0.isEmpty }
        guard let first = lines.first, let last = lines.last, lines.count >= 2,
              first.hasPrefix("-----BEGIN "), first.hasSuffix("-----"),
              last.hasPrefix("-----END "), last.hasSuffix("-----")
        else { throw CryptoKitASN1Error.invalidPEMDocument }
        let label = String(first.dropFirst(11).dropLast(5))
        guard String(last.dropFirst(9).dropLast(5)) == label,
              let data = Data(base64Encoded: lines.dropFirst().dropLast().joined())
        else { throw CryptoKitASN1Error.invalidPEMDocument }
        return (label, Array(data))
    }
}
