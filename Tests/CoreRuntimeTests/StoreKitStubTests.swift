// StoreKit's App Store calls are stubs only (Sources/StoreKit): each warns once in the console that
// it is one and still answers as before (no product, no transaction, purchases and payments fail),
// as no page or desktop app can reach the App Store.
import Testing
import SwiftUI
import StoreKit
import WebFoundation
#if !os(WASI)
import Foundation
#endif

#if !os(WASI)
@Suite(.serialized) @MainActor struct StoreKitStubTests {
    private let annual = Product(
        id: "pro.annual", type: .autoRenewable, displayName: "Pro", description: "Every feature",
        price: Decimal(string: "29.99")!, displayPrice: "$29.99",
        subscription: Product.SubscriptionInfo(subscriptionGroupID: "pro", subscriptionPeriod: .yearly, groupLevel: 1))

    @Test func productsAndPurchasesWarnThatTheyAreStubs() async throws {
        #expect(try await Product.products(for: ["pro.annual", "pro.monthly"]).isEmpty)
        #expect(_WebStub.hasWarned("Product.products(for:)"))
        await #expect(throws: Product.PurchaseError.productUnavailable) { _ = try await annual.purchase() }
        #expect(_WebStub.hasWarned("Product.purchase(options:)"))
        #expect(await annual.currentEntitlement == nil)
        #expect(_WebStub.hasWarned("Product.currentEntitlement"))
        #expect(await annual.latestTransaction == nil)
        #expect(_WebStub.hasWarned("Product.latestTransaction"))

        let subscription = try #require(annual.subscription)
        #expect(await subscription.isEligibleForIntroOffer == false)
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.isEligibleForIntroOffer"))
        #expect(await Product.SubscriptionInfo.isEligibleForIntroOffer(for: "pro") == false)
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.isEligibleForIntroOffer(for:)"))
        #expect(try await subscription.status.isEmpty)
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.status"))
        #expect(try await Product.SubscriptionInfo.status(for: "pro").isEmpty)
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.status(for:)"))

        var count = 0
        for await _ in Product.SubscriptionInfo.Status.updates { count += 1 }
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.Status.updates"))
        for await _ in Product.SubscriptionInfo.Status.all { count += 1 }
        #expect(_WebStub.hasWarned("Product.SubscriptionInfo.Status.all"))
        #expect(count == 0)

        // The view's purchase action buys as the product does.
        let purchase = EnvironmentValues().purchase
        await #expect(throws: Product.PurchaseError.productUnavailable) { _ = try await purchase(annual) }

    }

