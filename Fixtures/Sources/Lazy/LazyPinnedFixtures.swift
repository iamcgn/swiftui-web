// Laziness, pinned section headers and footers, sections and cell alignment in lazy grids
// (Docs/elements/Lazy.md, "Laziness and pinning").
import SwiftUI
import FixtureKit

/// Drives the scrolling steps: a reader target.
@Observable
public final class LazyScrollModel {
    public var target: String? = nil
    public var anchor: UnitPoint? = .top
    public init() {}
}

/// A section of `count` 20 pt rows between a 24 pt header and a 16 pt footer, probed
/// `<prefix>H`, `<prefix>0…`, `<prefix>F`; rows carry ids `<prefix><i>`.
struct PinnedSection: View {
    let prefix: String
    var count = 8
    var body: some View {
        Section {
            ForEach(0..<count, id: \.self) { index in
                (index.isMultiple(of: 2) ? Color.blue : Color.orange)
                    .frame(width: 200, height: 20)
                    .probe("\(prefix)\(index)")
                    .id("\(prefix)\(index)")
            }
        } header: {
            Color.gray.frame(width: 200, height: 24).probe("\(prefix)H")
        } footer: {
            Color.black.frame(width: 200, height: 16).probe("\(prefix)F")
        }
    }
}

struct PinnedStack: View {
    let model: LazyScrollModel
    var pinned: PinnedScrollableViews
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: pinned) {
                    PinnedSection(prefix: "a")
                    PinnedSection(prefix: "b")
                    PinnedSection(prefix: "c")
                }
            }
            .probe("scroll")
            .onChange(of: model.target) { _, target in
                if let target { proxy.scrollTo(target, anchor: model.anchor) }
            }
        }
    }
}

struct LazyRows: View {
    let model: LazyScrollModel
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(0..<200, id: \.self) { index in
                        (index.isMultiple(of: 2) ? Color.blue : Color.orange)
                            .frame(width: 200, height: 20)
                            .probe("r\(index)")
                            .id("r\(index)")
                    }
                }
            }
            .probe("scroll")
            .onChange(of: model.target) { _, target in
                if let target { proxy.scrollTo(target, anchor: model.anchor) }
            }
        }
    }
}

/// Pinned headers where no footer follows the rows, in a grid, and in a sideways stack
/// (`lazy/pinned-push-forms`); each scrolls to the id its model step names.
struct PinnedPushForms: View {
    let model: LazyScrollModel

    @ViewBuilder func section(_ prefix: String, footer: Bool, sideways: Bool = false, count: Int = 8) -> some View {
        Section {
            ForEach(0..<count, id: \.self) { index in
                (index.isMultiple(of: 2) ? Color.blue : Color.orange)
                    .frame(width: sideways ? 20 : 80, height: sideways ? 80 : 20)
                    .probe("\(prefix)\(index)")
                    .id("\(prefix)\(index)")
            }
        } header: {
            Color.gray.frame(width: sideways ? 24 : 80, height: sideways ? 80 : 24).probe("\(prefix)H")
        } footer: {
            if footer { Color.black.frame(width: sideways ? 16 : 80, height: sideways ? 80 : 16).probe("\(prefix)F") }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            HStack(spacing: 10) {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        section("a", footer: false); section("b", footer: false); section("c", footer: false)
                    }
                }
                .frame(width: 80)
                .probe("plain")
                ScrollView {
                    LazyVGrid(columns: [GridItem(.fixed(80), spacing: 0), GridItem(.fixed(80), spacing: 0)], spacing: 0, pinnedViews: .sectionHeaders) {
                        section("g", footer: true, count: 16); section("h", footer: true, count: 16); section("i", footer: true, count: 16)
                    }
                }
                .frame(width: 160)
                .probe("grid")
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        section("s", footer: true, sideways: true); section("t", footer: true, sideways: true); section("u", footer: true, sideways: true)
                    }
                }
                .frame(width: 200, height: 80)
                .probe("sideways")
            }
            .onChange(of: model.target) { _, target in
                guard let target else { return }
                // One step moves all three: the same row index in each.
                for prefix in ["b", "h", "t"] { proxy.scrollTo(prefix + target, anchor: model.anchor) }
            }
        }
    }
}

