import SwiftUI
import FixtureKit

/// iOS counterparts of drawing and layout fixtures whose values differ by platform.
public enum IOSDrawingFixtures {
    /// `scenePadding` on iOS: every edge, the edges named, the minimum placement, and the plain
    /// default padding beside them (`layout/scene-padding` on macOS).
    public static let scenePadding = Fixture("ios/drawing/scene-padding", size: CGSize(width: 320, height: 120)) {
        HStack(alignment: .top, spacing: 8) {
            Color.red.frame(width: 20, height: 20).probe("allInner").scenePadding().probe("all")
            Color.blue.frame(width: 20, height: 20).probe("horizontalInner").scenePadding(.horizontal).probe("horizontal")
            Color.green.frame(width: 20, height: 20).probe("topInner").scenePadding(.top).probe("top")
            Color.orange.frame(width: 20, height: 20).probe("minimumInner").scenePadding(.minimum, edges: .all).probe("minimum")
            Color.purple.frame(width: 20, height: 20).probe("plainInner").padding().probe("plain")
        }
        .probe("row")
    }.platform(.iOS)

    /// The hierarchical levels on iOS: under red, under blue, under no style, and the levels of a
    /// colour itself (`gradient/hierarchy` on macOS).
    public static let hierarchy = Fixture("ios/drawing/hierarchy", size: CGSize(width: 264, height: 128)) {
        hierarchyRows()
    }.platform(.iOS)

    public static let darkHierarchy = Fixture("ios/dark/hierarchy", size: CGSize(width: 264, height: 128)) {
        hierarchyRows()
    }.platform(.iOS).colorScheme(.dark)

