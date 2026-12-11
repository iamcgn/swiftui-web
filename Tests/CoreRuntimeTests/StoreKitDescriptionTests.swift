// StoreKit's product descriptions and placeholder icon (Sources/StoreKit/StoreViews.swift):
// `productDescription(_:)` shows or hides a product view's description, a custom style sees the
// choice in its configuration, and the automatic placeholder icon draws no text.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import StoreKit

#if !os(WASI)

private final class VisibilityLog {
    var seen: [Visibility] = []
}

private struct VisibilityStyle: ProductViewStyle {
    let log: VisibilityLog
    func makeBody(configuration: Configuration) -> some View {
        log.seen.append(configuration.descriptionVisibility)
        return Text(configuration.productID)
    }
}

private func needsHashable<T: Hashable>(_: T.Type) -> Bool { true }

@Suite @MainActor struct StoreKitDescriptionTests {
    private func texts(_ runtime: Runtime) -> [String] {
        runtime.root.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }
    }

    private func render<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        return runtime
    }

    private let annual = Product(
        id: "pro.annual", type: .autoRenewable, displayName: "Pro", description: "Every feature",
        price: Decimal(string: "29.99")!, displayPrice: "$29.99",
        subscription: Product.SubscriptionInfo(subscriptionGroupID: "pro", subscriptionPeriod: .yearly, groupLevel: 1))

    @Test func productDescriptionHidesAndShowsTheDescription() {
        #expect(texts(render(ProductView(annual))) == ["Pro", "Every feature", "$29.99"])
        #expect(texts(render(ProductView(annual).productDescription(.hidden))) == ["Pro", "$29.99"])
        #expect(texts(render(VStack { ProductView(annual) }.productDescription(.visible))) == ["Pro", "Every feature", "$29.99"])
    }

    @Test func aStyleSeesTheDescriptionChoice() {
        let log = VisibilityLog()
        _ = render(ProductView(id: "tip.small").productViewStyle(VisibilityStyle(log: log)).productDescription(.hidden))
        #expect(log.seen.last == .hidden)
        _ = render(ProductView(id: "tip.small").productViewStyle(VisibilityStyle(log: log)))
        #expect(log.seen.last == .automatic)
    }

    @Test func thePlaceholderIconDrawsNoText() {
        #expect(texts(render(HStack { AutomaticProductPlaceholderIcon(); Text("Pro") })) == ["Pro"])
    }

    @Test func commerceProductsAndBindingsAreHashable() async throws {
        #expect(needsHashable(AdvancedCommerceProduct.self))
        let binding = try await PaymentMethodBinding(id: "pin-1")
        #expect(Set([binding, try await PaymentMethodBinding(id: "pin-1")]).count == 1)
    }
}
#endif
