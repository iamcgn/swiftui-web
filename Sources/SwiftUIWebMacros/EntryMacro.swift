// The `@Entry` macro: on a stored property declared in an extension of `EnvironmentValues`,
// `FocusedValues`, `Transaction` or `ContainerValues`, it adds the key type the container needs and turns the
// property into accessors over the container's subscript (Docs/elements/Environment.md).
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct EntryMacro: AccessorMacro, PeerMacro {
    /// The key protocol for the extended container, from the lexical context.
    private static func container(in context: some MacroExpansionContext) -> (name: String, key: String, optional: Bool)? {
        for lexical in context.lexicalContext {
            guard let extensionDecl = lexical.as(ExtensionDeclSyntax.self) else { continue }
            let name = extensionDecl.extendedType.trimmedDescription.split(separator: ".").last.map(String.init) ?? ""
            switch name {
            case "EnvironmentValues": return (name, "EnvironmentKey", false)
            case "FocusedValues": return (name, "FocusedValueKey", true)
            case "Transaction": return (name, "TransactionKey", false)
            case "ContainerValues": return (name, "ContainerValueKey", false)
            default: return nil
            }
        }
        return nil
    }

    /// The property's name, its type (nil when it has none written: the key then infers it from
    /// the default, as the property does) and its default.
    private static func property(of declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext) throws -> (name: String, type: String?, initializer: String?)? {
        guard let variable = declaration.as(VariableDeclSyntax.self), let binding = variable.bindings.first,
              let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text else {
            context.diagnose(Diagnostic(node: Syntax(declaration), message: EntryMessage("'@Entry' can only be applied to a 'var' with a name")))
            return nil
        }
        let initializer = binding.initializer?.value
        guard let type = binding.typeAnnotation?.type.trimmedDescription ?? initializer.flatMap(literalType) else {
            if initializer != nil { return (name, nil, initializer?.trimmedDescription) }
            context.diagnose(Diagnostic(node: Syntax(declaration), message: EntryMessage("'@Entry' needs an explicit type or a default value")))
            return nil
        }
        return (name, type, initializer?.trimmedDescription)
    }

    /// The type of a literal default (`false`, `0`, `0.5`, `"text"`), which the property has too.
    private static func literalType(_ expression: ExprSyntax) -> String? {
        if expression.is(BooleanLiteralExprSyntax.self) { return "Bool" }
        if expression.is(IntegerLiteralExprSyntax.self) { return "Int" }
        if expression.is(FloatLiteralExprSyntax.self) { return "Double" }
        if expression.is(StringLiteralExprSyntax.self) { return "String" }
        if let prefix = expression.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" {
            return literalType(prefix.expression)
        }
        return nil
    }

    public static func expansion(of node: AttributeSyntax, providingAccessorsOf declaration: some DeclSyntaxProtocol,
                                 in context: some MacroExpansionContext) throws -> [AccessorDeclSyntax] {
        guard let property = try property(of: declaration, in: context) else { return [] }
        guard container(in: context) != nil else {
            context.diagnose(Diagnostic(node: Syntax(node), message: EntryMessage("'@Entry' can only be applied inside an extension of EnvironmentValues, FocusedValues, Transaction or ContainerValues")))
            return []
        }
        let key = "__Key_\(property.name)"
        return [
            "get { self[\(raw: key).self] }",
            "set { self[\(raw: key).self] = newValue }",
        ]
    }

    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
                                 in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        guard let property = try property(of: declaration, in: context), let container = container(in: context) else { return [] }
        let key = "__Key_\(property.name)"
        guard let type = property.type else {
            guard !container.optional, let initializer = property.initializer else {
                context.diagnose(Diagnostic(node: Syntax(declaration), message: EntryMessage("'@Entry' needs an explicit type")))
                return []
            }
            // No type to name (`@Entry var style = Style()`): the key keeps the default as the
            // property infers it, unchecked, as a computed one can't be written without its type.
            return ["private struct \(raw: key): \(raw: container.key) { nonisolated(unsafe) static let defaultValue = \(raw: initializer) }"]
        }
        if container.optional {
            // Focused values are optional and have no default.
            return ["private struct \(raw: key): \(raw: container.key) { typealias Value = \(raw: unwrapped(type)) }"]
        }
        // An optional with no initializer defaults to nil, as Apple's does (Mlem's
        // `@Entry var postContext: Post?`).
        guard let initializer = property.initializer ?? (unwrapped(type) != type ? "nil" : nil) else {
            context.diagnose(Diagnostic(node: Syntax(declaration), message: EntryMessage("'@Entry' needs a default value")))
            return []
        }
        // A computed default, as Apple's expansion has: a stored `static let` of a non-Sendable type
        // (a class, a closure) is shared mutable state, an error in the Swift 6 language mode.
        return ["private struct \(raw: key): \(raw: container.key) { static var defaultValue: \(raw: type) { \(raw: initializer) } }"]
    }

    /// `T?` or `Optional<T>` → `T` (focused values are declared optional).
    private static func unwrapped(_ type: String) -> String {
        if type.hasSuffix("?") { return String(type.dropLast()) }
        if type.hasPrefix("Optional<"), type.hasSuffix(">") { return String(type.dropFirst("Optional<".count).dropLast()) }
        return type
    }
}

struct EntryMessage: DiagnosticMessage {
    let message: String
    init(_ message: String) { self.message = message }
    var diagnosticID: MessageID { MessageID(domain: "SwiftUIWebMacros", id: "entry") }
    var severity: DiagnosticSeverity { .error }
}
