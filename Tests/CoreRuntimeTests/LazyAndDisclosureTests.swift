// Lazy stacks and grids (track resolution, flow, cross-axis filling) and DisclosureGroup
// (toggling by press, own state, chevron, styles). Layout against goldens is in GoldenFrameTests.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct LazyLayoutTests {
    private func runtime<V: View>(_ view: V, size: CGSize = CGSize(width: 300, height: 200)) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    @Test func gridTracks() {
        let layout = _LazyGridLayout(axis: .vertical, tracks: [GridItem(.fixed(60)), GridItem(.flexible()), GridItem(.flexible(minimum: 20, maximum: 80))],
                                     alignment: .center, spacing: nil)
        // Fixed first, the rest shared in order, each clamped: a later track's cap leaves room unused.
        #expect(layout.resolvedTracks(in: 280).map(\.size) == [60, 102, 80])
        #expect(layout.resolvedTracks(in: 280).map(\.spacingAfter) == [8, 8, 0])
        // Adaptive: as many tracks of the shared width as fit.
        let adaptive = _LazyGridLayout(axis: .vertical, tracks: [GridItem(.adaptive(minimum: 50), spacing: 10)], alignment: .center, spacing: nil)
        #expect(adaptive.resolvedTracks(in: 240).map(\.size) == [52.5, 52.5, 52.5, 52.5])
        #expect(adaptive.resolvedTracks(in: 240).map(\.spacingAfter) == [10, 10, 10, 0])
        // Without a proposal flexible tracks take their minimum.
        #expect(layout.resolvedTracks(in: nil).map(\.size) == [60, 10, 20])
        // An adaptive item given less than its minimum is one track of that (`lazy/grid-unbounded`).
        let narrow = _LazyGridLayout(axis: .vertical, tracks: [GridItem(.adaptive(minimum: 30))], alignment: .center, spacing: nil)
        #expect(narrow.resolvedTracks(in: 12).map(\.size) == [12])
    }

    /// Offered no width, a lazy grid is as wide as its first views ask for side by side, a
    /// section's header counted as one, or as its tracks if they need more
    /// (`lazy/grid-unbounded-sections`).
    @Test func aGridOfferedNoSizeGoesByItsFirstViews() {
        func frames<V: View>(_ view: V) -> [String: CGRect] {
            let runtime = Runtime()
            runtime.mount(view.frame(width: 300, height: 200, alignment: .topLeading))
            runtime.layout(in: CGSize(width: 300, height: 200))
            return runtime.probeFrames
        }
        let flexible = [GridItem(.flexible()), GridItem(.flexible())]
        // Cells of 40 and 12: 60 wide, two columns of 26.
        var f = frames(LazyVGrid(columns: flexible, spacing: 4) {
            Color.blue.frame(width: 40, height: 14)._probe("a")
            Color.green.frame(width: 12, height: 14)._probe("b")
            Color.blue.frame(width: 50, height: 14)
        }.fixedSize()._probe("grid"))
        #expect(f["grid"]?.width == 60)
        #expect(f["a"]?.minX == -7 && f["b"]?.minX == 41)
        // A 110 pt header and a 12 pt cell: 130 wide, with flexible columns and with fixed ones.
        f = frames(LazyVGrid(columns: flexible, spacing: 4) {
            Section {
                Color.blue.frame(width: 12, height: 14)._probe("a")
                Color.blue.frame(width: 12, height: 14)._probe("b")
            } header: { Color.orange.frame(width: 110, height: 10)._probe("header") }
        }.fixedSize()._probe("grid"))
        #expect(f["grid"]?.width == 130 && f["header"]?.minX == 10)
        #expect(f["a"]?.minX == 24.5 && f["b"]?.minX == 93.5)
        f = frames(LazyVGrid(columns: [GridItem(.fixed(30)), GridItem(.fixed(30))], spacing: 4) {
            Section {
                Color.blue.frame(width: 12, height: 14)._probe("a")
                Color.blue.frame(width: 12, height: 14)._probe("b")
            } header: { Color.orange.frame(width: 110, height: 10)._probe("header") }
        }.fixedSize()._probe("grid"))
        #expect(f["grid"]?.width == 130 && f["a"]?.minX == 40 && f["b"]?.minX == 78)
        // Fixed columns without a header are their own total.
        f = frames(LazyVGrid(columns: [GridItem(.fixed(30)), GridItem(.fixed(30))], spacing: 4) {
            Color.blue.frame(width: 12, height: 14)
            Color.blue.frame(width: 12, height: 14)
        }.fixedSize()._probe("grid"))
        #expect(f["grid"]?.width == 68)
    }

    /// Tracks share the width one after another (measured on macOS 27, lazy/grid-tracks).
    @Test func gridTracksShareInOrder() {
        func sizes(_ items: [GridItem], in width: CGFloat) -> [CGFloat] {
            _LazyGridLayout(axis: .vertical, tracks: items, alignment: .center, spacing: nil).resolvedTracks(in: width).map(\.size)
        }
        // An earlier track's unused share goes to the later ones.
        #expect(sizes([GridItem(.flexible(maximum: 80)), GridItem(.flexible()), GridItem(.fixed(60))], in: 280) == [80, 124, 60])
        #expect(sizes([GridItem(.flexible()), GridItem(.flexible(maximum: 40))], in: 280) == [136, 40])
        #expect(sizes([GridItem(.flexible(maximum: 50)), GridItem(.flexible(maximum: 70)), GridItem(.flexible())], in: 280) == [50, 70, 144])
        #expect(sizes([GridItem(.flexible(minimum: 100, maximum: 110)), GridItem(.flexible(maximum: 30)), GridItem(.flexible())], in: 280) == [100, 30, 134])
        // A minimum above the share takes from the later tracks, down to their own minimum.
        #expect(sizes([GridItem(.flexible(minimum: 150)), GridItem(.flexible())], in: 200) == [150, 42])
        #expect(sizes([GridItem(.flexible()), GridItem(.flexible(minimum: 150))], in: 200) == [96, 150])
        #expect(sizes([GridItem(.flexible(minimum: 120)), GridItem(.flexible(minimum: 120)), GridItem(.flexible())], in: 200) == [120, 120, 10])
        // Adaptive items: capped slots, slots beside a flexible track, and after a fixed one.
        #expect(sizes([GridItem(.adaptive(minimum: 50, maximum: 60))], in: 280) == [60, 60, 60, 60])
        #expect(sizes([GridItem(.adaptive(minimum: 40)), GridItem(.flexible())], in: 280) == [40, 40, 40, 136])
        #expect(sizes([GridItem(.fixed(100)), GridItem(.adaptive(minimum: 40, maximum: 45), spacing: 2)], in: 280) == [100, 41.5, 41.5, 41.5, 41.5])
    }

    /// Minimums that do not fit make the grid wider than its proposal, and the tracks are
    /// shared again in that width (lazy/grid-tracks `minLast`).
    @Test func gridGrowsPastItsProposal() {
        let layout = _LazyGridLayout(axis: .vertical, tracks: [GridItem(.flexible()), GridItem(.flexible(minimum: 150))], alignment: .center, spacing: nil)
        #expect(layout.resolvedTracks(in: 200).map(\.size) == [96, 150])
        #expect(layout.resolvedTracks(in: 254).map(\.size) == [123, 150])
    }

    @Test func gridsFlowAndStacksFill() {
        // Cells flow row by row; the grid takes the frame's width and centres its tracks in it.
        let grid = runtime(LazyVGrid(columns: [GridItem(.fixed(40)), GridItem(.fixed(40))], spacing: 4) {
            ForEach(0..<3, id: \.self) { index in Color.red.frame(height: 10)._probe("c\(index)") }
        }.frame(width: 120)._probe("grid"))
        #expect(grid.probeFrames["grid"] == CGRect(x: 90, y: 88, width: 120, height: 24))
        #expect(grid.probeFrames["c0"] == CGRect(x: 106, y: 88, width: 40, height: 10))
        #expect(grid.probeFrames["c1"] == CGRect(x: 154, y: 88, width: 40, height: 10))
        #expect(grid.probeFrames["c2"] == CGRect(x: 106, y: 102, width: 40, height: 10))
        // A horizontal grid flows column by column.
        let rows = runtime(LazyHGrid(rows: [GridItem(.fixed(30)), GridItem(.fixed(30))], spacing: 6) {
            ForEach(0..<3, id: \.self) { index in Color.green.frame(width: 40)._probe("h\(index)") }
        }.frame(height: 70)._probe("hgrid"))
        #expect(rows.probeFrames["hgrid"]?.size == CGSize(width: 86, height: 70))
        #expect(rows.probeFrames["h1"]?.origin.y == (rows.probeFrames["h0"]?.origin.y ?? 0) + 38)
        #expect(rows.probeFrames["h2"]?.origin.x == (rows.probeFrames["h0"]?.origin.x ?? 0) + 46)
        // Lazy stacks fill their cross axis.
        let stacks = runtime(HStack(spacing: 0) {
            LazyVStack(alignment: .leading) { Color.red.frame(width: 20, height: 20)._probe("red") }._probe("v")
            LazyHStack(alignment: .bottom) { Color.blue.frame(width: 20, height: 20)._probe("blue") }._probe("h")
        })
        #expect(stacks.probeFrames["v"]?.size == CGSize(width: 280, height: 20))
        #expect(stacks.probeFrames["h"]?.size == CGSize(width: 20, height: 200))
        #expect(stacks.probeFrames["blue"]?.maxY == 200)
    }
}

