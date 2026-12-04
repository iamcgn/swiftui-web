// The SwiftUI forms EhPanda calls: the iOS 13 slider with its label last, the text-label
// navigation links over an `isActive` binding (and the `tag:selection:` ones beside them), and
// `Color.init` named bare over UIKit colours, and a canvas drawing through `withCGContext`.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebUIKit
import WebGraphics

#if !os(WASI)
@Suite @MainActor struct EhPandaAPIsTests {
    /// EhPanda's reading settings: value labels as values, then `label: EmptyView.init`.
    @Test func theOlderSliderTakesItsLabelLast() {
        var scale = 1.0
        let binding = Binding(get: { scale }, set: { scale = $0 })
        let slider = Slider(value: binding, in: 1...3, step: 0.5,
                            minimumValueLabel: Text("1x"), maximumValueLabel: Text("3x"), label: EmptyView.init)
        #expect(slider.minimumValueLabel == Text("1x") && slider.maximumValueLabel == Text("3x"))
        #expect(slider.range == 1...3 && slider.step == 0.5)
        var edits: [Bool] = []
        let plain = Slider(value: binding, in: 0...1, onEditingChanged: { edits.append($0) }) { Text("Scale") }
        #expect(plain.label == Text("Scale") && plain.step == nil)
        plain.onEditingChanged.run(true)
        #expect(edits == [true])
        // A trailing label with nothing else still takes the current form.
        let current = Slider(value: binding, in: 0...1) { Text("Now") }
        #expect(current.label == Text("Now"))
    }

    /// EhPanda's `NavigationLink(_:unwrapping:destination:)` helper: a text title over
    /// `destination:isActive:`.
    @Test func textLinksOverAnActiveBinding() {
        var active = false
        let isActive = Binding(get: { active }, set: { active = $0 })
        let link = NavigationLink("Details", destination: Text("Page"), isActive: isActive)
        #expect(link.label == Text("Details") && link.isActive != nil && link.destination != nil)
        link.isActive?.wrappedValue = true
        #expect(active)
        let title: Substring = "Comments"
        let built = NavigationLink(title, isActive: isActive) { Text("List") }
        #expect(built.label == Text(title) && built.isActive?.wrappedValue == true)
        let plain = NavigationLink("Plain", destination: Text("Page"))
        #expect(plain.isActive == nil && plain.destination != nil)
    }

    /// `tag:selection:`: the link is active while the selection is its tag; pressing it selects
    /// it, and going back clears only its own tag.
    @Test func taggedLinksFollowTheSelection() {
        var selection: Int? = nil
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let first = NavigationLink("One", destination: Text("1"), tag: 1, selection: binding)
        let second = NavigationLink(tag: 2, selection: binding) { Text("2") } label: { Text("Two") }
        #expect(first.isActive?.wrappedValue == false && second.isActive?.wrappedValue == false)
        first.isActive?.wrappedValue = true
        #expect(selection == 1 && first.isActive?.wrappedValue == true && second.isActive?.wrappedValue == false)
        second.isActive?.wrappedValue = false
        #expect(selection == 1)
        first.isActive?.wrappedValue = false
        #expect(selection == nil)
    }

    /// EhPanda's card colours: `[UIColor].map(Color.init)` is not ambiguous, and `Color(.label)`
    /// stays UIKit's label colour (AssetSymbolsTests).
    @Test func aBareColorInitializerOverUIKitColors() {
        let colors: [UIColor] = [.red, UIColor(red: 0, green: 0.5, blue: 1, alpha: 1)]
        let mapped: [Color] = colors.map(Color.init)
        #expect(mapped == colors.map { Color(uiColor: $0) })
        #expect(Color(UIColor.red) == Color(uiColor: .red))
    }

    #if !canImport(CoreGraphics)
    /// EhPanda's Live Text highlights: shadowed fills drawn through `withCGContext` land in the
    /// canvas, with the shadow's group closed.
    @Test func aCanvasDrawsThroughACGContext() {
        let recorder = _GraphicsRecorder(environment: EnvironmentValues(), textEngine: ZeroTextEngine(), scale: 2)
        let context = GraphicsContext(recorder: recorder)
        context.withCGContext { cgContext in
            cgContext.setShadow(offset: .zero, blur: 15)
            cgContext.fill(CGRect(x: 1, y: 2, width: 10, height: 20))
        }
        let commands = recorder.list.commands
        #expect(commands.contains { if case .fillRect = $0 { return true }; if case .fillPath = $0 { return true }; return false })
        let opened = commands.filter { if case .beginShadow = $0 { return true }; if case .beginGroup = $0 { return true }; return false }.count
        let closed = commands.filter { if case .endGroup = $0 { return true }; return false }.count
        #expect(opened > 0 && opened == closed)
    }
    #endif
}
#endif
