// Resolvers: how a parameter turns a value of another type into its own (a String the user typed
// into an Int, a Double into an Int). On iOS the system runs a parameter's resolvers when Siri or
// Shortcuts hands it a value of the wrong type. Nothing hands a parameter a value on the web, so
// nothing runs them for the app, but they resolve when called, and a parameter keeps the ones it
// was given (`@Parameter(title: "Count", resolvers: { IntFromStringResolver() })`).
import WebFoundation
import SwiftUI

// MARK: - The parameter a resolver works for

/// What a resolver knows about the parameter it resolves for: its title, whether it may be empty,
/// its bounds and the ways it would ask the user. There is no one to ask on the web, so the asks
/// throw, as the parameter's own do.
public struct IntentParameterContext<Value: _IntentValue>: @unchecked Sendable {
    /// The parameter's name, as Shortcuts shows it.
    public let title: LocalizedStringResource
    /// Whether the parameter may be empty.
    public let isOptional: Bool
    /// The bounds of a number parameter, if it has them.
    public let inclusiveRange: (lowerBound: Value, upperBound: Value)?
    /// The names a Boolean parameter shows for its two values.
    public let displayName: Bool.IntentDisplayName?
    /// Whether a measurement parameter shows its value in the units of the person's locale.
    public let unitAdjustForLocale: Bool
    /// Whether a measurement parameter takes negative values.
    public let supportsNegativeNumbers: Bool
    let requestValueDialog: IntentDialog?
    let controlStyleName: String
    let dateKindName: String?

    /// A context for a parameter with only a title, for resolving a value outside an intent.
    public init(title: LocalizedStringResource, isOptional: Bool = false, inclusiveRange: (lowerBound: Value, upperBound: Value)? = nil) {
        self.title = title
        self.isOptional = isOptional
        self.inclusiveRange = inclusiveRange
        displayName = nil
        unitAdjustForLocale = true
        supportsNegativeNumbers = true
        requestValueDialog = nil
        controlStyleName = "stepper"
        dateKindName = nil
    }

    init<Parameter>(_ parameter: IntentParameter<Parameter>) where Parameter.ValueType == Value {
        title = parameter.title
        isOptional = parameter.isOptional
        inclusiveRange = parameter.inclusiveRange.map { (lowerBound: $0.lowerBound, upperBound: $0.upperBound) }
        displayName = parameter.displayName
        unitAdjustForLocale = parameter.unitAdjustForLocale
        supportsNegativeNumbers = parameter.supportsNegativeNumbers
        requestValueDialog = parameter.requestValueDialog
        controlStyleName = parameter.controlStyle.name
        dateKindName = parameter.dateKind.map { "\($0)" }
    }

    /// The error that tells the system to ask for the parameter's value. Nothing asks on the web.
    public func needsValueError(_ dialog: IntentDialog? = nil) -> AppIntentError {
        AppIntentError(.needsValue(title, dialog ?? requestValueDialog))
    }

    /// Asks the user for a value. There is no one to ask on the web, so this throws.
    public func requestValue(_ dialog: IntentDialog? = nil) async throws -> Value {
        throw needsValueError(dialog)
    }

    /// Asks the user to pick one of several values. There is no one to ask on the web, so this
    /// throws.
    public func requestDisambiguation(among itemsToDisambiguate: [Value], dialog: IntentDialog? = nil) async throws -> Value {
        throw AppIntentError(.unanswered(title))
    }

    /// The error that tells the system to ask the user to pick one of several values.
    public func needsDisambiguationError(among itemsToDisambiguate: [Value], dialog: IntentDialog? = nil) -> AppIntentError {
        AppIntentError(.unanswered(title))
    }

    /// Asks the user to confirm a value. There is no one to ask on the web, so this throws.
    public func requestConfirmation(for itemToConfirm: Value, dialog: IntentDialog? = nil) async throws -> Bool {
        throw AppIntentError(.unanswered(title))
    }

    /// Asks the user to confirm a value, showing a view. There is no one to ask on the web, so
    /// this throws.
    public func requestConfirmation<Content: View>(for itemToConfirm: Value, dialog: IntentDialog? = nil, view: Content) async throws -> Bool {
        throw AppIntentError(.unanswered(title))
    }
}

extension IntentParameterContext where Value: Sendable {
    /// How a number parameter is edited.
    public var controlStyle: IntentParameter<Value>.ControlStyle { .init(name: controlStyleName) }

