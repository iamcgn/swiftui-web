// The iOS profile's dark appearance (Docs/elements/iOS.md): black windows, text fields and
// plain lists, (28, 28, 30) grouped cards on a black ground, and the dark looks of the switch,
// the segmented picker and placeholders. Frames against goldens are in GoldenFrameTests (ios/dark/*).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSDarkModeTests {
    private static let body = ResolvedFont(family: "system", size: 17, weight: .regular, italic: false, textStyle: .body, profile: "iOS")

    private func runtime<V: View>(_ view: V, scheme: ColorScheme = .dark, size: CGSize = CGSize(width: 320, height: 300)) -> Runtime {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [
            RecordedTextEngine.key(font: Self.body, width: nil, string: "Hi"): .init(width: 16, height: 24.5, firstBaseline: 18, lastBaseline: 18),
        ])
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func commands<V: View>(_ view: V, scheme: ColorScheme = .dark) -> [String] {
        runtime(view, scheme: scheme).render(scale: 2).commands.map(\.description)
    }

    @Test func thePaletteIsMacOSsAndTheBackgroundsAreIOSs() {
        var light = EnvironmentValues(); light.platformProfile = .iOS
        var dark = light; dark.colorScheme = .dark
        #expect(Color.blue.resolve(in: light) == RGBA(r: 0, g: 136, b: 255))
        #expect(Color.blue.resolve(in: dark) == RGBA(r: 0, g: 145, b: 255))
        #expect(light._windowBackground == .white && dark._windowBackground == .black)
        #expect(dark._controlBackground == .black)
        #expect(light._groupedCard == .white && dark._groupedCard == RGBA(r: 28, g: 28, b: 30))
        #expect(PlatformProfile.iOS.resolve(.groupedBackground, scheme: .light) == RGBA(r: 242, g: 242, b: 247))
        #expect(PlatformProfile.iOS.resolve(.primary, scheme: .light) == .black)
        #expect(PlatformProfile.iOS.resolve(.secondary, scheme: .dark) == RGBA(r: 235, g: 235, b: 245, a: 0.6))
        #expect(PlatformProfile.iOS.resolve(.groupedBackground, scheme: .dark) == .black)
        // macOS keeps its own greys.
        #expect(EnvironmentValues().platformProfile.resolve(.windowBackground, scheme: .dark) == RGBA(r: 30, g: 30, b: 30))
    }

    @Test func groupedListsPaintBlackGroundsAndDarkCards() {
        let list = commands(List { Text("Hi") })
        #expect(list.contains { $0.hasPrefix("fillRect(0, 0, 320, 300) #000000") })
        #expect(list.contains { $0.hasPrefix("fillPath") && $0.hasSuffix("#1C1C1E") })
        let plain = commands(List { Text("Hi") }.listStyle(.plain))
        // A plain list paints black behind its rows only (ios/dark/list-plain).
        #expect(plain.contains { $0.hasPrefix("fillRect(0, 0, 320, 56) #000000") })
    }

    // ios/list/section-separators (light): a plain list draws a line under each section's last
    // row; `listSectionSeparator(.hidden)` hides it and `listSectionSeparatorTint` colours it.
    @Test func plainListsDrawTheSectionsBottomLine() {
        let lines = commands(List {
            Section { Text("Hi") }
            Section { Text("Hi") }.listSectionSeparator(.hidden)
            Section { Text("Hi") }.listSectionSeparatorTint(Color(red: 1, green: 0, blue: 0))
            Section { Text("Hi") }.listSectionSeparatorTint(Color(red: 0, green: 0, blue: 1), edges: .top)
        }.listStyle(.plain), scheme: .light).filter { $0.hasPrefix("fillRect(16, ") }
        #expect(lines.count == 3)
        #expect(lines.filter { $0.hasSuffix("#FF0000") }.count == 1)
        #expect(!lines.contains { $0.hasSuffix("#0000FF") })
    }

    // ios/list/section-separator-rows, -visible: the section's bottom line against its last
    // row's own settings, and the top line that is drawn only when asked for.
    @Test func sectionLinesAgainstTheirRows() {
        let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)
        func lines<V: View>(_ list: V) -> [String] {
            commands(list.listStyle(.plain), scheme: .light).filter { $0.hasPrefix("fillRect(16, ") }
        }
        // The section's tint wins over the row's, and shows the line over a row hiding its own.
        #expect(lines(List { Section { Text("Hi").listRowSeparatorTint(red) }.listSectionSeparatorTint(blue) }).map { String($0.suffix(7)) } == ["#0000FF"])
        #expect(lines(List { Section { Text("Hi").listRowSeparator(.hidden) }.listSectionSeparatorTint(blue) }).map { String($0.suffix(7)) } == ["#0000FF"])
        // Without one the line follows the row.
        #expect(lines(List { Section { Text("Hi").listRowSeparatorTint(red) } }).map { String($0.suffix(7)) } == ["#FF0000"])
        #expect(lines(List { Section { Text("Hi").listRowSeparator(.hidden) } }).isEmpty)
        // `.visible` on the section draws both of its lines in the separator grey, whatever
        // the row says; on the bottom edge alone, only that one.
        let grey = "#000000@\(23.0 / 255)"
        let both = lines(List { Section { Text("Hi").listRowSeparator(.hidden).listRowSeparatorTint(red) }.listSectionSeparator(.visible) })
        #expect(both.count == 2 && both.allSatisfy { $0.hasSuffix(grey) }, "\(both)")
        #expect(lines(List { Section { Text("Hi") }.listSectionSeparator(.visible, edges: .bottom) }).count == 1)
        // `.visible` on the first row draws the line above it too; a second row gets none.
        #expect(lines(List { Section { Text("Hi").listRowSeparator(.visible) } }).count == 2)
        #expect(lines(List { Section { Text("Hi"); Text("Hi").listRowSeparator(.visible) } }).count == 2)
        // The greys: 232 over white, and (84, 84, 88) at a half in dark.
        #expect(lines(List { Section { Text("Hi") } }) .allSatisfy { $0.hasSuffix(grey) })
        let dark = commands(List { Section { Text("Hi") } }.listStyle(.plain)).filter { $0.hasPrefix("fillRect(16, ") }
        #expect(dark.count == 1 && dark.allSatisfy { $0.hasSuffix("#545458@0.5") }, "\(dark)")
    }

    // ios/list/section-separator-top-tint, -tint-edges, section-visible-grouped,
    // section-tint-edges-grouped: a section's two lines share one colour, the bottom edge's
    // tint; a section tint on the top edge takes away the line a row asked for; cards draw the
    // section's lines when it says `.visible`.
    @Test func aSectionsLinesShareTheBottomEdgesTint() {
        let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)
        let grey = "#000000@\(23.0 / 255)"
        func tints<V: View>(_ list: V, plain: Bool = true) -> [String] {
            let all = plain ? commands(list.listStyle(.plain), scheme: .light) : commands(list, scheme: .light)
            return all.filter { $0.hasPrefix("fillRect(16, ") || $0.hasPrefix("fillRect(36, ") }.map { $0.hasSuffix(grey) ? "grey" : String($0.suffix(7)) }
        }
        // A tint on the top edge alone colours neither line; on the bottom edge alone, both.
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparator(.visible).listSectionSeparatorTint(red, edges: .top) }) == ["grey", "grey"])
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparator(.visible).listSectionSeparatorTint(red, edges: .bottom) }) == ["#FF0000", "#FF0000"])
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible).listRowSeparatorTint(blue, edges: .top) } }) == ["grey", "grey"])
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible).listRowSeparatorTint(blue, edges: .bottom) } }) == ["#0000FF", "#0000FF"])
        // The row asks for the top line; the section's bottom tint colours both.
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible) }.listSectionSeparatorTint(red, edges: .bottom) }) == ["#FF0000", "#FF0000"])
        // A section tint on the top edge takes the row's top line away.
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible) }.listSectionSeparatorTint(red, edges: .top) }) == ["grey"])
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible).listRowSeparatorTint(blue) }.listSectionSeparatorTint(red) }) == ["#FF0000"])
        // Cards: no section lines by default or with a tint alone; `.visible` on the section
        // draws both, in the bottom edge's tint.
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparatorTint(red) }, plain: false).isEmpty)
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparator(.visible) }, plain: false) == ["grey", "grey"])
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparator(.visible).listSectionSeparatorTint(red, edges: .top) }, plain: false) == ["grey", "grey"])
        #expect(tints(List { Section { Text("Hi") }.listSectionSeparator(.visible).listSectionSeparatorTint(red, edges: .bottom) }, plain: false) == ["#FF0000", "#FF0000"])
        #expect(tints(List { Section { Text("Hi").listRowSeparator(.visible).listRowSeparatorTint(blue, edges: .top) } }, plain: false) == ["grey", "grey"])
    }

    @Test func controlsTakeTheirDarkLooks() {
        // The switch's off track is (235, 235, 245) at 76/255 (iOS 27.2) and its on track the dark green
        // (48, 209, 88), as ios/dark/controls draws them.
        #expect(commands(Toggle("Hi", isOn: .constant(false))).contains { $0.hasPrefix("fillRRect") && $0.contains("#EBEBF5@0.298") })
        #expect(commands(Toggle("Hi", isOn: .constant(true))).contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#30D158") })
        // The selected segment is (235, 235, 245) at 30 % over the fill, not white.
        let segmented = commands(Picker("Hi", selection: .constant(1)) { Text("Hi").tag(1); Text("Hi").tag(2) }.pickerStyle(.segmented))
        #expect(segmented.contains { $0.hasPrefix("fillRRect") && $0.contains("#EBEBF5@0.3") })
        // A placeholder is the iOS placeholder text; the field's fill is black.
        let field = commands(TextField("Hi", text: .constant("")).textFieldStyle(.roundedBorder))
        #expect(field.contains { $0.hasPrefix("drawText(\"Hi\"") && $0.contains("#EBEBF5@0.3") })
        #expect(field.contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#000000") })
    }

    /// iOS 27.2: 25 with only the placeholder (26 on iOS 26.0), 26 with text.
    @Test func aPlainFieldIs25TallEmptyAnd26WithText() {
        #expect(runtime(TextField("Hi", text: .constant(""))._probe("f")).probeFrames["f"]?.height == 25)
        #expect(runtime(TextField("Hi", text: .constant("Hi"))._probe("f")).probeFrames["f"]?.height == 26)
    }
}
#endif
