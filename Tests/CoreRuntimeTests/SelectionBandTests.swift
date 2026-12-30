// The selected rows of a macOS list or table: grey in an inactive window, blue with white label
// colours while it has the focus (macOS 27.0.1, light and dark; Docs/elements/Table.md).
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)

/// The rounded bands a list or table paints behind its rows.
@MainActor func _bands(_ runtime: Runtime) -> [(rect: CGRect, color: RGBA)] {
    runtime.render(scale: 2).commands.compactMap {
        if case .fillPath(let path, let color, _) = $0, path.boundingRect.height >= 24, path.boundingRect.width > 100 { return (path.boundingRect, color) }
        return nil
    }
}

@MainActor @Suite struct SelectionBandTests {
    struct Item: Identifiable { let id: Int, name: String }
    static let items = [Item(id: 1, name: "Apple"), Item(id: 2, name: "Banana"), Item(id: 3, name: "Cherry")]

    private func runtime(_ view: some View, dark: Bool = false) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view.environment(\.colorScheme, dark ? .dark : .light))
        runtime.layout(in: CGSize(width: 360, height: 220))
        return runtime
    }
    private func focus(_ runtime: Runtime) {
        runtime.focus(semanticsIdentifier: runtime.semanticsTree().first { $0.role == .list }!.identifier)
        runtime.layout(in: CGSize(width: 360, height: 220))
    }
    private func texts(_ runtime: Runtime) -> [String: RGBA] {
        runtime.render(scale: 2).commands.reduce(into: [:]) { if case .drawText(let text, _, _, let color) = $1 { $0[text] = color } }
    }
    private func white(_ alpha: Double) -> RGBA { RGBA(red: 1, green: 1, blue: 1, alpha: alpha) }

    @Test(arguments: [false, true]) func aFocusedTableIsBlue(dark: Bool) {
        let r = runtime(Table(Self.items, selection: .constant(Set([2, 3]))) {
            TableColumn("Name", value: \.name)
            TableColumn("Second") { Text("second\($0.id)").foregroundStyle(.secondary) }
            TableColumn("Red") { Text("red\($0.id)").foregroundStyle(.red) }
        }, dark: dark)
        let resting = texts(r)
        #expect(_bands(r).last?.rect == CGRect(x: 10, y: 57, width: 340, height: 48), "two rows, one band")
        focus(r)
        let blue = dark ? RGBA(r: 0, g: 89, b: 209) : RGBA(r: 0, g: 100, b: 225)
        #expect(_bands(r).last?.rect == CGRect(x: 10, y: 57, width: 340, height: 48) && _bands(r).last?.color == blue)
        let focused = texts(r)
        #expect(focused["Banana"] == white(1) && focused["second2"] == white(0.7) && focused["red2"] == resting["red2"])
        #expect(focused["Apple"] == resting["Apple"] && focused["second1"] == resting["second1"], "the other rows keep their colours")
        #expect(focused.count == resting.count, "every cell is painted once more")
        r.hostIsFocused = false
        #expect(texts(r) == resting && _bands(r).last?.color != blue)
    }

    @Test func theLevelsAndTheAccentOnTheBand() {
        let r = runtime(List(selection: .constant(Set([1]))) {
            HStack {
                Text("tertiary").foregroundStyle(.tertiary)
                Text("quaternary").foregroundStyle(.quaternary)
                Text("quinary").foregroundStyle(.quinary)
                Text("accent").foregroundStyle(Color.accentColor)
                Text("black").foregroundStyle(.black)
                Button("button") {}.buttonStyle(.borderless)
            }.tag(1)
        })
        let resting = texts(r)
        focus(r)
        let focused = texts(r)
        #expect(focused["tertiary"] == white(0.35) && focused["quaternary"] == white(0.2) && focused["quinary"] == white(0.1))
        #expect(focused["accent"] == resting["accent"] && focused["black"] == resting["black"], "explicit colours stay")
        #expect(focused["button"] == white(1) && resting["button"] == RGBA(r: 0, g: 0, b: 0, a: 128.0 / 255))
    }

    @Test func rowsOfAListJoinWithTheLineBetweenThem() {
        func lines(_ r: Runtime) -> [(CGRect, RGBA)] {
            r.render(scale: 2).commands.compactMap { if case .fillRect(let rect, let color) = $0, rect.height == 1 { return (rect, color) } else { return nil } }
        }
        let list = { (selection: Set<Int>) in self.runtime(List(Self.items, selection: .constant(selection)) { Text($0.name) }) }
        let r = list([1, 2])
        #expect(_bands(r).allSatisfy { $0.rect == CGRect(x: 10, y: 10, width: 340, height: 48) } && _bands(r).count == 2, "each row's part of one band")
        #expect(lines(r).map(\.0.minY) == [33], "the line between them, none beside the band")
        focus(r)
        #expect(lines(r).last?.1 == white(92.0 / 255))
        #expect(lines(list([1, 3])).isEmpty)
        #expect(_bands(list([1, 3])).map(\.rect.minY) == [10, 58])
    }
}
#endif
