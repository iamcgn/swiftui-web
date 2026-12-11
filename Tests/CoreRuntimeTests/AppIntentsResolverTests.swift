// AppIntents resolvers (sw-frameworks): the built-in resolvers turn text and numbers into a
// parameter's value and refuse one outside its bounds; a specification tries its resolvers in
// order; a parameter given resolvers resolves a value of another type and sets it; and the asks
// a resolver's context offers throw, since no one can be asked on the web.
import Testing
import Foundation
import SwiftUI
import AppIntents
#if os(Linux)
import WebFoundation   // LocalizedStringResource
#endif

#if !os(WASI)
private struct CountIntent: AppIntent {
    static let title: LocalizedStringResource = "Count"
    @Parameter(title: "Cups", inclusiveRange: (1, 8), resolvers: { IntFromStringResolver(); IntFromDoubleResolver(roundingRule: .down) })
    var cups: Int
    func perform() async throws -> some IntentResult { .result() }
}

/// A resolver of the app's own: a size name as a number of cups.
private struct CupSizeResolver: Resolver {
    typealias Input = String
    typealias Output = Int
    func resolve(from input: String, context: Context) async throws -> Int? {
        ["small": 1, "large": 3][input]
    }
}

@ResolverSpecificationBuilder<Int> private func cupResolvers() -> ResolverSpecificationBuilder<Int>.Specification {
    CupSizeResolver()
    IntFromStringResolver()
}

@Suite struct AppIntentsResolverTests {
    @Test func builtInResolversReadTextAndNumbers() async throws {
        let ints = IntentParameterContext<Int>(title: "Count")
        #expect(try await IntFromStringResolver().resolve(from: " 42 ", context: ints) == 42)
        #expect(try await IntFromStringResolver(radix: 16).resolve(from: "ff", context: ints) == 255)
        #expect(try await IntFromStringResolver().resolve(from: "many", context: ints) == nil)
        #expect(try await IntFromDoubleResolver().resolve(from: 2.5, context: ints) == 3)
        #expect(try await IntFromDoubleResolver(roundingRule: .down).resolve(from: 2.5, context: ints) == 2)
        #expect(try await IntFromDoubleResolver().resolve(from: .infinity, context: ints) == nil)

        let doubles = IntentParameterContext<Double>(title: "Amount")
        #expect(try await DoubleFromIntResolver().resolve(from: 3, context: doubles) == 3.0)
        #expect(try await DoubleFromStringResolver().resolve(from: "1.25", context: doubles) == 1.25)

        let strings = IntentParameterContext<String>(title: "Name")
        #expect(try await StringFromIntResolver().resolve(from: 7, context: strings) == "7")
        #expect(try await BoolFromStringResolver().resolve(from: "Yes", context: IntentParameterContext<Bool>(title: "On")) == true)
        #expect(try await BoolFromStringResolver().resolve(from: "maybe", context: IntentParameterContext<Bool>(title: "On")) == nil)
        #expect(try await URLFromStringResolver().resolve(from: "https://example.com/a", context: IntentParameterContext<URL>(title: "Link"))?.host == "example.com")
        #expect(try await StringSearchCriteriaFromStringResolverSpecificification()
            .resolve(from: "tea", context: IntentParameterContext<StringSearchCriteria>(title: "Search"))?.term == "tea")
    }

    @Test func aResolverRefusesAValueOutsideTheBounds() async throws {
        let bounded = IntentParameterContext<Int>(title: "Cups", inclusiveRange: (lowerBound: 1, upperBound: 8))
        #expect(try await IntResolver().resolve(from: 8, context: bounded) == 8)
        await #expect(throws: AppIntentError.self) { _ = try await IntResolver().resolve(from: 9, context: bounded) }
        await #expect(throws: AppIntentError.self) { _ = try await IntFromStringResolver().resolve(from: "0", context: bounded) }
    }

    @Test func aSpecificationTriesItsResolversInOrder() async throws {
        let context = IntentParameterContext<Int>(title: "Cups")
        let defaults = Int.defaultResolverSpecification
        #expect(Array(defaults).count == 3)
        #expect(try await defaults.resolve("12", context: context) == 12)
        #expect(try await defaults.resolve(4.6, context: context) == 5)
        #expect(try await defaults.resolve(Date(), context: context) == nil)

        let custom = cupResolvers()
        #expect(try await custom.resolve("large", context: context) == 3)
        #expect(try await custom.resolve("2", context: context) == 2)
        #expect(custom == custom && custom != defaults)
        #expect(Array(EmptyResolverSpecification<Int>()).isEmpty)
        #expect(Array(Bool.defaultResolverSpecification).count == 1)
    }

    @Test func aParameterResolvesAValueOfAnotherType() async throws {
        let intent = CountIntent()
        #expect(try await intent.$cups._resolveAndSet("3"))
        #expect(intent.cups == 3)
        #expect(try await intent.$cups._resolveAndSet(6.9))
        #expect(intent.cups == 6)
        #expect(try await intent.$cups._resolveAndSet(5))
        #expect(intent.cups == 5)
        #expect(try await !intent.$cups._resolveAndSet(Date()))
        await #expect(throws: AppIntentError.self) { _ = try await intent.$cups._resolveAndSet("20") }
        #expect(intent.cups == 5)
    }

    @Test func aContextsAsksThrowOnTheWeb() async throws {
        let context = IntentParameterContext<String>(title: "Name", isOptional: true)
        #expect(context.isOptional && context.title.key == "Name")
        #expect(context.controlStyle == .stepper && context.dateKind == nil)
        await #expect(throws: AppIntentError.self) { _ = try await context.requestValue("Which name?") }
        await #expect(throws: AppIntentError.self) { _ = try await context.requestDisambiguation(among: ["A", "B"]) }
        await #expect(throws: AppIntentError.self) { _ = try await context.requestConfirmation(for: "A", dialog: nil, view: Text("A")) }
        _ = context.needsValueError()
        _ = context.needsDisambiguationError(among: ["A"])
    }
}
#endif
