// A value constraint whose scope lists SwiftUI's colour and underline under SwiftUI's names, with
// its own dynamic lookup, as IcySky's composer does: the scope's members are the ones meant, so
// `container.foregroundColor = …` is not ambiguous. In a file of its own, because the scope's
// dynamic lookup names `foregroundColor` a second time for every other scope in its file.
import Testing
import SwiftUI
import SwiftUIWebCore

private enum PatternAttribute: AttributedStringKey {
    typealias Value = String
    static let name = "Test.Pattern"
}

extension AttributeScopes {
    fileprivate struct ComposerLikeAttributes: AttributeScope {
        let textPattern: PatternAttribute
        let foregroundColor: AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
        let underlineStyle: AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute
    }
}

extension AttributeDynamicLookup {
    fileprivate subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.ComposerLikeAttributes, T>) -> T {
        self[T.self]
    }
}

private typealias ForegroundColor = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
private typealias UnderlineStyle = AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute

private struct PatternsArePurple: AttributedTextValueConstraint {
    typealias Scope = AttributeScopes.ComposerLikeAttributes
    typealias AttributeKey = ForegroundColor

    func constrain(_ container: inout Attributes) {
        if container.textPattern != nil {
            container.foregroundColor = .purple
        } else {
            container.foregroundColor = nil
        }
    }
}

private struct LinksAreUnderlined: AttributedTextValueConstraint {
    typealias Scope = AttributeScopes.ComposerLikeAttributes
    typealias AttributeKey = UnderlineStyle

    func constrain(_ container: inout Attributes) {
        if container.textPattern == "url" {
            container.underlineStyle = .single
        } else {
            container.underlineStyle = nil
        }
    }
}

@Suite struct ComposerScopeFormattingTests {
    @Test func aScopeNamingSwiftUIKeysMeansItsOwn() {
        var link = AttributeContainer()
        link[PatternAttribute.self] = "url"
        PatternsArePurple().constrain(&link)
        LinksAreUnderlined().constrain(&link)
        #expect(link[ForegroundColor.self] == .purple)
        #expect(link[UnderlineStyle.self] == .single)

        var plain = AttributeContainer()
        plain[ForegroundColor.self] = .red
        plain[UnderlineStyle.self] = .single
        PatternsArePurple().constrain(&plain)
        LinksAreUnderlined().constrain(&plain)
        #expect(plain[ForegroundColor.self] == nil)
        #expect(plain[UnderlineStyle.self] == nil)
    }
}
