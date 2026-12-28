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

    public static let all: [Fixture] = [scenePadding, hierarchy, darkHierarchy, angularSweeps, gradientForms, composedForms, gradientStrokes, canvasShadow, shadowRings, shadowStrokes, shadowBases, layerForms, gridAdaptiveUnbounded, gridUnboundedSections]
}
