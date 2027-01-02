// The configuration forms of the JSON coders, `encode(_:configuration:)` and
// `decode(_:from:configuration:)`, with a configuration value or a type that provides one
// (as `AttributedString` is coded with an attribute scope). The value travels in a wrapper
// that hands the coder to the value's own configured coding, so the JSON is what the value
// writes at the top level, as Foundation's coders write it.
#if !os(WASI)
import Foundation
#endif

/// A value coded with its configuration, as the top-level value of a document.
package struct _ConfiguredEncodable<Value: EncodableWithConfiguration>: Encodable {
    package let value: Value
    package let configuration: Value.EncodingConfiguration

    package init(_ value: Value, configuration: Value.EncodingConfiguration) {
        self.value = value
        self.configuration = configuration
    }

    package func encode(to encoder: any Encoder) throws {
        try value.encode(to: encoder, configuration: configuration)
    }
}

/// The configuration a `_ConfiguredDecodable` reads while its document decodes.
package enum _JSONDecodingConfiguration {
    package final class Box: @unchecked Sendable {
        let value: Any
        init(_ value: Any) { self.value = value }
    }

    @TaskLocal package static var current: Box?
}

/// A value decoded with its configuration from the top level of a document.
package struct _ConfiguredDecodable<Value: DecodableWithConfiguration>: Decodable {
    package let value: Value

    package init(from decoder: any Decoder) throws {
        guard let configuration = _JSONDecodingConfiguration.current?.value as? Value.DecodingConfiguration else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "No decoding configuration for \(Value.self)."))
        }
        value = try Value(from: decoder, configuration: configuration)
    }

    /// Decodes `Value` with `configuration` through `decode`, a coder's plain decode.
    package static func decode(configuration: Value.DecodingConfiguration, _ decode: (_ConfiguredDecodable<Value>.Type) throws -> _ConfiguredDecodable<Value>) throws -> Value {
        try _JSONDecodingConfiguration.$current.withValue(.init(configuration)) { try decode(Self.self).value }
    }
}