public enum LazyPinnedFixtures {
    /// Pinned section headers: the current section's header sticks to the top and the next
    /// pushes it away (steps scroll row b3 to the top, then the second header's row bH under the
    /// centre).
    public static let pinnedHeaders = Fixture(
        "lazy/pinned-headers", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [
            FixtureStep("b3") { $0.target = "b3" },
            FixtureStep("a7") { $0.anchor = .bottom; $0.target = "a7" },   // the second header just below
        ]
    ) { model in
        PinnedStack(model: model, pinned: .sectionHeaders)
    }

    /// Pinned section footers.
    public static let pinnedFooters = Fixture(
        "lazy/pinned-footers", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [
            FixtureStep("b3") { $0.target = "b3" },
            FixtureStep("b0-bottom") { $0.anchor = .bottom; $0.target = "b0" },
        ]
    ) { model in
        PinnedStack(model: model, pinned: .sectionFooters)
    }

    /// Both pinned at once.
    public static let pinnedBoth = Fixture(
        "lazy/pinned-both", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [FixtureStep("b3") { $0.target = "b3" }]
    ) { model in
        PinnedStack(model: model, pinned: [.sectionHeaders, .sectionFooters])
    }

    /// The push (`lazy/pinned-push`), headers and footers both pinned: first section b's header
    /// comes in near the visible end, where its pinned footer would sit (`meet`: row a7's
    /// three-quarter point at the view's), then it reaches the top and meets section a's
    /// pinned header (`push`: row b0's fifth at the view's fifth, so the header lies at 12).
    public static let pinnedPush = Fixture(
        "lazy/pinned-push", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [
            FixtureStep("meet") { $0.anchor = UnitPoint(x: 0.5, y: 0.75); $0.target = "a7" },
            FixtureStep("near") { $0.anchor = UnitPoint(x: 0.5, y: 0.3); $0.target = "b0" },   // section a ends at 30
            FixtureStep("push") { $0.anchor = UnitPoint(x: 0.5, y: 56.0 / 180); $0.target = "b1" },   // and at 12
        ]
    ) { model in
        PinnedStack(model: model, pinned: [.sectionHeaders, .sectionFooters])
    }

    /// The same two positions with the headers alone pinned.
    public static let pinnedPushHeaders = Fixture(
        "lazy/pinned-push-headers", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [
            FixtureStep("near") { $0.anchor = UnitPoint(x: 0.5, y: 0.3); $0.target = "b0" },
            FixtureStep("push") { $0.anchor = UnitPoint(x: 0.5, y: 56.0 / 180); $0.target = "b1" },
        ]
    ) { model in
        PinnedStack(model: model, pinned: .sectionHeaders)
    }

    /// The push without a footer, in a grid and sideways. Each section is 184 pt of rows
    /// under a 24 pt header (the grid's and the sideways stack's with a 16 pt footer);
    /// the steps bring the second section's first row to 54 and then its second row to 56
    /// (the vertical ones; the sideways stack by the same anchors along its width).
    public static let pinnedPushForms = Fixture(
        "lazy/pinned-push-forms", size: CGSize(width: 480, height: 200),
        model: { LazyScrollModel() },
        steps: [
            FixtureStep("near") { $0.anchor = UnitPoint(x: 0.3, y: 0.3); $0.target = "0" },
            FixtureStep("push") { $0.anchor = UnitPoint(x: 56.0 / 180, y: 56.0 / 180); $0.target = "1" },
        ]
    ) { model in
        PinnedPushForms(model: model)
    }

    /// 200 rows: which rows exist (probes report only created rows), at rest and scrolled.
    public static let laziness = Fixture(
        "lazy/laziness", size: CGSize(width: 300, height: 200),
        model: { LazyScrollModel() },
        steps: [FixtureStep("r100") { $0.target = "r100" }]
    ) { model in
        LazyRows(model: model)
    }