    /// Whether a date parameter takes a date, a time or both.
    public var dateKind: IntentParameter<Value>.DateKind? {
        switch dateKindName {
        case "date": IntentParameter<Value>.DateKind.date
        case "time": IntentParameter<Value>.DateKind.time
        case "dateTime": IntentParameter<Value>.DateKind.dateTime
        default: nil
        }
    }
}

// MARK: - Resolvers

/// Turns a value of one type into a parameter's value: `IntFromStringResolver` reads "42" as 42.
/// Answering nil means this resolver can't, and the next one is tried.
public protocol Resolver<Input, Output>: Sendable {
    associatedtype Input
    associatedtype Output: _IntentValue
    typealias Context = IntentParameterContext<Output>
    func resolve(from input: Input, context: Context) async throws -> Output?
}

extension Resolver {
    /// Runs this resolver on a value of any type: nil when the value isn't its input.
    func resolveAny(_ input: Any, context: Any) async throws -> Any? {
        guard let input = input as? Input, let context = context as? Context else { return nil }
        return try await resolve(from: input, context: context)
    }
}

/// A resolver that refuses a value outside its parameter's bounds.
public protocol RangeCheckingResolver: Resolver where Output: Comparable {}

extension RangeCheckingResolver {
    /// Throws when the parameter has bounds and the value is outside them.
    public func checkParameterRangeContains(value: Output, context: Context) throws {
        guard let range = context.inclusiveRange else { return }
        if value < range.lowerBound || value > range.upperBound {
            throw AppIntentError(.unrecoverable("\(value) is outside \(context.title.key)'s range"))
        }
    }
}

/// An Int that is already an Int, checked against the parameter's bounds.
public struct IntResolver: RangeCheckingResolver, Hashable {
    public typealias Input = Int
    public typealias Output = Int
    public init() {}
    public func resolve(from input: Int, context: Context) async throws -> Int? {
        try checkParameterRangeContains(value: input, context: context)
        return input
    }
}

/// A Double that is already a Double, checked against the parameter's bounds.
public struct DoubleResolver: RangeCheckingResolver, Hashable {
    public typealias Input = Double
    public typealias Output = Double
    public init() {}
    public func resolve(from input: Double, context: Context) async throws -> Double? {
        try checkParameterRangeContains(value: input, context: context)
        return input
    }
}

