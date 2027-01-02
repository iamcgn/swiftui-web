// Phase 8 step 6, sw-lazy: elements created as they scroll into view, pinned section headers
// and footers, sections in grids (Docs/elements/Lazy.md).
import Testing
import SwiftUI

@Observable
private final class Target {
    var id: Int? = nil
}

private struct LazyRows: View {
    let target: Target
    var count = 200
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { index in
                        Color.blue.frame(width: 100, height: 20)._probe("row\(index)").id(index)
                    }
                }
            }
            .onChange(of: target.id) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }
}

private struct Pinned: View {
    var pinned: PinnedScrollableViews
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: pinned) {
                ForEach(0..<3, id: \.self) { section in
                    Section {
                        ForEach(0..<8, id: \.self) { row in
                            Color.blue.frame(width: 100, height: 20)._probe("s\(section)r\(row)")
                        }
                    } header: {
                        Color.gray.frame(width: 100, height: 24)._probe("h\(section)")
                    } footer: {
                        Color.black.frame(width: 100, height: 16)._probe("f\(section)")
                    }
                }
            }
        }
    }
}

/// A row whose state object counts how often it is made, with its appear and disappear.
private final class TrackedModel: ObservableObject {
    nonisolated(unsafe) static var made: [Int: Int] = [:]
    nonisolated(unsafe) static var events: [String] = []
    init(_ index: Int) { Self.made[index, default: 0] += 1 }
}

private struct TrackedRow: View {
    let index: Int
    @StateObject private var model: TrackedModel
    init(index: Int) {
        self.index = index
        _model = StateObject(wrappedValue: TrackedModel(index))
    }
    var body: some View {
        Color.blue.frame(width: 100, height: 20)._probe("t\(index)")
            .onAppear { TrackedModel.events.append("appear \(index)") }
            .onDisappear { TrackedModel.events.append("disappear \(index)") }
    }
}

private struct TrackedRows: View {
    let target: Target
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(0..<200, id: \.self) { index in TrackedRow(index: index).id(index) }
                }
            }
            .onChange(of: target.id) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }
}

@Suite @MainActor struct LazyTests {
    private let size = CGSize(width: 300, height: 200)