    /// Sections in a lazy grid: headers and footers take a line of their own. The ids are unique
    /// across the sections: a lazy container drops cells whose id another cell already has.
    public static let gridSections = Fixture("lazy/grid-sections", size: CGSize(width: 300, height: 300)) {
        ScrollView {
            LazyVGrid(columns: [GridItem(.fixed(60)), GridItem(.fixed(60)), GridItem(.fixed(60))], spacing: 4) {
                Section {
                    ForEach(0..<5, id: \.self) { index in Color.red.frame(height: 20).probe("a\(index)") }
                } header: {
                    Color.gray.frame(height: 24).probe("aH")
                } footer: {
                    Color.black.frame(height: 16).probe("aF")
                }
                Section {
                    ForEach(10..<14, id: \.self) { index in Color.blue.frame(height: 20).probe("b\(index - 10)") }
                } header: {
                    Text("Second").probe("bH")
                }
            }
            .probe("grid")
        }
        .frame(width: 240)
        .probe("scroll")
    }

    /// `GridItem.alignment` against the grid's: tracks of 60 with a leading, a default and a
    /// bottom-trailing item in a `.trailing` grid; one tall cell makes the line 40.
    public static let gridAlignment = Fixture("lazy/grid-alignment", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 16) {
            LazyVGrid(columns: [GridItem(.fixed(60), alignment: .leading), GridItem(.fixed(60)), GridItem(.fixed(60), alignment: .bottomTrailing)],
                      alignment: .trailing, spacing: 4) {
                Color.red.frame(width: 20, height: 20).probe("t0")
                Color.red.frame(width: 20, height: 40).probe("t1")
                Color.red.frame(width: 20, height: 20).probe("t2")
                Color.blue.frame(width: 20, height: 20).probe("t3")
            }
            .frame(width: 240)
            .probe("trailing")
            LazyVGrid(columns: [GridItem(.fixed(60), alignment: .leading), GridItem(.fixed(60)), GridItem(.fixed(60), alignment: .bottomTrailing)],
                      alignment: .leading, spacing: 4) {
                Color.red.frame(width: 20, height: 20).probe("l0")
                Color.red.frame(width: 20, height: 40).probe("l1")
                Color.red.frame(width: 20, height: 20).probe("l2")
            }
            .frame(width: 240)
            .probe("leading")
        }
    }

    /// One line of probed cells in a lazy vertical grid of a given width (`lazy/grid-tracks`).
    struct TrackGrid: View {
        let name: String
        let width: CGFloat
        let columns: [GridItem]
        let cells: Int

        init(_ name: String, width: CGFloat = 280, _ columns: [GridItem], cells: Int? = nil) {
            self.name = name
            self.width = width
            self.columns = columns
            self.cells = cells ?? columns.count
        }

        var body: some View {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<cells, id: \.self) { index in
                    (index % 2 == 0 ? Color.blue : Color.orange).frame(height: 10).probe("\(name)\(index)")
                }
            }
            .frame(width: width)
            .probe(name)
        }
    }

    /// How a lazy grid shares its width among its tracks: flexible tracks with a maximum or a
    /// minimum in every position, minimums that do not fit, adaptive tracks with a maximum and
    /// beside a flexible one, and a width that does not divide evenly. One line of cells each.
    public static let gridTracks = Fixture("lazy/grid-tracks", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 8) {
            TrackGrid("cappedFirst", [GridItem(.flexible(maximum: 80)), GridItem(.flexible()), GridItem(.fixed(60))])
            TrackGrid("cappedLast", [GridItem(.flexible()), GridItem(.flexible(maximum: 40))])
            TrackGrid("cascade", [GridItem(.flexible(maximum: 50)), GridItem(.flexible(maximum: 70)), GridItem(.flexible())])
            TrackGrid("minFirst", width: 200, [GridItem(.flexible(minimum: 150)), GridItem(.flexible())])
            TrackGrid("minLast", width: 200, [GridItem(.flexible()), GridItem(.flexible(minimum: 150))])
            TrackGrid("minBoth", width: 200, [GridItem(.flexible(minimum: 120)), GridItem(.flexible(minimum: 120)), GridItem(.flexible())])
            TrackGrid("bounded", [GridItem(.flexible(minimum: 100, maximum: 110)), GridItem(.flexible(maximum: 30)), GridItem(.flexible())])
            TrackGrid("thirds", width: 200, [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())])
            TrackGrid("adaptiveMax", [GridItem(.adaptive(minimum: 50, maximum: 60))], cells: 6)
            TrackGrid("adaptiveMixed", [GridItem(.adaptive(minimum: 40)), GridItem(.flexible())], cells: 6)
            TrackGrid("adaptiveFixed", [GridItem(.fixed(100)), GridItem(.adaptive(minimum: 40, maximum: 45), spacing: 2)], cells: 6)
        }
    }

    /// One line of probed cells in a lazy horizontal grid of a given height (`lazy/hgrid-tracks`).
    struct RowTrackGrid: View {
        let name: String
        let height: CGFloat
        let rows: [GridItem]
        let cells: Int

        init(_ name: String, height: CGFloat = 120, _ rows: [GridItem], cells: Int? = nil) {
            self.name = name
            self.height = height
            self.rows = rows
            self.cells = cells ?? rows.count
        }

        var body: some View {
            LazyHGrid(rows: rows, spacing: 4) {
                ForEach(0..<cells, id: \.self) { index in
                    (index % 2 == 0 ? Color.blue : Color.orange).frame(width: 10).probe("\(name)\(index)")
                }
            }
            .frame(height: height)
            .probe(name)
        }
    }

    /// How a lazy horizontal grid shares its height among its row tracks, and how wide it is:
    /// flexible rows with a maximum or a minimum, minimums that do not fit, adaptive rows with
    /// a maximum, beside a flexible row and after a fixed one, and a second column of cells.
    public static let hgridTracks = Fixture("lazy/hgrid-tracks", size: CGSize(width: 320, height: 260)) {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                RowTrackGrid("cappedFirst", [GridItem(.flexible(maximum: 30)), GridItem(.flexible()), GridItem(.fixed(20))])
                RowTrackGrid("cappedLast", [GridItem(.flexible()), GridItem(.flexible(maximum: 20))])
                RowTrackGrid("cascade", [GridItem(.flexible(maximum: 20)), GridItem(.flexible(maximum: 30)), GridItem(.flexible())])
                RowTrackGrid("minFirst", height: 80, [GridItem(.flexible(minimum: 60)), GridItem(.flexible())])
                RowTrackGrid("minBoth", height: 80, [GridItem(.flexible(minimum: 50)), GridItem(.flexible(minimum: 50)), GridItem(.flexible())])
                RowTrackGrid("thirds", height: 100, [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())])
            }
            HStack(alignment: .top, spacing: 8) {
                RowTrackGrid("adaptiveMax", [GridItem(.adaptive(minimum: 20, maximum: 25))], cells: 7)
                RowTrackGrid("adaptiveMixed", [GridItem(.adaptive(minimum: 20)), GridItem(.flexible())], cells: 6)
                RowTrackGrid("adaptiveFixed", [GridItem(.fixed(40)), GridItem(.adaptive(minimum: 20, maximum: 24), spacing: 2)], cells: 6)
                RowTrackGrid("aligned", [GridItem(.fixed(30), alignment: .top), GridItem(.flexible(maximum: 40), alignment: .bottom), GridItem(.flexible())], cells: 5)
                RowTrackGrid("wrapped", [GridItem(.flexible()), GridItem(.flexible())], cells: 5)
            }
        }
        .padding(8)
    }

    /// One line of probed cells in a lazy vertical grid with a grid alignment and cells of a
    /// width of their own (`lazy/grid-leftovers`).
    struct AlignedTrackGrid: View {
        let name: String
        var width: CGFloat = 280
        var alignment: HorizontalAlignment = .center
        var cellWidth: CGFloat?
        let columns: [GridItem]
        var cells: Int?

        var body: some View {
            LazyVGrid(columns: columns, alignment: alignment, spacing: 4) {
                ForEach(0..<(cells ?? columns.count), id: \.self) { index in
                    (index % 2 == 0 ? Color.blue : Color.orange).frame(width: cellWidth, height: 10).probe("\(name)\(index)")
                }
            }
            .frame(width: width)
            .probe(name)
        }
    }

    /// What the track fixtures left out: an adaptive item capped by its maximum before a
    /// flexible and before a fixed track, tracks short of the width and past it under a leading
    /// and a trailing grid alignment, and cells narrower than their track under their item's
    /// alignment, in a vertical and in a horizontal grid.
    public static let gridLeftovers = Fixture("lazy/grid-leftovers", size: CGSize(width: 320, height: 280)) {
        VStack(spacing: 8) {
            AlignedTrackGrid(name: "adaptiveFlexible", columns: [GridItem(.adaptive(minimum: 40, maximum: 45)), GridItem(.flexible())], cells: 8)
            AlignedTrackGrid(name: "adaptiveFixed", columns: [GridItem(.adaptive(minimum: 40, maximum: 45)), GridItem(.fixed(60))], cells: 8)
            AlignedTrackGrid(name: "shortLeading", alignment: .leading, columns: [GridItem(.flexible(maximum: 40)), GridItem(.flexible(maximum: 40))])
            AlignedTrackGrid(name: "shortTrailing", alignment: .trailing, columns: [GridItem(.flexible(maximum: 40)), GridItem(.flexible(maximum: 40))])
            AlignedTrackGrid(name: "pastLeading", width: 200, alignment: .leading, columns: [GridItem(.flexible(minimum: 150)), GridItem(.flexible(minimum: 150))])
            AlignedTrackGrid(name: "pastTrailing", width: 200, alignment: .trailing, columns: [GridItem(.flexible(minimum: 150)), GridItem(.flexible(minimum: 150))])
            AlignedTrackGrid(name: "narrow", cellWidth: 20, columns: [GridItem(.fixed(80), alignment: .leading), GridItem(.fixed(80), alignment: .trailing), GridItem(.fixed(80))])
            LazyHGrid(rows: [GridItem(.fixed(30), alignment: .top), GridItem(.fixed(30), alignment: .bottom), GridItem(.fixed(30))], spacing: 4) {
                ForEach(0..<6, id: \.self) { index in
                    (index % 2 == 0 ? Color.blue : Color.orange).frame(width: 10, height: 10).probe("short\(index)")
                }
            }
            .probe("short")
        }
    }

    /// Sections in lazy grids offered no size across their tracks (`lazy/grid-unbounded-sections`):
    /// a header wider than the cells and one narrower, under `fixedSize` with fixed and with
    /// flexible columns, rows with a tall header, and cells of different widths in flexible columns.
    public static let gridUnboundedSections = Fixture("lazy/grid-unbounded-sections", size: CGSize(width: 400, height: 300)) {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                LazyVGrid(columns: [GridItem(.fixed(30)), GridItem(.fixed(30))], spacing: 4) {
                    Section {
                        UnboundedCells(tag: "a", width: 12, height: 14)
                    } header: {
                        Color.orange.frame(width: 110, height: 10).probe("wideHeader")
                    }
                }
                .fixedSize().border(.gray).probe("fixedWide")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    Section {
                        UnboundedCells(tag: "b", width: 12, height: 14)
                    } header: {
                        Color.orange.frame(width: 110, height: 10).probe("flexWideHeader")
                    } footer: {
                        Color.purple.frame(width: 20, height: 6).probe("flexFooter")
                    }
                }
                .fixedSize().border(.gray).probe("flexWide")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    Section {
                        UnboundedCells(tag: "c", width: 12, height: 14)
                    } header: {
                        Color.orange.frame(width: 16, height: 10).probe("narrowHeader")
                    }
                }
                .fixedSize().border(.gray).probe("flexNarrow")
            }
            .probe("columns")
            HStack(alignment: .top, spacing: 12) {
                LazyHGrid(rows: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    Section {
                        UnboundedCells(tag: "d", width: 20, height: 12)
                    } header: {
                        Color.orange.frame(width: 10, height: 70).probe("tallHeader")
                    }
                }
                .fixedSize().border(.gray).probe("rowsTall")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    Color.blue.frame(width: 40, height: 14).probe("wideCell")
                    Color.green.frame(width: 12, height: 14).probe("narrowCell")
                    Color.blue.frame(width: 20, height: 14).probe("thirdCell")
                    Color.green.frame(width: 50, height: 14).probe("fourthCell")
                }
                .fixedSize().border(.gray).probe("uneven")
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.fixed(20)), GridItem(.flexible(maximum: 16))], spacing: 4) {
                    Color.blue.frame(width: 40, height: 14).probe("m0")
                    Color.green.frame(width: 12, height: 14).probe("m1")
                    Color.blue.frame(width: 26, height: 14).probe("m2")
                }
                .fixedSize().border(.gray).probe("mixed")
            }
            .probe("rows")
        }
    }

    /// Lazy grids with an adaptive item beside others under no offer (`lazy/grid-adaptive-unbounded`).
    public static let gridAdaptiveUnbounded = Fixture("lazy/grid-adaptive-unbounded", size: CGSize(width: 400, height: 120)) {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 20)), GridItem(.fixed(30))], spacing: 4) {
                    UnboundedCells(tag: "a", width: 12, height: 14)
                }
                .fixedSize().border(.gray).probe("adaptiveFixed")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.adaptive(minimum: 20, maximum: 40))], spacing: 4) {
                    UnboundedCells(tag: "b", width: 12, height: 14)
                }
                .fixedSize().border(.gray).probe("flexibleAdaptive")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 20)), GridItem(.adaptive(minimum: 30))], spacing: 4) {
                    UnboundedCells(tag: "c", width: 12, height: 14)
                }
                .fixedSize().border(.gray).probe("twoAdaptive")
                LazyHGrid(rows: [GridItem(.adaptive(minimum: 20)), GridItem(.fixed(30))], spacing: 4) {
                    UnboundedCells(tag: "d", width: 14, height: 12)
                }
                .fixedSize().border(.gray).probe("adaptiveRows")
            }
            .probe("adaptive")
        }
    }

    /// Lazy grids offered an unbounded extent by something other than a stack: `fixedSize`,
    /// a scroll view across their tracks, an overlay.
    public static let gridUnbounded = Fixture("lazy/grid-unbounded", size: CGSize(width: 400, height: 520)) {
        let rows = [GridItem(.fixed(20)), GridItem(.fixed(20))]
        let columns = [GridItem(.fixed(30)), GridItem(.fixed(30))]
        return VStack(spacing: 8) {
            HStack(spacing: 12) {
                LazyHGrid(rows: rows, spacing: 4) { UnboundedCells(tag: "a", width: 20, height: 12) }
                    .fixedSize().border(.gray).probe("fixedBoth")
                LazyHGrid(rows: rows, spacing: 4) { UnboundedCells(tag: "b", width: 20, height: 12) }
                    .fixedSize(horizontal: false, vertical: true).border(.gray).probe("fixedTall")
                LazyVGrid(columns: columns, spacing: 4) { UnboundedCells(tag: "c", width: 12, height: 14) }
                    .fixedSize().border(.gray).probe("columnsFixed")
            }
            .probe("fixedRow")
            ScrollView(.vertical) {
                LazyHGrid(rows: rows, spacing: 4) { UnboundedCells(tag: "d", width: 20, height: 12) }
                    .border(.gray).probe("rowsInScroll")
            }
            .frame(width: 300, height: 70).border(.black).probe("verticalScroll")
            ScrollView(.horizontal) {
                LazyVGrid(columns: columns, spacing: 4) { UnboundedCells(tag: "e", width: 12, height: 14) }
                    .border(.gray).probe("columnsInScroll")
            }
            .frame(width: 300, height: 70).border(.black).probe("horizontalScroll")
            ScrollView(.horizontal) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible(minimum: 40))], spacing: 4) { UnboundedCells(tag: "f", width: 12, height: 14) }
                    .border(.gray).probe("flexibleInScroll")
            }
            .frame(width: 300, height: 70).border(.black).probe("flexibleScroll")
            HStack(spacing: 12) {
                Color.clear.frame(width: 160, height: 70).overlay {
                    LazyHGrid(rows: rows, spacing: 4) { UnboundedCells(tag: "g", width: 20, height: 12) }
                        .border(.gray).probe("inOverlay")
                }
                .border(.black).probe("overlayBox")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 30))], spacing: 4) { UnboundedCells(tag: "h", width: 12, height: 14) }
                    .fixedSize().border(.gray).probe("adaptiveFixed")
                LazyHGrid(rows: [GridItem(.flexible()), GridItem(.flexible(minimum: 24))], spacing: 4) { UnboundedCells(tag: "i", width: 20, height: 12) }
                    .fixedSize().border(.gray).probe("flexibleFixed")
            }
            .probe("lastRow")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(8)
    }

    struct UnboundedCells: View {
        var tag: String
        var width: CGFloat
        var height: CGFloat
        var body: some View {
            ForEach(0..<5, id: \.self) { index in
                (index % 2 == 0 ? Color.blue : Color.orange).frame(width: width, height: height).probe("\(tag)\(index)")
            }
        }
    }

    /// Lazy containers whose content is not a whole number of points long (`lazy/fractional`):
    /// a lazy stack of three 10.5 pt rows, a lazy grid of three 10.25 pt rows in one column, a
    /// lazy row of three 10.5 pt columns, and a plain stack of the first for comparison.
    public static let fractional = Fixture("lazy/fractional", size: CGSize(width: 320, height: 120)) {
        HStack(alignment: .top, spacing: 20) {
            ScrollView {
                LazyVStack(spacing: 0) { ForEach(0..<3, id: \.self) { index in Color.red.frame(height: 10.5).probe("s\(index)") } }
                    .background(Color.gray).probe("stack")
            }
            .frame(width: 60, height: 100).probe("stackScroll")
            ScrollView {
                LazyVGrid(columns: [GridItem(.fixed(40))], spacing: 0) { ForEach(0..<3, id: \.self) { index in Color.blue.frame(height: 10.25).probe("g\(index)") } }
                    .background(Color.gray).probe("grid")
            }
            .frame(width: 60, height: 100).probe("gridScroll")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) { ForEach(0..<3, id: \.self) { index in Color.green.frame(width: 10.5, height: 30).probe("r\(index)") } }
                    .background(Color.gray).probe("row")
            }
            .frame(width: 60, height: 100).probe("rowScroll")
            VStack(spacing: 0) { ForEach(0..<3, id: \.self) { _ in Color.red.frame(width: 40, height: 10.5) } }
                .background(Color.gray).probe("plain")
        }
        .probe("all")
    }
    public static let iOSFractional = Fixture("ios/lazy/fractional", size: fractional.size) { fractional.content() }.platform(.iOS)

    /// What a lazy stack or grid does with its offer (`lazy/offers`), each in a bordered box.
    /// Row 0: a lazy column narrower than its children, leading, centred and trailing, and one
    /// offered nothing (`fixedSize`) whose first child is the narrow one, then the wide one.
    /// Row 1: the same as lazy rows. Row 2: lazy stacks inside plain stacks beside a colour, a
    /// lazy grid sharing a row with a colour and with fixed boxes, a circle offered one length.
    public static let offers = Fixture("lazy/offers", size: CGSize(width: 480, height: 340)) {
        VStack(spacing: 26) {
            HStack(spacing: 34) {
                LazyVStack(alignment: .leading, spacing: 4) { Color.red.frame(width: 20, height: 10).probe("a1"); Color.blue.frame(width: 50, height: 10).probe("a2") }.probe("a").frame(width: 30).border(.black)
                LazyVStack(spacing: 4) { Color.red.frame(width: 20, height: 10).probe("b1"); Color.blue.frame(width: 50, height: 10).probe("b2") }.probe("b").frame(width: 30).border(.black)
                LazyVStack(alignment: .trailing, spacing: 4) { Color.red.frame(width: 20, height: 10).probe("c1"); Color.blue.frame(width: 50, height: 10).probe("c2") }.probe("c").frame(width: 30).border(.black)
                LazyVStack(spacing: 4) { Color.red.frame(width: 20, height: 10).probe("d1"); Color.blue.frame(width: 50, height: 10).probe("d2"); Color.green.frame(height: 6).probe("d3") }.fixedSize().probe("d").border(.black)
                LazyVStack(spacing: 4) { Color.blue.frame(width: 50, height: 10).probe("e1"); Color.red.frame(width: 20, height: 10).probe("e2"); Color.green.frame(height: 6).probe("e3") }.fixedSize().probe("e").border(.black)
            }
            HStack(spacing: 34) {
                LazyHStack(alignment: .top, spacing: 4) { Color.red.frame(width: 10, height: 20).probe("f1"); Color.blue.frame(width: 10, height: 50).probe("f2") }.probe("f").frame(height: 30).border(.black)
                LazyHStack(spacing: 4) { Color.red.frame(width: 10, height: 20).probe("g1"); Color.blue.frame(width: 10, height: 50).probe("g2") }.probe("g").frame(height: 30).border(.black)
                LazyHStack(alignment: .bottom, spacing: 4) { Color.red.frame(width: 10, height: 20).probe("h1"); Color.blue.frame(width: 10, height: 50).probe("h2") }.probe("h").frame(height: 30).border(.black)
                LazyHStack(spacing: 4) { Color.red.frame(width: 10, height: 20).probe("i1"); Color.blue.frame(width: 10, height: 50).probe("i2"); Color.green.frame(width: 6).probe("i3") }.fixedSize().probe("i").border(.black)
            }
            HStack(spacing: 24) {
                VStack(spacing: 0) {
                    LazyHStack(spacing: 4) { Color.red.frame(width: 10, height: 10).probe("j1"); Color.blue.frame(width: 10, height: 30).probe("j2") }.probe("j")
                    Color.green.probe("jBeside")
                }.frame(width: 40, height: 60).border(.black)
                HStack(spacing: 0) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) { Color.red.frame(width: 10, height: 8).probe("k1"); Color.blue.frame(width: 10, height: 8).probe("k2") }.probe("k")
                    Color.green.probe("kBeside")
                }.frame(width: 90, height: 40).border(.black)
                HStack(spacing: 0) {
                    LazyVGrid(columns: [GridItem(.fixed(20)), GridItem(.fixed(20))]) { Color.red.frame(height: 8).probe("l1"); Color.blue.frame(height: 8).probe("l2") }.probe("l")
                    Color.green.frame(width: 10, height: 10).probe("lBeside")
                    Color.orange.frame(width: 10, height: 10).probe("lLast")
                }.frame(width: 150, height: 30).border(.black).probe("lRow")
                Circle().fill(.purple).probe("circle").fixedSize(horizontal: false, vertical: true).probe("circleBox").frame(width: 36).border(.black)
            }
        }
        .probe("stack")
    }

    /// `lazy/offers` on iOS.
    public static let iOSOffers = Fixture("ios/lazy/offers", size: offers.size) { offers.content() }.platform(.iOS)

    public static let all: [Fixture] = [offers, iOSOffers, pinnedHeaders, pinnedFooters, pinnedBoth, pinnedPush, pinnedPushHeaders, pinnedPushForms, laziness, gridSections, gridAlignment, gridTracks, hgridTracks, gridLeftovers, gridUnbounded, gridUnboundedSections, gridAdaptiveUnbounded, fractional, iOSFractional]
}
