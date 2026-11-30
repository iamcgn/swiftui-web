// Built in the Swift 5 language mode, as GoCycling is: a helper with no actor of its own that puts
// a SwiftUI card in a hosting controller and lays it out to take a snapshot, as GoCycling's ride
// share image does. Over Apple's SwiftUI `UIHostingController` is `@preconcurrency`, so this warns
// rather than fails; it does here too.
import SwiftUI

public enum NonisolatedHostingRender {
    public static func layOut<Card: View>(_ card: Card, size: CGSize) -> UIHostingController<Card> {
        let controller = UIHostingController(rootView: card)
        controller.view.bounds = CGRect(origin: .zero, size: size)
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        return controller
    }
}
