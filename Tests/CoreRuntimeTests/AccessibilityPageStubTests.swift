// The accessibility modifiers the page's overlay accepts without effect are stubs only in a page
// (Sources/SwiftUIWebCore/API/AccessibilityAttachment.swift and TextAccessibility.swift): each
// warns once in the console when applied, and the view it modifies is as before.
import Testing
import SwiftUI
import SwiftUIWebCore
import WebFoundation

@Suite @MainActor struct AccessibilityPageStubTests {
    @Test func acceptedModifiersWarnThatTheyAreStubs() {
        _ = Color.red.accessibilityActivationPoint(.center)
        #expect(_WebStub.hasWarned("View.accessibilityActivationPoint(_:)"))
        _ = Color.red.accessibilityDragPoint(.top, description: "Drag")
        #expect(_WebStub.hasWarned("View.accessibilityDragPoint(_:description:)"))
        _ = Color.red.accessibilityLabel("Pad").accessibilityDropPoint(.bottom, description: "Drop", isEnabled: true)
        #expect(_WebStub.hasWarned("View.accessibilityDropPoint(_:description:)"))
        _ = Color.red.accessibilityScrollStatus("Page 1")
        #expect(_WebStub.hasWarned("View.accessibilityScrollStatus(_:isEnabled:)"))
        _ = Color.red.accessibilityLabel("Code").accessibilityTextContentType(.sourceCode)
        #expect(_WebStub.hasWarned("View.accessibilityTextContentType(_:)"))
        let text: Text = Text("Log").accessibilityTextContentType(.console)
        _ = text
        #expect(_WebStub.hasWarned("Text.accessibilityTextContentType(_:)"))

        let namespace = Namespace().wrappedValue
        _ = Text("Name").accessibilityLabeledPair(role: .label, id: "name", in: namespace)
        #expect(_WebStub.hasWarned("View.accessibilityLabeledPair(role:id:in:)"))
        _ = Color.red.accessibilityLinkedGroup(id: "row", in: namespace)
        #expect(_WebStub.hasWarned("View.accessibilityLinkedGroup(id:in:)"))
        let focus = AccessibilityFocusState<Bool>()
        _ = Color.red.accessibilityDefaultFocus(focus.projectedValue, true)
        #expect(_WebStub.hasWarned("View.accessibilityDefaultFocus(_:_:)"))
    }
}
