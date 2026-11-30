// The `@Animatable` macro (iOS 26): on a view, modifier or shape, it adds the `Animatable`
// conformance and an `animatableData` made of the type's stored `var` properties (one
// property's own animatable data, or `AnimatableValues` of several), leaving out constants,
// wrapped properties and those marked `@AnimatableIgnored`.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct AnimatableMacro: MemberMacro, ExtensionMacro {
    /// The stored, animatable `var` properties of the type: name and written type.
    static func properties(of group: some DeclGroupSyntax) -> [(name: String, type: String)] {
        var result: [(name: String, type: String)] = []
        for member in group.memberBlock.members {
            guard let variable = member.decl.as(VariableDeclSyntax.self), variable.bindingSpecifier.tokenKind == .keyword(.var) else { continue }
            // Static properties and wrapped or ignored ones (`@AnimatableIgnored`, `@State`)
            // are not part of the animatable data.
            if variable.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }) { continue }
            if !variable.attributes.isEmpty { continue }
            for binding in variable.bindings {
                guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text else { continue }
                if let accessors = binding.accessorBlock {
                    // Only observers keep a property stored.
                    guard case .accessors(let list) = accessors.accessors,
                          list.allSatisfy({ $0.accessorSpecifier.tokenKind == .keyword(.willSet) || $0.accessorSpecifier.tokenKind == .keyword(.didSet) })
                    else { continue }
                }
                guard let type = binding.typeAnnotation?.type.trimmedDescription ?? binding.initializer.flatMap({ literalType($0.value) }) else { continue }
                result.append((name, type))
            }
        }
        return result
    }

    /// The type of a literal default (`0`, `0.5`), which the property has too.
    private static func literalType(_ expression: ExprSyntax) -> String? {
        if expression.is(IntegerLiteralExprSyntax.self) || expression.is(FloatLiteralExprSyntax.self) { return "Double" }
        if let prefix = expression.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" { return literalType(prefix.expression) }
        return nil
    }

    public static func expansion(of node: AttributeSyntax, providingMembersOf declaration: some DeclGroupSyntax,
                                 conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        let properties = properties(of: declaration)
        guard !properties.isEmpty else { return [] }
        let isPublic = declaration.modifiers.contains { $0.name.tokenKind == .keyword(.public) || $0.name.tokenKind == .keyword(.open) }
        let access = isPublic ? "public " : ""
        if properties.count == 1, let only = properties.first {
            return ["""
            \(raw: access)nonisolated var animatableData: \(raw: only.type).AnimatableData {
                get { \(raw: only.name).animatableData }
                set { \(raw: only.name).animatableData = newValue }
            }
            """]
        }
        let types = properties.map { "\($0.type).AnimatableData" }.joined(separator: ", ")
        let values = properties.map { "\($0.name).animatableData" }.joined(separator: ", ")
        let assignments = properties.enumerated().map { "\($0.element.name).animatableData = values.\($0.offset)" }.joined(separator: "\n")
        return ["""
        \(raw: access)nonisolated var animatableData: SwiftUI.AnimatableValues<\(raw: types)> {
            get { SwiftUI.AnimatableValues(\(raw: values)) }
            set {
                let values = newValue.value
                \(raw: assignments)
            }
        }
        """]
    }

    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
                                 providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
                                 in context: some MacroExpansionContext) throws -> [ExtensionDeclSyntax] {
        guard !protocols.isEmpty else { return [] }
        return [try ExtensionDeclSyntax("extension \(type.trimmed): SwiftUI.Animatable {}")]
    }
}

/// `@AnimatableIgnored` leaves a property out of `@Animatable`'s animatable data; the attribute
/// itself adds nothing.
public struct AnimatableIgnoredMacro: PeerMacro {
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        []
    }
}
