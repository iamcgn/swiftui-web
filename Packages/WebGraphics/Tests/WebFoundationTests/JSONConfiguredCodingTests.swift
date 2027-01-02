// The JSON coders' configuration forms (encode(_:configuration:), decode(_:from:configuration:))
// held to Foundation's: the same document from a configured value, the same value back.
import Testing
import Foundation
@testable import WebFoundation

@Suite struct JSONConfiguredCodingTests {
    struct PriceUnit: Sendable { var currency: String; var scale: Int }

    struct Price: EncodableWithConfiguration, DecodableWithConfiguration, Equatable {
        var cents: Int
        var currency: String

        enum Keys: String, CodingKey { case amount, currency }

        func encode(to encoder: any Encoder, configuration: PriceUnit) throws {
            var container = encoder.container(keyedBy: Keys.self)
            try container.encode(Double(cents) / Double(configuration.scale), forKey: .amount)
            try container.encode(configuration.currency, forKey: .currency)
        }

        init(cents: Int, currency: String) { self.cents = cents; self.currency = currency }

        init(from decoder: any Decoder, configuration: PriceUnit) throws {
            let container = try decoder.container(keyedBy: Keys.self)
            cents = Int((try container.decode(Double.self, forKey: .amount) * Double(configuration.scale)).rounded())
            currency = try container.decodeIfPresent(String.self, forKey: .currency) ?? configuration.currency
        }
    }

    enum Dollars: EncodingConfigurationProviding, DecodingConfigurationProviding {
        static let encodingConfiguration = PriceUnit(currency: "USD", scale: 100)
        static let decodingConfiguration = PriceUnit(currency: "USD", scale: 100)
    }

    private func ours(_ price: Price, _ unit: PriceUnit) throws -> String {
        var format = _JSONFormat()
        format.sortedKeys = true
        return String(decoding: try _TransferJSONEncoder().encode(_ConfiguredEncodable(price, configuration: unit), options: _JSONEncodingOptions(), format: format), as: UTF8.self)
    }

    @Test func aConfiguredValueWritesWhatFoundationWrites() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let price = Price(cents: 1250, currency: "USD")
        let yen = PriceUnit(currency: "JPY", scale: 1)
        #expect(try ours(price, yen) == String(decoding: try encoder.encode(price, configuration: yen), as: UTF8.self))
        #expect(try ours(price, Dollars.encodingConfiguration) == String(decoding: try encoder.encode(price, configuration: Dollars.self), as: UTF8.self))
        #expect(try ours(price, Dollars.encodingConfiguration) == #"{"amount":12.5,"currency":"USD"}"#)
    }

    @Test func aConfiguredValueReadsBackAsFoundationReadsIt() throws {
        let data = Data(#"{"amount":12.5}"#.utf8)
        let unit = PriceUnit(currency: "EUR", scale: 100)
        let mine = try _ConfiguredDecodable<Price>.decode(configuration: unit) { try _TransferJSONDecoder().decode($0, from: data, options: _JSONDecodingOptions()) }
        let foundations = try JSONDecoder().decode(Price.self, from: data, configuration: unit)
        #expect(mine == foundations && mine == Price(cents: 1250, currency: "EUR"))
        let provided = try JSONDecoder().decode(Price.self, from: data, configuration: Dollars.self)
        let mineProvided = try _ConfiguredDecodable<Price>.decode(configuration: Dollars.decodingConfiguration) { try _TransferJSONDecoder().decode($0, from: data, options: _JSONDecodingOptions()) }
        #expect(mineProvided == provided)
        // Outside a configured decode there's no configuration to read.
        #expect(throws: DecodingError.self) { try _TransferJSONDecoder().decode(_ConfiguredDecodable<Price>.self, from: data, options: _JSONDecodingOptions()) }
    }
}
