// iOS inline and navigation link pickers as rows of a form (ios/picker/form, ios/picker/link;
// iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSPickerRowsTests {
    @Observable final class Model { var flavour = "Mint" }

    private func mount<V: View>(_ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 620))
        return runtime
    }

    /// Outside a section an inline picker is a section of its own: the label is the header,
    /// 56 pt option rows follow, and pressing a row selects it.
    @Test func anInlinePickerIsASectionOfOptionRows() throws {
        let model = Model()
        let runtime = mount(Form {
            Picker("Flavour", selection: Binding(get: { model.flavour }, set: { model.flavour = $0 })) {
                Text("Vanilla")._probe("vanilla").tag("Vanilla")
                Text("Mint")._probe("mint").tag("Mint")
                Text("Cocoa")._probe("cocoa").tag("Cocoa")
            }
            .pickerStyle(.inline)
        })
        let frames = runtime.probeFrames
        let vanilla = try #require(frames["vanilla"]), mint = try #require(frames["mint"]), cocoa = try #require(frames["cocoa"])
        #expect(vanilla.minX == 36 && mint.minX == 36)
        #expect(mint.midY - vanilla.midY == 56 && cocoa.midY - mint.midY == 56)
        let texts = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(texts.contains { $0.contains("\"Flavour\"") }, "the label is the header: \(texts)")
        runtime.pointerDown(at: CGPoint(x: 160, y: cocoa.midY))
        runtime.pointerUp(at: CGPoint(x: 160, y: cocoa.midY))
        #expect(model.flavour == "Cocoa")
    }

    /// In a section the label is a row above the options.
    @Test func inASectionTheLabelIsARow() throws {
        let runtime = mount(Form {
            Section {
                Text("Above")._probe("above")
                Picker("Size", selection: .constant(2)) {
                    Text("Small")._probe("small").tag(1)
                    Text("Large")._probe("large").tag(2)
                }
                .pickerStyle(.inline)
            }
        })
        let frames = runtime.probeFrames
        let above = try #require(frames["above"]), small = try #require(frames["small"]), large = try #require(frames["large"])
        #expect(small.midY - above.midY == 112, "the label's row lies between")
        #expect(large.midY - small.midY == 56)
    }

    /// A navigation link picker's value ends 22 pt before the row's content edge, leaving the
    /// chevron its room, and shows the selected option or the current value label.
    @Test func aLinkPickerShowsItsValueBeforeTheChevron() throws {
        let runtime = mount(NavigationStack {
            Form {
                Picker("Linked", selection: .constant(2)) {
                    Text("One")._probe("one").tag(1)
                    Text("Two")._probe("two").tag(2)
                }
                .pickerStyle(.navigationLink)
                Picker(selection: .constant("Mint")) {
                    Text("Mint").tag("Mint")
                } label: {
                    Text("Flavour")._probe("label")
                } currentValueLabel: {
                    Text("Cocoa")._probe("value")
                }
                .pickerStyle(.navigationLink)
            }
        })
        let frames = runtime.probeFrames
        #expect(frames["one"] == nil)
        #expect(try #require(frames["two"]).maxX == 284 - 22)
        #expect(try #require(frames["value"]).maxX == 284 - 22)
        #expect(try #require(frames["label"]).minX == 36)
    }
}
#endif
