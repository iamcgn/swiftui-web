// WidgetKit's `#Preview` (Docs/elements/Preview.md): a widget previewed at a size, with a
// timeline of entries or a timeline provider, optionally set up with an app intent. Like a
// view's preview it expands to an enum conforming to `_PreviewRegistration`; its body is a
// `_WidgetPreview` (WidgetKit) that draws the widget's view for each entry at the family's size.
import SwiftSyntax
import SwiftSyntaxMacros

public struct WidgetPreviewMacro: DeclarationMacro {
    public static func expansion(of node: some FreestandingMacroExpansionSyntax, in context: some MacroExpansionContext) throws -> [DeclSyntax] {
        var name: ExprSyntax = "nil"
        // The preview's arguments, as `_WidgetPreview`'s initializer labels them.
        var arguments: [(label: String, value: String)] = []
        for argument in node.arguments {
            switch argument.label?.text {
            case nil: name = argument.expression
            case "as": arguments.append(("family", argument.expression.trimmedDescription))
            case "using": arguments.append(("intent", argument.expression.trimmedDescription))
            case let label?: arguments.append((label, argument.expression.trimmedDescription))
            }
        }
        if let widget = node.trailingClosure { arguments.append(("widget", widget.trimmedDescription)) }
        for closure in node.additionalTrailingClosures {
            arguments.append((closure.label.text, closure.closure.trimmedDescription))
        }
        let location = context.location(of: node, at: .afterLeadingTrivia, filePathMode: .fileID)
        let fileLiteral = location?.file.description ?? "\"Unknown\""
        let lineLiteral = location?.line.description ?? "0"
        let enumName = context.makeUniqueName("widgetPreview")
        let call = arguments.map { "\($0.label): \($0.value)" }.joined(separator: ", ")
        return ["""
        enum \(enumName): _PreviewRegistration {
            @MainActor static var preview: _Preview {
                _Preview(name: \(name), traits: [], file: \(raw: fileLiteral), line: \(raw: lineLiteral), body: {
                    _WidgetPreview(\(raw: call))
                })
            }
        }
        """]
    }
}
