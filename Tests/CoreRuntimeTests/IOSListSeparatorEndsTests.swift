// Where an iOS list row's separator starts and ends (ios/list/separator-leading and its plain
// twin, iOS 27.2): at the row's first text, or at its `listRowSeparatorLeading` and
// `listRowSeparatorTrailing` guides; a plain list's lines stop 16 short of the edge. A label
// row is its title's height, the icon centred on the title and free to overflow it
// (ios/label/list).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSListSeparatorEndsTests {
    private func mounted<V: View>(_ view: V, iOS: Bool = true, rightToLeft: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if rightToLeft { environment.layoutDirection = .rightToLeft }
        environment.displayScale = 2
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 640))
        runtime.layout(in: CGSize(width: 320, height: 640))
        return runtime
    }

    /// The separators' horizontal extents, top to bottom.
    private func lines(_ runtime: Runtime) -> [ClosedRange<CGFloat>] {
        var result: [(y: CGFloat, x: ClosedRange<CGFloat>)] = []
        for description in runtime.render(scale: 2).commands.map(\.description) where description.hasPrefix("fillRect(") {
            let numbers = description.dropFirst("fillRect(".count).split(separator: ")")[0].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard numbers.count == 4, numbers[3] <= 1, numbers[2] > 100 else { continue }
            result.append((CGFloat(numbers[1]), CGFloat(numbers[0])...CGFloat(numbers[0] + numbers[2])))
        }
        return result.sorted { $0.y < $1.y }.map(\.x)
    }

    private var rows: some View {
        List {
            Text("Apple")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple")._probe("afterSwatch") }
            Label { Text("Apple")._probe("title") } icon: { Color.blue.frame(width: 20, height: 40)._probe("icon") }._probe("label")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple") }.alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }
            HStack { Text("Apple"); Spacer() }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] - 40 }
            VStack(alignment: .leading) { Color.red.frame(width: 60, height: 8); Text("Apple").padding(.leading, 30) }
            Color.green.frame(height: 20)
            Text("Apple")
        }
    }

    @Test func groupedSeparatorsStartAtTheFirstTextOrTheGuide() throws {
        let r = mounted(rows)
        let swatchText = try #require(r.probeFrames["afterSwatch"]), title = try #require(r.probeFrames["title"])
        let found = lines(r)
        try #require(found.count == 8, "\(found)")
        #expect(found.map(\.lowerBound) == [36, swatchText.minX, title.minX, 36, 76, 36, 66, 36])
        #expect(found.map(\.upperBound) == [284, 284, 284, 284, 284, 244, 284, 284])
        #expect(title.minX == 76)
    }

    /// In a right-to-left list the guides and the first text measure from the right, the
    /// leading edge, and every line is the left-to-right one mirrored in the 320 pt list
    /// (#1329: the guide's 40 gave 76 … 284 in both directions).
    @Test func rightToLeftSeparatorsAreMirrored() throws {
        for list in [AnyView(rows), AnyView(rows.listStyle(.plain))] {
            let ltr = lines(mounted(list))
            let rtl = lines(mounted(list, rightToLeft: true))
            try #require(rtl.count == ltr.count, "\(rtl) vs \(ltr)")
            #expect(rtl == ltr.map { (320 - $0.upperBound)...(320 - $0.lowerBound) }, "\(rtl) vs \(ltr)")
        }
        // The guide's row on its own: 36 … 244, not 76 … 284.
        let guided = lines(mounted(List {
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }
            Text("Pear")
        }, rightToLeft: true))
        #expect(guided.first == 36...244, "\(guided)")
    }

    @Test func plainSeparatorsStopSixteenShortOfTheEdge() throws {
        // A plain list also draws the line under its last row.
        let found = lines(mounted(rows.listStyle(.plain)))
        try #require(found.count == 9, "\(found)")
        #expect(found.map(\.lowerBound)[3...] == [16, 56, 16, 46, 16, 16])
        #expect(found.map(\.upperBound) == [304, 304, 304, 304, 304, 264, 304, 304, 304])
    }

    /// A 40 pt icon leaves the label as tall as its title and sits centred on it.
    @Test func aLabelRowIsItsTitlesHeight() throws {
        let r = mounted(rows)
        let label = try #require(r.probeFrames["label"]), title = try #require(r.probeFrames["title"]), icon = try #require(r.probeFrames["icon"])
        #expect(label.height == title.height)
        #expect(icon.height == 40)
        #expect(abs(icon.midY - title.midY) < 1e-9)
        #expect(label.minX == 36)
        #expect(icon.midX == 48)    // centred in the 24 pt slot
    }

    /// macOS 27.0.1 draws the same ends (list/separator-leading: 54 after the swatch, 56 for the
    /// guide at 40, 16 … 304 otherwise).
    @Test func macOSStartsAtTheFirstTextToo() throws {
        let r = mounted(List {
            HStack { Color.red.frame(width: 30, height: 12); Text("Apple")._probe("text") }
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }
            HStack { Text("Apple"); Spacer() }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] - 40 }
            Text("Apple")
        }, iOS: false)
        let found = lines(r), text = try #require(r.probeFrames["text"])
        try #require(found.count == 3, "\(found)")
        #expect(found.map(\.lowerBound) == [text.minX, 56, 16])
        #expect(found.map(\.upperBound) == [304, 304, 264])
        #expect(text.minX == 54)
    }

    /// iOS 27.2 (ios/picker/basic): a segmented picker's titles are regular, the selected one medium.
    @Test func segmentTitlesAreRegularAndTheSelectedOneMedium() {
        let r = mounted(Picker("Size", selection: .constant(2)) { Text("Small").tag(1); Text("Medium").tag(2) }.pickerStyle(.segmented))
        let texts = r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText(") }
        #expect(texts.contains { $0.hasPrefix("drawText(\"Small\" system 13 w400 ") }, "\(texts)")
        #expect(texts.contains { $0.hasPrefix("drawText(\"Medium\" system 13 w500 ") }, "\(texts)")
    }

    /// iOS 27.2 (ios/form/basic `picker`): a menu picker's value in a list row ends 16 before the
    /// row's trailing edge, leaving room for the chevrons.
    @Test func aRowsPickerValueEndsSixteenBeforeTheTrailingEdge() throws {
        let r = mounted(List {
            Text("Vanilla")._probe("plain")
            Picker("Flavour", selection: .constant(1)) { Text("Vanilla").tag(1); Text("Mint").tag(2) }
        })
        let plain = try #require(r.probeFrames["plain"])
        let values = r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText(\"Vanilla\"") }
        try #require(values.count == 2, "\(values)")
        let x = try #require(values[1].components(separatedBy: " at ").last?.split(separator: ",").first.flatMap { Double($0) })
        #expect(abs(CGFloat(x) + plain.width - (284 - 16)) < 0.01, "\(values[1]) \(plain)")
    }
}
#endif
