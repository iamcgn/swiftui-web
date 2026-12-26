// iOS's LabeledContent row, a link's colours and a label's distances (ios/labeled/stack,
// ios/labeled/form, ios/link/basic; iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSLabeledContentAndLinkTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 600))
        return runtime
    }

    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }

    /// The row is as wide as it is offered: the label at the leading edge, the value at the
    /// trailing one, centred on a label of two lines; rows stand 8 apart.
    @Test func theRowFillsTheWidthWithTheValueTrailing() throws {
        let r = runtime(VStack {
            LabeledContent("Version", value: "1.0")._probe("string")
            LabeledContent { Text("Custom")._probe("value") } label: {
                Text("Title")._probe("title")
                Text("Subtitle")._probe("subtitle")
            }
            ._probe("subtitled")
        }.padding())
        let string = try #require(r.probeFrames["string"]), subtitled = try #require(r.probeFrames["subtitled"])
        let value = try #require(r.probeFrames["value"]), title = try #require(r.probeFrames["title"]), subtitle = try #require(r.probeFrames["subtitle"])
        #expect(string.minX == 16 && string.width == 288)
        #expect(subtitled.minY - string.maxY == 8)
        #expect(title.minX == 16 && subtitle.minX == 16 && subtitle.minY > title.maxY)
        #expect(value.maxX == 304 && value.midY == subtitled.midY)
        #expect(subtitled.height == subtitle.maxY - title.minY)
    }

    /// In a form the subtitle stands 4 under the title, and a switch without a label keeps its
    /// own 28 pt frame as the row's value.
    @Test func inAFormTheSubtitleStandsFourUnderAndASwitchKeepsItsFrame() throws {
        let r = runtime(Form {
            LabeledContent { Text("Custom") } label: {
                Text("Title")._probe("title")
                Text("Subtitle")._probe("subtitle")
            }
            LabeledContent("Switch") { Toggle("", isOn: .constant(true)).labelsHidden()._probe("toggle") }._probe("control")
        })
        let title = try #require(r.probeFrames["title"]), subtitle = try #require(r.probeFrames["subtitle"])
        let toggle = try #require(r.probeFrames["toggle"]), control = try #require(r.probeFrames["control"])
        #expect(subtitle.minY - title.maxY == 4)
        #expect(toggle.height == 28 && control.height == 28 && toggle.maxX == control.maxX)
    }

    /// A link is the accent colour on iOS, not macOS's link blue.
    @Test func aLinkIsTheAccentColour() {
        let link = Link("Hello", destination: URL(string: "https://example.com")!)
        let drawn = commands(runtime(link)).joined(separator: "\n")
        #expect(drawn.contains("#0088FF"))
        #expect(!drawn.contains("#0068DA"))
        let disabled = commands(runtime(link.disabled(true))).joined(separator: "\n")
        #expect(!disabled.contains("#0088FF") && !disabled.contains("#0068DA"))
    }

    /// A label stands a text's distance from the texts above and below it: its icon asks
    /// nothing there.
    @Test func aLabelStandsATextsDistanceFromTexts() throws {
        let r = runtime(VStack {
            Text("A")._probe("a")
            Text("B")._probe("b")
            Label("Site", systemImage: "globe")._probe("label")
            Text("C")._probe("c")
        })
        let a = try #require(r.probeFrames["a"]), b = try #require(r.probeFrames["b"])
        let label = try #require(r.probeFrames["label"]), c = try #require(r.probeFrames["c"])
        let texts = b.minY - a.maxY
        #expect(texts < 8)
        #expect(label.minY - b.maxY == texts)
        #expect(c.minY - label.maxY == texts)
    }
}
#endif
