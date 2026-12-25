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

    public static let darkHierarchy = Fixture("ios/drawing/hierarchy-dark", size: CGSize(width: 264, height: 128)) {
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

    public static let all: [Fixture] = [scenePadding, hierarchy, darkHierarchy]
}