/// An Int read from text, in a given radix ("ff" is 255 in radix 16).
public struct IntFromStringResolver: RangeCheckingResolver, Hashable {
    public typealias Input = String
    public typealias Output = Int
    /// The base the text is written in.
    public let radix: Int
    public init(radix: Int = 10) { self.radix = radix }
    public func resolve(from input: String, context: Context) async throws -> Int? {
        guard let value = Int(input.trimmingCharacters(in: .whitespaces), radix: radix) else { return nil }
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// An Int from a Double, rounded by a rule.
public struct IntFromDoubleResolver: RangeCheckingResolver, Hashable {
    public typealias Input = Double
    public typealias Output = Int
    /// How the Double is rounded.
    public let roundingRule: FloatingPointRoundingRule
    public init(roundingRule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) { self.roundingRule = roundingRule }
    public func resolve(from input: Double, context: Context) async throws -> Int? {
        let rounded = input.rounded(roundingRule)
        guard rounded.isFinite, rounded >= Double(Int.min), rounded < Double(Int.max) else { return nil }
        let value = Int(rounded)
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// A Double from an Int.
public struct DoubleFromIntResolver: RangeCheckingResolver, Hashable {
    public typealias Input = Int
    public typealias Output = Double
    public init() {}
    public func resolve(from input: Int, context: Context) async throws -> Double? {
        let value = Double(input)
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// A Double read from text.
public struct DoubleFromStringResolver: RangeCheckingResolver, Hashable {
    public typealias Input = String
    public typealias Output = Double
    public init() {}
    public func resolve(from input: String, context: Context) async throws -> Double? {
        guard let value = Double(input.trimmingCharacters(in: .whitespaces)) else { return nil }
        try checkParameterRangeContains(value: value, context: context)
        return value
    }
}

/// An Int written as text.
public struct StringFromIntResolver: Resolver, Hashable {
    public typealias Input = Int
    public typealias Output = String
    public init() {}
    public func resolve(from input: Int, context: Context) async throws -> String? { String(input) }
}

/// A Double written as text.
public struct StringFromDoubleResolver: Resolver, Hashable {
    public typealias Input = Double
    public typealias Output = String
    public init() {}
    public func resolve(from input: Double, context: Context) async throws -> String? { String(input) }
}

/// A Bool read from text: true, yes, on and 1, or false, no, off and 0.
public struct BoolFromStringResolver: Resolver, Hashable {
    public typealias Input = String
    public typealias Output = Bool
    public init() {}
    public func resolve(from input: String, context: Context) async throws -> Bool? {
        switch input.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true", "yes", "on", "1": true
        case "false", "no", "off", "0": false
        default: nil
        }
    }
}

/// A URL read from text.
public struct URLFromStringResolver: Resolver, Hashable {
    public typealias Input = String
    public typealias Output = URL
    public init() {}
    public func resolve(from input: String, context: Context) async throws -> URL? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return URL(string: text)
    }
}

/// Text as an attributed string with no attributes.
public struct AttributedStringFromStringResolver: Resolver, Hashable {
    public typealias Input = String
    public typealias Output = AttributedString
    public init() {}
    public func resolve(from input: String, context: Context) async throws -> AttributedString? { AttributedString(input) }
}

/// Text as the term of a string search.
public struct StringSearchCriteriaFromStringResolverSpecificification: Resolver, Hashable {
    public typealias Input = String
    public typealias Output = StringSearchCriteria
    public init() {}
    public func resolve(from input: String, context: Context) async throws -> StringSearchCriteria? { StringSearchCriteria(term: input) }
}

// MARK: - Specifications

/// The resolvers a parameter tries, in order.
public protocol ResolverSpecification<Output>: Sequence, Hashable, Sendable where Element == any Resolver {
    associatedtype Output: _IntentValue
}

extension ResolverSpecification {
    /// Tries each resolver in turn on a value, answering the first that resolves it, or nil.
    public func resolve(_ input: Any, context: IntentParameterContext<Output>) async throws -> Output? {
        if let value = input as? Output { return value }
        for resolver in self {
            if let value = try await resolver.resolveAny(input, context: context) as? Output { return value }
        }
        return nil
    }
}

/// No resolvers: a parameter takes only values of its own type.
public struct EmptyResolverSpecification<Output: _IntentValue>: ResolverSpecification {
    public typealias Element = any Resolver
    public typealias Iterator = EmptyCollection<any Resolver>.Iterator
    public init() {}
    public func makeIterator() -> EmptyCollection<any Resolver>.Iterator { EmptyCollection().makeIterator() }
    public static func == (lhs: Self, rhs: Self) -> Bool { true }
    public func hash(into hasher: inout Hasher) {}
}

/// Builds a parameter's resolvers: `resolvers: { IntFromStringResolver(); IntFromDoubleResolver() }`.
@resultBuilder
public enum ResolverSpecificationBuilder<Output: _IntentValue> {
    /// Resolvers in the order they are tried.
    public struct Specification: ResolverSpecification {
        public typealias Element = any Resolver
        public typealias Iterator = IndexingIterator<[any Resolver]>
        let resolvers: [any Resolver]

        init(_ resolvers: [any Resolver]) { self.resolvers = resolvers }

        public func makeIterator() -> IndexingIterator<[any Resolver]> { resolvers.makeIterator() }

        /// Two specifications are equal when they try resolvers of the same types in the same order.
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.names == rhs.names }
        public func hash(into hasher: inout Hasher) { hasher.combine(names) }
        private var names: [String] { resolvers.map { String(reflecting: type(of: $0)) } }
    }

    public static func buildExpression<R: Resolver>(_ resolver: R) -> Specification where R.Output == Output { Specification([resolver]) }
    public static func buildPartialBlock(first: Specification) -> Specification { first }
    public static func buildPartialBlock(accumulated: Specification, next: Specification) -> Specification { Specification(accumulated.resolvers + next.resolvers) }
    public static func buildBlock() -> Specification { Specification([]) }
    public static func buildBlock(_ c0: Specification) -> Specification { c0 }
    public static func buildBlock(_ c0: Specification, _ c1: Specification) -> Specification { joined(c0, c1) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification) -> Specification { joined(c0, c1, c2) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification) -> Specification { joined(c0, c1, c2, c3) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification) -> Specification { joined(c0, c1, c2, c3, c4) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification, _ c5: Specification) -> Specification { joined(c0, c1, c2, c3, c4, c5) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification, _ c5: Specification, _ c6: Specification) -> Specification { joined(c0, c1, c2, c3, c4, c5, c6) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification, _ c5: Specification, _ c6: Specification, _ c7: Specification) -> Specification { joined(c0, c1, c2, c3, c4, c5, c6, c7) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification, _ c5: Specification, _ c6: Specification, _ c7: Specification, _ c8: Specification) -> Specification { joined(c0, c1, c2, c3, c4, c5, c6, c7, c8) }
    public static func buildBlock(_ c0: Specification, _ c1: Specification, _ c2: Specification, _ c3: Specification, _ c4: Specification, _ c5: Specification, _ c6: Specification, _ c7: Specification, _ c8: Specification, _ c9: Specification) -> Specification { joined(c0, c1, c2, c3, c4, c5, c6, c7, c8, c9) }

    private static func joined(_ parts: Specification...) -> Specification { Specification(parts.flatMap(\.resolvers)) }
}

// MARK: - A parameter's resolvers

extension IntentParameter {
    /// A parameter with resolvers for values of other types.
    public convenience init<Specification: ResolverSpecification>(
        title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
        controlStyle: ControlStyle = .stepper, inclusiveRange: InclusiveRange<Value.ValueType>? = nil,
        requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default,
        @ResolverSpecificationBuilder<Value.ValueType> resolvers: () -> Specification) where Specification.Output == Value.ValueType {
        self.init(title: title, description: description, default: defaultValue, controlStyle: controlStyle, inclusiveRange: inclusiveRange,
                  requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        let specification = resolvers()
        resolveValue = { input, parameter in try await specification.resolve(input, context: IntentParameterContext(parameter)) }
    }

    /// Resolves a value of any type with the parameter's resolvers and sets it, as the system does
    /// on iOS when Shortcuts hands the parameter a value. Answers whether it resolved.
    @discardableResult
    public func _resolveAndSet(_ input: Any) async throws -> Bool {
        if let value = input as? Value { wrappedValue = value; return true }
        guard let resolveValue, let resolved = try await resolveValue(input, self), let value = resolved as? Value else { return false }
        wrappedValue = value
        return true
    }
}

// MARK: - Each value type's own resolvers

extension String {
    public typealias Specification = ResolverSpecificationBuilder<String>.Specification
    public static var defaultResolverSpecification: Specification { .init([StringFromIntResolver(), StringFromDoubleResolver()]) }
}

extension Int {
    public typealias Specification = ResolverSpecificationBuilder<Int>.Specification
    public static var defaultResolverSpecification: Specification { .init([IntResolver(), IntFromStringResolver(), IntFromDoubleResolver()]) }
}

extension Double {
    public typealias Specification = ResolverSpecificationBuilder<Double>.Specification
    public static var defaultResolverSpecification: Specification { .init([DoubleResolver(), DoubleFromIntResolver(), DoubleFromStringResolver()]) }
}

extension Bool {
    public typealias Specification = ResolverSpecificationBuilder<Bool>.Specification
    public static var defaultResolverSpecification: Specification { .init([BoolFromStringResolver()]) }
}

extension URL {
    public typealias Specification = ResolverSpecificationBuilder<URL>.Specification
    public static var defaultResolverSpecification: Specification { .init([URLFromStringResolver()]) }
}

extension AttributedString {
    public typealias Specification = ResolverSpecificationBuilder<AttributedString>.Specification
    public static var defaultResolverSpecification: Specification { .init([AttributedStringFromStringResolver()]) }
}

extension StringSearchCriteria {
    public typealias Specification = ResolverSpecificationBuilder<StringSearchCriteria>.Specification
    public static var defaultResolverSpecification: Specification { .init([StringSearchCriteriaFromStringResolverSpecificification()]) }
}

extension Date {
    public typealias Specification = EmptyResolverSpecification<Date>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension DateComponents {
    public typealias Specification = EmptyResolverSpecification<DateComponents>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension Measurement {
    public typealias Specification = EmptyResolverSpecification<Measurement<UnitType>>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension EntityIdentifier {
    public typealias Specification = EmptyResolverSpecification<EntityIdentifier>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension IntentPerson {
    public typealias Specification = EmptyResolverSpecification<IntentPerson>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension IntentCurrencyAmount {
    public typealias Specification = EmptyResolverSpecification<IntentCurrencyAmount>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension IntentPaymentMethod {
    public typealias Specification = EmptyResolverSpecification<IntentPaymentMethod>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension IntentWidgetFamily {
    public typealias Specification = EmptyResolverSpecification<IntentWidgetFamily>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension Optional where Wrapped: _IntentValue {
    public typealias Specification = EmptyResolverSpecification<Wrapped.ValueType>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension Array where Element: _IntentValue {
    public typealias Specification = EmptyResolverSpecification<Element>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension Set where Element: _IntentValue {
    public typealias Specification = EmptyResolverSpecification<Element>
    public static var defaultResolverSpecification: Specification { .init() }
}

extension AppEntity {
    /// An entity takes only entities: Shortcuts finds them through the entity's query.
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() }
}

extension AppEnum {
    /// A case is read from its raw value's text.
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() }
}
