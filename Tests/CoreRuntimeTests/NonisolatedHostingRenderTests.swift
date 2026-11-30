// A Swift 5 mode helper with no actor of its own builds a hosting controller (GoCycling's ride
// share image): it compiles, as over Apple's `@preconcurrency` UIHostingController, and works
// when called on the main actor.
import Testing
import SwiftUI
import LanguageMode5Fixtures

@Suite @MainActor struct NonisolatedHostingRenderTests {
    @Test func aNonisolatedHelperLaysOutAHostingController() {
        let controller = NonisolatedHostingRender.layOut(Text("Ride"), size: CGSize(width: 120, height: 80))
        #expect(controller.view.bounds.size == CGSize(width: 120, height: 80))
    }
}