@Suite @MainActor struct DisclosureGroupTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [
            RecordedTextEngine.key(font: Self.system13, width: nil, string: "Details"): .init(width: 44, height: 16, firstBaseline: 13, lastBaseline: 13),
            RecordedTextEngine.key(font: Self.system13, width: nil, string: "Inside"): .init(width: 36.5, height: 16, firstBaseline: 13, lastBaseline: 13),
        ])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    @Observable final class ExpandModel: @unchecked Sendable { var expanded = false }

    @Test func rowsAndToggling() {
        let box = ExpandModel()
        let r = runtime(DisclosureGroup("Details", isExpanded: Binding(get: { box.expanded }, set: { box.expanded = $0 })) {
            Text("Inside")._probe("inside")
        }._probe("group"))
        // Collapsed: a 24 pt full-width row, the label 11.5 in; the chevron is a grey stroke.
        #expect(r.probeFrames["group"] == CGRect(x: 0, y: 38, width: 200, height: 24))
        #expect(r.probeFrames["inside"] == nil)
        let commands = r.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("strokePath(3 elements) w=1.5 cap=round join=round #000000@\(64.0 / 255)") })
        #expect(commands.contains { $0.hasPrefix("drawText(\"Details\" system 13 w400 at 11.5,") })
        // A press on the row expands; the content is centred under it.
        r.pointerDown(at: CGPoint(x: 30, y: 50)); r.pointerUp(at: CGPoint(x: 30, y: 50))
        #expect(box.expanded)
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(r.probeFrames["group"]?.height == 40)
        #expect(r.probeFrames["inside"] == CGRect(x: (200 - 36.5) / 2, y: 30 + 24, width: 36.5, height: 16))
        // Without a binding the group keeps its own state.
        let own = runtime(DisclosureGroup("Details") { Text("Inside")._probe("inside") }._probe("group"))
        #expect(own.probeFrames["inside"] == nil)
        own.pointerDown(at: CGPoint(x: 30, y: 50)); own.pointerUp(at: CGPoint(x: 30, y: 50))
        own.layout(in: CGSize(width: 200, height: 100))
        #expect(own.probeFrames["inside"] != nil)
    }

    struct BareStyle: DisclosureGroupStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack { configuration.label; if configuration.isExpanded { configuration.content } }
        }
    }

    @Test func customStyle() {
        let r = runtime(DisclosureGroup("Details", isExpanded: .constant(true)) { Text("Inside") }.disclosureGroupStyle(BareStyle())._probe("group"))
        #expect(r.probeFrames["group"]?.size == CGSize(width: 44 + 8 + 36.5, height: 16))
    }
}

#endif
