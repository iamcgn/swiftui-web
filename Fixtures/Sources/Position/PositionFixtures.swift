// `position` (the view's centre at a point in its parent's space, taking the proposed size) and
// safe-area modifiers (`safeAreaInset`, `safeAreaPadding`, `ignoresSafeArea`).
import SwiftUI
import FixtureKit

public enum PositionFixtures {
    public static let position = Fixture("position/basic", size: CGSize(width: 320, height: 240), content: {
        VStack(spacing: 10) {
            ZStack {
                Color(white: 0.9)
                Color.red.frame(width: 40, height: 40).position(x: 50, y: 30).probe("inZStack")
                Color.blue.frame(width: 30, height: 30).position(CGPoint(x: 150, y: 60)).probe("point")
            }
            .frame(width: 200, height: 90)
            .probe("zstack")
            HStack(spacing: 10) {
                Text("Left").probe("left")
                Color.green.frame(width: 30, height: 30).position(x: 20, y: 20).probe("inHStack")
                Text("Right").probe("right")
            }
            .frame(height: 50)
            .probe("hstack")
            VStack(spacing: 4) {
                Text("Above").probe("above")
                Color.orange.frame(width: 30, height: 20).position(x: 40, y: 10).probe("inVStack")
                Text("Below").probe("below")
            }
            .probe("vstack")
        }
        .probe("stack")
    })

