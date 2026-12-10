// CoreDataModelGen: the CoreDataModel build plugin's tool. It reads a target's Core Data models
// (`.xcdatamodeld` bundles, or bare `.xcdatamodel` directories) and writes the Swift Xcode would
// generate for them (the entity classes and their `@NSManaged` properties, here accessors over
// the object's values), plus a description of each model that `NSPersistentContainer(name:)`
// finds by the model's name. A bundle's earlier versions are described too (without classes), so
// an app that migrates its store version by version finds each one, and each mapping model
// (`.xcmappingmodel`) becomes a registered `NSMappingModel` between two versions.
//
//   CoreDataModelGen <output.swift> <module> <model or mapping model>...

#if os(WASI)
print("CoreDataModelGen runs on the build host")
#else
import Foundation

// MARK: - Reading the model's XML

struct XMLElement {
    var name: String
    var attributes: [String: String]
    var children: [XMLElement] = []
    /// The text directly inside the element (a mapping model's attribute values).
    var text = ""
    func attribute(_ key: String) -> String? { attributes[key] }
    func flag(_ key: String) -> Bool { attributes[key] == "YES" }
    func all(_ name: String) -> [XMLElement] { children.filter { $0.name == name } }
}

/// A small XML reader for the model's `contents` file and a mapping model's `xcmapping.xml`:
/// elements, attributes, and the text inside elements.
func parseXML(_ text: String) -> XMLElement {
    var stack: [XMLElement] = [XMLElement(name: "#document", attributes: [:])]
    let scalars = Array(text.unicodeScalars)
    var i = 0
    func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&#10;", with: "\n").replacingOccurrences(of: "&amp;", with: "&")
    }
    while i < scalars.count {
        guard scalars[i] == "<" else {
            stack[stack.count - 1].text.unicodeScalars.append(scalars[i])
            i += 1
            continue
        }
        var j = i + 1
        // Declarations, comments and processing instructions.
        if j < scalars.count, scalars[j] == "?" || scalars[j] == "!" {
            if j + 2 < scalars.count, scalars[j] == "!", scalars[j + 1] == "-", scalars[j + 2] == "-" {
                while j + 2 < scalars.count, !(scalars[j] == "-" && scalars[j + 1] == "-" && scalars[j + 2] == ">") { j += 1 }
                i = j + 3
            } else {
                while j < scalars.count, scalars[j] != ">" { j += 1 }
                i = j + 1
            }
            continue
        }
        let closing = j < scalars.count && scalars[j] == "/"
        if closing { j += 1 }
        var name = ""
        while j < scalars.count, !" \t\r\n/>".unicodeScalars.contains(scalars[j]) { name.unicodeScalars.append(scalars[j]); j += 1 }
        var attributes: [String: String] = [:]
        var selfClosing = false
        while j < scalars.count, scalars[j] != ">" {
            if scalars[j] == "/" { selfClosing = true; j += 1; continue }
            if " \t\r\n".unicodeScalars.contains(scalars[j]) { j += 1; continue }
            var key = ""
            while j < scalars.count, !"= \t\r\n/>".unicodeScalars.contains(scalars[j]) { key.unicodeScalars.append(scalars[j]); j += 1 }
            while j < scalars.count, " \t\r\n".unicodeScalars.contains(scalars[j]) { j += 1 }
            guard j < scalars.count, scalars[j] == "=" else { continue }
            j += 1
            while j < scalars.count, " \t\r\n".unicodeScalars.contains(scalars[j]) { j += 1 }
            guard j < scalars.count else { break }
            let quote = scalars[j]
            j += 1
            var value = ""
            while j < scalars.count, scalars[j] != quote { value.unicodeScalars.append(scalars[j]); j += 1 }
            j += 1
            attributes[key] = unescape(value)
        }
        i = j + 1
        if closing {
            if stack.count > 1 {
                var element = stack.removeLast()
                element.text = unescape(element.text)
                stack[stack.count - 1].children.append(element)
            }
        } else if selfClosing {
            stack[stack.count - 1].children.append(XMLElement(name: name, attributes: attributes))
        } else {
            stack.append(XMLElement(name: name, attributes: attributes))
        }
    }
    while stack.count > 1 {
        let element = stack.removeLast()
        stack[stack.count - 1].children.append(element)
    }
    return stack[0]
}

// MARK: - The model

struct Attribute {
    var name: String
    var type: String
    var optional: Bool
    var transient: Bool
    var scalar: Bool
    var defaultValue: String?
    var customClassName: String?
    var hashModifier: String? = nil
    var renamingID: String? = nil
}

struct Relationship {
    var name: String
    var destination: String
    var inverse: String?
    var toMany: Bool
    var ordered: Bool
    var optional: Bool
    var deleteRule: String
    var minCount: Int
    var maxCount: Int
    var hashModifier: String? = nil
    var renamingID: String? = nil
}