    @Test func transactionsAndTheAppStoreWarnThatTheyAreStubs() async throws {
        var count = 0
        for await _ in StoreKit.Transaction.updates { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.updates"))
        for await _ in StoreKit.Transaction.all { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.all"))
        for await _ in StoreKit.Transaction.currentEntitlements { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.currentEntitlements"))
        for await _ in StoreKit.Transaction.unfinished { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.unfinished"))
        for await _ in StoreKit.Transaction.currentEntitlements(for: "pro.annual") { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.currentEntitlements(for:)"))
        for await _ in StoreKit.Transaction.all(for: "pro.annual") { count += 1 }
        #expect(_WebStub.hasWarned("Transaction.all(for:)"))
        for await _ in StoreKit.Message.messages { count += 1 }
        #expect(_WebStub.hasWarned("Message.messages"))
        #expect(count == 0)

        #expect(await StoreKit.Transaction.currentEntitlement(for: "pro.annual") == nil)
        #expect(_WebStub.hasWarned("Transaction.currentEntitlement(for:)"))
        #expect(await StoreKit.Transaction.latest(for: "pro.annual") == nil)
        #expect(_WebStub.hasWarned("Transaction.latest(for:)"))

        try await AppStore.sync()
        #expect(_WebStub.hasWarned("AppStore.sync()"))
        #expect(!AppStore.canMakePayments)
        #expect(_WebStub.hasWarned("AppStore.canMakePayments"))
        await #expect(throws: StoreKitError.self) { _ = try await AppTransaction.shared }
        #expect(_WebStub.hasWarned("AppTransaction.shared"))
        await #expect(throws: StoreKitError.self) { _ = try await AppTransaction.refresh() }
        #expect(_WebStub.hasWarned("AppTransaction.refresh()"))

    }

    @Test func theOriginalAPIWarnsThatItIsAStub() throws {
        #expect(!SKPaymentQueue.canMakePayments())
        #expect(_WebStub.hasWarned("SKPaymentQueue.canMakePayments()"))
        SKProductsRequest(productIdentifiers: ["unlock"]).start()
        #expect(_WebStub.hasWarned("SKProductsRequest.start()"))
        SKReceiptRefreshRequest().start()
        #expect(_WebStub.hasWarned("SKReceiptRefreshRequest.start()"))

        // A payment still fails at once; its transaction is finished so the shared queue is left
        // as it was found.
        let queue = SKPaymentQueue.default()
        let product = SKProduct(productIdentifier: "unlock", localizedTitle: "Unlock", price: NSDecimalNumber(string: "1.99"), priceLocale: Locale(identifier: "en_US"))
        queue.add(SKPayment(product: product))
        #expect(_WebStub.hasWarned("SKPaymentQueue.add(_:)"))
        let failed = try #require(queue.transactions.last)
        #expect(failed.transactionState == .failed && (failed.error as? SKError)?.code == .paymentNotAllowed)
        queue.finishTransaction(failed)

        queue.restoreCompletedTransactions()
        #expect(_WebStub.hasWarned("SKPaymentQueue.restoreCompletedTransactions()"))
        queue.presentCodeRedemptionSheet()
        #expect(_WebStub.hasWarned("SKPaymentQueue.presentCodeRedemptionSheet()"))
        queue.showPriceConsentIfNeeded()
        #expect(_WebStub.hasWarned("SKPaymentQueue.showPriceConsentIfNeeded()"))
        SKStoreReviewController.requestReview()
        #expect(_WebStub.hasWarned("SKStoreReviewController.requestReview()"))

        var status: SKCloudServiceAuthorizationStatus?
        SKCloudServiceController.requestAuthorization { status = $0 }
        #expect(status == .restricted && _WebStub.hasWarned("SKCloudServiceController.requestAuthorization(_:)"))
        let music = SKCloudServiceController()
        var capabilities: SKCloudServiceCapability = [.musicCatalogPlayback]
        music.requestCapabilities { found, _ in capabilities = found }
        #expect(capabilities.isEmpty && _WebStub.hasWarned("SKCloudServiceController.requestCapabilities(completionHandler:)"))
        var country: String? = "none asked"
        music.requestStorefrontCountryCode { code, _ in country = code }
        #expect(country == nil && _WebStub.hasWarned("SKCloudServiceController.requestStorefrontCountryCode(completionHandler:)"))
        music.requestStorefrontIdentifier { _, _ in }
        #expect(_WebStub.hasWarned("SKCloudServiceController.requestStorefrontIdentifier(completionHandler:)"))
        music.requestUserToken(forDeveloperToken: "token") { _, _ in }
        #expect(_WebStub.hasWarned("SKCloudServiceController.requestUserToken(forDeveloperToken:completionHandler:)"))

    }

    @Test func storeViewsWarnThatTheyAreStubs() {
        // A view of a product the app already has asks the store nothing.
        _ = ProductView(annual)

        _ = ProductView(id: "pro.annual")
        #expect(_WebStub.hasWarned("ProductView(id:)"))
        _ = StoreView(ids: ["pro.annual"])
        #expect(_WebStub.hasWarned("StoreView(ids:)"))
        _ = SubscriptionStoreView(groupID: "pro")
        #expect(_WebStub.hasWarned("SubscriptionStoreView(groupID:)"))
        _ = SubscriptionStoreView(productIDs: ["pro.annual"])
        #expect(_WebStub.hasWarned("SubscriptionStoreView(productIDs:)"))
        _ = SubscriptionStoreView(subscriptions: [annual])
        #expect(_WebStub.hasWarned("SubscriptionStoreView(subscriptions:)"))
        _ = SubscriptionOfferView(id: "pro.annual")
        #expect(_WebStub.hasWarned("SubscriptionOfferView"))

        let requestReview = EnvironmentValues().requestReview
        requestReview()
        #expect(_WebStub.hasWarned("RequestReviewAction.callAsFunction()"))

    }
}
#endif
