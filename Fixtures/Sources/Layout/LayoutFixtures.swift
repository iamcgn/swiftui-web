// Layout fixtures: only Color, stacks, Spacer, Divider and layout modifiers, so they hold
// before text exists. Each also pins one undocumented constant (see PlatformMetrics).
import SwiftUI
import FixtureKit

/// A guide of the fixtures' own, at the leading edge unless a view says otherwise.
private enum GuideCrossingColumn: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[HorizontalAlignment.leading] }
}

private extension HorizontalAlignment {
    static let guideCrossingColumn = HorizontalAlignment(GuideCrossingColumn.self)
}

/// Answers half of what it is offered plus 30 on each axis, so offering it its own answer
/// gives a different size again; it places its subviews a quarter of the placement offer
/// wide and high, which shows what offer it was placed with (layout/stack-offer).
private struct HalfPlusThirtyLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: (proposal.width ?? 100) / 2 + 30, height: (proposal.height ?? 100) / 2 + 30)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let offer = ProposedViewSize(width: (proposal.width ?? 0) / 4, height: (proposal.height ?? 0) / 4)
        for subview in subviews { subview.place(at: bounds.origin, anchor: .topLeading, proposal: offer) }
    }
}

/// A layout that is as tall as it is offered, between two bounds; 10 wide when offered no width.
private struct ClampedHeightLayout: Layout {
    var least: CGFloat
    var most: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : 10 } ?? 10
        return CGSize(width: width, height: min(most, max(least, proposal.height ?? least)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews { subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// A layout that places its subviews at its origin and answers an explicit top only when it
/// is given one.
private struct GuideCrossingLayout: Layout {
    var top: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.reduce(CGSize.zero) { size, subview in
            let fit = subview.sizeThatFits(.unspecified)
            return CGSize(width: max(size.width, fit.width), height: max(size.height, fit.height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews { subview.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified) }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guide == .top ? top.map { bounds.minY + $0 } : nil
    }
}

public enum LayoutFixtures {
    static func box(_ color: Color, _ w: CGFloat, _ h: CGFloat) -> some View {
        color.frame(width: w, height: h)
    }

    public static let rootCentering = Fixture("layout/root-centering", size: CGSize(width: 200, height: 100)) {
        Color.red.frame(width: 50, height: 30).probe("box")
    }

    public static let paddingDefault = Fixture("layout/padding-default", size: CGSize(width: 200, height: 100)) { paddingDefaultBody() }

    @MainActor static func paddingDefaultBody() -> some View {
        Color.red.probe("inner").padding().probe("outer")
    }

    public static let paddingEdges = Fixture("layout/padding-edges", size: CGSize(width: 200, height: 100)) { paddingEdgesBody() }

    @MainActor static func paddingEdgesBody() -> some View {
        Color.red.probe("inner").padding(.leading, 30).padding(.vertical).padding(EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)).probe("outer")
    }

    public static let spacingDefault = Fixture("layout/spacing-default", size: CGSize(width: 300, height: 100)) {
        HStack {
            box(.red, 50, 50).probe("a")
            box(.blue, 50, 50).probe("b")
            box(.green, 50, 50).probe("c")
        }
        .probe("stack")
    }

    public static let vstackSpacingDefault = Fixture("layout/vstack-spacing-default", size: CGSize(width: 100, height: 300)) {
        VStack {
            box(.red, 50, 50).probe("a")
            box(.blue, 50, 50).probe("b")
        }
        .probe("stack")
    }

    public static let divider = Fixture("layout/divider", size: CGSize(width: 200, height: 200)) {
        VStack(spacing: 0) {
            box(.red, 100, 20).probe("a")
            Divider().probe("hdivider")
            HStack(spacing: 0) {
                box(.blue, 20, 60).probe("b")
                Divider().probe("vdivider")
                box(.green, 20, 60).probe("c")
            }
            .probe("hstack")
        }
        .probe("vstack")
    }

    /// Dividers under the modifiers apps use to colour them, on iOS (macOS: `layout/divider-forms`).
    @MainActor @ViewBuilder private static func styledDividers() -> some View {
        VStack(spacing: 14) {
            Divider().probe("plain")
            Divider().foregroundStyle(.red).probe("foregroundStyle")
            Divider().foregroundColor(.blue).probe("foregroundColor")
            Divider().tint(.red).probe("tint")
            Divider().background(Color.red).probe("background")
            Divider().overlay(Color.blue).probe("overlay")
            Divider().opacity(0.5).probe("opacity")
            Divider().frame(height: 4).background(Color.green).probe("tall")
            HStack(spacing: 14) {
                Divider().probe("vertical")
                Divider().foregroundStyle(.red).probe("verticalStyle")
                Divider().overlay(Color.blue).probe("verticalOverlay")
            }
            .frame(height: 30)
        }
        .padding(20)
        .probe("stack")
    }

    public static let iOSDividerStyled = Fixture("ios/divider/styled", size: CGSize(width: 200, height: 240)) { styledDividers() }.platform(.iOS)

    /// What a stack and a fixed frame do to the distances of the texts inside them: a row of
    /// texts, a row with a plain view among them, and texts in frames of a set height or width,
    /// each between dividers.
    public static let spacingFrames = Fixture("layout/spacing-frames", size: CGSize(width: 320, height: 540)) {
        VStack {
            Text("Above").probe("t1")
            HStack { Text("Left"); Color.red.frame(width: 10, height: 10); Text("Right") }.probe("mixed")
            Divider().probe("d1")
            Text("Below").frame(height: 40).probe("tall")
            Divider().probe("d2")
            HStack { Text("Left"); Text("Right") }.probe("texts")
            Divider().probe("d3")
            Text("Above").frame(width: 100).probe("wide")
            Divider().probe("d4")
            HStack { Text("Left"); Color.red.frame(width: 10, height: 10); Text("Right") }.frame(height: 40).probe("mixedTall")
            Divider().probe("d5")
            VStack { Text("Left"); Text("Right") }.probe("column")
            Divider().probe("d6")
            ZStack { Text("Left"); Text("Right") }.probe("layers")
            Divider().probe("d7")
            HStack { Spacer(); Color.red.frame(width: 10, height: 10) }.probe("plain")
            Divider().probe("d8")
            VStack { Color.red.frame(width: 10, height: 10); Text("Right") }.probe("colorFirst")
            Divider().probe("d9")
            VStack { Text("Left"); Color.red.frame(width: 10, height: 10) }.probe("textFirst")
            Divider().probe("d10")
            Text("Below").probe("t2")
        }
        .padding()
        .probe("stack")
    }

    public static let hstackDistribution = Fixture("layout/hstack-distribution", size: CGSize(width: 300, height: 100)) {
        HStack(spacing: 0) {
            Color.red.probe("a")
            Color.blue.frame(width: 50).probe("b")
            Color.green.probe("c")
        }
    }

    public static let hstackPriority = Fixture("layout/hstack-priority", size: CGSize(width: 300, height: 100)) {
        HStack(spacing: 0) {
            Color.red.frame(minWidth: 20).probe("a")
            Color.blue.frame(minWidth: 20).layoutPriority(1).probe("b")
            Color.green.frame(width: 60).probe("c")
        }
    }

    public static let spacer = Fixture("layout/spacer", size: CGSize(width: 300, height: 100)) {
        HStack {
            box(.red, 50, 50).probe("a")
            Spacer().probe("spacer")
            box(.blue, 50, 50).probe("b")
        }
        .probe("stack")
    }

    public static let spacerMinLength = Fixture("layout/spacer-min-length", size: CGSize(width: 300, height: 100)) {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                box(.red, 250, 20).probe("a")
                Spacer(minLength: 20).probe("s1")
                box(.blue, 100, 20).probe("b")
            }
            .probe("overflow")
            HStack(spacing: 0) {
                Spacer().probe("s2")
                box(.green, 40, 20).probe("c")
                Spacer().probe("s3")
            }
            .probe("balanced")
            Spacer().probe("vspacer")
        }
    }

    public static let vstackAlignment = Fixture("layout/vstack-alignment", size: CGSize(width: 300, height: 200)) {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                box(.red, 100, 20).probe("l1")
                box(.blue, 50, 20).probe("l2")
            }
            .probe("leading")
            VStack(alignment: .trailing, spacing: 4) {
                box(.red, 100, 20).probe("t1")
                box(.blue, 50, 20).probe("t2")
            }
            .probe("trailing")
        }
    }

    public static let hstackAlignment = Fixture("layout/hstack-alignment", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 4) {
                box(.red, 20, 60).probe("top1")
                box(.blue, 20, 30).probe("top2")
            }
            HStack(alignment: .bottom, spacing: 4) {
                box(.red, 20, 60).probe("bottom1")
                box(.blue, 20, 30).probe("bottom2")
            }
        }
    }

    public static let zstack = Fixture("layout/zstack", size: CGSize(width: 200, height: 200)) {
        ZStack(alignment: .bottomTrailing) {
            box(.red, 100, 100).probe("a")
            box(.blue, 30, 30).probe("b")
        }
        .probe("stack")
    }

    public static let zstackFill = Fixture("layout/zstack-fill", size: CGSize(width: 200, height: 200)) {
        ZStack(alignment: .topLeading) {
            Color.red.probe("fill")
            box(.blue, 30, 30).probe("b")
        }
    }

    public static let frameFixed = Fixture("layout/frame-fixed", size: CGSize(width: 200, height: 200)) {
        box(.red, 40, 40).probe("inner")
            .frame(width: 120, height: 80, alignment: .topLeading)
            .probe("outer")
    }

    public static let frameFlex = Fixture("layout/frame-flex", size: CGSize(width: 300, height: 300)) {
        VStack(spacing: 0) {
            box(.red, 40, 20).frame(minWidth: 100).probe("min")
            box(.red, 40, 20).frame(maxWidth: 200).probe("max")
            box(.red, 40, 20).frame(minWidth: 50, maxWidth: .infinity).probe("fill")
            box(.red, 40, 20).frame(idealWidth: 150).fixedSize().probe("ideal")
            Color.red.frame(maxWidth: 120, maxHeight: 20).probe("clampFlexible")
            box(.red, 250, 20).frame(maxWidth: 200).probe("overflow")
        }
    }

    public static let fixedSize = Fixture("layout/fixed-size", size: CGSize(width: 200, height: 200)) {
        VStack(spacing: 0) {
            Color.red.fixedSize().probe("both")
            Color.blue.fixedSize(horizontal: true, vertical: false).frame(height: 30).probe("horizontal")
        }
    }

    public static let alignmentGuide = Fixture("layout/alignment-guide", size: CGSize(width: 300, height: 200)) {
        VStack(alignment: .leading, spacing: 4) {
            box(.red, 100, 20).alignmentGuide(.leading) { $0[.trailing] }.probe("a")
            box(.blue, 50, 20).probe("b")
            box(.green, 30, 20).alignmentGuide(.leading) { $0.width / 2 }.probe("c")
        }
        .probe("stack")
    }

    public static let groupModifier = Fixture("layout/group-modifier", size: CGSize(width: 300, height: 100)) {
        HStack(spacing: 0) {
            Group {
                Color.red.probe("a")
                Color.blue.probe("b")
            }
            .frame(width: 50, height: 50)
            .padding(5)
            Color.green.probe("c")
        }
    }

    public static let nestedStacks = Fixture("layout/nested-stacks", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Color.red.probe("a")
                Color.blue.frame(width: 80).probe("b")
            }
            .padding(10)
            .probe("row")
            HStack {
                box(.green, 40, 40).probe("c")
                Spacer()
                box(.yellow, 40, 40).probe("d")
            }
            .frame(height: 60)
            .probe("bottom")
        }
    }

    public static let hstackIdeal = Fixture("layout/hstack-ideal", size: CGSize(width: 300, height: 200)) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                box(.red, 30, 30).probe("a")
                box(.blue, 40, 30).probe("b")
            }
            .probe("row")
            box(.green, 200, 10).probe("wide")
        }
        .probe("column")
    }

    /// ViewThatFits over a grid of widths and heights: the stack fits in 200, the fallback text
    /// takes 60 and 10 (nothing fits: the last child); vertically the stack fits 60 and the text
    /// takes 20; `in: .horizontal` ignores the height.
    public static let viewThatFits = Fixture("layout/view-that-fits", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits {
                HStack { Text("One"); Text("Two"); Text("Three") }.fixedSize().probe("wideStack")
                Text("One").fixedSize().probe("wideFallback")
            }
            .frame(width: 200, alignment: .leading).probe("wide")
            ViewThatFits {
                HStack { Text("One"); Text("Two"); Text("Three") }.fixedSize().probe("narrowStack")
                Text("One").fixedSize().probe("narrowFallback")
            }
            .frame(width: 60, alignment: .leading).probe("narrow")
            ViewThatFits {
                HStack { Text("One"); Text("Two"); Text("Three") }.fixedSize().probe("tinyStack")
                Text("One").fixedSize().probe("tinyFallback")
            }
            .frame(width: 10, alignment: .leading).probe("tiny")
            ViewThatFits(in: .vertical) {
                VStack { Text("One"); Text("Two") }.fixedSize().probe("tallStack")
                Text("Hello").fixedSize().probe("tallFallback")
            }
            .frame(height: 60, alignment: .top).probe("tall")
            ViewThatFits(in: .vertical) {
                VStack { Text("One"); Text("Two") }.fixedSize().probe("shortStack")
                Text("Hello").fixedSize().probe("shortFallback")
            }
            .frame(height: 20, alignment: .top).probe("short")
            ViewThatFits(in: .horizontal) {
                HStack { Text("One"); Text("Two") }.fixedSize().probe("axisStack")
                Text("One").fixedSize().probe("axisFallback")
            }
            .frame(width: 100, height: 8, alignment: .topLeading).probe("axis")
        }
        .padding(20)
        .probe("stack")
    }

    /// `scenePadding`: the scene's padding on every edge, on the edges named, the minimum
    /// placement, and the plain default padding beside them.
    public static let scenePadding = Fixture("layout/scene-padding", size: CGSize(width: 320, height: 120)) {
        HStack(alignment: .top, spacing: 8) {
            Color.red.frame(width: 20, height: 20).probe("allInner").scenePadding().probe("all")
            Color.blue.frame(width: 20, height: 20).probe("horizontalInner").scenePadding(.horizontal).probe("horizontal")
            Color.green.frame(width: 20, height: 20).probe("topInner").scenePadding(.top).probe("top")
            Color.orange.frame(width: 20, height: 20).probe("minimumInner").scenePadding(.minimum, edges: .all).probe("minimum")
            Color.purple.frame(width: 20, height: 20).probe("plainInner").padding().probe("plain")
        }
        .probe("row")
    }

    private static func guideCell<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        content().frame(width: 80, height: 50).background(Color.orange.opacity(0.3))
    }

    private static var guideBlue: some View { box(.blue, 30, 10) }
    private static var guideGreen: some View { box(.green, 10, 20) }

    /// Which explicit guides a stack hands on to whoever aligns it: an overlay or a frame asking
    /// for an edge (a to e, k, l), an outer stack asking for an edge (f) or for a guide of its
    /// own through a VStack, an HStack, a GroupBox and a ZStack (g to j), and two children with
    /// different values for that guide in one stack (m, n).
    /// What a stack offers a child when it places it: the share of the sizing pass, or the
    /// child's answer. Each `…Offer` marker is a quarter of the placement offer.
    public static let stackOffer = Fixture("layout/stack-offer", size: CGSize(width: 440, height: 420)) { stackOfferBody() }

    @MainActor static func stackOfferBody() -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                Color.red.frame(width: 112, height: 20)
                Color.blue.frame(width: 96, height: 20)
                HalfPlusThirtyLayout { Color.green.probe("hOffer") }
                    .background(Color.gray.opacity(0.3)).probe("hHalf")
            }
            .frame(height: 60).probe("hRow")
            HStack(spacing: 16) {
                HalfPlusThirtyLayout { Color.green.probe("pairOfferA") }
                    .background(Color.gray.opacity(0.3)).probe("pairA")
                HalfPlusThirtyLayout { Color.green.probe("pairOfferB") }
                    .background(Color.gray.opacity(0.3)).probe("pairB")
                Color.orange.frame(height: 20).probe("pairRest")
            }
            .frame(height: 60).probe("pairRow")
            HStack(spacing: 16) {
                VStack(spacing: 8) {
                    Color.red.frame(width: 20, height: 40)
                    Color.blue.frame(width: 20, height: 30)
                    HalfPlusThirtyLayout { Color.green.probe("vOffer") }
                        .background(Color.gray.opacity(0.3)).probe("vHalf")
                }
                .frame(width: 100).probe("vColumn")
                VStack(spacing: 8) {
                    HalfPlusThirtyLayout { Color.green.probe("framedOffer") }
                        .background(Color.gray.opacity(0.3)).probe("framedHalf")
                }
                .frame(width: 100, height: 120).probe("framedColumn")
                HalfPlusThirtyLayout { Color.green.probe("paddedOffer") }
                    .background(Color.gray.opacity(0.3)).probe("paddedHalf")
                    .padding(10).probe("padded")
            }
            .probe("columns")
        }
        .probe("stack")
    }

    /// A stack offered no size across its axis (under `fixedSize`, in a scroll view): what its
    /// flexible children are offered across once the stack knows its own cross size.
    /// A stack offered nothing across its axis offers its children its cross size
    /// (`layout/fixed-stack-cross`): here the children size themselves, and may not answer
    /// their own answer again (a custom layout, a grid, `ViewThatFits`, bounded flexible
    /// frames, lazy stacks, text, a nested stack with a spacer).
    /// Children of equal flexibility with different least sizes: which one a stack serves first.
    public static let stackFlexOrder = Fixture("layout/stack-flex-order", size: CGSize(width: 520, height: 240)) { stackFlexOrderBody() }

    /// A child that answers less to an endless offer than to none (`layout/stack-shrinking-order`):
    /// it counts as one of a fixed size, served where it stands among those and before any that
    /// can grow. Rows of 100 pt, the last two columns.
    public static let stackShrinkingOrder = Fixture("layout/stack-shrinking-order", size: CGSize(width: 340, height: 220)) {
        HStack(spacing: 20) {
            VStack(spacing: 8) {
                shrinkingRow { ShrinkingLayout(least: 20) { Color.red }.probe("a1"); Color.blue.frame(width: 10).probe("a2"); Color.green.frame(width: 10).probe("a3") }
                shrinkingRow { Color.blue.frame(width: 10).probe("b1"); ShrinkingLayout(least: 20) { Color.red }.probe("b2"); Color.green.frame(width: 10).probe("b3") }
                shrinkingRow { Color.blue.frame(width: 10).probe("c1"); Color.green.frame(width: 10).probe("c2"); ShrinkingLayout(least: 20) { Color.red }.probe("c3") }
                shrinkingRow { Color.green.frame(minWidth: 5, maxWidth: 15).probe("d1"); ShrinkingLayout(least: 20) { Color.red }.probe("d2") }
                shrinkingRow { Color.green.probe("e1"); ShrinkingLayout(least: 20) { Color.red }.probe("e2") }
                shrinkingRow { ShrinkingLayout(least: 30) { Color.red }.probe("f1"); Color.blue.frame(width: 10).probe("f2"); ShrinkingLayout(least: 20) { Color.orange }.probe("f3") }
            }
            VStack(spacing: 0) { Color.blue.frame(height: 10).probe("g1"); Color.green.frame(height: 10).probe("g2"); ShrinkingLayout(least: 20, axis: .vertical) { Color.red }.probe("g3") }
                .frame(width: 30, height: 100)
            VStack(spacing: 0) { ShrinkingLayout(least: 20, axis: .vertical) { Color.red }.probe("h1"); Color.blue.frame(height: 10).probe("h2"); Color.green.frame(height: 10).probe("h3") }
                .frame(width: 30, height: 100)
        }
    }
    /// `layout/stack-shrinking-order` on iOS.
    public static let iOSStackShrinkingOrder = Fixture("ios/layout/stack-shrinking-order", size: stackShrinkingOrder.size) { stackShrinkingOrder.content() }.platform(.iOS)

    @MainActor static func shrinkingRow(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 0) { content() }.frame(width: 100, height: 16)
    }

    /// Takes what it is offered, at least `least`, and nothing at all when offered everything.
    struct ShrinkingLayout: Layout {
        let least: CGFloat
        var axis: Axis = .horizontal
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let offer = axis == .horizontal ? proposal.width : proposal.height
            let length = offer == .infinity ? 0 : max(least, offer ?? least)
            return axis == .horizontal ? CGSize(width: length, height: proposal.height ?? 10) : CGSize(width: proposal.width ?? 10, height: length)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
        }
    }

    @MainActor static func stackFlexOrderBody() -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                VStack(spacing: 0) {
                    Color.red.probe("a1"); Color.orange.probe("a2"); Color.green.frame(minHeight: 40).probe("a3")
                }
                .frame(width: 30, height: 90).probe("a")
                VStack(spacing: 0) {
                    Color.green.frame(minHeight: 40).probe("b1"); Color.red.probe("b2"); Color.orange.probe("b3")
                }
                .frame(width: 30, height: 90).probe("b")
                VStack(spacing: 0) {
                    Color.green.frame(minHeight: 40).probe("d1"); Color.blue.frame(minHeight: 28).probe("d2"); Color.red.probe("d3")
                }
                .frame(width: 30, height: 90).probe("d")
                VStack(spacing: 0) {
                    Color.red.probe("e1"); Color.blue.frame(minHeight: 28).probe("e2"); Color.green.frame(minHeight: 40).probe("e3")
                }
                .frame(width: 30, height: 90).probe("e")
                VStack(spacing: 0) {
                    ClampedHeightLayout(least: 10, most: 50) { Color.red }.probe("g1")
                    ClampedHeightLayout(least: 45, most: 85) { Color.green }.probe("g2")
                }
                .frame(width: 30, height: 70).probe("g")
                VStack(spacing: 0) {
                    ClampedHeightLayout(least: 45, most: 85) { Color.green }.probe("h1")
                    ClampedHeightLayout(least: 10, most: 50) { Color.red }.probe("h2")
                }
                .frame(width: 30, height: 70).probe("h")
                VStack(spacing: 0) {
                    ClampedHeightLayout(least: 0, most: 1000) { Color.red }.probe("i1")
                    Color.green.frame(minHeight: 50).probe("i2")
                }
                .frame(width: 30, height: 90).probe("i")
                VStack(spacing: 0) {
                    Color.green.frame(minHeight: 50).probe("j1")
                    ClampedHeightLayout(least: 0, most: 1000) { Color.red }.probe("j2")
                }
                .frame(width: 30, height: 90).probe("j")
                VStack(spacing: 0) {
                    Color.red.probe("n1")
                    Color.orange.probe("n2")
                    HStack(spacing: 0) { Color.green.frame(height: 40); Color.blue.probe("nFree") }.probe("n3")
                }
                .frame(width: 30, height: 90).probe("n")
                VStack(spacing: 0) {
                    HStack(spacing: 0) { Color.green.frame(height: 40); Color.blue }.probe("o1")
                    Color.red.probe("o2")
                    Color.orange.probe("o3")
                }
                .frame(width: 30, height: 90).probe("o")
                VStack(spacing: 0) {
                    Color.green.frame(minHeight: 40).probe("q1"); Color.blue.frame(minHeight: 40).probe("q2"); Color.red.probe("q3")
                }
                .frame(width: 30, height: 90).probe("q")
            }
            HStack(spacing: 0) {
                Color.red.probe("k1"); Color.blue.frame(minWidth: 28).probe("k2"); Color.green.frame(minWidth: 40).probe("k3")
            }
            .frame(width: 90, height: 20).probe("k")
            HStack(spacing: 0) {
                Color.green.frame(minWidth: 40).probe("l1"); Color.red.probe("l2"); Color.orange.probe("l3")
            }
            .frame(width: 90, height: 20).probe("l")
        }
        .probe("stack")
    }

    public static let fixedStackCrossLayouts = Fixture("layout/fixed-stack-cross-layouts", size: CGSize(width: 520, height: 440)) {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 60)
                    HalfPlusThirtyLayout { Color.green }.probe("hHalf")
                }
                .fixedSize().probe("hHalfStack")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 120)
                    HalfPlusThirtyLayout { Color.green }.probe("hHalfTall")
                }
                .fixedSize().probe("hHalfTallStack")
                VStack(spacing: 4) {
                    Color.blue.frame(width: 60, height: 10)
                    HalfPlusThirtyLayout { Color.green }.probe("vHalf")
                }
                .fixedSize().probe("vHalfStack")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                        GridRow { Color.red.probe("gridCell"); Color.orange }
                        GridRow { Color.yellow; Color.green }
                    }
                    .probe("hGrid")
                }
                .fixedSize().probe("hGridStack")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    ViewThatFits(in: .vertical) {
                        Color.red.frame(width: 12, height: 60).probe("fitsTall")
                        Color.green.frame(width: 12, height: 20).probe("fitsShort")
                    }
                    .probe("hFits")
                }
                .fixedSize().probe("hFitsStack")
            }
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    Color.red.frame(minHeight: 15, maxHeight: 25).probe("hFlexMax")
                    Color.orange.frame(minHeight: 60).probe("hFlexMin")
                    Color.green.frame(maxHeight: .infinity).probe("hFlexInf")
                }
                .fixedSize().probe("hFlexStack")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    LazyVStack(spacing: 2) {
                        Color.red.frame(height: 8)
                        Color.orange.frame(height: 8)
                    }
                    .frame(width: 20).probe("hLazyV")
                    LazyHStack(spacing: 2) {
                        Color.red.frame(width: 8)
                        Color.orange.frame(width: 8).probe("lazyHCell")
                    }
                    .probe("hLazyH")
                }
                .fixedSize().probe("hLazyStack")
                VStack(spacing: 4) {
                    Color.blue.frame(width: 120, height: 10)
                    Text("Wrapping text that is wider than its sibling").probe("vText")
                    Text("Short").probe("vShort")
                }
                .fixedSize().probe("vTextStack")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    VStack(spacing: 0) {
                        Color.red.frame(width: 12, height: 6)
                        Spacer()
                        Color.orange.frame(width: 12, height: 6).probe("nestedBottom")
                    }
                    .probe("hNested")
                }
                .fixedSize().probe("hNestedStack")
            }
            ScrollView(.horizontal) {
                VStack(spacing: 4) {
                    Color.blue.frame(width: 60, height: 10)
                    HalfPlusThirtyLayout { Color.green }.frame(height: 20).probe("scrollHalf")
                    Grid(horizontalSpacing: 2) { GridRow { Color.red.probe("scrollGridCell"); Color.orange } }
                        .frame(height: 10).probe("scrollGrid")
                    ViewThatFits(in: .horizontal) {
                        Color.red.frame(width: 100, height: 8)
                        Color.green.frame(width: 30, height: 8)
                    }
                    .probe("scrollFits")
                }
                .probe("scrollColumn")
            }
            .frame(width: 200, height: 80).probe("scroll")
        }
        .probe("stack")
    }

    public static let fixedStackCross = Fixture("layout/fixed-stack-cross", size: CGSize(width: 460, height: 360)) { fixedStackCrossBody() }

    @MainActor static func fixedStackCrossBody() -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Color.red.frame(idealWidth: 20, idealHeight: 10).probe("s1")
                    Color.blue.frame(width: 10, height: 30).probe("s2")
                    Color.green.probe("s3")
                }
                .fixedSize().probe("hstack")
                VStack(spacing: 4) {
                    Color.red.frame(idealWidth: 20, idealHeight: 10).probe("v1")
                    Color.blue.frame(width: 30, height: 10)
                    Color.green.probe("v3")
                }
                .fixedSize().probe("vstack")
                ZStack {
                    Color.red.probe("zs1")
                    Color.blue.frame(width: 30, height: 20)
                }
                .fixedSize().probe("zstackFixed")
                HStack(spacing: 4) {
                    Color.red.frame(idealWidth: 20).probe("h1")
                    Color.blue.frame(width: 10, height: 30)
                }
                .fixedSize(horizontal: true, vertical: false).frame(height: 40).probe("hstackHorizontal")
                HStack(spacing: 4) {
                    Color.red.frame(idealWidth: 20).probe("hv1")
                    Color.blue.frame(width: 10, height: 30)
                }
                .fixedSize(horizontal: false, vertical: true).frame(width: 60).probe("hstackVertical")
            }
            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 40)
                    Divider().probe("divider")
                    Color.red.frame(minHeight: 5, maxHeight: 25).probe("capped")
                    Color.green.frame(width: 12).probe("wide")
                    Color.orange.aspectRatio(2, contentMode: .fit).probe("ratio")
                }
                .fixedSize().probe("mixed")
                VStack(spacing: 4) {
                    Color.blue.frame(width: 60, height: 10)
                    Divider().probe("vDivider")
                    Color.red.frame(height: 8).probe("vWide")
                    Color.orange.aspectRatio(2, contentMode: .fit).probe("vRatio")
                }
                .fixedSize().probe("vMixed")
                ZStack(alignment: .topLeading) {
                    Color.blue.frame(width: 40, height: 30)
                    Color.red.frame(maxWidth: 20, maxHeight: 50).probe("zCapped")
                    Color.green.frame(width: 60, height: 6).probe("zWide")
                }
                .fixedSize().probe("zMixed")
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 30)
                    VStack(spacing: 2) {
                        Color.red.probe("nested1")
                        Color.green.frame(width: 16, height: 6)
                    }
                    .probe("nested")
                }
                .fixedSize().probe("outer")
            }
            ScrollView {
                HStack(spacing: 4) {
                    Color.blue.frame(width: 10, height: 24)
                    Color.red.probe("scrolled")
                    Divider().probe("scrolledDivider")
                    Color.green.frame(width: 10)
                }
                .probe("scrollRow")
            }
            .frame(width: 200, height: 60).probe("scroll")
        }
        .probe("stack")
    }

    /// Flexible frames offered no size (under `fixedSize`, in a scroll view): the size the
    /// frame takes, and what its content is offered inside it.
    /// A flexible frame around content larger than its offer: which of the offer, the content
    /// and the frame's own bounds decides its size, and where the 100 pt box then puts it.
    public static let flexFrameOverflow = Fixture("layout/flex-frame-overflow", size: CGSize(width: 360, height: 320)) {
        VStack(spacing: 8) {
            Color.green.frame(width: 150, height: 12).probe("maxInfIn")
                .frame(maxWidth: .infinity, alignment: .topLeading).probe("maxInf")
                .frame(width: 100, height: 14).probe("maxInfBox")
            Color.orange.frame(width: 150, height: 12).probe("maxFiniteIn")
                .frame(maxWidth: 120, alignment: .leading).probe("maxFinite")
                .frame(width: 100, height: 14).probe("maxFiniteBox")
            Color.red.frame(width: 150, height: 12).probe("maxSmallIn")
                .frame(maxWidth: 60, alignment: .leading).probe("maxSmall")
                .frame(width: 100, height: 14).probe("maxSmallBox")
            Color.blue.frame(width: 150, height: 12).probe("minOnlyIn")
                .frame(minWidth: 50, alignment: .leading).probe("minOnly")
                .frame(width: 100, height: 14).probe("minOnlyBox")
            Color.purple.frame(width: 150, height: 12).probe("minMaxIn")
                .frame(minWidth: 50, maxWidth: .infinity, alignment: .leading).probe("minMax")
                .frame(width: 100, height: 14).probe("minMaxBox")
            Color.pink.frame(width: 150, height: 12).probe("minMaxFiniteIn")
                .frame(minWidth: 50, maxWidth: 120, alignment: .leading).probe("minMaxFinite")
                .frame(width: 100, height: 14).probe("minMaxFiniteBox")
            Color.teal.frame(minWidth: 150).frame(height: 12).probe("flexibleIn")
                .frame(maxWidth: .infinity, alignment: .leading).probe("flexible")
                .frame(width: 100, height: 14).probe("flexibleBox")
            Color.gray.frame(width: 40, height: 12).probe("narrowIn")
                .frame(minWidth: 150, alignment: .leading).probe("narrow")
                .frame(width: 100, height: 14).probe("narrowBox")
            HStack(spacing: 30) {
                Color.green.frame(width: 12, height: 70).probe("maxHeightIn")
                    .frame(maxHeight: .infinity, alignment: .top).probe("maxHeight")
                    .frame(width: 14, height: 40).probe("maxHeightBox")
                Color.orange.frame(width: 12, height: 70).probe("minHeightIn")
                    .frame(minHeight: 20, alignment: .top).probe("minHeight")
                    .frame(width: 14, height: 40).probe("minHeightBox")
                Color.red.frame(width: 12, height: 70).probe("bothIn")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).probe("both")
                    .frame(width: 8, height: 40).probe("bothBox")
            }
            .frame(height: 80)
        }
        .probe("stack")
    }

    public static let flexFrameUnsized = Fixture("layout/flex-frame-unsized", size: CGSize(width: 460, height: 300)) { flexFrameUnsizedBody() }

    @MainActor static func flexFrameUnsizedBody() -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Color.green.probe("minBothIn").frame(minWidth: 50, maxWidth: 80, minHeight: 30).fixedSize().probe("minBoth")
                Color.orange.probe("maxBothIn").frame(maxWidth: 30, maxHeight: 6).fixedSize().probe("maxBoth")
                Color.red.probe("minWidthIn").frame(minWidth: 40).fixedSize().probe("minWidth")
                Color.blue.probe("minHeightIn").frame(minHeight: 40).fixedSize().probe("minHeight")
                Color.purple.probe("idealIn").frame(idealWidth: 24, maxWidth: 60, idealHeight: 16).fixedSize().probe("ideal")
                Color.pink.probe("idealMinIn").frame(minWidth: 30, idealWidth: 20, minHeight: 8, idealHeight: 30, maxHeight: 20).fixedSize().probe("idealMin")
                Color.teal.probe("infinityIn").frame(maxWidth: .infinity, maxHeight: .infinity).fixedSize().probe("infinity")
            }
            HStack(spacing: 12) {
                Color.green.probe("horizontalIn").frame(minWidth: 50, minHeight: 30).fixedSize(horizontal: true, vertical: false).frame(height: 20).probe("horizontal")
                Color.orange.probe("verticalIn").frame(minWidth: 50, minHeight: 30).fixedSize(horizontal: false, vertical: true).frame(width: 20).probe("vertical")
                Color.red.frame(width: 12, height: 12).probe("alignedIn")
                    .frame(minWidth: 40, minHeight: 30, alignment: .bottomTrailing).fixedSize().probe("aligned")
                Text("Apple").probe("textIn").frame(minWidth: 60, minHeight: 30).fixedSize().probe("text")
                Color.blue.probe("paddedIn").padding(4).frame(minWidth: 40, minHeight: 20).fixedSize().probe("padded")
            }
            ScrollView {
                HStack(spacing: 12) {
                    Color.green.probe("scrollMinIn").frame(minHeight: 30).probe("scrollMin")
                    Color.orange.probe("scrollMaxIn").frame(maxHeight: 6).probe("scrollMax")
                    Color.red.probe("scrollIdealIn").frame(idealHeight: 16, maxHeight: 40).probe("scrollIdeal")
                }
                .probe("scrollRow")
            }
            .frame(width: 200, height: 50).probe("scroll")
            ScrollView(.horizontal) {
                VStack(spacing: 4) {
                    Color.green.probe("sideMinIn").frame(minWidth: 30).probe("sideMin")
                    Color.orange.probe("sideMaxIn").frame(maxWidth: 6).probe("sideMax")
                }
                .probe("sideColumn")
            }
            .frame(width: 200, height: 40).probe("sideScroll")
        }
        .probe("stack")
    }

    public static let guideCrossing = Fixture("layout/guide-crossing", size: CGSize(width: 400, height: 280)) {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Color.clear.frame(width: 80, height: 50).background(Color.orange.opacity(0.3)).overlay(alignment: .leading) {
                    VStack(spacing: 2) {
                        guideBlue.alignmentGuide(.leading) { _ in -6 }
                        guideGreen.alignmentGuide(.leading) { _ in -10 }
                    }.probe("a")
                }.probe("aCell")
                Color.clear.frame(width: 80, height: 50).background(Color.orange.opacity(0.3)).overlay(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        guideBlue.alignmentGuide(.leading) { _ in -6 }
                        guideGreen.alignmentGuide(.leading) { _ in -10 }
                    }.probe("b")
                }.probe("bCell")
                VStack(alignment: .leading, spacing: 2) {
                    guideBlue.alignmentGuide(.leading) { _ in -6 }
                    guideGreen
                }.probe("c").frame(width: 80, height: 50, alignment: .leading).background(Color.orange.opacity(0.3)).probe("cCell")
                HStack(alignment: .top, spacing: 4) {
                    GuideCrossingLayout { guideBlue.alignmentGuide(.top) { _ in -6 } }
                    GuideCrossingLayout(top: 10) { guideGreen }
                    box(.red, 20, 30)
                }.probe("d").frame(width: 80, height: 50, alignment: .top).background(Color.orange.opacity(0.3)).probe("dCell")
            }
            HStack(spacing: 10) {
                HStack(alignment: .top, spacing: 4) {
                    guideBlue.alignmentGuide(.top) { _ in -6 }
                    guideGreen
                }.probe("e").frame(width: 80, height: 50, alignment: .top).background(Color.orange.opacity(0.3)).probe("eCell")
                guideCell {
                    VStack(alignment: .leading, spacing: 2) {
                        box(.red, 4, 4).probe("fMark")
                        VStack(spacing: 2) {
                            guideBlue.alignmentGuide(.leading) { _ in -6 }
                            guideGreen.alignmentGuide(.leading) { _ in -10 }
                        }.probe("f")
                    }
                }
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("gMark")
                        VStack(spacing: 2) {
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                            guideGreen
                        }.probe("g")
                    }
                }
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("hMark")
                        HStack(spacing: 2) {
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                            guideGreen
                        }.probe("h")
                    }
                }
            }
            HStack(spacing: 10) {
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("iMark")
                        GroupBox {
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                            guideGreen
                        }.probe("i")
                    }
                }
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("jMark")
                        ZStack {
                            guideGreen
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                        }.probe("j")
                    }
                }
                Color.clear.frame(width: 80, height: 50).background(Color.orange.opacity(0.3)).overlay(alignment: .leading) {
                    HStack(spacing: 2) {
                        guideBlue.alignmentGuide(.leading) { _ in -6 }
                        guideGreen
                    }.probe("k")
                }.probe("kCell")
                Color.clear.frame(width: 80, height: 50).background(Color.orange.opacity(0.3)).overlay(alignment: .top) {
                    VStack(spacing: 2) {
                        guideBlue.alignmentGuide(.top) { _ in -6 }
                        guideGreen
                    }.probe("l")
                }.probe("lCell")
            }
            HStack(spacing: 10) {
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("mMark")
                        VStack(alignment: .leading, spacing: 2) {
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                            guideGreen.alignmentGuide(.guideCrossingColumn) { _ in 4 }
                        }.probe("m")
                    }
                }
                guideCell {
                    VStack(alignment: .guideCrossingColumn, spacing: 2) {
                        box(.red, 4, 4).probe("nMark")
                        HStack(spacing: 2) {
                            guideGreen.alignmentGuide(.guideCrossingColumn) { _ in 4 }
                            guideBlue.alignmentGuide(.guideCrossingColumn) { _ in 10 }
                            guideGreen
                        }.probe("n")
                    }
                }
            }
        }
    }

    /// A divider outside the plain stack case (`layout/divider-forms`): in a frame taller than
    /// its line, padded, under a foreground style and a tint, with a background and an overlay,
    /// faded, in a `ZStack`, upright in an `HStack` with frames, over black and blue grounds, and
    /// in the dark colour scheme.
    public static let dividerForms = Fixture("layout/divider-forms", size: CGSize(width: 300, height: 330)) {
        VStack(spacing: 0) {
            Divider().probe("tallLine").frame(width: 200, height: 20).probe("tall")
            Divider().padding(.horizontal, 20).frame(height: 20).probe("padded")
            Divider().foregroundStyle(Color.red).frame(height: 20)
            Divider().tint(Color.red).frame(height: 20)
            Divider().background(Color.red).frame(height: 20)
            Divider().overlay(Color.blue).frame(height: 20)
            Divider().opacity(0.5).frame(height: 20)
            Divider().frame(height: 6).background(Color.yellow).frame(height: 20).probe("six")
            ZStack { Divider().probe("inZStack") }.frame(width: 100, height: 20)
            HStack(spacing: 0) {
                Divider().probe("upright").frame(height: 30)
                Divider().frame(width: 10, height: 30).background(Color.yellow).probe("uprightWide")
                Divider().frame(height: 30).padding(.horizontal, 6)
                ZStack { Color.black; Divider() }.frame(width: 60, height: 30)
                ZStack { Color.blue; Divider() }.frame(width: 60, height: 30)
                ZStack { Color.white; Divider() }.frame(width: 60, height: 30)
            }
            .frame(height: 40)
            .probe("row")
            ZStack { Color.black; Divider() }.frame(height: 30).environment(\.colorScheme, .dark)
            ZStack { Color.gray; Divider() }.frame(height: 30).environment(\.colorScheme, .dark)
            Divider().scaleEffect(x: 0.5, y: 6).frame(height: 20)
        }
        .frame(width: 300)
        .probe("stack")
    }

    /// `containerRelativeFrame` (`layout/container-relative-frame`): with no scroll view around
    /// it, and in scroll views: the whole length, a count with a span and spacing, a closure,
    /// both axes, an alignment, content margins and safe area padding on the scroll view.
    public static let containerRelativeFrame = Fixture("layout/container-relative-frame", size: CGSize(width: 400, height: 380)) { containerRelativeFrameBody() }

    @MainActor static func containerRelativeFrameBody() -> some View {
        VStack(spacing: 6) {
            Color.red.frame(height: 10).containerRelativeFrame(.horizontal) { length, _ in length / 2 }.probe("rootHalf")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(0..<6, id: \.self) { i in
                        Color.blue.frame(height: 20).containerRelativeFrame(.horizontal, count: 3, spacing: 10).probe("third\(i)")
                    }
                }
            }
            .frame(width: 320).probe("thirds")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { i in
                        Color.green.frame(height: 20).containerRelativeFrame(.horizontal, count: 4, span: 2, spacing: 10).probe("span\(i)")
                    }
                }
            }
            .frame(width: 320).probe("spans")
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    Color.orange.frame(height: 20).containerRelativeFrame(.horizontal).probe("whole")
                    Color.purple.frame(height: 20).containerRelativeFrame(.horizontal) { length, axis in axis == .horizontal ? length * 0.4 : 5 }.probe("closure")
                }
            }
            .frame(width: 320).probe("wholes")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Color.teal.frame(height: 20).containerRelativeFrame(.horizontal, count: 2, spacing: 10).probe("margin\(i)")
                    }
                }
            }
            .contentMargins(.horizontal, 20).frame(width: 320).probe("margins")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Color.pink.frame(height: 20).containerRelativeFrame(.horizontal, count: 2, spacing: 10).probe("pad\(i)")
                    }
                }
            }
            .safeAreaPadding(.horizontal, 20).frame(width: 320).probe("padded")
            HStack(spacing: 10) {
                ScrollView {
                    Color.blue.containerRelativeFrame([.horizontal, .vertical]) { length, _ in length / 2 }.probe("bothHalf")
                }
                .frame(width: 120, height: 80).probe("both")
                ScrollView {
                    Color.green.frame(width: 30, height: 20).probe("alignedInner").containerRelativeFrame(.horizontal, alignment: .trailing).probe("aligned")
                    Color.red.frame(width: 30, height: 20).probe("verticalInner").containerRelativeFrame(.vertical, alignment: .bottom).probe("verticalOnly")
                }
                .frame(width: 120, height: 80).probe("alignments")
                ScrollView([.horizontal, .vertical]) {
                    Color.orange.containerRelativeFrame([.horizontal, .vertical], count: 2, spacing: 0).probe("quarter")
                }
                .frame(width: 100, height: 80).probe("twoAxes")
            }
            VStack(spacing: 0) {
                Color.gray.frame(height: 10).containerRelativeFrame(.horizontal, count: 4, span: 3, spacing: 8).probe("rootSpan")
            }
            .frame(width: 200).probe("narrowParent")
        }
        .scrollIndicators(.hidden)
        .probe("stack")
    }

    /// Padding forms outside the earlier fixtures (`layout/padding-forms`): negative lengths
    /// (a view drawn past its frame, a size that would go below zero), padding larger than
    /// the room, nil lengths on named edges, insets with mixed signs, and alignment guides
    /// (implicit and explicit) read through padding.
    public static let paddingForms = Fixture("layout/padding-forms", size: CGSize(width: 440, height: 300)) { paddingFormsBody() }

    @MainActor static func paddingFormsBody() -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Color.red.frame(width: 40, height: 30).probe("negInner").padding(-8).probe("neg").border(.black)
                Color.blue.frame(width: 20, height: 20).probe("underInner").padding(-15).probe("under").border(.black)
                Color.green.frame(width: 40, height: 30).probe("mixedInner")
                    .padding(EdgeInsets(top: -6, leading: 12, bottom: 4, trailing: -10)).probe("mixed").border(.black)
                Color.orange.frame(width: 30, height: 30).probe("nilInner").padding(.horizontal, nil).probe("nilLength").border(.black)
                Color.purple.frame(width: 30, height: 30).padding([]).probe("noEdges").border(.black)
                Color.pink.frame(width: 30, height: 30).padding(.all, 0).probe("zero").border(.black)
            }
            HStack(spacing: 14) {
                Color.red.probe("tightInner").padding(30).probe("tightPadded").frame(width: 40, height: 40).probe("tight").border(.black)
                Color.blue.probe("exactInner").padding(20).probe("exactPadded").frame(width: 40, height: 40).border(.black)
                Color.green.frame(minWidth: 10, minHeight: 10).probe("minInner").padding(20).probe("minPadded").frame(width: 40, height: 40).border(.black)
                Color.orange.probe("growInner").padding(-10).probe("growPadded").frame(width: 40, height: 40).border(.black)
                Color.purple.probe("oneEdgeInner").padding(.leading, 50).probe("oneEdgePadded").frame(width: 40, height: 40).border(.black)
            }
            HStack(alignment: .bottom, spacing: 14) {
                Color.red.frame(width: 20, height: 30).probe("plainBottom")
                Color.blue.frame(width: 20, height: 20).padding(.bottom, 8).probe("paddedBottom").border(.black)
                Color.green.frame(width: 20, height: 20).alignmentGuide(.bottom) { $0[.bottom] - 5 }.probe("guideInner")
                    .padding(.bottom, 8).probe("guidePadded").border(.black)
                Color.orange.frame(width: 20, height: 20).alignmentGuide(.bottom) { $0[.bottom] - 5 }
                    .padding(.top, 8).probe("guidePaddedTop").border(.black)
                Color.purple.frame(width: 20, height: 20).alignmentGuide(.bottom) { $0[.bottom] - 5 }
                    .padding(-4).probe("guideNegative").border(.black)
                Color.pink.frame(width: 20, height: 20).padding(.bottom, 8).alignmentGuide(.bottom) { $0[.bottom] - 5 }.probe("guideOutside").border(.black)
            }
            HStack(spacing: 14) {
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { Color.red.frame(width: 10, height: 10).padding(.leading, 6).padding(.top, 3).probe("cornerPadded") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .bottomTrailing) { Color.red.frame(width: 10, height: 10).padding(-4).probe("cornerNegative") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .center) { Color.red.frame(width: 10, height: 10).padding(.leading, 20).probe("centerPadded") }
            }
        }
        .probe("stack")
    }

    /// Alignment guide forms outside the earlier fixtures (`layout/guide-forms`): guides in
    /// overlays, backgrounds, a ZStack and a frame; a guide set twice; a guide read from
    /// another guide; guides on both axes; an explicit guide through a frame, an offset and
    /// a fixed size; the other guides of a view with one explicit guide.
    public static let guideForms = Fixture("layout/guide-forms", size: CGSize(width: 460, height: 300)) {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Color.gray.frame(width: 60, height: 40).probe("o1")
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -6 }.alignmentGuide(.top) { _ in -4 }.probe("overlayIn") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .bottomTrailing) { GuideBox(.red).alignmentGuide(.trailing) { $0[.leading] }.alignmentGuide(.bottom) { $0[.top] }.probe("overlayOut") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .center) { GuideBox(.red).alignmentGuide(HorizontalAlignment.center) { $0[.leading] }.probe("overlayCenter") }
                Color.gray.frame(width: 60, height: 40)
                    .background(alignment: .top) { GuideBox(.red).alignmentGuide(.top) { $0[.bottom] }.probe("backgroundAbove") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .leading) { GuideBox(.red).alignmentGuide(.trailing) { _ in 0 }.probe("otherGuide") }
            }
            HStack(spacing: 14) {
                // The outer of two guides for one alignment wins; a guide can read the one inside.
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -5 }.alignmentGuide(.leading) { _ in -20 }.probe("twice") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -5 }.alignmentGuide(.leading) { $0[.leading] - 10 }.probe("chained") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -5 }.alignmentGuide(.top) { $0[.leading] }.probe("crossRead") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { $0[explicit: .leading] ?? -30 }.probe("explicitNone") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -5 }.alignmentGuide(.leading) { ($0[explicit: .leading] ?? -30) * 2 }.probe("explicitSome") }
            }
            HStack(spacing: 14) {
                // What carries an explicit guide outwards.
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.frame(width: 30, height: 20, alignment: .trailing).probe("throughFrame").border(.black) }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.padding(4).probe("throughPadding").border(.black) }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.offset(x: 5, y: 5).probe("throughOffset") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.fixedSize().probe("throughFixedSize") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.background(Color.yellow).probe("throughBackground") }
                Color.gray.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { GuideBox(.red).alignmentGuide(.leading) { _ in -8 }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).probe("throughFlexible") }
            }
            HStack(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    Color.gray.frame(width: 60, height: 40).probe("z1")
                    GuideBox(.red).alignmentGuide(.leading) { _ in -10 }.alignmentGuide(.top) { _ in 6 }.probe("z2")
                    GuideBox(.blue).alignmentGuide(.leading) { _ in 12 }.probe("z3")
                }
                .probe("zstack").border(.black)
                ZStack(alignment: .bottomTrailing) {
                    Color.gray.frame(width: 60, height: 40)
                    GuideBox(.red).alignmentGuide(.trailing) { $0.width + 10 }.alignmentGuide(.bottom) { $0.height + 10 }.probe("z4")
                }
                .probe("zstackGrown").border(.black)
                GuideBox(.red).alignmentGuide(.leading) { _ in -10 }.alignmentGuide(.top) { _ in -6 }
                    .frame(width: 60, height: 40, alignment: .topLeading).probe("frameGuide").border(.black)
                GuideBox(.red).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.alignmentGuide(VerticalAlignment.center) { $0.height }
                    .frame(width: 60, height: 40).probe("frameCenter").border(.black)
                GuideBox(.red).alignmentGuide(.trailing) { _ in 0 }
                    .frame(minWidth: 60, minHeight: 40, alignment: .trailing).probe("frameFlexible").border(.black)
            }
        }
        .probe("stack")
    }

    /// The 16 by 12 box of `layout/guide-forms`.
    struct GuideBox: View {
        let color: Color
        init(_ color: Color) { self.color = color }
        var body: some View { color.frame(width: 16, height: 12) }
    }

    /// `fixedSize` forms outside the earlier fixtures (`layout/fixed-size-forms`): frames with
    /// ideals and limits under it, one axis at a time, a fixed size larger than the room, a
    /// padded view fixed, and an aspect ratio under it.
    public static let fixedSizeForms = Fixture("layout/fixed-size-forms", size: CGSize(width: 460, height: 260)) {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Color.red.frame(idealWidth: 40, idealHeight: 24).fixedSize().probe("ideal")
                Color.blue.frame(minWidth: 20, idealWidth: 40, maxWidth: 80, minHeight: 10, idealHeight: 24, maxHeight: 50).fixedSize().probe("ranged")
                Color.purple.frame(idealWidth: 40).fixedSize(horizontal: true, vertical: false).frame(height: 30).probe("horizontal")
                Color.pink.frame(idealHeight: 20).fixedSize(horizontal: false, vertical: true).frame(width: 30).probe("vertical")
                Color.gray.frame(idealWidth: 40, idealHeight: 24).fixedSize(horizontal: false, vertical: false).frame(width: 20, height: 20).probe("neither")
            }
            HStack(spacing: 14) {
                Color.red.frame(idealWidth: 60, idealHeight: 20).fixedSize().probe("overInner").frame(width: 30, height: 30).probe("over").border(.black)
                Color.blue.frame(idealWidth: 60, idealHeight: 20).fixedSize().frame(width: 30, height: 30, alignment: .leading).probe("overLeading").border(.black)
                    .padding(.trailing, 30)
                Color.green.frame(idealWidth: 30, idealHeight: 20).padding(5).fixedSize().probe("padded").border(.black)
                Color.orange.aspectRatio(2, contentMode: .fit).fixedSize().probe("aspect")
                Color.purple.aspectRatio(2, contentMode: .fit).frame(idealWidth: 40).fixedSize().probe("aspectIdeal")
                Color.pink.frame(idealWidth: 40).aspectRatio(2, contentMode: .fit).fixedSize().probe("idealAspect")
            }
            HStack(spacing: 14) {
                Color.orange.fixedSize().frame(width: 40, height: 40).probe("defaultInFrame").border(.black)
            }
        }
        .probe("stack")
    }

    /// Padding around text: wrapping inside horizontal padding, baselines through vertical
    /// padding. The widths the texts come to are ones the text metrics already hold.
    public static let paddingText = Fixture("layout/padding-text", size: CGSize(width: 520, height: 540)) {
        let paragraph = TextMetricsRequests.paragraph
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Text(paragraph).probe("wrapH").padding(.horizontal, 25).probe("wrapHPadded").frame(width: 200, alignment: .topLeading).border(.gray).probe("wrapHBox")
                Text(paragraph).probe("wrapLeading").padding(.leading, 66).probe("wrapLeadingPadded").frame(width: 200, alignment: .topLeading).border(.gray)
            }
            HStack(alignment: .top, spacing: 10) {
                Text(paragraph).probe("wrapAll").padding(30).probe("wrapAllPadded").frame(width: 260, alignment: .topLeading).border(.gray).probe("wrapAllBox")
                Text(paragraph).probe("negative").padding(.horizontal, -25).probe("negativePadded").frame(width: 100, alignment: .topLeading).border(.gray).padding(.leading, 30)
            }
            Text(paragraph).probe("free").padding(.horizontal, 20).probe("freePadded").border(.gray).fixedSize()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Hello").probe("b0")
                Text("Hello").probe("b1Text").padding(.vertical, 12).probe("b1").border(.gray)
                Text("Hello").probe("b2Text").padding(.top, 20).probe("b2").border(.gray)
                Text("Hello").probe("b3Text").padding(.bottom, 20).probe("b3").border(.gray)
                Text("Top").probe("b4Text").padding(-4).probe("b4").border(.gray)
                Text("Hello").padding(8).background(.yellow).probe("b5Inner").padding(8).probe("b5").border(.gray)
            }
            .probe("firstRow")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(paragraph).probe("f1Text").padding(10).probe("f1").frame(width: 140).border(.gray)
                Text("Hello").probe("f2")
                Text(paragraph).probe("f3Text").frame(width: 100).padding(.bottom, 8).probe("f3").border(.gray)
            }
            .probe("firstParagraphs")
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(paragraph).probe("l1Text").padding(10).probe("l1").frame(width: 140).border(.gray)
                Text("Hello").probe("l2")
                Text(paragraph).probe("l3Text").frame(width: 100).padding(.bottom, 8).probe("l3").border(.gray)
            }
            .probe("lastParagraphs")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
    }

    /// `aspectRatio` on views that are not images (`layout/aspect-ratio-forms`). Row 0: a
    /// colour at 2:1 fitting and filling a 60 × 60 box, at 1:2 the same, and with no ratio
    /// given (the colour has none of its own). Row 1: a 40 × 20 fixed view with a ratio of 1
    /// fitting and filling, a ratio on a text, a ratio offered a width only (`fixedSize`
    /// vertically) and offered nothing. Row 2: ratios in a row sharing 300 pt, a ratio of
    /// zero and a negative one, and `scaledToFill` in a clipped box.
    public static let aspectRatioForms = Fixture("layout/aspect-ratio-forms", size: CGSize(width: 440, height: 260)) {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Color.red.aspectRatio(2, contentMode: .fit).probe("wideFit").frame(width: 60, height: 60).border(.gray)
                Color.red.aspectRatio(2, contentMode: .fill).probe("wideFill").frame(width: 60, height: 60).border(.gray)
                Color.blue.aspectRatio(0.5, contentMode: .fit).probe("tallFit").frame(width: 60, height: 60).border(.gray)
                Color.blue.aspectRatio(0.5, contentMode: .fill).probe("tallFill").frame(width: 60, height: 60).border(.gray)
                Color.green.aspectRatio(contentMode: .fit).probe("noneFit").frame(width: 60, height: 40).border(.gray)
                Color.green.aspectRatio(contentMode: .fill).probe("noneFill").frame(width: 60, height: 40).border(.gray)
            }
            .padding(.vertical, 20)
            HStack(spacing: 12) {
                Color.orange.frame(width: 40, height: 20).aspectRatio(1, contentMode: .fit).probe("fixedFit").frame(width: 60, height: 50).border(.gray)
                Color.orange.frame(width: 40, height: 20).aspectRatio(1, contentMode: .fill).probe("fixedFill").frame(width: 60, height: 50).border(.gray)
                Color.orange.frame(width: 40, height: 20).aspectRatio(contentMode: .fit).probe("fixedOwn").frame(width: 60, height: 50).border(.gray)
                Color.purple.aspectRatio(2, contentMode: .fit).fixedSize(horizontal: false, vertical: true).probe("widthOnly").frame(width: 60, height: 50).border(.gray)
                Color.purple.aspectRatio(2, contentMode: .fit).fixedSize().probe("unoffered").frame(width: 60, height: 50).border(.gray)
                Color.purple.frame(minWidth: 20, minHeight: 30).aspectRatio(2, contentMode: .fit).probe("minimums").frame(width: 60, height: 50).border(.gray)
            }
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Color.red.aspectRatio(1, contentMode: .fit).probe("rowA")
                    Color.blue.aspectRatio(2, contentMode: .fit).probe("rowB")
                    Color.green.aspectRatio(0.5, contentMode: .fit).probe("rowC")
                }
                .frame(width: 180, height: 60).border(.gray).probe("row")
                Color.teal.aspectRatio(0, contentMode: .fit).probe("zero").frame(width: 50, height: 40).border(.gray)
                Color.teal.aspectRatio(-2, contentMode: .fit).probe("negative").frame(width: 50, height: 40).border(.gray)
                Color.pink.frame(width: 30, height: 30).scaledToFill().probe("scaledFill").frame(width: 60, height: 40).clipped().border(.gray)
            }
        }
        .probe("stack")
    }

    /// How far a `layoutPriority` reaches (`layout/priority-reach`): each row is 100 wide, a red
    /// view of priority 1 inside a modifier or a container beside a blue colour of none. Where
    /// the priority reaches the row the red takes everything, elsewhere they share.
    public static let priorityReach = Fixture("layout/priority-reach", size: CGSize(width: 300, height: 260)) {
        let p = Color.red.layoutPriority(1)
        HStack(alignment: .top, spacing: 30) {
            VStack(spacing: 8) {
                HStack(spacing: 2) { p.probe("plain"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.padding(1).probe("padding"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.frame(maxWidth: .infinity).probe("frame"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.fixedSize(horizontal: false, vertical: true).probe("fixed"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.position(x: 5, y: 5).probe("position"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.safeAreaPadding(1).probe("safe"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.border(.black).probe("border"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.background(.yellow).probe("background"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.offset(y: 1).probe("offset"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.opacity(0.5).probe("opacity"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { p.layoutPriority(0).probe("again"); Color.blue }.frame(width: 100, height: 10)
            }
            VStack(spacing: 8) {
                HStack(spacing: 2) { VStack { p }.probe("stackOne"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { VStack(spacing: 0) { p; p }.probe("stackTwo"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { VStack { ForEach(0..<1, id: \.self) { _ in p } }.probe("stackEach"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { VStack { p.padding(1) }.probe("stackPadded"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { Group { p }.probe("group"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { AnyView(p).probe("any"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { AnyLayout(HStackLayout()) { p }.probe("layout"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { Grid { p }.probe("grid"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { ViewThatFits { p }.probe("fits"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { LazyVStack { p.frame(height: 10) }.probe("lazy"); Color.blue }.frame(width: 100, height: 10)
                HStack(spacing: 2) { GeometryReader { _ in p }.probe("geometry"); Color.blue }.frame(width: 100, height: 10)
            }
        }
        .probe("stack")
    }

    /// `layout/priority-reach` on iOS.
    public static let iOSPriorityReach = Fixture("ios/layout/priority-reach", size: priorityReach.size) { priorityReach.content() }.platform(.iOS)

    /// Layout priorities in a pile (`layout/pile-priority`), each pile in a bordered box of its
    /// own size. Row 0: a colour of priority 1 under a wide box; a box of priority 1 over a
    /// colour without one, in a frame larger than it; two of priority 1 of different shapes
    /// and one of -1; two negative ones. Row 1: at the top leading corner with a guide on the
    /// largest priority; bottom trailing with a guide on the other; a priority inside a
    /// padding, which hides it; a `ZStackLayout`. Row 2: in a row beside a colour; `fixedSize`
    /// around a pile with a colour of priority 1 and one with a box of priority 1.
    public static let pilePriority = Fixture("layout/pile-priority", size: CGSize(width: 460, height: 320)) {
        VStack(spacing: 24) {
            HStack(spacing: 30) {
                ZStack { Color.red.layoutPriority(1).probe("a1"); Color.blue.frame(width: 90, height: 10).probe("a2") }.probe("a").frame(width: 60, height: 40)
                ZStack { Color.orange.probe("b1"); Color.blue.frame(width: 30, height: 20).layoutPriority(1).probe("b2") }.probe("b").border(.black).frame(width: 60, height: 40)
                ZStack {
                    Color.red.frame(width: 30, height: 40).layoutPriority(1).probe("c1")
                    Color.blue.frame(width: 50, height: 20).layoutPriority(1).probe("c2")
                    Color.green.frame(width: 80, height: 6).layoutPriority(-1).probe("c3")
                }.probe("c").border(.black)
                ZStack { Color.red.frame(width: 30, height: 40).layoutPriority(-1).probe("d1"); Color.blue.frame(width: 50, height: 20).layoutPriority(-2).probe("d2") }.probe("d").border(.black)
            }
            HStack(spacing: 30) {
                ZStack(alignment: .topLeading) {
                    Color.red.frame(width: 30, height: 40).alignmentGuide(.leading) { _ in 12 }.layoutPriority(2).probe("e1")
                    Color.blue.frame(width: 50, height: 20).layoutPriority(2).probe("e2")
                    Color.green.opacity(0.5).frame(width: 60, height: 60).probe("e3")
                }.probe("e").border(.black)
                ZStack(alignment: .bottomTrailing) {
                    Color.red.frame(width: 40, height: 40).layoutPriority(1).probe("f1")
                    Color.blue.frame(width: 20, height: 20).alignmentGuide(.bottom) { _ in 10 }.probe("f2")
                }.probe("f").border(.black)
                ZStack { Color.red.frame(width: 20, height: 30).layoutPriority(1).padding(4).probe("g1"); Color.blue.frame(width: 50, height: 10).probe("g2") }.probe("g").border(.black)
                ZStackLayout(alignment: .top) { Color.red.frame(width: 30, height: 30).layoutPriority(1).probe("h1"); Color.blue.frame(width: 50, height: 10).probe("h2") }.probe("h").border(.black)
            }
            HStack(spacing: 30) {
                HStack(spacing: 4) {
                    ZStack { Color.red.frame(width: 100, height: 20).probe("i1"); Color.blue.layoutPriority(1).probe("i2") }.probe("i")
                    Color.green.probe("iBeside")
                }.frame(width: 84, height: 30)
                ZStack { Color.red.layoutPriority(1).probe("j1"); Color.blue.frame(width: 40, height: 6).probe("j2") }.fixedSize().probe("j")
                ZStack { Color.red.probe("k1"); Color.blue.frame(width: 40, height: 16).layoutPriority(1).probe("k2"); Color.green.frame(maxWidth: 10).probe("k3") }.fixedSize().probe("k")
            }
        }
        .probe("stack")
    }

    /// `layout/pile-priority` on iOS.
    public static let iOSPilePriority = Fixture("ios/layout/pile-priority", size: pilePriority.size) { pilePriority.content() }.platform(.iOS)

    /// The default distances of a row of a text and a box (`layout/spacing-mixed`), in three text
    /// styles: below and above a box, a text and another such row, and in a grid row.
    public static let spacingMixed = Fixture("layout/spacing-mixed", size: CGSize(width: 640, height: 320)) {
        let box = Color.red.frame(width: 12, height: 6), blue = Color.blue.frame(width: 6, height: 6)
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array([Font.caption2, .body, .title2].enumerated()), id: \.offset) { index, font in
                let t = Text("Hello").font(font), n = "\(index)"
                VStack { box; HStack { t; blue }.probe("a" + n); box.probe("b" + n); t.probe("c" + n) }
                VStack { t; HStack { t; blue }.probe("d" + n); HStack { blue; t }.probe("e" + n); t.probe("f" + n) }
                VStack { box; Grid { GridRow { t; blue } }.probe("g" + n); box.probe("h" + n); ZStack { blue; t }.probe("i" + n); box.probe("j" + n) }
            }
        }
        .probe("stack")
    }

    /// `layout/spacing-mixed` on iOS.
    public static let iOSSpacingMixed = Fixture("ios/layout/spacing-mixed", size: spacingMixed.size) { spacingMixed.content() }.platform(.iOS)

    /// The default distances around views that hold others (`layout/spacing-reach`), between
    /// boxes: containers of nothing or of spacers, down and across, then containers and
    /// modifiers around a text, over a box and a text.
    public static let spacingReach = Fixture("layout/spacing-reach", size: CGSize(width: 480, height: 420)) {
        let box = Color.red.frame(width: 12, height: 6), t = Text("A")
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 24) {
                VStack { box; HStack { }.probe("emptyRow"); box.probe("emptyRowAfter") }
                VStack { box; ZStack { }.probe("emptyPile"); box.probe("emptyPileAfter") }
                VStack { box; Grid { }.probe("emptyGrid"); box.probe("emptyGridAfter") }
                VStack { box; LazyVStack { }.frame(width: 10).probe("emptyLazy"); box.probe("emptyLazyAfter") }
                VStack { box; SpacingReachLayout { }.probe("emptyLayout"); box.probe("emptyLayoutAfter") }
                VStack { box; HStack { Spacer() }.frame(width: 20).probe("spacerRow"); box.probe("spacerRowAfter") }
                VStack { box; VStack { Spacer() }.frame(height: 12).probe("spacerColumn"); box.probe("spacerColumnAfter") }
                VStack { box; ZStack { Spacer() }.frame(width: 12, height: 12).probe("spacerPile"); box.probe("spacerPileAfter") }
            }
            HStack(alignment: .top, spacing: 24) {
                HStack { box; HStack { }.probe("emptyRowH"); box.probe("emptyRowHAfter") }
                HStack { box; ZStack { }.probe("emptyPileH"); box.probe("emptyPileHAfter") }
                HStack { box; Grid { }.probe("emptyGridH"); box.probe("emptyGridHAfter") }
                HStack { box; LazyVStack { }.frame(width: 10).probe("emptyLazyH"); box.probe("emptyLazyHAfter") }
                HStack { box; SpacingReachLayout { }.probe("emptyLayoutH"); box.probe("emptyLayoutHAfter") }
            }
            HStack(alignment: .top, spacing: 24) {
                VStack { box; HStack { t; box }.probe("row"); box.probe("rowAfter"); t.probe("rowText") }
                VStack { box; VStack { box; t }.probe("column"); box.probe("columnAfter"); t.probe("columnText") }
                VStack { box; Grid { GridRow { t } }.probe("grid"); box.probe("gridAfter"); t.probe("gridText") }
                VStack { box; Grid { GridRow { box }; GridRow { t } }.probe("gridColour"); box.probe("gridColourAfter"); t.probe("gridColourText") }
                VStack { box; GridLayout() { GridRow { t } }.probe("gridLayout"); box.probe("gridLayoutAfter"); t.probe("gridLayoutText") }
                VStack { box; SpacingReachLayout { t }.probe("one"); box.probe("oneAfter"); t.probe("oneText") }
                VStack { box; LazyVStack { t }.frame(width: 20).probe("lazy"); box.probe("lazyAfter"); t.probe("lazyText") }
            }
            HStack(alignment: .top, spacing: 24) {
                VStack { box; LazyVGrid(columns: [GridItem()]) { t }.frame(width: 20).probe("lazyGrid"); box.probe("lazyGridAfter"); t.probe("lazyGridText") }
                VStack { box; VStack { t; Spacer() }.frame(height: 30).probe("columnSpacer"); box.probe("columnSpacerAfter"); t.probe("columnSpacerText") }
                VStack { box; t.padding(.bottom, 3).probe("padBottom"); box.probe("padBottomAfter"); t.probe("padBottomText") }
                VStack { box; t.padding(.horizontal, 3).probe("padSides"); box.probe("padSidesAfter"); t.probe("padSidesText") }
                VStack { box; t.frame(height: 24).probe("tall"); box.probe("tallAfter"); t.probe("tallText") }
                VStack { box; t.frame(maxHeight: 16).probe("growing"); box.probe("growingAfter"); t.probe("growingText") }
            }
        }
        .probe("stack")
    }

    /// `layout/spacing-reach` on iOS.
    public static let iOSSpacingReach = Fixture("ios/layout/spacing-reach", size: spacingReach.size) { spacingReach.content() }.platform(.iOS)

    /// The default distances of symbols, empty texts and positioned views (`layout/spacing-symbols`).
    /// Row 0: a box, a symbol and a box, at five sizes, for a circle and a minus sign.
    /// Row 1: a circle at both image scales, resizable, beside texts, over another. Row 2: an empty
    /// text between boxes, between texts and across, a positioned box between texts.
    public static let spacingSymbols = Fixture("layout/spacing-symbols", size: CGSize(width: 640, height: 360)) {
        let box = Color.red.frame(width: 8, height: 6)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 6) {
                ForEach(["circle", "minus"], id: \.self) { name in
                    ForEach([13, 17, 20, 28, 34] as [CGFloat], id: \.self) { size in
                        VStack { box; Image(systemName: name).font(.system(size: size)).probe("\(name)\(Int(size))"); box.probe("\(name)\(Int(size))Below") }
                    }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                VStack { box; Image(systemName: "circle").imageScale(.small).probe("small"); box.probe("smallBelow") }
                VStack { box; Image(systemName: "circle").imageScale(.large).probe("large"); box.probe("largeBelow") }
                VStack { box; Image(systemName: "star").resizable().frame(width: 12).probe("resizable"); box.probe("resizableBelow") }.frame(height: 60)
                VStack { Text("Hello"); Image(systemName: "circle").probe("texts"); Text("Hello").probe("textsBelow") }
                VStack { Image(systemName: "circle"); Image(systemName: "circle").probe("pair"); box.probe("pairBelow") }
                VStack { box; HStack { Image(systemName: "circle"); box }.probe("row"); Text("Hello").probe("rowBelow") }
            }
            HStack(alignment: .top, spacing: 12) {
                VStack { box; Text("").probe("empty"); box.probe("emptyBelow") }
                VStack { Text("Hello"); Text("").probe("emptyTexts"); Text("Hello").probe("emptyTextsBelow") }
                HStack { box; Text("").probe("emptyAcross"); box.probe("emptyAcrossAfter") }
                VStack { Text("Hello"); Text("Hello").position(x: 20, y: 8).frame(width: 40).probe("position"); Text("Hello").probe("positionBelow") }.frame(height: 80)
            }
        }
        .probe("stack")
    }

    /// `layout/spacing-symbols` on iOS.
    public static let iOSSpacingSymbols = Fixture("ios/layout/spacing-symbols", size: spacingSymbols.size) { spacingSymbols.content() }.platform(.iOS)

    public static let all: [Fixture] = [spacingSymbols, iOSSpacingSymbols, spacingMixed, iOSSpacingMixed, priorityReach, iOSPriorityReach, pilePriority, iOSPilePriority, spacingReach, iOSSpacingReach, iOSDividerStyled, stackShrinkingOrder, iOSStackShrinkingOrder, stackFlexOrder, fixedStackCrossLayouts, flexFrameOverflow, flexFrameUnsized, fixedStackCross, stackOffer, guideCrossing, paddingText, viewThatFits, dividerForms, containerRelativeFrame, 
        rootCentering, paddingDefault, paddingEdges, paddingForms, guideForms, fixedSizeForms, spacingDefault, vstackSpacingDefault, divider, spacingFrames,
        hstackDistribution, hstackPriority, spacer, spacerMinLength, vstackAlignment, hstackAlignment,
        zstack, zstackFill, frameFixed, frameFlex, fixedSize, alignmentGuide, groupModifier,
        nestedStacks, hstackIdeal, scenePadding, aspectRatioForms,
    ]
}

/// A layout as large as its first subview (5 x 5 without one) that leaves its spacing to the
/// default (`layout/spacing-reach`).
struct SpacingReachLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? CGSize(width: 5, height: 5)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
}