    /// Safe-area insets in a fixed box: plain content is laid out inside the reduced area, a
    /// scroll view keeps its frame and pads its content, `ignoresSafeArea` extends under the bar.
    public static let safeArea = Fixture("position/safe-area", size: CGSize(width: 400, height: 260), content: {
        HStack(spacing: 20) {
            VStack(spacing: 0) {
                Color.red.probe("plainContent")
            }
            .safeAreaInset(edge: .bottom) { Color.blue.frame(height: 30).probe("plainBar") }
            .frame(width: 100, height: 200)
            .probe("plain")
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { i in Color.green.opacity(i % 2 == 0 ? 1 : 0.5).frame(height: 30).probe("row\(i)") }
                }
                .probe("scrollContent")
            }
            .safeAreaInset(edge: .bottom) { Color.blue.frame(height: 30).probe("scrollBar") }
            .frame(width: 100, height: 200)
            .probe("scroll")
            VStack(spacing: 0) {
                Color.orange.probe("ignoringContent")
            }
            .ignoresSafeArea()
            .safeAreaInset(edge: .top, spacing: 0) { Color.blue.frame(height: 30).probe("ignoringBar") }
            .frame(width: 100, height: 200)
            .probe("ignoring")
        }
        .probe("row")
    })

    public static let safeAreaPadding = Fixture("position/safe-area-padding", size: CGSize(width: 320, height: 200), content: {
        HStack(spacing: 20) {
            Color.red.safeAreaPadding(20).frame(width: 100, height: 150).probe("padded")
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { i in Color.green.opacity(i % 2 == 0 ? 1 : 0.5).frame(height: 30).probe("prow\(i)") }
                }
                .probe("paddedScrollContent")
            }
            .safeAreaPadding(.vertical, 20)
            .frame(width: 100, height: 150)
            .probe("paddedScroll")
        }
        .probe("row")
    })

    /// `GeometryProxy.safeAreaInsets` (sw-safe-area): a reader under an inset extends into the
    /// safe area and reports it (38: the bar and the spacing), one ignoring the safe area reports
    /// none; the red bars are as tall (wide) as the reported insets.
    public static let safeAreaGeometry = Fixture("position/safe-area-geometry", size: CGSize(width: 320, height: 240), content: {
        HStack(spacing: 20) {
            GeometryReader { proxy in
                Color.red.frame(width: 40, height: max(1, proxy.safeAreaInsets.bottom)).probe("ignoringBar")
            }
            .ignoresSafeArea()
            .safeAreaInset(edge: .bottom) { Color.blue.frame(height: 30).probe("bar1") }
            .frame(width: 100, height: 200)
            .probe("ignoring")
            GeometryReader { proxy in
                Color.red.frame(width: 40, height: max(1, proxy.safeAreaInsets.bottom)).probe("insideBar")
            }
            .safeAreaInset(edge: .bottom) { Color.blue.frame(height: 30).probe("bar2") }
            .frame(width: 100, height: 200)
            .probe("inside")
            GeometryReader { proxy in
                Color.red.frame(width: max(1, proxy.safeAreaInsets.leading), height: 40).probe("topBar")
            }
            .ignoresSafeArea()
            .safeAreaInset(edge: .leading) { Color.blue.frame(width: 20).probe("bar3") }
            .frame(width: 60, height: 200)
            .probe("leading")
        }
    })

    /// A safe-area inset on a `ForEach` gives every element its own inset view (sw-safe-area),
    /// and content ignoring the safe area under insets on every edge extends on every edge.
    public static let safeAreaElements = Fixture("position/safe-area-elements", size: CGSize(width: 320, height: 220), content: {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 0) {
                ForEach(["Apple", "Banana"], id: \.self) { Text($0).probe($0.lowercased()) }
                    .safeAreaInset(edge: .bottom, spacing: 2) { Color.red.frame(height: 6) }
            }
            .frame(width: 100)
            .probe("stack")
            Color.blue.ignoresSafeArea().probe("blue")
                .safeAreaInset(edge: .top) { Color.red.frame(height: 10) }
                .safeAreaInset(edge: .bottom) { Color.red.frame(height: 10) }
                .safeAreaInset(edge: .leading) { Color.red.frame(width: 10) }
                .safeAreaInset(edge: .trailing) { Color.red.frame(width: 10) }
                .frame(width: 100, height: 100)
                .probe("edges")
        }
    })

    /// GeometryReader forms: where its views sit, what it reads in a background, and frames in
    /// named, local and global spaces under offsets, scales and padding (each reading drawn as
    /// a bar's size).
    public static let geometryForms = Fixture("position/geometry-forms", size: CGSize(width: 520, height: 260), content: {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                GeometryReader { _ in
                    Color.red.frame(width: 30, height: 20).probe("first")
                    Color.blue.frame(width: 14, height: 34).probe("second")
                }
                .frame(width: 80, height: 50).background(Color(white: 0.9)).probe("several")
                GeometryReader { proxy in
                    Color.red.frame(width: proxy.size.width + 20, height: proxy.size.height / 2).probe("larger")
                }
                .frame(width: 60, height: 50).background(Color(white: 0.9)).probe("overflow")
                Color.orange.frame(width: 70, height: 50)
                    .background(GeometryReader { proxy in Color.blue.frame(width: proxy.size.width / 2, height: proxy.size.height / 2).probe("inBackground") })
                Color.orange.frame(width: 70, height: 50)
                    .overlay(alignment: .bottomTrailing) {
                        GeometryReader { proxy in Color.blue.frame(width: proxy.size.width / 2, height: 10).probe("inOverlay") }.frame(height: 20)
                    }
                GeometryReader { proxy in
                    Color.green.frame(width: 20, height: 20).position(x: proxy.size.width, y: proxy.size.height).probe("positioned")
                }
                .frame(width: 60, height: 50).background(Color(white: 0.9))
                GeometryReader { proxy in
                    Color.purple.frame(width: proxy.frame(in: .local).width / 3, height: proxy.frame(in: .local).minY + 10).probe("local")
                }
                .padding(8).frame(width: 60, height: 50).background(Color(white: 0.9))
            }
            .probe("row1")
            HStack(spacing: 12) {
                // The reader's frame in a space named on an ancestor: its offset from the
                // ancestor is the bar's size.
                ForEach(0..<5, id: \.self) { index in
                    GeometryReader { proxy in
                        let frame = proxy.frame(in: .named("space"))
                        Color.blue.frame(width: max(1, frame.minX), height: max(1, frame.minY)).probe("named\(index)")
                    }
                    .frame(width: 30, height: 30)
                    .background(Color(white: 0.8))
                    .modifier(SpaceShift(index: index))
                    .frame(width: 80, height: 70, alignment: .topLeading)
                    .background(Color(white: 0.92))
                    .coordinateSpace(name: "space")
                }
            }
            .probe("row2")
            HStack(spacing: 12) {
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .global)
                    Color.red.frame(width: frame.minX / 10, height: frame.minY / 10).probe("global")
                }
                .frame(width: 60, height: 40).background(Color(white: 0.9))
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .named("missing"))
                    Color.red.frame(width: frame.minX / 10, height: frame.minY / 10).probe("missing")
                }
                .frame(width: 60, height: 40).background(Color(white: 0.9))
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .named("scaled"))
                    Color.red.frame(width: frame.width / 2, height: frame.height / 2).probe("inScaled")
                }
                .frame(width: 30, height: 20).scaleEffect(2).frame(width: 60, height: 40).background(Color(white: 0.9)).coordinateSpace(name: "scaled")
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .named("outerOfScale"))
                    Color.red.frame(width: frame.minX, height: frame.height / 2).probe("spaceInsideScale")
                }
                .frame(width: 30, height: 20).padding(.leading, 10).coordinateSpace(name: "outerOfScale").scaleEffect(1.5).frame(width: 60, height: 40).background(Color(white: 0.9))
            }
            .probe("row3")
        }
        .probe("stack")
    })

    /// Anchors read through geometry effects: a view's bounds and points under an offset, a
    /// scale and a turn, resolved in an overlay outside the effect (the outline drawn where the
    /// anchor says), and anchors resolved by a reader that is itself under an effect.
    public static let anchorForms = Fixture("position/anchor-forms", size: CGSize(width: 520, height: 300), content: {
        VStack(spacing: 20) {
            HStack(spacing: 16) {
                ForEach(0..<5, id: \.self) { index in
                    Color.orange.frame(width: 30, height: 20)
                        .anchorPreference(key: AnchorBoundsKey.self, value: .bounds) { $0 }
                        .modifier(AnchorShift(index: index))
                        .frame(width: 80, height: 70)
                        .background(Color(white: 0.92))
                        .overlayPreferenceValue(AnchorBoundsKey.self) { anchor in
                            GeometryReader { proxy in
                                if let anchor {
                                    let rect = proxy[anchor]
                                    Rectangle().stroke(Color.blue, lineWidth: 2).frame(width: rect.width, height: rect.height)
                                        .offset(x: rect.minX, y: rect.minY).probe("bounds\(index)")
                                }
                            }
                        }
                }
            }
            .probe("row1")
            HStack(spacing: 16) {
                // Points: the centre and the bottom trailing corner under a scale and a turn.
                ForEach(0..<3, id: \.self) { index in
                    Color.orange.frame(width: 30, height: 20)
                        .anchorPreference(key: AnchorPointsKey.self, value: .center) { [$0] }
                        .transformAnchorPreference(key: AnchorPointsKey.self, value: .bottomTrailing) { $0.append($1) }
                        .transformAnchorPreference(key: AnchorPointsKey.self, value: .point(CGPoint(x: 5, y: 0))) { $0.append($1) }
                        .modifier(AnchorShift(index: index + 2))
                        .frame(width: 80, height: 70)
                        .background(Color(white: 0.92))
                        .overlayPreferenceValue(AnchorPointsKey.self) { anchors in
                            GeometryReader { proxy in
                                ForEach(Array(anchors.enumerated()), id: \.offset) { item in
                                    let point = proxy[item.element]
                                    Color.blue.frame(width: 4, height: 4).offset(x: point.x - 2, y: point.y - 2).probe("point\(index)-\(item.offset)")
                                }
                            }
                        }
                }
                // The reader under an effect of its own: the overlay is scaled, and offset.
                ForEach(0..<2, id: \.self) { index in
                    Color.orange.frame(width: 30, height: 20)
                        .anchorPreference(key: AnchorBoundsKey.self, value: .bounds) { $0 }
                        .frame(width: 80, height: 70, alignment: .topLeading)
                        .background(Color(white: 0.92))
                        .overlayPreferenceValue(AnchorBoundsKey.self) { anchor in
                            GeometryReader { proxy in
                                if let anchor {
                                    let rect = proxy[anchor]
                                    Rectangle().stroke(Color.blue, lineWidth: 2).frame(width: rect.width, height: rect.height)
                                        .offset(x: rect.minX, y: rect.minY).probe("reader\(index)")
                                }
                            }
                            .modifier(AnchorShift(index: index == 0 ? 2 : 1))
                        }
                }
            }
            .probe("row2")
            HStack(spacing: 16) {
                // Layers built from a preference: several views, a lone view with a guide, and
                // content with a guide of its own.
                Color.orange.frame(width: 70, height: 40).preference(key: LayerCountKey.self, value: 2)
                    .overlayPreferenceValue(LayerCountKey.self, alignment: .bottomTrailing) { count in
                        Color.blue.frame(width: 45 * CGFloat(count), height: 16).probe("layerWide")
                        Color.green.frame(width: 16, height: 25 * CGFloat(count)).probe("layerTall")
                    }
                    .frame(width: 100, height: 60)
                Color.orange.frame(width: 70, height: 40).preference(key: LayerCountKey.self, value: 2)
                    .backgroundPreferenceValue(LayerCountKey.self, alignment: .topLeading) { count in
                        Color.blue.frame(width: 10 * CGFloat(count), height: 10).alignmentGuide(.leading) { _ in 8 }.probe("layerGuided")
                    }
                    .frame(width: 100, height: 60)
                Color.orange.frame(width: 70, height: 40).alignmentGuide(VerticalAlignment.center) { _ in 0 }.preference(key: LayerCountKey.self, value: 2)
                    .overlayPreferenceValue(LayerCountKey.self) { count in Color.blue.frame(width: 10 * CGFloat(count), height: 10).probe("layerOnGuide") }
                    .frame(width: 100, height: 60)
            }
            .probe("row3")
        }
        .probe("stack")
    })

    /// `GeometryProxy.bounds(of:)`: a named space's bounds in the reader's own coordinates,
    /// with the reader padded, moved, scaled and turned inside the space, and a name no
    /// ancestor has (a red mark).
    public static let boundsOf = Fixture("position/bounds-of", size: CGSize(width: 520, height: 110), content: {
        HStack(spacing: 16) {
            ForEach(0..<5, id: \.self) { index in
                GeometryReader { proxy in
                    if let rect = proxy.bounds(of: .named(index == 4 ? "nowhere" : "space")) {
                        Rectangle().stroke(Color.blue, lineWidth: 2).frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY).probe("bounds\(index)")
                    } else {
                        Color.red.frame(width: 6, height: 6).probe("bounds\(index)")
                    }
                }
                .frame(width: 30, height: 20)
                .background(Color.orange)
                .modifier(BoundsShift(index: index))
                .frame(width: 80, height: 70)
                .background(Color(white: 0.92))
                .coordinateSpace(.named("space"))
            }
        }
        .probe("stack")
    })

    public static let all: [Fixture] = [position, safeArea, safeAreaPadding, safeAreaGeometry, safeAreaElements, geometryForms, anchorForms, boundsOf]
}

