// Generation schemas: the shape a model is asked to follow (an object's properties, a choice of
// strings or types, an array, a primitive), the guides that narrow a property (a count, a range,
// a choice, a pattern), and the dynamic schemas an app builds at run time. A schema prints as the
// JSON Schema the model would be shown.
import WebFoundation

/// One rule a guide sets.
indirect enum _GuideRule: Sendable, Equatable {
    case constant(String)
    case anyOf([String])
    case pattern(String)
    case minimum(Double)
    case maximum(Double)
    case range(Double, Double)
    case minimumCount(Int)
    case maximumCount(Int)
    case count(Int, Int)
    case element(_GuideRule)
}

/// A schema's shape.
indirect enum _SchemaNode: Sendable, Equatable {
    case any
    case string
    case integer
    case number
    case boolean
    case object(name: String, description: String?, properties: [_SchemaProperty])
    case choices(name: String, description: String?, strings: [String])
    case anyOf(name: String, description: String?, schemas: [_SchemaNode])
    case array(_SchemaNode, minimum: Int?, maximum: Int?)
    case reference(String)
}

/// One property of an object schema.
struct _SchemaProperty: Sendable, Equatable {
    let name: String
    let description: String?
    let node: _SchemaNode
    let isOptional: Bool
    let guides: [_GuideRule]
}

/// The shape of a generable type.
public struct GenerationSchema: Sendable, Equatable, CustomDebugStringConvertible {
    let root: _SchemaNode
    let dependencies: [String: _SchemaNode]

    init(_root: _SchemaNode, dependencies: [String: _SchemaNode] = [:]) {
        root = _root
        self.dependencies = dependencies
    }

    /// A property of an object schema.
    public struct Property: Sendable {
        let property: _SchemaProperty

        /// A property of `type`, narrowed by `guides`.
        public init<Value: Generable>(name: String, description: String? = nil, type: Value.Type, guides: [GenerationGuide<Value>] = []) {
            property = _SchemaProperty(name: name, description: description, node: Value.generationSchema.root,
                                       isOptional: false, guides: guides.map(\.rule))
        }

        /// An optional property of `type`, narrowed by `guides`.
        public init<Value: Generable>(name: String, description: String? = nil, type: Value?.Type, guides: [GenerationGuide<Value>] = []) {
            property = _SchemaProperty(name: name, description: description, node: Value.generationSchema.root,
                                       isOptional: true, guides: guides.map(\.rule))
        }

        /// A string property that matches each of `guides`.
        public init<RegexOutput>(name: String, description: String? = nil, type: String.Type, guides: [Regex<RegexOutput>] = []) {
            property = _SchemaProperty(name: name, description: description, node: .string, isOptional: false,
                                       guides: guides.map { _ in .pattern("regex") })
        }
    }

    /// An object of `type` with `properties`.
    public init(type: any Generable.Type, description: String? = nil, properties: [Property]) {
        self.init(_root: .object(name: Self.name(of: type), description: description, properties: properties.map(\.property)))
    }

    /// One of `choices`, for `type`.
    public init(type: any Generable.Type, description: String? = nil, anyOf choices: [String]) {
        self.init(_root: .choices(name: Self.name(of: type), description: description, strings: choices))
    }

    /// A value of one of `types`.
    public init(type: any Generable.Type, description: String? = nil, anyOf types: [any Generable.Type]) {
        self.init(_root: .anyOf(name: Self.name(of: type), description: description, schemas: types.map { $0.generationSchema.root }))
    }

    /// The schema `root` describes, its references resolved among `dependencies`.
    public init(root: DynamicGenerationSchema, dependencies: [DynamicGenerationSchema]) throws {
        var named: [String: _SchemaNode] = [:]
        for dependency in dependencies {
            guard let name = dependency.name else { continue }
            if named[name] != nil {
                throw SchemaError.duplicateType(schema: nil, type: name, context: .init(debugDescription: "two dependencies are named '\(name)'"))
            }
            named[name] = dependency.node
        }
        var missing: [String] = []
        Self.collectReferences(root.node, known: named, into: &missing)
        for node in named.values { Self.collectReferences(node, known: named, into: &missing) }
        if !missing.isEmpty {
            throw SchemaError.undefinedReferences(schema: root.name, references: missing,
                                                  context: .init(debugDescription: "no schema is named " + missing.joined(separator: ", ")))
        }
        self.init(_root: root.node, dependencies: named)
    }