struct Entity {
    var name: String
    var className: String?
    var parent: String?
    var isAbstract: Bool
    var codegen: String?
    var attributes: [Attribute]
    var relationships: [Relationship]
    /// Properties in the model's order (attributes and relationships interleaved).
    var order: [String]
    /// The Version Hash Modifier and Renaming ID set in Xcode's model editor.
    var hashModifier: String? = nil
    var renamingID: String? = nil

    /// The Swift class name: the represented class without a module prefix.
    var swiftClass: String? {
        guard let className, !className.isEmpty, className != "NSManagedObject" else { return nil }
        return className.split(separator: ".").last.map(String.init)
    }
    /// Whether this tool writes the class (Xcode's "Class Definition") or only its
    /// properties (Xcode's "Category/Extension").
    var generatesClass: Bool { codegen == "class" && swiftClass != nil }
    var generatesProperties: Bool { (codegen == "class" || codegen == "category") && swiftClass != nil }
}

struct Model {
    var name: String
    var entities: [Entity]
    var configurations: [(String, [String])]
    /// The current version's name (a bare model's is its own).
    var currentVersion: String? = nil
    /// A bundle's other versions.
    var earlierVersions: [Model] = []
}

func readModel(at path: String) throws -> Model {
    let url = URL(fileURLWithPath: path)
    let name = url.deletingPathExtension().lastPathComponent
    var versionURL = url
    if url.pathExtension == "xcdatamodeld" {
        let fm = FileManager.default
        var current: String?
        let plist = url.appendingPathComponent(".xccurrentversion")
        if let text = try? String(contentsOf: plist, encoding: .utf8),
           let range = text.range(of: "_XCCurrentVersionName") {
            let rest = text[range.upperBound...]
            if let open = rest.range(of: "<string>"), let close = rest.range(of: "</string>", range: open.upperBound..<rest.endIndex) {
                current = String(rest[open.upperBound..<close.lowerBound])
            }
        }
        if let current, fm.fileExists(atPath: url.appendingPathComponent(current).path) {
            versionURL = url.appendingPathComponent(current)
        } else {
            let versions = ((try? fm.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0.hasSuffix(".xcdatamodel") }.sorted()
            guard let last = versions.last else { throw GenError("no .xcdatamodel in \(path)") }
            versionURL = url.appendingPathComponent(last)
        }
    }
    var model = try readVersion(at: versionURL, name: name)
    model.currentVersion = versionURL.deletingPathExtension().lastPathComponent
    if url.pathExtension == "xcdatamodeld" {
        let versions = ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0.hasSuffix(".xcdatamodel") }.sorted()
        for version in versions where version != versionURL.lastPathComponent {
            let versionName = String(version.dropLast(".xcdatamodel".count))
            model.earlierVersions.append(try readVersion(at: url.appendingPathComponent(version), name: versionName))
        }
    }
    return model
}

/// One version's entities and configurations (its `contents` file).
func readVersion(at versionURL: URL, name: String) throws -> Model {
    let contents = versionURL.appendingPathComponent("contents")
    let text = try String(contentsOf: contents, encoding: .utf8)
    let document = parseXML(text)
    guard let root = document.children.first(where: { $0.name == "model" }) else { throw GenError("no <model> in \(contents.path)") }
    var entities: [Entity] = []
    for element in root.all("entity") {
        guard let entityName = element.attribute("name") else { continue }
        var entity = Entity(name: entityName, className: element.attribute("representedClassName"), parent: element.attribute("parentEntity"),
                            isAbstract: element.flag("isAbstract"), codegen: element.attribute("codeGenerationType"),
                            attributes: [], relationships: [], order: [],
                            hashModifier: element.attribute("versionHashModifier"), renamingID: element.attribute("elementID"))
        for child in element.children {
            guard let propertyName = child.attribute("name") else { continue }
            switch child.name {
            case "attribute":
                let type = child.attribute("attributeType") ?? "Undefined"
                let scalar = child.attribute("usesScalarValueType").map { $0 == "YES" } ?? true
                entity.attributes.append(Attribute(name: propertyName, type: type, optional: child.flag("optional"), transient: child.flag("transient"),
                                                   scalar: scalar, defaultValue: child.attribute("defaultValueString"),
                                                   customClassName: child.attribute("customClassName"),
                                                   hashModifier: child.attribute("versionHashModifier"), renamingID: child.attribute("elementID")))
                entity.order.append(propertyName)
            case "relationship":
                guard let destination = child.attribute("destinationEntity") else { continue }
                entity.relationships.append(Relationship(name: propertyName, destination: destination, inverse: child.attribute("inverseName"),
                                                         toMany: child.flag("toMany"), ordered: child.flag("ordered"), optional: child.flag("optional"),
                                                         deleteRule: child.attribute("deletionRule") ?? "Nullify",
                                                         minCount: Int(child.attribute("minCount") ?? "") ?? 0, maxCount: Int(child.attribute("maxCount") ?? "") ?? 0,
                                                         hashModifier: child.attribute("versionHashModifier"), renamingID: child.attribute("elementID")))
                entity.order.append(propertyName)
            default:
                continue
            }
        }
        entities.append(entity)
    }
    var configurations: [(String, [String])] = []
    for element in root.all("configuration") {
        guard let configurationName = element.attribute("name") else { continue }
        configurations.append((configurationName, element.all("memberEntity").compactMap { $0.attribute("name") }))
    }
    return Model(name: name, entities: entities, configurations: configurations)
}