/// How the reader of `position/geometry-forms` is moved inside its named space.
private struct SpaceShift: ViewModifier {
    var index: Int
    func body(content: Content) -> some View {
        switch index {
        case 0: content.padding(.leading, 20).padding(.top, 10)
        case 1: content.offset(x: 20, y: 10)
        case 2: content.padding(10).scaleEffect(1.5, anchor: .topLeading)
        case 3: content.position(x: 40, y: 30)
        default: content.padding(.leading, 20).rotationEffect(.degrees(90))
        }
    }
}

private struct AnchorBoundsKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct AnchorPointsKey: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []
    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) { value += nextValue() }
}

/// The effect over the anchored view of `position/anchor-forms`.
private struct AnchorShift: ViewModifier {
    var index: Int
    func body(content: Content) -> some View {
        switch index {
        case 0: content
        case 1: content.offset(x: 12, y: -8)
        case 2: content.scaleEffect(1.5, anchor: .topLeading)
        case 3: content.rotationEffect(.degrees(90))
        default: content.rotationEffect(.degrees(30)).scaleEffect(x: 1.5, y: 1)
        }
    }
}

private struct LayerCountKey: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

/// How the reader of `position/bounds-of` sits inside its named space.
private struct BoundsShift: ViewModifier {
    var index: Int
    func body(content: Content) -> some View {
        switch index {
        case 0: content.padding(.leading, 10)
        case 1: content.offset(x: 12, y: -8)
        case 2: content.scaleEffect(1.5)
        case 3: content.rotationEffect(.degrees(90))
        default: content
        }
    }
}
