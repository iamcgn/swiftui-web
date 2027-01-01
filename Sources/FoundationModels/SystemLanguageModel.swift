// Foundation Models on the web (iOS 26): the on-device language model's API, so an app that
// offers writing help or tagging builds and runs. A browser has no on-device model, so the
// system model reports itself unavailable (`.deviceNotEligible`, as on a device without Apple
// Intelligence) and every request fails with `GenerationError.assetsUnavailable`. Apps check
// `availability` or `isAvailable` first and hide the feature, as they do on such a device. The
// model is a stub only in a browser and the desktop app, which can't reach Apple's on-device
// model: asking for it warns once in the console (`_WebStub`) and answers as above.
// `@Generable` and `@Guide` build the same conformances and schemas as Apple's macros, and
// `GeneratedContent` reads and writes JSON, so the app's own types and tools round-trip.
@_exported import WebFoundation

/// The on-device language model behind Apple Intelligence.
public final class SystemLanguageModel: Sendable {
    /// The base model, for general use.
    public static let `default` = SystemLanguageModel()

    /// What the model is used for.
    public struct UseCase: Sendable, Equatable, Hashable {
        let name: String
        /// Chat, writing help and other general tasks.
        public static let general = UseCase(name: "general")
        /// Tagging and extracting entities from text.
        public static let contentTagging = UseCase(name: "contentTagging")
    }

    /// The safety checks applied to the model's input and output.
    public struct Guardrails: Sendable, Equatable {
        let permissive: Bool
        /// The standard checks.
        public static let `default` = Guardrails(permissive: false)
        /// Checks relaxed for transforming the user's own text.
        public static let permissiveContentTransformations = Guardrails(permissive: true)
    }

    /// Whether the model can be used.
    public enum Availability: Equatable, Sendable {
        /// Why the model can't be used.
        public enum UnavailableReason: Equatable, Sendable {
            /// The device doesn't support Apple Intelligence.
            case deviceNotEligible
            /// Apple Intelligence is turned off.
            case appleIntelligenceNotEnabled
            /// The model is still downloading or otherwise not ready.
            case modelNotReady
        }
        case available
        case unavailable(UnavailableReason)
    }

    /// The use case the model was made for.
    public let useCase: UseCase
    /// The checks the model applies.
    public let guardrails: Guardrails

    /// The model for `useCase`.
    public init(useCase: UseCase = .general, guardrails: Guardrails = .default) {
        self.useCase = useCase
        self.guardrails = guardrails
    }

    /// Always unavailable in a browser: there is no on-device model to run.
    public var availability: Availability {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("SystemLanguageModel.availability", "it is .unavailable(.deviceNotEligible), so isAvailable is false")
        return .unavailable(.deviceNotEligible)
    }

    /// Whether `availability` is `.available`: never, in a browser.
    public var isAvailable: Bool { availability == .available }

    /// Whether the model supports `locale`: none, as the model isn't here.
    public func supportsLocale(_ locale: Locale = Locale.current) -> Bool {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("SystemLanguageModel.supportsLocale(_:)", "it is false for every locale")
        return false
    }
}
