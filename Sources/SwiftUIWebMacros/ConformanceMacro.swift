// A macro that only adds the conformances its declaration names: `@AssistantIntent(schema:)`,
// `@AssistantEntity(schema:)` and `@AssistantEnum(schema:)` mark a type as taking on an
// assistant schema, and the schema itself needs nothing more on the web.
import SwiftSyntax
import SwiftSyntaxMacros

public struct ConformanceMacro: ExtensionMacro {
    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
                                 providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
                                 in context: some MacroExpansionContext) throws -> [ExtensionDeclSyntax] {
        guard !protocols.isEmpty else { return [] }
        let list = protocols.map(\.trimmedDescription).joined(separator: ", ")
        return [try ExtensionDeclSyntax("extension \(type.trimmed): \(raw: list) {}")]
    }
}
