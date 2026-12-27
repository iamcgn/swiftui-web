// Controls under a redaction (redacted/controls, ios/redacted/controls and their privacy
// twins; macOS 27.0.1 and iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct RedactedControlsTests {
    private func runtime<V: View>(_ view: V, iOS: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view.frame(width: 200))
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func commands<V: View>(_ view: V, iOS: Bool = false) -> [String] { runtime(view, iOS: iOS).render(scale: 2).commands.map(\.description) }
    private func has(_ commands: [String], _ text: String) -> Bool { commands.contains { $0.contains(text) } }
    private let white = "#FFFFFF@\(41.0 / 255)"

    /// A checked checkbox keeps its box and shows an 11.5 pt white square for the check.
    @Test func aCheckedCheckboxShowsASquare() {
        let toggle = Toggle("A", isOn: .constant(true))
        let redacted = commands(toggle.redacted(reason: .placeholder))
        #expect(redacted.contains { $0.hasPrefix("fillRect(") && $0.contains(", 11.5, 11.5) \(white)") }, "\(redacted)")
        #expect(!redacted.contains { $0.hasPrefix("strokePath") })
        #expect(commands(toggle).contains { $0.hasPrefix("strokePath") })
        // The same for a sensitive one under the privacy reason; not for one that is not.
        #expect(has(commands(toggle.privacySensitive().redacted(reason: .privacy)), white))
        #expect(!has(commands(toggle.redacted(reason: .privacy)), white))
    }

    /// A prominent button's bar is white at 41/255; an iOS bordered button's the accent at it.
    @Test func buttonBarsTakeTheLabelsColour() {
        let prominent = commands(Button("Abc") {}.buttonStyle(.borderedProminent).redacted(reason: .placeholder))
        #expect(has(prominent, white) && !has(prominent, "drawText"), "\(prominent)")
        let bordered = commands(Button("Abc") {}.buttonStyle(.bordered).redacted(reason: .placeholder))
        #expect(has(bordered, "#000000@0.137"), "\(bordered)")
        let iOS = commands(Button("Abc") {}.buttonStyle(.bordered).redacted(reason: .placeholder), iOS: true)
        #expect(has(iOS, "#0088FF@\(41.0 / 255)"), "\(iOS)")
        #expect(has(commands(Text("Abc").redacted(reason: .placeholder), iOS: true), "#000000@\(41.0 / 255)"))
    }

    /// A segment's bar is its title's own ink; an iOS menu picker's value the opaque accent.
    @Test func pickerBarsAreTheTitlesInk() {
        let picker = Picker("P", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.labelsHidden()
        let segments = commands(picker.pickerStyle(.segmented).redacted(reason: .placeholder), iOS: true)
        #expect(segments.filter { $0.hasPrefix("fillRRect(") && $0.hasSuffix("#000000") }.count == 2, "\(segments)")
        let menu = commands(picker.redacted(reason: .placeholder), iOS: true)
        #expect(menu.contains { $0.hasPrefix("fillRRect(") && $0.hasSuffix("#0088FF") } && menu.contains { $0.hasPrefix("strokePath") }, "\(menu)")
        // macOS: the pop-up's chevrons become a 10.5 pt square of the ink.
        let popUp = commands(picker.redacted(reason: .placeholder))
        #expect(popUp.contains { $0.hasPrefix("fillRect(") && $0.contains(", 10.5, 10.5) #000000@0.137") } && !popUp.contains { $0.hasPrefix("strokePath") }, "\(popUp)")
    }

    /// iOS: a stepper's glyphs are two 16.5 pt squares, a field's text a bar; macOS keeps both.
    @Test func iOSStepperAndFieldHideTheirContent() {
        let stepper = Stepper("S", value: .constant(1)).labelsHidden()
        let squares = commands(stepper.redacted(reason: .placeholder), iOS: true).filter { $0.hasPrefix("fillRect(") && $0.contains(", 16.5, 16.5) ") }
        #expect(squares.count == 2, "\(squares)")
        let field = TextField("P", text: .constant("Hello")).textFieldStyle(.roundedBorder)
        #expect(!has(commands(field.redacted(reason: .placeholder), iOS: true), "drawText(\"Hello\""))
        #expect(has(commands(field.redacted(reason: .placeholder)), "drawText(\"Hello\""))
        #expect(has(commands(field, iOS: true), "drawText(\"Hello\""))
    }

    /// Under the privacy reason a text marked itself keeps its plain width; inside a marked
    /// stack, group or padding it takes the placeholder layout (redacted/privacy-nesting).
    @Test func sensitiveContainersUseThePlaceholderLayout() throws {
        func width<V: View>(_ view: V) throws -> CGFloat {
            try #require(runtime(view.redacted(reason: .privacy)).probeFrames["t"]).width
        }
        let plain = try width(Text("Bordered")._probe("t"))
        #expect(try width(Text("Bordered").privacySensitive()._probe("t")) == plain)
        #expect(try width(Text("Bordered").font(.title).privacySensitive()._probe("t")) == (try width(Text("Bordered").font(.title)._probe("t"))))
        let placeholder = try #require(runtime(Text("Bordered")._probe("t").redacted(reason: .placeholder)).probeFrames["t"]).width
        #expect(placeholder == 50.5 && plain != placeholder)
        #expect(try width(VStack { Text("Bordered")._probe("t") }.privacySensitive()) == placeholder)
        #expect(try width(Group { Text("Bordered")._probe("t") }.privacySensitive()) == placeholder)
        #expect(try width(Text("Bordered")._probe("t").padding(4).privacySensitive()) == placeholder)
    }
}
#endif
