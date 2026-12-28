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

    public static let paddingDefault = Fixture("layout/padding-default", size: CGSize(width: 200, height: 100)) {
        Color.red.probe("inner").padding().probe("outer")
    }

    public static let paddingEdges = Fixture("layout/padding-edges", size: CGSize(width: 200, height: 100)) {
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

    public static let all: [Fixture] = [flexFrameOverflow, flexFrameUnsized, fixedStackCross, stackOffer, guideCrossing, viewThatFits, 
        rootCentering, paddingDefault, paddingEdges, spacingDefault, vstackSpacingDefault, divider, spacingFrames,
        hstackDistribution, hstackPriority, spacer, spacerMinLength, vstackAlignment, hstackAlignment,
        zstack, zstackFill, frameFixed, frameFlex, fixedSize, alignmentGuide, groupModifier,
        nestedStacks, hstackIdeal, scenePadding,
    ]
}
