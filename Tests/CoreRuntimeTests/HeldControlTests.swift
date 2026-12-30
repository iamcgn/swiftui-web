// What macOS's buttons, links, toggles and other controls draw while the pointer holds them down (macOS 27.0.1,
// Docs/elements/Button.md "Held"). The pixel limit can't see most of these, so the emitted colours
// are tested.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebGraphics

#if !os(WASI)
@Suite @MainActor struct HeldControlTests {
    /// The colours drawn at rest and held, in drawing order, as red, green and blue in 0 … 255
    /// and the alpha in 255ths.
    private func looks<V: View>(_ view: V, dark: Bool = false) -> (rest: [[Int]], held: [[Int]], after: [[Int]]) {
        let renderer = HeadlessRenderer(size: CGSize(width: 120, height: 60), textEngine: RecordedTextEngine(entries: [:]))
        renderer.mount(view.environment(\.colorScheme, dark ? .dark : .light))
        func colours() -> [[Int]] {
            renderer.renderFrame().commands.compactMap { command -> [Int]? in
                let color: RGBA
                switch command {
                case .fillRect(_, let c), .fillRRect(_, _, let c), .fillPath(_, let c, _): color = c
                default: return nil
                }
                return [color.red, color.green, color.blue, color.alpha].map { Int(($0 * 255).rounded()) }
            }
        }
        let rest = colours()
        renderer.runtime.pointerDown(at: CGPoint(x: 60, y: 30))
        let held = colours()
        renderer.runtime.pointerUp(at: CGPoint(x: 60, y: 30))
        return (rest, held, colours())
    }

    /// A label that takes the button's colour.
    private var bar: some View { Rectangle().frame(width: 40, height: 10) }

    @Test func aBezelDarkensInLightAndLightensInDark() {
        for (dark, ink) in [(false, 0), (true, 255)] {
            let label = Color(red: 1, green: 0, blue: 1).frame(width: 40, height: 10)
            let bordered = looks(Button {} label: { label }, dark: dark)
            #expect(bordered.held == [[ink, ink, ink, 43], [255, 0, 255, 255]])
            #expect(bordered.after == bordered.rest)
            let prominent = looks(Button {} label: { label }.buttonStyle(.borderedProminent), dark: dark)
            #expect(prominent.held == [prominent.rest[0], [ink, ink, ink, 26], [255, 0, 255, 255]])
            let tinted = looks(Button {} label: { label }.buttonStyle(.bordered).tint(Color(red: 0, green: 1, blue: 0)), dark: dark)
            #expect(tinted.rest[0] == [0, 255, 0, 13] && tinted.held[0] == [0, 255, 0, 38])
        }
    }

    @Test func aLabelAloneChangesItsColour() {
        for (dark, ink) in [(false, 0), (true, 255)] {
            let borderless = looks(Button {} label: { bar }.buttonStyle(.borderless), dark: dark)
            #expect(borderless.rest == [[ink, ink, ink, dark ? 140 : 128]] && borderless.held == [[ink, ink, ink, 217]])
            #expect(looks(Button {} label: { bar }.buttonStyle(.accessoryBar), dark: dark).held.first == [ink, ink, ink, 43])
        }
        #expect(looks(Button {} label: { bar }.buttonStyle(.link)).held == [[0, 76, 181, 255]])
        #expect(looks(Button {} label: { bar }.buttonStyle(.link), dark: true).held == [[111, 202, 255, 255]])
        #expect(looks(Link(destination: URL(string: "https://example.com")!) { bar }).held == [[0, 76, 181, 255]])
        // A red tint, (255, 56, 60) and (255, 66, 69).
        #expect(looks(Button {} label: { bar }.buttonStyle(.borderless).tint(.red)).held == [[215, 32, 36, 255]])
        #expect(looks(Button {} label: { bar }.buttonStyle(.borderless).tint(.red), dark: true).held == [[255, 112, 115, 255]])
        // Colours of its own stay as they are.
        #expect(looks(Button {} label: { Color(red: 1, green: 0, blue: 1).frame(width: 40, height: 10) }.buttonStyle(.borderless)).held == [[255, 0, 255, 255]])
    }

    @Test func togglesChangeAsButtonsDo() {
        for (dark, ink) in [(false, 0), (true, 255)] {
            #expect(looks(Toggle("", isOn: .constant(false)).labelsHidden(), dark: dark).held.first == [ink, ink, ink, 48])
            let off = looks(Toggle(isOn: .constant(false)) { bar }.toggleStyle(.button), dark: dark)
            #expect(off.held.first == [ink, ink, ink, 43] && off.after == off.rest)
            let on = looks(Toggle(isOn: .constant(true)) { bar }.toggleStyle(.button), dark: dark)
            #expect(on.held.count == on.rest.count + 1 && on.held[1] == [ink, ink, ink, 26])
        }
        let green = Color(red: 0, green: 1, blue: 0)
        #expect(looks(Toggle(isOn: .constant(true)) { bar }.toggleStyle(.button).tint(green)).rest == [[0, 255, 0, 38], [0, 255, 0, 255]])
        #expect(looks(Toggle(isOn: .constant(false)) { bar }.toggleStyle(.button).tint(green)).rest == [[0, 255, 0, 13], [0, 255, 0, 255]])
    }

    /// The held half of a stepper and the bezel read 43/255 together, and the divider goes.
    @Test func aStepperDarkensTheHeldHalf() {
        for (dark, ink) in [(false, 0), (true, 255)] {
            let look = looks(Stepper("", value: .constant(1)).labelsHidden(), dark: dark)
            #expect(look.rest.count == 2 && look.rest[0] == [ink, ink, ink, 20])
            #expect(look.held == [[ink, ink, ink, 20], [ink, ink, ink, 25]])
            #expect(look.after == look.rest)
        }
    }

    @Test func aSliderDarkensItsFill() {
        let look = looks(Slider(value: .constant(0.5)).frame(width: 90))
        #expect(look.held.count == look.rest.count + 1 && look.held[2] == [0, 0, 0, 26])
        #expect(look.after == look.rest)
    }

    @Test func aHeldSegmentOrRadioButtonDarkens() {
        func picker(_ selection: Int) -> some View { Picker("", selection: .constant(selection)) { Color.red.frame(width: 20, height: 10).tag(0) }.labelsHidden() }
        for (dark, ink) in [(false, 0), (true, 255)] {
            // Another segment, then the selected one, which keeps its fill under the tenth.
            let other = looks(picker(1).pickerStyle(.segmented), dark: dark)
            #expect(other.held.count == other.rest.count + 1 && other.held[1] == [ink, ink, ink, 43] && other.after == other.rest)
            let selected = looks(picker(0).pickerStyle(.segmented), dark: dark)
            #expect(selected.held.count == selected.rest.count + 1 && selected.held[2] == [ink, ink, ink, 26])
            let radio = looks(picker(1).pickerStyle(.radioGroup), dark: dark)
            #expect(radio.rest[0] == [ink, ink, ink, 25] && radio.held[0] == [ink, ink, ink, 48] && radio.after == radio.rest)
            let on = looks(picker(0).pickerStyle(.radioGroup), dark: dark)
            #expect(on.held.count == on.rest.count + 1 && on.held[1] == [ink, ink, ink, 26])
        }
    }

    @Test func aDisabledControlStaysAsItIs() {
        for style in [AnyView(Button {} label: { bar }), AnyView(Button {} label: { bar }.buttonStyle(.accessoryBar)), AnyView(Toggle("", isOn: .constant(true)).labelsHidden())] {
            let look = looks(style.disabled(true))
            #expect(look.held == look.rest)
        }
    }
}
#endif