    /// Why a dynamic schema can't be made.
    public enum SchemaError: Error, LocalizedError {
        /// What went wrong, for debugging.
        public struct Context: Sendable {
            public let debugDescription: String
            public init(debugDescription: String) { self.debugDescription = debugDescription }
        }
        case duplicateType(schema: String?, type: String, context: Context)
        case duplicateProperty(schema: String, property: String, context: Context)
        case emptyTypeChoices(schema: String, context: Context)
        case undefinedReferences(schema: String?, references: [String], context: Context)

        public var errorDescription: String? {
            switch self {
            case .duplicateType(_, _, let context), .duplicateProperty(_, _, let context),
                 .emptyTypeChoices(_, let context), .undefinedReferences(_, _, let context):
                return context.debugDescription
            }
        }
    }

    public var debugDescription: String {
        var definitions: [String: GeneratedContent] = [:]
        for (name, node) in dependencies { definitions[name] = Self.json(node) }
        let root = Self.json(self.root)
        guard !definitions.isEmpty, case .structure(var properties, var keys) = root.kind else { return root.jsonString }
        let sorted = definitions.keys.sorted()
        var defs: [String: GeneratedContent] = [:]
        for name in sorted { defs[name] = definitions[name] }
        properties["$defs"] = GeneratedContent(kind: .structure(properties: defs, orderedKeys: sorted))
        keys.append("$defs")
        return GeneratedContent(kind: .structure(properties: properties, orderedKeys: keys)).jsonString
    }

    static func name(of type: any Generable.Type) -> String { String(describing: type) }

    private static func collectReferences(_ node: _SchemaNode, known: [String: _SchemaNode], into missing: inout [String]) {
        switch node {
        case .reference(let name): if known[name] == nil, !missing.contains(name) { missing.append(name) }
        case .object(_, _, let properties): for property in properties { collectReferences(property.node, known: known, into: &missing) }
        case .anyOf(_, _, let schemas): for schema in schemas { collectReferences(schema, known: known, into: &missing) }
        case .array(let element, _, _): collectReferences(element, known: known, into: &missing)
        case .any, .string, .integer, .number, .boolean, .choices: break
        }
    }