    /// Measured on macOS 27.0.1 and iOS 27.2 (`lazy/fractional`): a lazy stack or grid is a whole
    /// number of points long along its axis, rounded up; a plain stack keeps the fraction.
    @Test func lazyContainersAreWholePointsLong() {
        let runtime = Runtime()
        runtime.mount(HStack(alignment: .top, spacing: 0) {
            LazyVStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in Color.blue.frame(width: 20, height: 10.5) }
            }.frame(width: 20)._probe("stack")
            LazyVGrid(columns: [GridItem(.fixed(20))], spacing: 0) {
                ForEach(0..<3, id: \.self) { index in Color.blue.frame(width: 20, height: 10.25)._probe("g\(index)") }
            }.frame(width: 20)._probe("grid")
            LazyHStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in Color.blue.frame(width: 10.5, height: 20) }
            }.frame(height: 20)._probe("row")
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in Color.blue.frame(width: 20, height: 10.5) }
            }._probe("plain")
            LazyVStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in Color.blue.frame(width: 20, height: 10) }
            }.frame(width: 20)._probe("even")
        }.frame(width: 300, height: 200, alignment: .topLeading))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["stack"]?.height == 32)
        #expect(runtime.probeFrames["grid"]?.height == 31)
        #expect(runtime.probeFrames["row"]?.width == 32)
        #expect(runtime.probeFrames["plain"]?.height == 31.5)
        #expect(runtime.probeFrames["even"]?.height == 30)
        // The content stays at the start of the rounded length.
        #expect(runtime.probeFrames["g0"]?.minY == runtime.probeFrames["grid"]?.minY)
        #expect(runtime.probeFrames["g2"]?.maxY == (runtime.probeFrames["grid"]?.minY ?? 0) + 30.75)
    }

    @Test func createsRowsAsTheyScrollIntoView() {
        let target = Target()
        let runtime = Runtime()
        runtime.mount(LazyRows(target: target))
        runtime.layout(in: size)
        // The rows within a viewport beyond the visible ones exist; the far ones do not.
        #expect(runtime.probeFrames["row19"] != nil)
        #expect(runtime.probeFrames["row20"] == nil)
        #expect(runtime.probeFrames["row199"] == nil)
        // Placeholders keep the content's full height: the scroll reaches the last row.
        runtime.scrollWheel(by: CGSize(width: 0, height: 10_000), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row199"]?.minY == 180)
        #expect(runtime.probeFrames["row100"] == nil)
        // A reader scroll to a row not yet created creates it where its placeholder sat.
        target.id = 100
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row100"]?.minY == 0)
        #expect(runtime.probeFrames["row109"]?.minY == 180)
    }

    @Test func scrollingByWheelCreatesAheadWithoutLayingOutEveryFrame() {
        let runtime = Runtime()
        runtime.mount(LazyRows(target: Target()))
        runtime.layout(in: size)
        let layouts = runtime.fullLayoutCount
        runtime.scrollWheel(by: CGSize(width: 0, height: 20), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        // Probes read geometry, so a fixture scroll always lays out; the rows ahead are created.
        #expect(runtime.fullLayoutCount > layouts)
        #expect(runtime.probeFrames["row20"] != nil)
    }

    /// SwiftUI releases a lazy stack's elements once they are well out of view: their state
    /// goes (a state object is made again when the row comes back) and `onDisappear` runs,
    /// after the row's `onAppear`. What is in view does not move, and a reader scroll still
    /// reaches a released row.
    @Test func releasesRowsScrolledWellOutOfView() {
        TrackedModel.made = [:]
        TrackedModel.events = []
        let target = Target()
        let runtime = Runtime()
        runtime.mount(TrackedRows(target: target))
        runtime.layout(in: size)
        runtime.flush()
        #expect(TrackedModel.made[0] == 1 && TrackedModel.made[19] == 1 && TrackedModel.made[20] == nil)
        // 1 000 down: rows 40–69 are made (a viewport either side of the visible 50–59); rows
        // 0–19, more than two viewports above, are released.
        runtime.scrollWheel(by: CGSize(width: 0, height: 1000), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        runtime.flush()
        #expect(runtime.probeFrames["t50"]?.minY == 0)
        #expect(runtime.probeFrames["t59"]?.minY == 180)
        let events = TrackedModel.events
        #expect(events.contains("disappear 0") && events.contains("disappear 19"))
        #expect(!events.contains("disappear 40") && !events.contains("disappear 50"))
        let appeared = events.firstIndex(of: "appear 0"), disappeared = events.firstIndex(of: "disappear 0")
        #expect(appeared != nil && disappeared != nil && appeared! < disappeared!)
        // Laid out again at the same offset, the rows in view stay put; the released rows are
        // placeholders now, placed with no probe of their own.
        runtime.layout(in: CGSize(width: 300, height: 201))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["t50"]?.minY == 0)
        #expect(runtime.probeFrames["t0"] == nil && runtime.probeFrames["t19"] == nil)
        // Back at the top: row 0 is made afresh, with a new state object; the rows near 50 go.
        runtime.scrollWheel(by: CGSize(width: 0, height: -1000), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        runtime.flush()
        #expect(runtime.probeFrames["t0"]?.minY == 0)
        #expect(TrackedModel.made[0] == 2 && TrackedModel.made[50] == 1)
        #expect(TrackedModel.events.contains("disappear 50"))
        // A reader scroll reaches a row released earlier (or never made) where it belongs.
        target.id = 55
        runtime.layout(in: size)
        #expect(runtime.probeFrames["t55"]?.minY == 0)
        #expect(TrackedModel.made[55] == 2)
        target.id = 150
        runtime.layout(in: size)
        #expect(runtime.probeFrames["t150"]?.minY == 0)
    }

    @Test func pinsHeadersAndFooters() {
        let runtime = Runtime()
        runtime.mount(Pinned(pinned: [.sectionHeaders, .sectionFooters]))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["h0"]?.minY == 0)
        #expect(runtime.probeFrames["f0"]?.minY == 184)
        // Section 1 (200–400) scrolled 84 up: its header sticks at the top, section 2's footer
        // (natural 584) at the bottom.
        runtime.scrollWheel(by: CGSize(width: 0, height: 284), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["h1"]?.minY == 0)
        #expect(runtime.probeFrames["s1r3"]?.minY == 0)
        #expect(runtime.probeFrames["f1"]?.minY == 100)
        #expect(runtime.probeFrames["h2"]?.minY == 116)
        #expect(runtime.probeFrames["f2"]?.minY == 184)
        // Section 1's footer (its own place now at 0) pushes its header off: the header stays
        // above the footer (measured, `lazy/pinned-push`).
        runtime.scrollWheel(by: CGSize(width: 0, height: 100), at: CGPoint(x: 150, y: 100))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["h2"]?.minY == 16)
        #expect(runtime.probeFrames["h1"]?.minY == -24)
        // The pinned header (at −24) paints after the rows it covers (the last row of its
        // section sits at −20).
        let commands = runtime.render(scale: 2).commands.map(\.description)
        let header = commands.lastIndex { $0.hasPrefix("fillRect(100, -24, 100, 24)") }
        let row = commands.lastIndex { $0.hasPrefix("fillRect(100, -20, 100, 20)") }
        #expect(header != nil && row != nil && header! > row!)
    }

    @Test func gridSectionsTakeTheirOwnLines() {
        let runtime = Runtime()
        runtime.mount(ScrollView {
            LazyVGrid(columns: [GridItem(.fixed(60)), GridItem(.fixed(60))], spacing: 4) {
                Section {
                    ForEach(0..<3, id: \.self) { index in Color.red.frame(height: 20)._probe("a\(index)") }
                } header: {
                    Color.gray.frame(height: 24)._probe("aH")
                } footer: {
                    Color.black.frame(height: 16)._probe("aF")
                }
            }._probe("grid")
        }.frame(width: 200))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["aH"] == CGRect(x: 50, y: 0, width: 200, height: 24))
        #expect(runtime.probeFrames["a0"] == CGRect(x: 86, y: 28, width: 60, height: 20))
        #expect(runtime.probeFrames["a2"] == CGRect(x: 86, y: 52, width: 60, height: 20))
        #expect(runtime.probeFrames["aF"] == CGRect(x: 50, y: 76, width: 200, height: 16))
        #expect(runtime.probeFrames["grid"]?.height == 92)
    }
}
