// Custom Layout fixtures: layouts written against the public Layout API (a wrapping flow, a
// radial ring, one reading layout values, priorities and spacing) and AnyLayout switching.
import SwiftUI
import FixtureKit

/// Wraps subviews into rows of at most `width`, 8 pt apart, rows 6 pt apart; caches the rows.
/// Places each subview 12 points below the one before, at the leading edge; answers the top
/// guide itself when `top` is set (`customlayout/guides`).
struct StepLayout: Layout {
    var top: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        var size = CGSize.zero
        for (index, subview) in subviews.enumerated() {
            let fit = subview.sizeThatFits(.unspecified)
            size.width = max(size.width, fit.width)
            size.height = max(size.height, CGFloat(index) * 12 + fit.height)
        }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(index) * 12), anchor: .topLeading, proposal: .unspecified)
        }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGFloat? {
        guide == .top ? top.map { bounds.minY + $0 } : nil
    }
}

struct FlowLayout: Layout {
    struct Cache { var rows: [[Int]] = []; var width: CGFloat = 0 }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    private func rows(for width: CGFloat, subviews: Subviews, cache: inout Cache) -> [[Int]] {
        if cache.width == width, !cache.rows.isEmpty { return cache.rows }
        var rows: [[Int]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { rows.append([]); x = 0 }
            rows[rows.count - 1].append(index)
            x += size.width + 8
        }
        cache.rows = rows
        cache.width = width
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? 300
        var height: CGFloat = 0
        for (i, row) in rows(for: width, subviews: subviews, cache: &cache).enumerated() {
            if i > 0 { height += 6 }
            height += row.map { subviews[$0].sizeThatFits(.unspecified).height }.max() ?? 0
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        var y = bounds.minY
        for (i, row) in rows(for: bounds.width, subviews: subviews, cache: &cache).enumerated() {
            if i > 0 { y += 6 }
            var x = bounds.minX
            var rowHeight: CGFloat = 0
            for index in row {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + 8
                rowHeight = max(rowHeight, size.height)
            }
            y += rowHeight
        }
    }
}

/// Places subviews by their centres on a circle inscribed in the bounds.
struct RadialLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let side = min(proposal.width ?? 200, proposal.height ?? 200)
        return CGSize(width: side, height: side)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let radius = min(bounds.width, bounds.height) / 2 - 12
        for (index, subview) in subviews.enumerated() {
            // Quarter turns only, so no trigonometry: 0°, 90°, 180°, 270° and back.
            let offsets: [(CGFloat, CGFloat)] = [(0, -1), (1, 0), (0, 1), (-1, 0)]
            let (dx, dy) = offsets[index % offsets.count]
            let scale: CGFloat = index < offsets.count ? 1 : 0.5
            subview.place(at: CGPoint(x: bounds.midX + dx * radius * scale, y: bounds.midY + dy * radius * scale), anchor: .center, proposal: .unspecified)
        }
    }
}

/// A layout value: how many extra points of leading space a subview gets.
struct IndentKey: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}

extension View {
    func indent(_ value: CGFloat) -> some View { layoutValue(key: IndentKey.self, value: value) }
}

/// A vertical stack that indents by the layout value, orders by priority (higher first) and
/// spaces rows by their spacing preferences.
struct ValueLayout: Layout {
    private func order(_ subviews: Subviews) -> [Int] {
        subviews.indices.sorted { subviews[$0].priority > subviews[$1].priority || (subviews[$0].priority == subviews[$1].priority && $0 < $1) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var height: CGFloat = 0, width: CGFloat = 0
        let indices = order(subviews)
        for (n, index) in indices.enumerated() {
            let size = subviews[index].sizeThatFits(.unspecified)
            if n > 0 { height += subviews[indices[n - 1]].spacing.distance(to: subviews[index].spacing, along: .vertical) }
            height += size.height
            width = max(width, size.width + subviews[index][IndentKey.self])
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        let indices = order(subviews)
        for (n, index) in indices.enumerated() {
            let size = subviews[index].sizeThatFits(.unspecified)
            if n > 0 { y += subviews[indices[n - 1]].spacing.distance(to: subviews[index].spacing, along: .vertical) }
            subviews[index].place(at: CGPoint(x: bounds.minX + subviews[index][IndentKey.self], y: y), proposal: ProposedViewSize(size))
            y += size.height
        }
    }
}

/// Drives `customlayout/any`.
@Observable
public final class CustomLayoutModel {
    public var horizontal = true
    public init() {}
}

public enum CustomLayoutFixtures {
    public static let flow = Fixture("customlayout/flow", size: CGSize(width: 320, height: 160)) {
        FlowLayout {
            Text("One").probe("one")
            Text("Two").probe("two")
            Text("Three").probe("three")
            Text("Four").probe("four")
            Text("Five").probe("five")
            Color.red.frame(width: 60, height: 30).probe("box")
            Text("Six").probe("six")
        }
        .frame(width: 160)
        .probe("flow")
    }

    public static let radial = Fixture("customlayout/radial", size: CGSize(width: 240, height: 240)) {
        RadialLayout {
            Text("A").probe("a")
            Text("B").probe("b")
            Color.blue.frame(width: 20, height: 20).probe("c")
            Text("D").probe("d")
            Text("E").probe("e")
        }
        .frame(width: 160, height: 160)
        .probe("radial")
    }

    public static let values = Fixture("customlayout/values", size: CGSize(width: 240, height: 160)) {
        ValueLayout {
            Text("Low").probe("low")
            Text("High").layoutPriority(1).indent(20).probe("high")
            Color.green.frame(width: 40, height: 10).indent(8).probe("bar")
            Text("Last").probe("last")
        }
        .probe("values")
    }

    public static let any = Fixture(
        "customlayout/any", size: CGSize(width: 240, height: 120),
        model: { CustomLayoutModel() },
        steps: [FixtureStep("vertical") { $0.horizontal = false }, FixtureStep("horizontal") { $0.horizontal = true }]
    ) { model in
        let layout = model.horizontal ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 4))
        layout {
            Text("One").probe("one")
            Color.red.frame(width: 30, height: 20).probe("box")
            Text("Three").probe("three")
        }
        .probe("stack")
    }

