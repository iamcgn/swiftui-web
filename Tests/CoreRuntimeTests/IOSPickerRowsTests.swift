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

    /// The pushed page: the label's first text as its title, the options' own sections; the
    /// selected option again stays, another goes back.
    @Test func theLinkPickersPageGoesBackAfterAChoice() throws {
        let model = Model()
        let runtime = mount(NavigationStack {
            Form {
                Picker(selection: Binding(get: { model.flavour }, set: { model.flavour = $0 })) {
                    Section("Sweet") { Text("Vanilla")._probe("vanilla").tag("Vanilla") }
                    Section("Fresh") { Text("Mint").tag("Mint")._probe("mint") }
                } label: {
                    HStack { Color.red.frame(width: 20, height: 10); VStack { Text("Flavour"); Text("Pick one") } }._probe("label")
                }
                .pickerStyle(.navigationLink)
                .labelsHidden()
            }
            .navigationTitle("Root")
        })
        func press(_ point: CGPoint) {
            runtime.pointerDown(at: point); runtime.pointerUp(at: point)
            for _ in 0..<90 { _ = runtime.advanceAnimations(elapsed: 1.0 / 60); runtime.layout(in: CGSize(width: 320, height: 620)) }
        }
        let row = try #require(runtime.probeFrames["label"], "the label shows even when labels are hidden")
        press(CGPoint(x: 160, y: row.midY))
        #expect(runtime.navigationTitle == "Flavour")
        let texts = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(texts.contains { $0.contains("\"Sweet\"") } && texts.contains { $0.contains("\"Fresh\"") }, "\(texts)")
        press(CGPoint(x: 160, y: try #require(runtime.probeFrames["mint"]).midY))
        #expect(runtime.navigationTitle == "Flavour" && model.flavour == "Mint")
        press(CGPoint(x: 160, y: try #require(runtime.probeFrames["vanilla"]).midY))
        #expect(model.flavour == "Vanilla")
        #expect(runtime.probeFrames["mint"] == nil, "the page is gone")
        let after = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(after.contains { $0.contains("\"Root\"") } && !after.contains { $0.contains("\"Sweet\"") }, "\(after)")
    }

    /// Apple's cells on the page, from the bar's lower edge (74 there; ours is 64 high in a
    /// window without a status bar): the first at 35, or at 44.5 and 218.5 under section
    /// headers, 56 high.
    @Test func theLinkPickersPageHasApplesRows() throws {
        func rows<Options: View>(@ViewBuilder _ options: () -> Options) throws -> [String: CGRect] {
            let runtime = mount(NavigationStack {
                Form { Picker("Size", selection: .constant(1)) { options() }.pickerStyle(.navigationLink)._probe("row") }
            })
            let size = CGSize(width: 375, height: 647)
            runtime.layout(in: size)
            let row = try #require(runtime.probeFrames["row"])
            runtime.pointerDown(at: CGPoint(x: 160, y: row.midY)); runtime.pointerUp(at: CGPoint(x: 160, y: row.midY))
            for _ in 0..<90 { _ = runtime.advanceAnimations(elapsed: 1.0 / 60); runtime.layout(in: size) }
            return runtime.probeFrames
        }
        let bar: CGFloat = 64
        let plain = try rows { Text("Small")._probe("small").tag(0); Text("Large").tag(1); Text("Extra")._probe("extra").tag(2) }
        #expect(plain["small"]?.midY == bar + 35 + 28)
        #expect(plain["extra"]?.midY == bar + 35 + 112 + 28)
        let sections = try rows {
            Section("First") { Text("Small")._probe("small").tag(0); Text("Large").tag(1) }
            Section("Second") { Text("Extra")._probe("extra").tag(2) }
        }
        #expect(sections["small"]?.midY == bar + 44.5 + 28)
        #expect(sections["extra"]?.midY == bar + 218.5 + 28)
    }
}
#endif