    /// `node` as JSON Schema.
    static func json(_ node: _SchemaNode, guides: [_GuideRule] = []) -> GeneratedContent {
        var properties: [String: GeneratedContent] = [:]
        var keys: [String] = []
        func set(_ key: String, _ value: GeneratedContent) {
            if properties[key] == nil { keys.append(key) }
            properties[key] = value
        }
        func string(_ value: String) -> GeneratedContent { GeneratedContent(kind: .string(value)) }
        func number(_ value: Double) -> GeneratedContent { GeneratedContent(kind: .number(value)) }
        switch node {
        case .any: break
        case .string: set("type", string("string"))
        case .integer: set("type", string("integer"))
        case .number: set("type", string("number"))
        case .boolean: set("type", string("boolean"))
        case .object(let name, let description, let objectProperties):
            set("type", string("object"))
            set("title", string(name))
            if let description { set("description", string(description)) }
            var values: [String: GeneratedContent] = [:]
            var order: [String] = []
            for property in objectProperties {
                var value = json(property.node, guides: property.guides)
                if let description = property.description, case .structure(var inner, var innerKeys) = value.kind {
                    if inner["description"] == nil { innerKeys.append("description") }
                    inner["description"] = string(description)
                    value = GeneratedContent(kind: .structure(properties: inner, orderedKeys: innerKeys))
                }
                if values[property.name] == nil { order.append(property.name) }
                values[property.name] = value
            }
            set("properties", GeneratedContent(kind: .structure(properties: values, orderedKeys: order)))
            let required = objectProperties.filter { !$0.isOptional }.map { string($0.name) }
            set("required", GeneratedContent(kind: .array(required)))
            set("additionalProperties", GeneratedContent(kind: .bool(false)))
        case .choices(let name, let description, let strings):
            set("type", string("string"))
            set("title", string(name))
            if let description { set("description", string(description)) }
            set("enum", GeneratedContent(kind: .array(strings.map(string))))
        case .anyOf(let name, let description, let schemas):
            set("title", string(name))
            if let description { set("description", string(description)) }
            set("anyOf", GeneratedContent(kind: .array(schemas.map { json($0) })))
        case .array(let element, let minimum, let maximum):
            set("type", string("array"))
            var elementGuides: [_GuideRule] = []
            for rule in guides { if case .element(let inner) = rule { elementGuides.append(inner) } }
            set("items", json(element, guides: elementGuides))
            if let minimum { set("minItems", number(Double(minimum))) }
            if let maximum { set("maxItems", number(Double(maximum))) }
        case .reference(let name):
            set("$ref", string("#/$defs/" + name))
        }
        for rule in guides {
            switch rule {
            case .constant(let value): set("enum", GeneratedContent(kind: .array([string(value)])))
            case .anyOf(let values): set("enum", GeneratedContent(kind: .array(values.map(string))))
            case .pattern(let pattern): set("pattern", string(pattern))
            case .minimum(let value): set("minimum", number(value))
            case .maximum(let value): set("maximum", number(value))
            case .range(let low, let high): set("minimum", number(low)); set("maximum", number(high))
            case .minimumCount(let count): set("minItems", number(Double(count)))
            case .maximumCount(let count): set("maxItems", number(Double(count)))
            case .count(let low, let high): set("minItems", number(Double(low))); set("maxItems", number(Double(high)))
            case .element: break
            }
        }
        return GeneratedContent(kind: .structure(properties: properties, orderedKeys: keys))
    }
}

/// A rule that narrows what a model may generate for a value.
public struct GenerationGuide<Value>: Sendable {
    let rule: _GuideRule
    init(_ rule: _GuideRule) { self.rule = rule }
}

extension GenerationGuide where Value == String {
    /// Always `value`.
    public static func constant(_ value: String) -> GenerationGuide<String> { GenerationGuide(.constant(value)) }
    /// One of `values`.
    public static func anyOf(_ values: [String]) -> GenerationGuide<String> { GenerationGuide(.anyOf(values)) }
    /// A string that matches `regex`.
    public static func pattern<Output>(_ regex: Regex<Output>) -> GenerationGuide<String> { GenerationGuide(.pattern("regex")) }
}

extension GenerationGuide where Value == Int {
    public static func minimum(_ value: Int) -> GenerationGuide<Int> { GenerationGuide(.minimum(Double(value))) }
    public static func maximum(_ value: Int) -> GenerationGuide<Int> { GenerationGuide(.maximum(Double(value))) }
    public static func range(_ range: ClosedRange<Int>) -> GenerationGuide<Int> {
        GenerationGuide(.range(Double(range.lowerBound), Double(range.upperBound)))
    }
}

extension GenerationGuide where Value == Double {
    public static func minimum(_ value: Double) -> GenerationGuide<Double> { GenerationGuide(.minimum(value)) }
    public static func maximum(_ value: Double) -> GenerationGuide<Double> { GenerationGuide(.maximum(value)) }
    public static func range(_ range: ClosedRange<Double>) -> GenerationGuide<Double> { GenerationGuide(.range(range.lowerBound, range.upperBound)) }
}

extension GenerationGuide where Value == Float {
    public static func minimum(_ value: Float) -> GenerationGuide<Float> { GenerationGuide(.minimum(Double(value))) }
    public static func maximum(_ value: Float) -> GenerationGuide<Float> { GenerationGuide(.maximum(Double(value))) }
    public static func range(_ range: ClosedRange<Float>) -> GenerationGuide<Float> {
        GenerationGuide(.range(Double(range.lowerBound), Double(range.upperBound)))
    }
}