    @MainActor @ViewBuilder static func hierarchyRows() -> some View {
        VStack(spacing: 8) {
            GradientFixtures.Levels().foregroundStyle(.red).probe("red")
            GradientFixtures.Levels().foregroundStyle(.blue).probe("blue")
            GradientFixtures.Levels().probe("plain")
            HStack(spacing: 8) {
                Rectangle().fill(Color.red).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.secondary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.tertiary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.quaternary).frame(width: 40, height: 20)
                Rectangle().fill(Color.red.quinary).frame(width: 40, height: 20)
            }
            .probe("ofColor")
        }
    }

    /// The Mac's drawing and lazy grid fixtures on an iPhone, the same views: a fixture named
    /// `ios/drawing/x` draws what the Mac's `x` does (`canvas-shadow` is `canvas/shadow`).
    public static let angularSweeps = Fixture("ios/drawing/angular-sweeps", size: GradientFixtures.angularSweeps.size) { GradientFixtures.angularSweeps.content() }.platform(.iOS)
    public static let gradientForms = Fixture("ios/drawing/gradient-forms", size: GradientFixtures.forms.size) { GradientFixtures.forms.content() }.platform(.iOS)
    public static let composedForms = Fixture("ios/drawing/composed-forms", size: ShapeFixtures.composedForms.size) { ShapeFixtures.composedForms.content() }.platform(.iOS)
    public static let gradientStrokes = Fixture("ios/drawing/gradient-strokes", size: CanvasFixtures.gradientStrokes.size) { CanvasFixtures.gradientStrokes.content() }.platform(.iOS)
    public static let canvasShadow = Fixture("ios/drawing/canvas-shadow", size: CanvasFixtures.shadow.size) { CanvasFixtures.shadow.content() }.platform(.iOS)
    public static let shadowRings = Fixture("ios/drawing/shadow-rings", size: EffectsFixtures.shadowRings.size) { EffectsFixtures.shadowRings.content() }.platform(.iOS)
    public static let shadowStrokes = Fixture("ios/drawing/shadow-strokes", size: EffectsFixtures.shadowStrokes.size) { EffectsFixtures.shadowStrokes.content() }.platform(.iOS)
    public static let shadowBases = Fixture("ios/drawing/shadow-bases", size: PaintFixtures.shadowBases.size) { PaintFixtures.shadowBases.content() }.platform(.iOS)
    public static let layerForms = Fixture("ios/drawing/layer-forms", size: PaintFixtures.layerForms.size) { PaintFixtures.layerForms.content() }.platform(.iOS)
    public static let gridAdaptiveUnbounded = Fixture("ios/lazy/grid-adaptive-unbounded", size: LazyPinnedFixtures.gridAdaptiveUnbounded.size) { LazyPinnedFixtures.gridAdaptiveUnbounded.content() }.platform(.iOS)
    public static let gridUnboundedSections = Fixture("ios/lazy/grid-unbounded-sections", size: LazyPinnedFixtures.gridUnboundedSections.size) { LazyPinnedFixtures.gridUnboundedSections.content() }.platform(.iOS)

    public static let gradientOptions = Fixture("ios/drawing/gradient-options", size: CanvasTiledFixtures.gradientOptions.size) { CanvasTiledFixtures.gradientOptions.content() }.platform(.iOS)
    public static let shapeCorners = Fixture("ios/drawing/shape-corners", size: ShapeFixtures.corners.size) { ShapeFixtures.corners.content() }.platform(.iOS)
    public static let maskEffects = Fixture("ios/drawing/mask-effects", size: EffectsFixtures.maskEffects.size) { EffectsFixtures.maskEffects.content() }.platform(.iOS)
    public static let gradientCorners = Fixture("ios/drawing/gradient-corners", size: GradientFixtures.corners.size) { GradientFixtures.corners.content() }.platform(.iOS)
    public static let alphaThreshold = Fixture("ios/drawing/alpha-threshold", size: CanvasFixtures.alphaThreshold.size) { CanvasFixtures.alphaThreshold.content() }.platform(.iOS)
    public static let meshForms = Fixture("ios/drawing/mesh-forms", size: GradientFixtures.meshForms.size) { GradientFixtures.meshForms.content() }.platform(.iOS)
    public static let nested = Fixture("ios/drawing/nested", size: EffectsFixtures.nested.size) { EffectsFixtures.nested.content() }.platform(.iOS)
    /// Views faded inside their shadow, and one faded outside it: on an iPhone the first kind
    /// is punched out of its shadow (iOS 27.2).
    public static let shadow = Fixture("ios/drawing/shadow-faded", size: CGSize(width: 360, height: 220)) {
        VStack(spacing: 40) {
            HStack(spacing: 50) {
                Color.gray.frame(width: 60, height: 60).opacity(0.5).shadow(radius: 6).probe("faded")
                Circle().fill(Color.blue).frame(width: 60, height: 60).opacity(0.3).shadow(color: .red, radius: 4, x: 6).probe("offset")
                Color.green.frame(width: 60, height: 60).shadow(radius: 6).opacity(0.5).probe("outside")
            }
            HStack(spacing: 50) {
                Color.orange.frame(width: 60, height: 60).opacity(0.5).shadow(color: .black, radius: 0, x: 8).probe("hard")
                RoundedRectangle(cornerRadius: 12).fill(Color.purple).frame(width: 60, height: 60).opacity(0.8).shadow(color: .black, radius: 10).probe("rounded")
                Color.red.frame(width: 60, height: 60).opacity(0.5).shadow(radius: 3).shadow(color: .blue, radius: 8, x: -6).probe("twice")
            }
        }
        .probe("stack")
    }
    .platform(.iOS)

    /// More views faded inside a shadow (`ios/drawing/shadow-faded-more`): a faded group of
    /// two views, of overlapping views, a shape whose colour is translucent with no `opacity`,
    /// a translucent colour view, padding and an offset between the fade and the shadow, and
    /// a faded view with an opaque background.
    public static let shadowFadedMore = Fixture("ios/drawing/shadow-faded-more", size: CGSize(width: 400, height: 220)) {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                HStack(spacing: 8) { Color.blue.frame(width: 26, height: 60); Color.green.frame(width: 26, height: 60) }
                    .opacity(0.5).shadow(radius: 6).probe("group")
                ZStack { Color.blue.frame(width: 40, height: 40).offset(x: -10, y: -10); Color.green.frame(width: 40, height: 40).offset(x: 10, y: 10) }
                    .frame(width: 60, height: 60).opacity(0.5).shadow(radius: 6).probe("overlap")
                Circle().fill(Color.red.opacity(0.5)).frame(width: 60, height: 60).shadow(radius: 6).probe("translucentShape")
                Color.gray.opacity(0.5).frame(width: 60, height: 60).shadow(radius: 6).probe("translucentColour")
            }
            HStack(spacing: 40) {
                Color.orange.frame(width: 44, height: 44).opacity(0.5).padding(8).shadow(radius: 6).probe("padded")
                Color.purple.frame(width: 60, height: 60).opacity(0.5).offset(x: 6).shadow(radius: 6).probe("moved")
                Color.red.frame(width: 40, height: 40).opacity(0.5).frame(width: 60, height: 60).background(Color.yellow).shadow(radius: 6).probe("backed")
                Color.gray.frame(width: 60, height: 60).opacity(0.5).compositingGroup().shadow(radius: 6).probe("grouped")
            }
        }
        .probe("stack")
    }
    .platform(.iOS)

    /// Safe-area insets at the sides and inset views of a size of their own
    /// (`ios/layout/safe-area-sides`): a short view with a tall leading or trailing inset, and
    /// top insets narrower and wider than the view.
    public static let safeAreaSides = Fixture("ios/layout/safe-area-sides", size: CGSize(width: 400, height: 140)) {
        HStack(alignment: .top, spacing: 16) {
            Color.blue.frame(width: 40, height: 20).probe("leadView")
                .safeAreaInset(edge: .leading) { Color.red.frame(width: 10) }
                .probe("lead").frame(width: 80, height: 100).border(Color.gray)
            Color.blue.frame(width: 40, height: 20).probe("trailView")
                .safeAreaInset(edge: .trailing) { Color.red.frame(width: 10, height: 60) }
                .probe("trail").frame(width: 80, height: 100).border(Color.gray)
            Color.blue.frame(width: 40, height: 20).probe("narrowView")
                .safeAreaInset(edge: .top) { Color.red.frame(width: 20, height: 10) }
                .probe("narrow").frame(width: 80, height: 100).border(Color.gray)
            Color.blue.frame(width: 40, height: 20).probe("wideView")
                .safeAreaInset(edge: .top) { Color.red.frame(width: 70, height: 10) }
                .probe("wide").frame(width: 80, height: 100).border(Color.gray)
        }
        .probe("row")
    }
    .platform(.iOS)

    public static let semanticStyles = Fixture("ios/drawing/semantic-styles", size: PaintFixtures.semanticStyles.size) { PaintFixtures.semanticStyles.content() }.platform(.iOS)
    public static let styleLevels = Fixture("ios/drawing/style-levels", size: PaintFixtures.styleLevels.size) { PaintFixtures.styleLevels.content() }.platform(.iOS)
    public static let effectCorners = Fixture("ios/drawing/effect-corners", size: EffectsFixtures.corners.size) { EffectsFixtures.corners.content() }.platform(.iOS)
    public static let safeAreaElements = Fixture("ios/layout/safe-area-elements", size: PositionFixtures.safeAreaElements.size) { PositionFixtures.safeAreaElements.content() }.platform(.iOS)
    public static let all: [Fixture] = [scenePadding, hierarchy, darkHierarchy, angularSweeps, gradientForms, composedForms, gradientStrokes, canvasShadow, shadowRings, shadowStrokes, shadowBases, layerForms, gridAdaptiveUnbounded, gridUnboundedSections, gradientOptions, shapeCorners, nested, shadow, maskEffects, gradientCorners, alphaThreshold, meshForms, semanticStyles, styleLevels, effectCorners, safeAreaElements, shadowFadedMore, safeAreaSides]
}