    /// `GridLayout` as a layout value against the `Grid` view of the same rows (sw-custom-layout).
    public static let gridLayout = Fixture("customlayout/grid-layout", size: CGSize(width: 320, height: 220)) {
        VStack(spacing: 12) {
            AnyLayout(GridLayout(horizontalSpacing: 10, verticalSpacing: 6)) {
                GridRow {
                    Color.red.frame(width: 40, height: 20).probe("a")
                    Color.blue.frame(width: 60, height: 30).probe("b")
                }
                GridRow(alignment: .top) {
                    Text("One").probe("one")
                    Color.green.frame(width: 30, height: 40).probe("c")
                }
                Color.orange.frame(height: 8).probe("wide")
            }
            .probe("layout")
            Grid(horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Color.red.frame(width: 40, height: 20).probe("a2")
                    Color.blue.frame(width: 60, height: 30).probe("b2")
                }
                GridRow(alignment: .top) {
                    Text("One").probe("one2")
                    Color.green.frame(width: 30, height: 40).probe("c2")
                }
                Color.orange.frame(height: 8).probe("wide2")
            }
            .probe("grid")
        }
    }

    /// Alignment guides through containers, read by an overlay's alignment: what a custom
    /// layout answers without and with `explicitAlignment`, and what a `ZStack` and an `HStack`
    /// answer for their views' top guides.
    public static let guides = Fixture("customlayout/guides", size: CGSize(width: 520, height: 200)) {
        VStack(spacing: 20) {
            HStack(spacing: 16) {
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .top) { StepLayout { Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -6 }.probe("loneStep") }.probe("lone") }
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .top) {
                        StepLayout {
                            Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -4 }
                            Color.green.frame(width: 10, height: 20).alignmentGuide(.top) { _ in -12 }
                        }
                        .probe("pair")
                    }
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .top) {
                        StepLayout(top: 5) {
                            Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -4 }
                            Color.green.frame(width: 10, height: 20)
                        }
                        .probe("answered")
                    }
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .topLeading) {
                        StepLayout {
                            Color.blue.frame(width: 30, height: 10).alignmentGuide(.leading) { _ in -8 }
                            Color.green.frame(width: 10, height: 20)
                        }
                        .probe("oneOfTwo")
                    }
            }
            HStack(spacing: 16) {
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .top) {
                        ZStack(alignment: .leading) {
                            Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -4 }
                            Color.green.frame(width: 10, height: 20).alignmentGuide(.top) { _ in -12 }
                        }
                        .probe("zstack")
                    }
                Color.orange.frame(width: 80, height: 50)
                    .overlay(alignment: .top) {
                        HStack(spacing: 2) {
                            Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -6 }
                            Color.green.frame(width: 10, height: 20)
                        }
                        .probe("hstack")
                    }
            }
        }
        .probe("stack")
    }

    /// A layout's properties and spacing (`customlayout/properties`). Column 0: a divider and
    /// a spacer in a layout with no orientation, a vertical one and a horizontal one (the
    /// layout stacks its views downwards in each). Column 1: what a column gives a layout
    /// whose `spacing` is its views' merged, none, or an empty `ViewSpacing()`; between
    /// texts.
    public static let properties = Fixture("customlayout/properties", size: CGSize(width: 300, height: 260)) {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { kind in
                    Oriented(orientation: kind == 0 ? nil : (kind == 1 ? .vertical : .horizontal)) {
                        Color.red.frame(width: 30, height: 10)
                        Divider().probe("divider\(kind)")
                        Spacer().border(Color.blue).probe("spacer\(kind)")
                        Color.red.frame(width: 30, height: 10)
                    }
                    .frame(width: 100, height: 70)
                    .border(Color.gray)
                    .probe("oriented\(kind)")
                }
            }
            VStack(spacing: nil) {
                Text("Above").probe("above")
                SpacedLayout(mode: 0) { Text("First").probe("merged"); Color.green.frame(width: 40, height: 10) }
                Text("Between").probe("between1")
                SpacedLayout(mode: 1) { Text("Second").probe("none"); Color.green.frame(width: 40, height: 10) }
                Text("Between").probe("between2")
                SpacedLayout(mode: 2) { Text("Third").probe("empty"); Color.green.frame(width: 40, height: 10) }
                Text("Below").probe("below")
            }
            .probe("spaced")
        }
        .padding(10)
        .probe("stack")
    }

    /// What a text answers a layout that offers it little (`customlayout/proposals`): each
    /// layout is as wide as its text's answer (4 pt at least) and 6 pt taller, with the text
    /// drawn at its ideal size under a bar of the answered width.
    public static let proposals = Fixture("customlayout/proposals", size: CGSize(width: 300, height: 400)) {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<8, id: \.self) { kind in
                MeasuredProposalLayout(kind: kind) {
                    if kind == 6 { Text("A line of words to wrap").lineLimit(1) }
                    else if kind == 7 { Text("Fixed words to wrap").fixedSize(horizontal: false, vertical: true) }
                    else { Text("A line of words to wrap") }
                    Color.purple
                }
                .border(Color.orange)
                .probe("layout\(kind)")
                .frame(width: 280, height: 48, alignment: .topLeading)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    public static let all: [Fixture] = [flow, radial, values, any, gridLayout, guides, properties, proposals]
}