// MARK: - Reading a mapping model

struct PropertyMapping {
    var name: String
    /// Swift that makes the value expression, when the mapping has one this tool can read.
    var expression: String?
}

struct EntityMapping {
    var name: String
    var type: String
    var source: String?
    var destination: String?
    var policy: String?
    var number: Int
    var attributes: [PropertyMapping]
    var relationships: [PropertyMapping]
}

struct MappingModel {
    var name: String
    var source: (version: String, bundle: String)
    var destination: (version: String, bundle: String)
    var entityMappings: [EntityMapping]
}

/// A mapping model's `xcmapping.xml`: Xcode's mapping editor keeps it as a Core Data XML store
/// of mapping objects (the mapping model, its entity mappings, and their property mappings,
/// whose value expressions are keyed archives).
func readMapping(at path: String) throws -> MappingModel {
    let url = URL(fileURLWithPath: path)
    let file = url.appendingPathComponent("xcmapping.xml")
    let document = parseXML(try String(contentsOf: file, encoding: .utf8))
    guard let database = document.children.first(where: { $0.name == "database" }) else { throw GenError("no <database> in \(file.path)") }
    var objects: [String: XMLElement] = [:]
    for object in database.all("object") { if let id = object.attribute("id") { objects[id] = object } }
    func value(_ object: XMLElement, _ name: String) -> String? {
        object.all("attribute").first { $0.attribute("name") == name }.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    func related(_ object: XMLElement, _ name: String) -> [XMLElement] {
        let ids = object.all("relationship").first { $0.attribute("name") == name }?.attribute("idrefs") ?? ""
        return ids.split(separator: " ").compactMap { objects[String($0)] }
    }
    /// A model version from its path: `…/Model.xcdatamodeld/Model 2.xcdatamodel`.
    func version(_ path: String?) throws -> (version: String, bundle: String) {
        guard let path else { throw GenError("\(file.path) names no source or destination model") }
        let url = URL(fileURLWithPath: path)
        let version = url.deletingPathExtension().lastPathComponent
        let parent = url.deletingLastPathComponent()
        return (version, parent.pathExtension == "xcdatamodeld" ? parent.deletingPathExtension().lastPathComponent : version)
    }
    func propertyMapping(_ object: XMLElement) -> PropertyMapping? {
        guard let name = value(object, "name") else { return nil }
        var expression: String?
        if let data = value(object, "valueexpressiondata"),
           let bytes = Data(base64Encoded: data, options: .ignoreUnknownCharacters) {
            expression = archivedExpression([UInt8](bytes))
        }
        return PropertyMapping(name: name, expression: expression)
    }
    guard let model = database.all("object").first(where: { $0.attribute("type") == "XDDEVMAPPINGMODEL" }) else {
        throw GenError("no mapping model in \(file.path)")
    }
    var entityMappings: [EntityMapping] = []
    for object in related(model, "entitymappings") {
        let source = value(object, "sourcename")
        let destination = value(object, "destinationname")
        let type = value(object, "mappingtypename") ?? "Undefined"
        let name = value(object, "name") ?? {
            switch type {
            case "Add": return "Add" + (destination ?? "")
            case "Remove": return "Remove" + (source ?? "")
            default: return (source ?? "") + "To" + (destination ?? "")
            }
        }()
        entityMappings.append(EntityMapping(
            name: name, type: type, source: source, destination: destination,
            policy: value(object, "migrationpolicyclassname"), number: Int(value(object, "mappingnumber") ?? "") ?? 0,
            attributes: related(object, "attributemappings").compactMap(propertyMapping).sorted { $0.name < $1.name },
            relationships: related(object, "relationshipmappings").compactMap(propertyMapping).sorted { $0.name < $1.name }))
    }
    entityMappings.sort { $0.number != $1.number ? $0.number < $1.number : $0.name < $1.name }
    return MappingModel(name: url.deletingPathExtension().lastPathComponent, source: try version(value(model, "sourcemodelpath")),
                        destination: try version(value(model, "destinationmodelpath")), entityMappings: entityMappings)
}

// MARK: - Reading a value expression

/// A binary property list's values (`bplist00`), as far as a keyed archive needs.
indirect enum PlistValue {
    case null, bool(Bool), int(Int), real(Double), string(String), data([UInt8]), uid(Int)
    case array([PlistValue]), dict([String: PlistValue])

    var string: String? { if case .string(let s) = self { return s }; return nil }
    var int: Int? { if case .int(let i) = self { return i }; return nil }
    var uid: Int? { if case .uid(let u) = self { return u }; return nil }
    var dict: [String: PlistValue]? { if case .dict(let d) = self { return d }; return nil }
    var array: [PlistValue]? { if case .array(let a) = self { return a }; return nil }
}

func readBinaryPlist(_ bytes: [UInt8]) -> PlistValue? {
    guard bytes.count > 40, bytes.prefix(8).elementsEqual("bplist00".utf8) else { return nil }
    func number(_ start: Int, _ size: Int) -> Int {
        guard start >= 0, size > 0, start + size <= bytes.count else { return -1 }
        var value = 0
        for byte in bytes[start..<(start + size)] { value = value << 8 | Int(byte) }
        return value
    }
    let trailer = bytes.count - 32
    let offsetSize = Int(bytes[trailer + 6])
    let refSize = Int(bytes[trailer + 7])
    let count = number(trailer + 8, 8)
    let top = number(trailer + 16, 8)
    let table = number(trailer + 24, 8)
    guard count > 0, top >= 0, top < count, table >= 0 else { return nil }
    var depth = 0
    func object(_ index: Int) -> PlistValue? {
        guard index >= 0, index < count, depth < 64 else { return nil }
        depth += 1
        defer { depth -= 1 }
        let offset = number(table + index * offsetSize, offsetSize)
        guard offset >= 0, offset < bytes.count else { return nil }
        let marker = bytes[offset]
        let low = Int(marker & 0x0F)
        var start = offset + 1
        var length = low
        let kind = marker >> 4
        if [0x4, 0x5, 0x6, 0xA, 0xD].contains(kind), low == 0x0F {
            guard start < bytes.count, bytes[start] >> 4 == 0x1 else { return nil }
            let size = 1 << Int(bytes[start] & 0x0F)
            length = number(start + 1, size)
            start += 1 + size
        }
        switch kind {
        case 0x0: return marker == 0x08 ? .bool(false) : marker == 0x09 ? .bool(true) : .null
        case 0x1:
            return .int(number(start, 1 << low))
        case 0x2:
            let size = 1 << low
            guard start + size <= bytes.count else { return nil }
            var bits: UInt64 = 0
            for byte in bytes[start..<(start + size)] { bits = bits << 8 | UInt64(byte) }
            return .real(size == 4 ? Double(Float(bitPattern: UInt32(truncatingIfNeeded: bits))) : Double(bitPattern: bits))
        case 0x4:
            guard length >= 0, start + length <= bytes.count else { return nil }
            return .data(Array(bytes[start..<(start + length)]))
        case 0x5:
            guard length >= 0, start + length <= bytes.count else { return nil }
            return .string(String(decoding: bytes[start..<(start + length)], as: UTF8.self))
        case 0x6:
            guard length >= 0, start + length * 2 <= bytes.count else { return nil }
            let units = (0..<length).map { UInt16(bytes[start + $0 * 2]) << 8 | UInt16(bytes[start + $0 * 2 + 1]) }
            return .string(String(decoding: units, as: UTF16.self))
        case 0x8: return .uid(number(start, low + 1))
        case 0xA:
            return .array((0..<max(length, 0)).compactMap { object(number(start + $0 * refSize, refSize)) })
        case 0xD:
            var dict: [String: PlistValue] = [:]
            for i in 0..<max(length, 0) {
                guard let key = object(number(start + i * refSize, refSize))?.string,
                      let value = object(number(start + (length + i) * refSize, refSize)) else { continue }
                dict[key] = value
            }
            return .dict(dict)
        default: return nil
        }
    }
    return object(top)
}

/// Swift that makes the archived `NSExpression`, or nil for an expression this tool does not
/// read (the property then takes the source's value of the same name).
func archivedExpression(_ bytes: [UInt8]) -> String? {
    guard let archive = readBinaryPlist(bytes)?.dict, let objects = archive["$objects"]?.array,
          let root = archive["$top"]?.dict?["root"]?.uid else { return nil }
    func resolve(_ value: PlistValue?) -> PlistValue? {
        guard let value else { return nil }
        if let uid = value.uid { return uid == 0 || uid >= objects.count ? nil : objects[uid] }
        return value
    }
    func constant(_ value: PlistValue?) -> String? {
        guard let value = resolve(value) else { return "nil" }
        switch value {
        case .string(let s): return literal(s)
        case .int(let i): return "\(i)"
        case .real(let d): return "\(d)"
        case .bool(let b): return "\(b)"
        case .dict(let d):
            // An archived number or string object.
            if let s = resolve(d["NS.string"])?.string { return literal(s) }
            if let n = resolve(d["NS.intval"])?.int { return "\(n)" }
            return nil
        default: return nil
        }
    }
    var depth = 0
    func expression(_ uid: Int) -> String? {
        guard uid > 0, uid < objects.count, depth < 32, let object = objects[uid].dict,
              let type = resolve(object["NSExpressionType"])?.int else { return nil }
        depth += 1
        defer { depth -= 1 }
        switch type {
        case 0:
            return constant(object["NSConstantValue"]).map { "WebCoreData.NSExpression(forConstantValue: \($0))" }
        case 1:
            return "WebCoreData.NSExpression.expressionForEvaluatedObject()"
        case 2:
            return resolve(object["NSVariable"])?.string.map { "WebCoreData.NSExpression(forVariable: \(literal($0)))" }
        case 3, 10:
            // A key path, or the key path a function's argument names (as a string).
            guard let path = resolve(object["NSKeyPath"])?.string else { return nil }
            return type == 3 ? "WebCoreData.NSExpression(forKeyPath: \(literal(path)))" : "WebCoreData.NSExpression(forConstantValue: \(literal(path)))"
        case 4:
            guard let selector = resolve(object["NSSelectorName"])?.string else { return nil }
            var arguments: [String] = []
            for argument in resolve(object["NSArguments"])?.dict?["NS.objects"]?.array ?? [] {
                guard let uid = argument.uid, let rendered = expression(uid) else { return nil }
                arguments.append(rendered)
            }
            guard let operand = object["NSOperand"]?.uid, let target = expression(operand) else {
                return "WebCoreData.NSExpression(forFunction: \(literal(selector)), arguments: [\(arguments.joined(separator: ", "))])"
            }
            return "WebCoreData.NSExpression(forFunction: \(target), selectorName: \(literal(selector)), arguments: [\(arguments.joined(separator: ", "))])"
        default:
            return nil
        }
    }
    return expression(root)
}

struct GenError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

// MARK: - Writing Swift

let keywords: Set<String> = [
    "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func", "import", "init", "inout", "internal", "let", "open",
    "operator", "private", "precedencegroup", "protocol", "public", "rethrows", "static", "struct", "subscript", "typealias", "var",
    "break", "case", "catch", "continue", "default", "defer", "do", "else", "fallthrough", "for", "guard", "if", "in", "repeat", "return",
    "throw", "switch", "where", "while", "Any", "as", "false", "is", "nil", "self", "Self", "super", "throws", "true", "try",
]

func identifier(_ name: String) -> String { keywords.contains(name) ? "`\(name)`" : name }

func literal(_ string: String) -> String {
    var out = "\""
    for scalar in string.unicodeScalars {
        switch scalar {
        case "\\": out += "\\\\"
        case "\"": out += "\\\""
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default: out.unicodeScalars.append(scalar)
        }
    }
    return out + "\""
}

func capitalized(_ name: String) -> String { name.prefix(1).uppercased() + name.dropFirst() }

/// The attribute's `NSAttributeType` case.
func attributeType(_ type: String) -> String {
    switch type {
    case "Integer 16": return ".integer16AttributeType"
    case "Integer 32": return ".integer32AttributeType"
    case "Integer 64": return ".integer64AttributeType"
    case "Decimal": return ".decimalAttributeType"
    case "Double": return ".doubleAttributeType"
    case "Float": return ".floatAttributeType"
    case "String": return ".stringAttributeType"
    case "Boolean": return ".booleanAttributeType"
    case "Date": return ".dateAttributeType"
    case "Binary": return ".binaryDataAttributeType"
    case "UUID": return ".UUIDAttributeType"
    case "URI": return ".URIAttributeType"
    case "Transformable": return ".transformableAttributeType"
    case "Object ID": return ".objectIDAttributeType"
    case "Composite": return ".compositeAttributeType"
    default: return ".undefinedAttributeType"
    }
}

/// The attribute's default value as a Swift expression, or `nil`.
func defaultValue(_ attribute: Attribute) -> String {
    guard let text = attribute.defaultValue else { return "nil" }
    switch attribute.type {
    case "Integer 16", "Integer 32", "Integer 64":
        return Int64(text).map { "Int64(\($0))" } ?? Double(text).map { "Int64(\(Int64($0)))" } ?? "nil"
    case "Double", "Float", "Decimal":
        return Double(text).map { "Double(\($0))" } ?? "nil"
    case "Boolean":
        return ["YES", "TRUE", "1"].contains(text.uppercased()) ? "true" : "false"
    case "String":
        return literal(text)
    case "Date":
        return Double(text).map { "Date(timeIntervalSinceReferenceDate: \($0))" } ?? "nil"
    case "UUID":
        return "UUID(uuidString: \(literal(text)))"
    case "URI":
        return "URL(string: \(literal(text)))"
    default:
        return "nil"
    }
}

/// The Swift type and accessor body Xcode's generated property has, for an attribute.
func property(_ attribute: Attribute) -> (type: String, get: String)? {
    let key = literal(attribute.name)
    switch attribute.type {
    case "Integer 16": return attribute.scalar ? ("Int16", "_genInteger(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Integer 32": return attribute.scalar ? ("Int32", "_genInteger(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Integer 64": return attribute.scalar ? ("Int64", "_genInteger(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Double": return attribute.scalar ? ("Double", "_genDouble(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Float": return attribute.scalar ? ("Float", "_genFloat(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Boolean": return attribute.scalar ? ("Bool", "_genBool(\(key))") : ("NSNumber?", "_genNumber(\(key))")
    case "Decimal": return ("Decimal?", "_genValue(\(key))")
    case "String": return ("String?", "_genValue(\(key))")
    case "Date": return ("Date?", "_genValue(\(key))")
    case "Binary": return ("Data?", "_genValue(\(key))")
    case "UUID": return ("UUID?", "_genValue(\(key))")
    case "URI": return ("URL?", "_genValue(\(key))")
    case "Object ID": return ("NSManagedObjectID?", "_genValue(\(key))")
    case "Transformable":
        let className = attribute.customClassName.flatMap { $0.isEmpty ? nil : $0 } ?? "NSObject"
        let bridged = ["NSArray": "[Any]", "NSMutableArray": "[Any]", "NSDictionary": "[AnyHashable: Any]", "NSMutableDictionary": "[AnyHashable: Any]",
                       "NSString": "String", "NSData": "Data", "NSDate": "Date", "NSURL": "URL", "NSUUID": "UUID"]
        let bare = className.hasPrefix("[") ? className : (className.split(separator: ".").last.map(String.init) ?? className)
        return ("\(bridged[bare] ?? bare)?", "_genValue(\(key))")
    default:
        return nil
    }
}

/// The attribute types that Objective-C represents with the runtime for WebAssembly: numbers and
/// the Foundation values that bridge to objects (WebFoundation, ObjectiveCBridging.swift).
/// `Decimal` bridges only where its formatting is linked, an object ID is a plain class, and a
/// transformable attribute's type is the app's, so those properties stay Swift-only.
let representableAttributeTypes: Set<String> = [
    "Int16", "Int32", "Int64", "Double", "Float", "Bool", "NSNumber?",
    "String?", "Date?", "Data?", "UUID?", "URL?",
]

/// Names whose Objective-C selectors NSObject or NSManagedObject already take: a property of such
/// a name stays Swift-only rather than clash with them.
let reservedSelectorNames: Set<String> = [
    "class", "hash", "description", "debugDescription", "superclass", "self", "copy", "mutableCopy",
    "zone", "retain", "release", "autorelease", "retainCount", "isProxy", "init", "new", "alloc", "dealloc",
]

/// A generated property: its accessors over the object's values. With the Objective-C runtime for
/// WebAssembly a property of a type Objective-C represents is `@objc`, as Xcode's `@NSManaged`
/// ones are, so `#keyPath(Item.date)` and `#selector` name it (Dime's sort descriptors and
/// predicates, `NSSortDescriptor(key: #keyPath(Transaction.date), ascending: false)`).
func accessor(_ name: String, type: String, get: String, objc: Bool) -> String {
    let body = """
        public var \(identifier(name)): \(type) {
            get { \(get) }
            set { _genSetValue(newValue, \(literal(name))) }
        }

    """
    guard objc, !reservedSelectorNames.contains(name) else { return body }
    return """
    #if os(WASI) && canImport(ObjectiveC)
        @objc
    \(body)#else
    \(body)#endif

    """
}

func deleteRule(_ rule: String) -> String {
    switch rule {
    case "Cascade": return ".cascadeDeleteRule"
    case "Deny": return ".denyDeleteRule"
    case "No Action": return ".noActionDeleteRule"
    default: return ".nullifyDeleteRule"
    }
}

func modelTypeName(_ model: String) -> String {
    "_SwiftUIWebCoreDataModel_" + String(model.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
}

func versionTypeName(_ version: String, of bundle: String) -> String {
    modelTypeName(bundle) + "__" + String(version.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
}

func mappingTypeName(_ mapping: String) -> String {
    "_SwiftUIWebCoreDataMapping_" + String(mapping.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
}

/// The entity descriptions of a model (or a version of one), for `_generated(name:entities:)`.
/// Entities whose classes the module generates name them, with their key paths; an earlier
/// version's (no class owners) are plain managed objects.
func entityDescriptions(_ model: Model, classOwners: [String: String]?, module: String) -> String {
    var out = ""
    for entity in model.entities {
        let generated = classOwners.map { entity.generatesProperties && $0[entity.swiftClass ?? ""] == model.name } ?? false
        let classExpression = generated ? "\(entity.swiftClass!).self" : classOwners == nil ? "NSManagedObject.self" : "nil"
        out += """
                NSEntityDescription._generated(\(literal(entity.name)), className: \(literal(entity.className ?? "NSManagedObject")), class: \(classExpression), module: \(literal(module)),
                                               parent: \(entity.parent.map(literal) ?? "nil"), isAbstract: \(entity.isAbstract), properties: [

        """
        for name in entity.order {
            if let attribute = entity.attributes.first(where: { $0.name == name }) {
                out += "                NSAttributeDescription._generated(\(literal(name)), \(attributeType(attribute.type)), optional: \(attribute.optional), transient: \(attribute.transient), defaultValue: \(defaultValue(attribute))\(identity(attribute.hashModifier, attribute.renamingID))),\n"
            } else if let relationship = entity.relationships.first(where: { $0.name == name }) {
                out += "                NSRelationshipDescription._generated(\(literal(name)), destination: \(literal(relationship.destination)), inverse: \(relationship.inverse.map(literal) ?? "nil"), toMany: \(relationship.toMany), ordered: \(relationship.ordered), optional: \(relationship.optional), deleteRule: \(deleteRule(relationship.deleteRule)), minCount: \(relationship.minCount), maxCount: \(relationship.maxCount)\(identity(relationship.hashModifier, relationship.renamingID))),\n"
            }
        }
        out += "            ]"
        if generated, let swiftClass = entity.swiftClass {
            let names = entity.attributes.filter { property($0) != nil }.map(\.name) + entity.relationships.map(\.name)
            if names.isEmpty {
                out += ", keyPaths: [:]"
            } else {
                out += ", keyPaths: [\n"
                for name in names { out += "                \\\(swiftClass).\(identifier(name)): \(literal(name)),\n" }
                out += "            ]"
            }
        }
        out += identity(entity.hashModifier, entity.renamingID) + "),\n"
    }
    return out
}

/// The trailing `hashModifier:` and `renamingIdentifier:` arguments of a generated entity or
/// property, when the model sets them (a modifier changes the version hash, so a store written
/// before it was set needs a migration even when the schema is the same).
func identity(_ hashModifier: String?, _ renamingID: String?) -> String {
    var out = ""
    if let hashModifier, !hashModifier.isEmpty { out += ", hashModifier: \(literal(hashModifier))" }
    if let renamingID, !renamingID.isEmpty { out += ", renamingIdentifier: \(literal(renamingID))" }
    return out
}

/// The `configurations:` argument for a model that has configurations.
func configurationsArgument(_ model: Model) -> String {
    guard !model.configurations.isEmpty else { return "" }
    var out = ", configurations: [\n"
    for (name, members) in model.configurations {
        out += "            \(literal(name)): [\(members.map(literal).joined(separator: ", "))],\n"
    }
    return out + "        ]"
}

func generate(models: [Model], mappings: [MappingModel] = [], module: String) -> String {
    let sources = models.map { $0.name + ".xcdatamodeld" } + mappings.map { $0.name + ".xcmappingmodel" }
    var out = """
    // Generated by the CoreDataModel plugin from \(sources.joined(separator: ", ")). Do not edit.
    import WebCoreData
    #if canImport(UIKit)
    import UIKit   // transformable attributes of UIKit classes (UIColor, UIImage)
    #endif

    """
    var classOwners: [String: String] = [:]   // class name -> the model that writes it
    for model in models {
        let modelType = modelTypeName(model.name)
        let byName = Dictionary(model.entities.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        func className(of entityName: String) -> String {
            byName[entityName]?.swiftClass ?? "NSManagedObject"
        }

        for entity in model.entities where entity.generatesProperties {
            guard let swiftClass = entity.swiftClass, classOwners[swiftClass] == nil else { continue }
            classOwners[swiftClass] = model.name
            if entity.generatesClass {
                let superclass = entity.parent.map(className(of:)) ?? "NSManagedObject"
                out += """

                public class \(swiftClass): \(superclass), @unchecked Sendable {
                    public override class func entity() -> NSEntityDescription {
                        \(modelType).model.entitiesByName[\(literal(entity.name))]!
                    }
                }

                """
            }
            out += """

            extension \(swiftClass) {
                public class func fetchRequest() -> NSFetchRequest<\(swiftClass)> {
                    let request = NSFetchRequest<\(swiftClass)>(entityName: \(literal(entity.name)))
                    request.entity = \(modelType).model.entitiesByName[\(literal(entity.name))]
                    return request
                }

            """
            for attribute in entity.attributes {
                guard let (type, get) = property(attribute) else { continue }
                out += accessor(attribute.name, type: type, get: get,
                                objc: representableAttributeTypes.contains(type))
            }
            for relationship in entity.relationships {
                let destination = className(of: relationship.destination)
                let type = relationship.toMany ? (relationship.ordered ? "NSOrderedSet?" : "NSSet?") : "\(destination)?"
                let get = relationship.toMany ? (relationship.ordered ? "_genOrdered" : "_genSet") : "_genObject"
                // An ordered to-many relationship's `NSOrderedSet` is a value type here, which
                // Objective-C cannot represent; the other relationships' types are objects.
                out += accessor(relationship.name, type: type, get: "\(get)(\(literal(relationship.name)))",
                                objc: !(relationship.toMany && relationship.ordered))
            }
            out += "}\n"
            for relationship in entity.relationships where relationship.toMany {
                let destination = className(of: relationship.destination)
                let name = capitalized(relationship.name)
                let key = literal(relationship.name)
                out += """

                // MARK: Generated accessors for \(relationship.name)
                extension \(swiftClass) {
                    public func addTo\(name)(_ value: \(destination)) { _genAdd(value, \(key)) }
                    public func removeFrom\(name)(_ value: \(destination)) { _genRemove(value, \(key)) }

                """
                if relationship.ordered {
                    out += """
                        public func insertInto\(name)(_ value: \(destination), at idx: Int) { _genInsert(value, at: idx, \(key)) }
                        public func removeFrom\(name)(at idx: Int) { _genRemove(at: idx, \(key)) }
                        public func insertInto\(name)(_ values: [\(destination)], at indexes: IndexSet) { _genInsert(values, at: indexes, \(key)) }
                        public func removeFrom\(name)(at indexes: IndexSet) { _genRemove(at: indexes, \(key)) }
                        public func replace\(name)(at idx: Int, with value: \(destination)) { _genReplace(at: idx, with: value, \(key)) }
                        public func addTo\(name)(_ values: NSOrderedSet) { _genAdd(values, \(key)) }
                        public func removeFrom\(name)(_ values: NSOrderedSet) { _genRemove(values, \(key)) }

                    """
                } else {
                    out += """
                        public func addTo\(name)(_ values: NSSet) { _genAdd(values, \(key)) }
                        public func removeFrom\(name)(_ values: NSSet) { _genRemove(values, \(key)) }

                    """
                }
                out += "}\n"
            }
            // As Xcode's codegen does: the root entities' classes are `Identifiable` (by an `id`
            // attribute, or by identity), and subentities' classes inherit it.
            if entity.parent == nil {
                out += "\nextension \(swiftClass): Identifiable {}\n"
            }
        }

        // The model's description, and its bundle's earlier versions'.
        out += """

        public enum \(modelType): _GeneratedCoreDataModel {
            public static let model: NSManagedObjectModel = NSManagedObjectModel._generated(name: \(literal(model.name)), entities: [

        """
        out += entityDescriptions(model, classOwners: classOwners, module: module)
        out += "        ]" + configurationsArgument(model)
        if let current = model.currentVersion { out += ", currentVersion: \(literal(current))" }
        out += ")\n}\n"
        for version in model.earlierVersions {
            out += """

            public enum \(versionTypeName(version.name, of: model.name)): _GeneratedCoreDataModel {
                public static let model: NSManagedObjectModel = NSManagedObjectModel._generatedVersion(\(literal(version.name)), of: \(literal(model.name)), entities: [

            """
            out += entityDescriptions(version, classOwners: nil, module: module)
            out += "        ]" + configurationsArgument(version) + ")\n}\n"
        }
    }
    for mapping in mappings {
        out += """

        public enum \(mappingTypeName(mapping.name)): _GeneratedCoreDataMapping {
            public static let mapping: NSMappingModel = NSMappingModel._generated(
                name: \(literal(mapping.name)), source: (version: \(literal(mapping.source.version)), bundle: \(literal(mapping.source.bundle))),
                destination: (version: \(literal(mapping.destination.version)), bundle: \(literal(mapping.destination.bundle))),
                module: \(literal(module)), entityMappings: [

        """
        for entity in mapping.entityMappings {
            let type: String
            switch entity.type {
            case "Custom": type = "customEntityMappingType"
            case "Add": type = "addEntityMappingType"
            case "Remove": type = "removeEntityMappingType"
            case "Copy": type = "copyEntityMappingType"
            case "Transform": type = "transformEntityMappingType"
            default: type = "undefinedEntityMappingType"
            }
            func properties(_ list: [PropertyMapping]) -> String {
                list.map { property in
                    "                NSPropertyMapping._generated(\(literal(property.name))\(property.expression.map { ", " + $0 } ?? "")),\n"
                }.joined()
            }
            out += "            NSEntityMapping._generated(\(literal(entity.name)), type: .\(type), source: \(entity.source.map(literal) ?? "nil"), "
            out += "destination: \(entity.destination.map(literal) ?? "nil"), policy: \(entity.policy.map(literal) ?? "nil"), attributes: [\n"
            out += properties(entity.attributes) + "            ], relationships: [\n" + properties(entity.relationships) + "            ]),\n"
        }
        out += "        ])\n}\n"
    }
    out += """

    public enum _SwiftUIWebCoreDataModels: _GeneratedCoreDataModelIndex {
        public static var models: [any _GeneratedCoreDataModel.Type] { [\(models.map { modelTypeName($0.name) + ".self" }.joined(separator: ", "))] }
        public static var versions: [any _GeneratedCoreDataModel.Type] { [\(models.flatMap { model in model.earlierVersions.map { versionTypeName($0.name, of: model.name) + ".self" } }.joined(separator: ", "))] }
        public static var mappings: [any _GeneratedCoreDataMapping.Type] { [\(mappings.map { mappingTypeName($0.name) + ".self" }.joined(separator: ", "))] }
    }

    """
    return out
}

// MARK: - Main

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    FileHandle.standardError.write(Data("usage: CoreDataModelGen <output.swift> <module> <model or mapping model>...\n".utf8))
    exit(2)
}
do {
    let paths = arguments.dropFirst(3)
    let models = try paths.filter { !$0.hasSuffix(".xcmappingmodel") }.map(readModel(at:))
    let mappings = try paths.filter { $0.hasSuffix(".xcmappingmodel") }.map(readMapping(at:))
    let source = generate(models: models, mappings: mappings, module: arguments[2])
    try source.write(to: URL(fileURLWithPath: arguments[1]), atomically: true, encoding: .utf8)
} catch {
    FileHandle.standardError.write(Data("CoreDataModelGen: \(error)\n".utf8))
    exit(1)
}
#endif
