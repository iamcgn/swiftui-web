// `scenePadding(_:)` as BackyardBirds titles its backyard cards: the system's default padding on
// the edges it names, as `padding(_:)` with no length gives.
import Testing
import SwiftUI

@Suite @MainActor struct ScenePaddingTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 200))
        return runtime.probeFrames
    }

    /// Measured on macOS 27.0.1 (`layout/scene-padding`): 20 pt on each edge named, the minimum
    /// placement the same, where the default padding is 16.
    @Test func scenePaddingIsTwentyPointsOnMacOS() {
        let scene = frames(Color.red.frame(width: 10, height: 10).scenePadding(.horizontal)._probe("p"))["p"]
        #expect(scene?.size == CGSize(width: 50, height: 10))
        let all = frames(Color.red.frame(width: 10, height: 10).scenePadding()._probe("p"))["p"]
        #expect(all?.size == CGSize(width: 50, height: 50))
        let minimum = frames(Color.red.frame(width: 10, height: 10).scenePadding(.minimum, edges: .vertical)._probe("p"))["p"]
        #expect(minimum?.size == CGSize(width: 10, height: 50))
        let plain = frames(Color.red.frame(width: 10, height: 10).padding()._probe("p"))["p"]
        #expect(plain?.size == CGSize(width: 42, height: 42))
        // The iOS profile keeps the default padding (not measured there).
        let phone = frames(Color.red.frame(width: 10, height: 10).scenePadding()._probe("p").environment(\.platformProfile, .iOS))["p"]
        #expect(phone?.size == CGSize(width: 42, height: 42))
    }
}
