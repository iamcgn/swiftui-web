// The wasm JSON coder held to Foundation's JSONEncoder and JSONDecoder (#1052 to #1055): each
// case runs through both, natively, and the two must agree.
import Testing
import Foundation
@testable import WebFoundation

@Suite struct JSONParityTests {
    private func ours<T: Encodable>(_ value: T, snakeCase: Bool = false) throws -> Data {
        var options = _JSONEncodingOptions()
        if snakeCase { options.keyStrategy = .snakeCase }
        var format = _JSONFormat()
        format.sortedKeys = true
        return try _TransferJSONEncoder().encode(value, options: options, format: format)
    }

    private func theirs<T: Encodable>(_ value: T, snakeCase: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if snakeCase { encoder.keyEncodingStrategy = .convertToSnakeCase }
        return try encoder.encode(value)
    }

    private func ours<T: Decodable>(_ type: T.Type, _ data: Data, snakeCase: Bool = false) throws -> T {
        var options = _JSONDecodingOptions()
        options.convertsFromSnakeCase = snakeCase
        return try _TransferJSONDecoder().decode(type, from: data, options: options)
    }

    private func theirs<T: Decodable>(_ type: T.Type, _ data: Data, snakeCase: Bool = false) throws -> T {
        let decoder = JSONDecoder()
        if snakeCase { decoder.keyDecodingStrategy = .convertFromSnakeCase }
        return try decoder.decode(type, from: data)
    }

    struct Order: Codable, Equatable {
        var userIdCode: Int
        var labels: [String: Int]
    }

    /// #1052: a key strategy renames a model's keys, not a `[String: …]` dictionary's.
    @Test func snakeCaseLeavesDictionaryKeys() throws {
        let order = Order(userIdCode: 2, labels: ["customerID": 1, "orderTotal": 3])
        let encoded = try ours(order, snakeCase: true)
        #expect(String(decoding: encoded, as: UTF8.self) == String(decoding: try theirs(order, snakeCase: true), as: UTF8.self))
        #expect(String(decoding: encoded, as: UTF8.self) == #"{"labels":{"customerID":1,"orderTotal":3},"user_id_code":2}"#)
        let json = Data(#"{"user_id_code":2,"labels":{"item_count":1,"order_total":3}}"#.utf8)
        let decoded = try ours(Order.self, json, snakeCase: true)
        #expect(decoded == (try theirs(Order.self, json, snakeCase: true)))
        #expect(decoded.labels.keys.sorted() == ["item_count", "order_total"] && decoded.userIdCode == 2)
    }

    /// #1053: the whole `UInt64` range encodes and decodes.
    @Test func theWholeUInt64RangeRoundTrips() throws {
        let values: [UInt64] = [9_007_199_254_740_993, 9_223_372_036_854_775_807, 9_223_372_036_854_775_808, .max]
        let encoded = try ours(values)
        #expect(encoded == (try theirs(values)))
        #expect(try ours([UInt64].self, encoded) == values)
        #expect(try ours([UInt64].self, Data("[18446744073709551615]".utf8)) == [.max])
        #expect(try ours([UInt].self, Data("[18446744073709551615]".utf8)) == [UInt(UInt64.max)])
    }

    /// #1054: a UTF-8 byte order mark and BOM-marked UTF-16 documents read like plain UTF-8.
    @Test func byteOrderMarksAndUTF16Decode() throws {
        let documents: [[UInt8]] = [
            Array("[7]".utf8),
            [0xEF, 0xBB, 0xBF] + Array("[7]".utf8),
            [0xFF, 0xFE, 0x5B, 0x00, 0x37, 0x00, 0x5D, 0x00],
            [0xFE, 0xFF, 0x00, 0x5B, 0x00, 0x37, 0x00, 0x5D],
        ]
        for bytes in documents {
            let data = Data(bytes)
            #expect(try ours([Int].self, data) == [7], "\(bytes)")
            #expect(try theirs([Int].self, data) == [7], "Foundation: \(bytes)")
        }
    }

    /// #1055: numbers follow JSON's grammar and stay finite.
    @Test func numbersFollowJSONsGrammar() throws {
        for good in ["0", "1.25", "1e+3", "-0", "-0.5", "2E-2", "123456789"] {
            let data = Data("[\(good)]".utf8)
            #expect(try ours([Double].self, data) == (try theirs([Double].self, data)), "\(good)")
        }
        for bad in ["01", "1.", "-01", "1.e2", "1e500", "1e", "+1", ".5", "-"] {
            let data = Data("[\(bad)]".utf8)
            #expect(throws: (any Error).self, "\(bad)") { try ours([Double].self, data) }
            #expect(throws: (any Error).self, "Foundation: \(bad)") { try theirs([Double].self, data) }
        }
    }
}
