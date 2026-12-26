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

    public static let all: [Fixture] = [pinnedHeaders, pinnedFooters, pinnedBoth, pinnedPush, pinnedPushHeaders, laziness, gridSections, gridAlignment, gridTracks, hgridTracks, gridLeftovers]
}
