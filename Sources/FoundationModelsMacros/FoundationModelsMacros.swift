// Foundation Models' macros. `@Generable` on a struct writes its schema from the stored properties
// (each `@Guide`'s description and guides), its init from generated content, its generated
// content, and a `PartiallyGenerated` struct with each property optional. On an enum it writes the
// same from the cases: a case without values is its name as a string, and a case with values is an
// object with the case's name as its one key. `@Guide` itself adds nothing: `@Generable` reads it.
import SwiftCompilerPlugin
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct GuideMacro: PeerMacro {
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
                                 in context: some MacroExpansionContext) throws -> [DeclSyntax] { [] }
}

public struct GenerableMacro: ExtensionMacro {
    struct StoredProperty {
        let name: String
        let type: String
        let isOptional: Bool
        let baseType: String
        let description: String?
        let guides: [String]
        let regexGuides: [String]
    }

    struct EnumCase {
        let name: String
        /// Each value's label, or nil for an unlabeled one.
        let labels: [String?]
    }

    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
                                 providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
                                 in context: some MacroExpansionContext) throws -> [ExtensionDeclSyntax] {
        let access = accessLevel(of: declaration)
        let typeDescription = describedArgument(node, label: "description") ?? "nil"
        let conformance = protocols.isEmpty ? "" : ": FoundationModels.Generable"
        let typeName = type.trimmedDescription
        let body: String
        if let structDecl = declaration.as(StructDeclSyntax.self) {
            body = structBody(storedProperties(of: structDecl.memberBlock), access: access, typeDescription: typeDescription)
        } else if let enumDecl = declaration.as(EnumDeclSyntax.self) {
            body = enumBody(cases(of: enumDecl.memberBlock), access: access, typeName: typeName, typeDescription: typeDescription)
        } else {
            context.diagnose(Diagnostic(node: Syntax(node), message: GenerableMessage("'@Generable' applies to a struct or an enum")))
            return []
        }
        let decl: DeclSyntax = "extension \(raw: typeName)\(raw: conformance) {\n\(raw: body)\n}"
        guard let extensionDecl = decl.as(ExtensionDeclSyntax.self) else { return [] }
        return [extensionDecl]
    }

    // MARK: Structs

    static func structBody(_ properties: [StoredProperty], access: String, typeDescription: String) -> String {
        var lines: [String] = []
        lines.append("\(access)nonisolated init(_ generatedContent: FoundationModels.GeneratedContent) throws {")
        for property in properties {
            lines.append("    self.\(property.name) = try generatedContent.value(forProperty: \(literal(property.name)))")
        }
        lines.append("}")

        let pairs = properties.map { "\(literal($0.name)): self.\($0.name)" }
        lines.append("\(access)nonisolated var generatedContent: FoundationModels.GeneratedContent {")
        lines.append("    FoundationModels.GeneratedContent(properties: [\(pairs.isEmpty ? ":" : pairs.joined(separator: ", "))])")
        lines.append("}")

        lines.append("\(access)nonisolated static var generationSchema: FoundationModels.GenerationSchema {")
        lines.append("    FoundationModels.GenerationSchema(type: Self.self, description: \(typeDescription), properties: [")
        for property in properties {
            var arguments = "name: \(literal(property.name)), description: \(property.description ?? "nil"), type: \(property.type).self"
            if !property.regexGuides.isEmpty {
                arguments = "name: \(literal(property.name)), description: \(property.description ?? "nil"), type: Swift.String.self"
                arguments += ", guides: [\(property.regexGuides.joined(separator: ", "))]"
            } else if !property.guides.isEmpty {
                arguments += ", guides: [\(property.guides.joined(separator: ", "))]"
            }
            lines.append("        FoundationModels.GenerationSchema.Property(\(arguments)),")
        }
        lines.append("    ])")
        lines.append("}")

        let hasOwnID = properties.contains { $0.name == "id" }
        lines.append("\(access)struct PartiallyGenerated: \(hasOwnID ? "" : "Identifiable, ")FoundationModels.ConvertibleFromGeneratedContent {")
        if !hasOwnID { lines.append("    \(access)var id: FoundationModels.GenerationID") }
        for property in properties {
            lines.append("    \(access)var \(property.name): FoundationModels._PartiallyGenerated<\(property.baseType)>?")
        }
        lines.append("    \(access)nonisolated init(_ generatedContent: FoundationModels.GeneratedContent) throws {")
        if !hasOwnID { lines.append("        self.id = generatedContent.id ?? FoundationModels.GenerationID()") }
        for property in properties {
            lines.append("        self.\(property.name) = try generatedContent.value(forProperty: \(literal(property.name)))")
        }
        lines.append("    }")
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    static func storedProperties(of members: MemberBlockSyntax) -> [StoredProperty] {
        var result: [StoredProperty] = []
        for member in members.members {
            guard let variable = member.decl.as(VariableDeclSyntax.self) else { continue }
            let isStatic = variable.modifiers.contains { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }
            if isStatic { continue }
            let isLet = variable.bindingSpecifier.tokenKind == .keyword(.let)
            let (description, guides, regexGuides) = guide(of: variable.attributes)
            let bindings = Array(variable.bindings)
            for (index, binding) in bindings.enumerated() {
                guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.trimmedDescription else { continue }
                if let accessors = binding.accessorBlock, isComputed(accessors) { continue }
                if isLet, binding.initializer != nil { continue }
                // `let a, b: Int`: the type is written on the last binding.
                let annotation = binding.typeAnnotation ?? bindings[index...].first { $0.typeAnnotation != nil }?.typeAnnotation
                guard let type = annotation?.type.trimmedDescription else { continue }
                let (isOptional, base) = optionalBase(type)
                result.append(StoredProperty(name: name, type: type, isOptional: isOptional, baseType: base,
                                             description: description, guides: guides, regexGuides: regexGuides))
            }
        }
        return result
    }

    static func isComputed(_ accessors: AccessorBlockSyntax) -> Bool {
        switch accessors.accessors {
        case .getter: return true
        case .accessors(let list):
            return list.contains { accessor in
                let kind = accessor.accessorSpecifier.tokenKind
                return kind != .keyword(.willSet) && kind != .keyword(.didSet)
            }
        }
    }

    static func optionalBase(_ type: String) -> (Bool, String) {
        if type.hasSuffix("?") { return (true, String(type.dropLast())) }
        if type.hasSuffix("!") { return (true, String(type.dropLast())) }
        if type.hasPrefix("Optional<"), type.hasSuffix(">") { return (true, String(type.dropFirst(9).dropLast())) }
        return (false, type)
    }

    /// The description, guides and regular-expression guides of a property's `@Guide`.
    static func guide(of attributes: AttributeListSyntax) -> (String?, [String], [String]) {
        for element in attributes {
            guard let attribute = element.as(AttributeSyntax.self) else { continue }
            let name = attribute.attributeName.trimmedDescription
            guard name == "Guide" || name == "FoundationModels.Guide" else { continue }
            var description: String?
            var guides: [String] = []
            var regexGuides: [String] = []
            if case .argumentList(let list) = attribute.arguments {
                for argument in list {
                    let text = argument.expression.trimmedDescription
                    if argument.label?.text == "description" {
                        description = text
                    } else if argument.expression.is(RegexLiteralExprSyntax.self) || text.hasPrefix("Regex") || text.hasPrefix("try Regex") {
                        regexGuides.append(text)
                    } else {
                        guides.append(text)
                    }
                }
            }
            return (description, guides, regexGuides)
        }
        return (nil, [], [])
    }

    // MARK: Enums

    static func cases(of members: MemberBlockSyntax) -> [EnumCase] {
        var result: [EnumCase] = []
        for member in members.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                let labels: [String?] = element.parameterClause?.parameters.map { parameter in
                    guard let first = parameter.firstName, first.tokenKind != .wildcard else { return nil }
                    return first.text
                } ?? []
                result.append(EnumCase(name: element.name.text, labels: labels))
            }
        }
        return result
    }

    static func enumBody(_ cases: [EnumCase], access: String, typeName: String, typeDescription: String) -> String {
        var lines: [String] = []
        let plain = cases.filter { $0.labels.isEmpty }
        let valued = cases.filter { !$0.labels.isEmpty }

        lines.append("\(access)nonisolated init(_ generatedContent: FoundationModels.GeneratedContent) throws {")
        if !plain.isEmpty {
            lines.append("    if case .string(let name) = generatedContent.kind {")
            lines.append("        switch name {")
            for item in plain { lines.append("        case \(literal(item.name)): self = .\(item.name); return") }
            lines.append("        default: break")
            lines.append("        }")
            lines.append("    }")
        }
        if !valued.isEmpty {
            lines.append("    if case .structure(let properties, _) = generatedContent.kind {")
            for item in valued {
                lines.append("        if let payload = properties[\(literal(item.name))] {")
                if item.labels.count == 1, item.labels[0] == nil {
                    lines.append("            self = .\(item.name)(try payload.value())")
                } else {
                    let arguments = item.labels.enumerated().map { index, label in
                        let key = label ?? "_\(index)"
                        let value = "try payload.value(forProperty: \(literal(key)))"
                        return label.map { "\($0): \(value)" } ?? value
                    }
                    lines.append("            self = .\(item.name)(\(arguments.joined(separator: ", ")))")
                }
                lines.append("            return")
                lines.append("        }")
            }
            lines.append("    }")
        }
        lines.append("    throw FoundationModels._generableDecodingFailure(\(literal("the content isn't a case of \(typeName)")))")
        lines.append("}")

        lines.append("\(access)nonisolated var generatedContent: FoundationModels.GeneratedContent {")
        if cases.isEmpty {
            lines.append("    FoundationModels.GeneratedContent(kind: .null)")
        } else {
            lines.append("    switch self {")
            for item in plain { lines.append("    case .\(item.name): return FoundationModels.GeneratedContent(\(literal(item.name)))") }
            for item in valued {
                let bindings = item.labels.indices.map { "let v\($0)" }.joined(separator: ", ")
                let content: String
                if item.labels.count == 1, item.labels[0] == nil {
                    content = "FoundationModels.GeneratedContent(v0)"
                } else {
                    let pairs = item.labels.enumerated().map { index, label in "\(literal(label ?? "_\(index)")): v\(index)" }
                    content = "FoundationModels.GeneratedContent(properties: [\(pairs.joined(separator: ", "))])"
                }
                lines.append("    case .\(item.name)(\(bindings)): return FoundationModels.GeneratedContent(properties: [\(literal(item.name)): \(content)])")
            }
            lines.append("    }")
        }
        lines.append("}")

        let names = cases.map { literal($0.name) }.joined(separator: ", ")
        lines.append("\(access)nonisolated static var generationSchema: FoundationModels.GenerationSchema {")
        lines.append("    FoundationModels.GenerationSchema(type: Self.self, description: \(typeDescription), anyOf: [\(names)] as [Swift.String])")
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    // MARK: Helpers

    static func accessLevel(of declaration: some DeclGroupSyntax) -> String {
        for modifier in declaration.modifiers {
            switch modifier.name.text {
            case "public", "open": return "public "
            case "package": return "package "
            default: continue
            }
        }
        return ""
    }

    static func describedArgument(_ node: AttributeSyntax, label: String) -> String? {
        guard case .argumentList(let list) = node.arguments else { return nil }
        return list.first { $0.label?.text == label }?.expression.trimmedDescription
    }

    static func literal(_ text: String) -> String {
        var out = "\""
        for character in text {
            switch character {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            default: out.append(character)
            }
        }
        return out + "\""
    }
}

struct GenerableMessage: DiagnosticMessage {
    let message: String
    init(_ message: String) { self.message = message }
    var diagnosticID: MessageID { MessageID(domain: "FoundationModelsMacros", id: message) }
    var severity: DiagnosticSeverity { .error }
}

@main
struct FoundationModelsMacrosPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [GenerableMacro.self, GuideMacro.self]
}