/// Stacks its views downwards with no spacing and says which orientation it has
/// (`customlayout/properties`).
struct OrientedLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 100, height: 70))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: 20))
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: 20))
            y += size.height + 2
        }
    }
}

/// The three orientations of `OrientedLayout` as types, since `layoutProperties` is static.
struct VerticalOrientedLayout: Layout {
    static var layoutProperties: LayoutProperties { var p = LayoutProperties(); p.stackOrientation = .vertical; return p }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { OrientedLayout().sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) { OrientedLayout().placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache) }
}

struct HorizontalOrientedLayout: Layout {
    static var layoutProperties: LayoutProperties { var p = LayoutProperties(); p.stackOrientation = .horizontal; return p }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { OrientedLayout().sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) { OrientedLayout().placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache) }
}

/// One of the three by its orientation.
struct Oriented<Content: View>: View {
    var orientation: Axis?
    @ViewBuilder var content: Content
    var body: some View {
        switch orientation {
        case .vertical?: VerticalOrientedLayout() { content }
        case .horizontal?: HorizontalOrientedLayout() { content }
        default: OrientedLayout() { content }
        }
    }
}

/// A column of its views with no gaps whose own spacing is the default (mode 0), none
/// (mode 1) or an empty `ViewSpacing()` (mode 2).
struct SpacedLayout: Layout {
    var mode: Int
    func spacing(subviews: Subviews, cache: inout Void) -> ViewSpacing {
        switch mode {
        case 1: return ViewSpacing.zero
        case 2: return ViewSpacing()
        default:
            var merged = ViewSpacing()
            for subview in subviews { merged.formUnion(subview.spacing) }
            return merged
        }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(0, +))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: .unspecified)
            y += size.height
        }
    }
}

/// Measures its first view with one proposal (0: zero; 1: no width; 2: no height; 3: 60 pt
/// wide and no height; 4: 60 by 0; 5: 20 pt wide, nothing given for the height; 6 and 7: zero
/// again) and answers that size, 4 pt wide at least and 6 pt taller. The text is placed at its
/// ideal size, 6 pt down, under the second view as a bar of the answered width.
struct MeasuredProposalLayout: Layout {
    var kind: Int
    private var offer: ProposedViewSize {
        switch kind {
        case 1: return ProposedViewSize(width: 0, height: nil)
        case 2: return ProposedViewSize(width: nil, height: 0)
        case 3: return ProposedViewSize(width: 60, height: 0)
        case 4: return ProposedViewSize(width: 60, height: 10)
        case 5: return ProposedViewSize(width: 20, height: nil)
        default: return .zero
        }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let size = subviews[0].sizeThatFits(offer)
        return CGSize(width: max(size.width, 4), height: size.height + 6)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let size = subviews[0].sizeThatFits(offer)
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: max(size.width, 4), height: 4))
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + 6), proposal: .unspecified)
    }
}