extension GenerationGuide {
    /// At least `count` elements.
    public static func minimumCount<Element>(_ count: Int) -> GenerationGuide<[Element]> where Value == [Element] {
        GenerationGuide<[Element]>(.minimumCount(count))
    }
    /// At most `count` elements.
    public static func maximumCount<Element>(_ count: Int) -> GenerationGuide<[Element]> where Value == [Element] {
        GenerationGuide<[Element]>(.maximumCount(count))
    }
    /// Exactly `count` elements.
    public static func count<Element>(_ count: Int) -> GenerationGuide<[Element]> where Value == [Element] {
        GenerationGuide<[Element]>(.count(count, count))
    }
    /// A number of elements in `count`.
    public static func count<Element>(_ count: ClosedRange<Int>) -> GenerationGuide<[Element]> where Value == [Element] {
        GenerationGuide<[Element]>(.count(count.lowerBound, count.upperBound))
    }
    /// Each element narrowed by `guide`.
    public static func element<Element>(_ guide: GenerationGuide<Element>) -> GenerationGuide<[Element]> where Value == [Element] {
        GenerationGuide<[Element]>(.element(guide.rule))
    }
}

/// A guide as `@Guide` takes it: the guide for the property's type, which `@Generable` writes
/// out against that type.
public struct _GuideArgument: Sendable {
    init() {}
    public static func constant(_ value: String) -> _GuideArgument { _GuideArgument() }
    public static func anyOf(_ values: [String]) -> _GuideArgument { _GuideArgument() }
    public static func pattern<Output>(_ regex: Regex<Output>) -> _GuideArgument { _GuideArgument() }
    public static func minimum(_ value: Int) -> _GuideArgument { _GuideArgument() }
    public static func minimum(_ value: Double) -> _GuideArgument { _GuideArgument() }
    public static func maximum(_ value: Int) -> _GuideArgument { _GuideArgument() }
    public static func maximum(_ value: Double) -> _GuideArgument { _GuideArgument() }
    public static func range(_ range: ClosedRange<Int>) -> _GuideArgument { _GuideArgument() }
    public static func range(_ range: ClosedRange<Double>) -> _GuideArgument { _GuideArgument() }
    public static func minimumCount(_ count: Int) -> _GuideArgument { _GuideArgument() }
    public static func maximumCount(_ count: Int) -> _GuideArgument { _GuideArgument() }
    public static func count(_ count: Int) -> _GuideArgument { _GuideArgument() }
    public static func count(_ count: ClosedRange<Int>) -> _GuideArgument { _GuideArgument() }
    public static func element(_ guide: _GuideArgument) -> _GuideArgument { _GuideArgument() }
}

/// A schema built at run time, by name, for content whose shape the app learns as it runs.
public struct DynamicGenerationSchema: Sendable {
    let name: String?
    let node: _SchemaNode

    /// A property of a dynamic object schema.
    public struct Property: Sendable {
        let property: _SchemaProperty

        public init(name: String, description: String? = nil, schema: DynamicGenerationSchema, isOptional: Bool = false) {
            property = _SchemaProperty(name: name, description: description, node: schema.node, isOptional: isOptional, guides: [])
        }
    }

    /// An object named `name` with `properties`.
    public init(name: String, description: String? = nil, properties: [Property]) {
        self.name = name
        node = .object(name: name, description: description, properties: properties.map(\.property))
    }

    /// One of `choices`.
    public init(name: String, description: String? = nil, anyOf choices: [String]) {
        self.name = name
        node = .choices(name: name, description: description, strings: choices)
    }

    /// A value of one of `schemas`.
    public init(name: String, description: String? = nil, anyOf schemas: [DynamicGenerationSchema]) {
        self.name = name
        node = .anyOf(name: name, description: description, schemas: schemas.map(\.node))
    }

    /// An array of `itemSchema` values.
    public init(arrayOf itemSchema: DynamicGenerationSchema, minimumElements: Int? = nil, maximumElements: Int? = nil) {
        name = nil
        node = .array(itemSchema.node, minimum: minimumElements, maximum: maximumElements)
    }

    /// The schema named `name` among a schema's dependencies.
    public init(referenceTo name: String) {
        self.name = nil
        node = .reference(name)
    }

    /// The schema of `type`, narrowed by `guides`.
    public init<Value: Generable>(type: Value.Type, guides: [GenerationGuide<Value>] = []) {
        name = nil
        node = Value.generationSchema.root
    }
}
