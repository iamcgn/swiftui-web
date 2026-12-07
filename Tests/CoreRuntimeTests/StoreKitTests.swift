// StoreKit (sw-frameworks): the store a web page has is empty. Products don't load, transaction
// sequences end, entitlements are absent, payments fail as not allowed, a products request lists
// its identifiers as invalid, product views show their product as unavailable (to a custom style
// too) and the App Store sheets close as soon as they open.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import StoreKit

#if !os(WASI)
@MainActor private final class StoreLog {
    var entries: [String] = []
    var refund = true
    var redeem = true
}

/// A custom product view style that writes down what it was given.
private struct RecordingStyle: ProductViewStyle {
    let log: StoreLog
    func makeBody(configuration: Configuration) -> some View {
        var state = "other"
        if case .unavailable = configuration.state { state = "unavailable" }
        log.entries.append("\(configuration.productID) \(state) \(configuration.product == nil) \(configuration.hasCurrentEntitlement)")
        return Text(configuration.product?.displayPrice ?? "–")
    }
}

/// A custom style that draws the standard product view for its configuration (RevenueCat's
/// debug screen).
private struct FallbackStyle: ProductViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        ProductView(configuration)
    }
}

private final class PaymentObserver: SKPaymentTransactionObserver, SKProductsRequestDelegate {
    var updated: [SKPaymentTransaction] = []
    var restored = false
    var response: SKProductsResponse?
    var finished = false

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        updated += transactions
    }
    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) { restored = true }
    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) { self.response = response }
    func requestDidFinish(_ request: SKRequest) { finished = true }
}

/// Writes down the downloads the queue reports (SwiftyStoreKit's download handler).
private final class DownloadObserver: SKPaymentTransactionObserver, @unchecked Sendable {
    var reports: [[SKDownloadState]] = []
    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {}
    func paymentQueue(_ queue: SKPaymentQueue, updatedDownloads downloads: [SKDownload]) {
        reports.append(downloads.map(\.state))
    }
}

private final class ReceiptRefresh: SKRequestDelegate {
    var failure: (any Error)?
    var finished = false
    func requestDidFinish(_ request: SKRequest) { finished = true }
    func request(_ request: SKRequest, didFailWithError error: any Error) { failure = error }
}

@Suite @MainActor struct StoreKitTests {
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

    @Test func theStoreIsEmpty() async throws {
        #expect(try await Product.products(for: ["pro.annual", "pro.monthly"]).isEmpty)
        #expect(try await Product.SubscriptionInfo.status(for: "pro").isEmpty)
        #expect(await StoreKit.Transaction.currentEntitlement(for: "pro.annual") == nil)
        #expect(await StoreKit.Transaction.latest(for: "pro.annual") == nil)
        var count = 0
        for await _ in StoreKit.Transaction.all { count += 1 }
        for await _ in StoreKit.Transaction.updates { count += 1 }
        for await _ in StoreKit.Transaction.currentEntitlements { count += 1 }
        for await _ in StoreKit.Transaction.unfinished { count += 1 }
        for await _ in Product.SubscriptionInfo.Status.updates { count += 1 }
        #expect(count == 0)
        try await AppStore.sync()
        #expect(!AppStore.canMakePayments)
        await #expect(throws: StoreKitError.self) { _ = try await AppTransaction.shared }
    }

    @Test func aProductCanNotBeBought() async throws {
        await #expect(throws: Product.PurchaseError.productUnavailable) { _ = try await annual.purchase() }
        #expect(await annual.currentEntitlement == nil)
        #expect(await annual.subscription?.isEligibleForIntroOffer == false)
        #expect(annual.subscription?.subscriptionPeriod.unit.localizedDescription == "Year")
        #expect(Product.SubscriptionPeriod.Unit.month.formatted(annual.subscriptionPeriodUnitFormatStyle) == "month")
        #expect(annual.subscriptionPeriodFormatStyle.format(.everyThreeMonths) == "3 months")
        #expect(annual.price.formatted(annual.priceFormatStyle).contains("29.99"))
        #expect(annual.type == .autoRenewable && annual.type.localizedDescription == "Auto-Renewable Subscription")
    }

    @Test func verificationResults() throws {
        let transaction = StoreKit.Transaction(id: 7, productID: "seeds", productType: .consumable, purchaseDate: Date(timeIntervalSince1970: 0))
        let verified = VerificationResult<StoreKit.Transaction>.verified(transaction)
        let unverified = VerificationResult<StoreKit.Transaction>.unverified(transaction, .invalidSignature)
        #expect(try verified.payloadValue.id == 7)
        #expect(throws: VerificationResult<StoreKit.Transaction>.VerificationError.invalidSignature) { _ = try unverified.payloadValue }
        #expect(unverified.unsafePayloadValue.productID == "seeds")
        #expect(transaction.storefront.countryCode == "USA")
        if case .consumable = transaction.productType {} else { Issue.record("product type") }
        let purchase = Product.PurchaseResult.success(verified)
        if case .success(.verified(let t)) = purchase { #expect(t.purchasedQuantity == 1) } else { Issue.record("purchase result") }
    }

    #if canImport(ObjectiveC)
    /// RevenueCat names the redemption sheet by selector, as Apple's is an Objective-C method.
    @Test func theRedemptionSheetIsNamedBySelector() {
        #expect(SKPaymentQueue.default().responds(to: #selector(SKPaymentQueue.presentCodeRedemptionSheet)))
    }

    /// RevenueCat reads a product's price as a `Decimal` and keeps a date as an object among its
    /// subscriber attributes, a `[String: NSObject]`.
    @Test func pricesAndDatesBridgeAsObjects() {
        let product = SKProduct(productIdentifier: "pro", localizedTitle: "Pro", price: NSDecimalNumber(string: "4.99"), priceLocale: Locale(identifier: "en_US"))
        let price = product.price as Decimal
        #expect(price == Decimal(string: "4.99") && Double(truncating: price as NSNumber) == 4.99)
        let date = Date(timeIntervalSince1970: 100)
        let attributes: [String: NSObject] = ["setTime": date as NSDate, "isSynced": NSNumber(value: true)]
        let stored = attributes["setTime"] as? NSDate
        #expect(stored?.timeIntervalSince1970 == 100 && stored.map { $0 as Date } == date)
        #expect(stored?.isEqual(NSDate(timeIntervalSince1970: 100)) == true)
    }

    /// RevenueCat takes AppsFlyer's conversion data, an `[AnyHashable: Any]`, in an `@objc`
    /// method, and makes an error of a generic `NSError` type from its metatype.
    final class ConversionData: NSObject {
        var received: [AnyHashable: Any]?
        @objc func setConversionData(_ data: [AnyHashable: Any]?) { received = data }
    }

    static func error<Result: NSError>(code: Int) -> Result { Result(domain: "attribution", code: code, userInfo: nil) }

    @Test func hashableKeysAndGenericErrorsCrossAsObjects() {
        let attribution = ConversionData()
        attribution.setConversionData(["af_status": "Organic", 1: true])
        #expect(attribution.received?["af_status"] as? String == "Organic")
        #expect(attribution.received?[1] as? Bool == true)
        let error: NSError = Self.error(code: 7)
        #expect(error.code == 7 && error.domain == "attribution")
    }
    #endif

    @Test func theOriginalAPIRefusesPayments() {
        let observer = PaymentObserver()
        let queue = SKPaymentQueue.default()
        queue.add(observer)
        defer { queue.remove(observer) }
        #expect(!SKPaymentQueue.canMakePayments())

        let request = SKProductsRequest(productIdentifiers: ["unlock", "tip"])
        request.delegate = observer
        request.start()
        #expect(observer.response?.products.isEmpty == true)
        #expect(observer.response?.invalidProductIdentifiers == ["tip", "unlock"])
        #expect(observer.finished)

        // RevenueCat's receipt refresh: there is no App Store receipt to fetch on the web.
        let refresh = ReceiptRefresh()
        let receiptRequest: SKRequest = SKReceiptRefreshRequest()
        receiptRequest.delegate = refresh
        receiptRequest.start()
        #expect((refresh.failure as? SKError)?.code == .unknown && !refresh.finished)
        #expect(SKReceiptRefreshRequest(receiptProperties: [SKReceiptPropertyIsExpired: true]).receiptProperties?.count == 1)

        let product = SKProduct(productIdentifier: "unlock", localizedTitle: "Unlock", price: NSDecimalNumber(string: "1.99"), priceLocale: Locale(identifier: "en_US"))
        queue.add(SKPayment(product: product))
        #expect(observer.updated.count == 1)
        let failed = observer.updated[0]
        #expect(failed.transactionState == .failed && failed.payment.productIdentifier == "unlock")
        #expect((failed.error as? SKError)?.code == .paymentNotAllowed)
        queue.finishTransaction(failed)
        #expect(queue.transactions.isEmpty)

        queue.restoreCompletedTransactions()
        #expect(observer.restored)

        var capabilities: SKCloudServiceCapability = [.musicCatalogPlayback]
        SKCloudServiceController().requestCapabilities { capability, _ in capabilities = capability }
        #expect(capabilities.isEmpty)
        #expect(SKCloudServiceController.authorizationStatus() == .restricted)
    }

    @Test func productViewsShowTheirProductAsUnavailable() {
        let runtime = render(VStack {
            ProductView(id: "pro.annual")
            ProductView(annual)
        })
        #expect(texts(runtime) == ["Unavailable", "Pro", "Every feature", "$29.99"])

        let log = StoreLog()
        let styled = render(ProductView(id: "tip.small") { Text("icon") }.productViewStyle(RecordingStyle(log: log)))
        #expect(log.entries.last == "tip.small unavailable true false")
        #expect(texts(styled) == ["–"])

        // A style that falls back to the standard view for its configuration draws that view,
        // not itself again.
        let fallback = render(ProductView(id: "tip.small").productViewStyle(FallbackStyle()))
        #expect(texts(fallback) == ["Unavailable"])
    }

    /// The App Store's messages (RevenueCat's deferred price-consent and billing notices): the
    /// web has none, so the sequence ends, and consent asks for nothing.
    @Test func noStoreMessages() async throws {
        var count = 0
        for await _ in Message.messages { count += 1 }
        #expect(count == 0)
        #expect(Message.Reason.priceIncreaseConsent != .generic)
        #expect(Message.Reason(rawValue: "billingIssue") == .billingIssue)
        SKPaymentQueue.default().showPriceConsentIfNeeded()
        // FoodTruck's StoreMessagesManager keeps the environment's display action to call with
        // each message.
        let display = EnvironmentValues().displayStoreKitMessage
        let call: (Message) throws -> Void = display.callAsFunction
        _ = call
    }

    @Test func storesShowMarketingAndAnEmptyStore() {
        let runtime = render(VStack {
            StoreView(ids: ["a", "b"]) { _ in Text("never") }
            StoreView(ids: ["c"], prefersPromotionalIcon: true)
            SubscriptionStoreView(groupID: "pro", visibleRelationships: .upgrade) { Text("Go Pro") }
                .containerBackground(for: .subscriptionStoreFullHeight) { Color.blue }
                .subscriptionStoreControlIcon { _, info in Text("\(info.groupLevel)") }
                .storeButton(.visible, for: .redeemCode)
                .subscriptionStoreButtonLabel(.multiline)
                .subscriptionStorePickerItemBackground(.thinMaterial)
                .onInAppPurchaseCompletion { _, _ in }
        })
        #expect(texts(runtime) == ["Unavailable", "Unavailable", "Unavailable", "Go Pro", "Subscriptions unavailable"])
    }

    @Test func aStoreBuiltFromStoreContentShowsTheNote() {
        let runtime = render(VStack {
            SubscriptionStoreView(productIDs: ["pro.monthly", "pro.yearly"]) {
                EmptyStoreContent()
                EmptyStoreContent()
            }
            SubscriptionStoreView(groupID: "pro")
        })
        #expect(texts(runtime) == ["Subscriptions unavailable", "Subscriptions unavailable"])
    }

    @Test func billingPlansPurchaseIntentsAndTheCustomLinkAreEmpty() async throws {
        let plan: Product.SubscriptionInfo.BillingPlanType = .monthly
        switch plan {
        case .upFront: Issue.record("monthly matched upFront")
        case .monthly: break
        default: Issue.record("monthly matched nothing")
        }
        let terms = Product.SubscriptionInfo.PricingTerms(
            billingPlanType: .monthly, billingPrice: 4.99, billingDisplayPrice: "$4.99",
            commitmentInfo: .init(period: .yearly))
        #expect(terms.commitmentInfo.period == .yearly)
        #expect(terms.subscriptionOffers.isEmpty)

        // No purchase intent arrives: the sequence waits until its task is cancelled.
        let waiting = Task { () -> Int in
            var count = 0
            for await _ in PurchaseIntent.intents { count += 1 }
            return count
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        waiting.cancel()
        #expect(await waiting.value == 0)

        #expect(await ExternalPurchaseCustomLink.isEligible == false)
        #expect(try await ExternalPurchaseCustomLink.token(for: "ACQUISITION") == nil)
        await #expect(throws: StoreKitError.self) { try await ExternalPurchaseCustomLink.showNotice(type: .browser) }
    }

    @Test func storeSheetsCloseAndTasksDeliverNoEntitlements() async {
        let log = StoreLog()
        let runtime = render(Text("Store")
            .refundRequestSheet(for: 7, isPresented: Binding(get: { log.refund }, set: { log.refund = $0 })) { result in
                if case .failure(.failed) = result { log.entries.append("refund failed") }
            }
            .offerCodeRedemption(isPresented: Binding(get: { log.redeem }, set: { log.redeem = $0 })) { result in
                if case .failure = result { log.entries.append("redeem failed") }
            }
            .subscriptionStatusTask(for: "pro") { state in
                let count = await state.map { @Sendable statuses in statuses.count }.value
                log.entries.append("statuses \(count.map { String($0) } ?? "nil")")
            })
        for _ in 0..<400 where !log.entries.contains(where: { $0.hasPrefix("statuses") }) {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(!log.refund && !log.redeem)
        #expect(Set(log.entries) == ["refund failed", "redeem failed", "statuses 0"])
        _ = runtime
    }
}
@Suite struct StoreKitOfferTests {
    @Test func noStorefrontAndNoDiscounts() async {
        #expect(await Storefront.current == nil)
        var count = 0
        for await _ in Storefront.updates { count += 1 }
        #expect(count == 0)
        let queue = SKPaymentQueue.default()
        #expect(queue.storefront == nil)
        #expect(queue.delegate == nil)
        let product = SKProduct(productIdentifier: "pro", localizedTitle: "Pro", price: NSDecimalNumber(string: "4.99"), priceLocale: Locale(identifier: "en_US"))
        #expect(product.introductoryPrice == nil)
        #expect(product.discounts.isEmpty)
    }

    @Test func mutablePaymentCarriesItsDiscount() {
        let product = SKProduct(productIdentifier: "pro", localizedTitle: "Pro", price: NSDecimalNumber(string: "4.99"), priceLocale: Locale(identifier: "en_US"))
        let payment = SKMutablePayment(product: product)
        #expect(payment.paymentDiscount == nil)
        let discount = SKPaymentDiscount(identifier: "offer", keyIdentifier: "key", nonce: UUID(), signature: "sig", timestamp: 1)
        payment.paymentDiscount = discount
        payment.simulatesAskToBuyInSandbox = true
        #expect(payment.paymentDiscount?.identifier == "offer")
        #expect(payment.simulatesAskToBuyInSandbox)
    }

    @Test func errorKeepsItsUserInfo() {
        let error = SKError(.paymentNotAllowed, userInfo: [NSLocalizedDescriptionKey: "No payments"])
        #expect(error.userInfo[NSLocalizedDescriptionKey] as? String == "No payments")
        #expect(error.errorCode == 4)
        #expect(error == SKError(.paymentNotAllowed))
        #expect(SKError.errorDomain == "SKErrorDomain")
        #expect(SKError(.paymentMethodBindingConfigurationRequired).errorCode == 21)
        // SwiftyStoreKit makes the error from a failed transaction's NSError.
        let bridged = SKError(_nsError: NSError(domain: SKErrorDomain, code: 2, userInfo: [NSLocalizedDescriptionKey: "Cancelled"]))
        #expect(bridged.code == .paymentCancelled && bridged.userInfo[NSLocalizedDescriptionKey] as? String == "Cancelled")
        #expect(SKError(_nsError: NSError(domain: SKErrorDomain, code: 999, userInfo: nil)).code == .unknown)
    }

    @Test func errorCodesAreNamedOnTheError() {
        // RevenueCat matches every App Store code by name (`case SKError.overlayTimeout`).
        let codes: [SKError.Code] = [.cloudServiceRevoked, .privacyAcknowledgementRequired, .unauthorizedRequestData,
                                     .invalidOfferIdentifier, .invalidSignature, .missingOfferParams, .invalidOfferPrice,
                                     .overlayCancelled, .overlayInvalidConfiguration, .overlayTimeout, .ineligibleForOffer,
                                     .overlayPresentedInBackgroundScene, .paymentMethodBindingConfigurationRequired]
        let named: [SKError.Code] = [SKError.cloudServiceRevoked, SKError.privacyAcknowledgementRequired, SKError.unauthorizedRequestData,
                                     SKError.invalidOfferIdentifier, SKError.invalidSignature, SKError.missingOfferParams,
                                     SKError.invalidOfferPrice, SKError.overlayCancelled, SKError.overlayInvalidConfiguration,
                                     SKError.overlayTimeout, SKError.ineligibleForOffer, SKError.overlayPresentedInBackgroundScene,
                                     SKError.paymentMethodBindingConfigurationRequired]
        #expect(named == codes)
        let error: any Error = SKError(.overlayTimeout)
        var matched = false
        if case SKError.overlayTimeout = error { matched = true }
        #expect(matched)
    }

    @MainActor @Test func downloadsMoveThroughTheQueue() {
        let product = SKProduct(productIdentifier: "pack", localizedTitle: "Pack", price: NSDecimalNumber(string: "0.99"), priceLocale: Locale(identifier: "en_US"))
        #expect(!product.isDownloadable && product.downloadContentLengths.isEmpty && product.downloadContentVersion.isEmpty)
        let transaction = SKPaymentTransaction(payment: SKPayment(product: product), state: .purchased, error: nil)
        #expect(transaction.downloads.isEmpty)

        let observer = DownloadObserver()
        let queue = SKPaymentQueue.default()
        queue.add(observer)
        defer { queue.remove(observer) }
        let first = SKDownload(transaction: transaction, contentIdentifier: "levels", expectedContentLength: 2_048)
        let second = SKDownload(transaction: transaction, contentIdentifier: "music")
        #expect(first.state == .waiting && first.progress == 0 && first.contentURL == nil)
        #expect(first.timeRemaining == SKDownload.timeRemainingUnknown && SKDownloadTimeRemainingUnknown == -1)
        #expect(first.expectedContentLength == 2_048 && first.transaction === transaction)

        queue.pause([first])
        #expect(first.state == .paused)
        queue.resume([first])
        // Nothing is hosted for the web: a download that runs fails.
        #expect(first.state == .failed)
        queue.start([second])
        #expect(second.state == .failed)
        // Ended downloads don't move again, and nothing is reported for them.
        queue.cancel([first, second])
        #expect(observer.reports == [[.paused], [.failed], [.failed]])
        #expect(first.state == .failed && second.state == .failed)

        let third = SKDownload(transaction: transaction, contentIdentifier: "art")
        queue.cancel([third])
        #expect(third.state == .cancelled && observer.reports.last == [.cancelled])
    }

    @Test func purchaseOptionsCollectInASet() throws {
        let offer = Product.SubscriptionOffer(id: "back", type: .winBack, price: 0, displayPrice: "Free",
                                              period: .monthly, periodCount: 1, paymentMode: .freeTrial)
        var options: Set<Product.PurchaseOption> = [.winBackOffer(offer), .introductoryOfferEligibility(compactJWS: "jws")]
        options.formUnion(Product.PurchaseOption.promotionalOffer("spring", compactJWS: "signed"))
        options.insert(.promotionalOffer(offerID: "spring", keyID: "key", nonce: UUID(), signature: Data([1, 2]), timestamp: 3))
        options.insert(.billingPlanType(.monthly))
        options.insert(.billingPlanType(.monthly))
        options.insert(.simulatesAskToBuyInSandbox(true))
        options.insert(.simulatesAskToBuyInSandbox(false))
        #expect(options.count == 8)
        #expect(Product.PurchaseError.paymentMethodBindingConfigurationRequired != .productUnavailable)
    }

    @Test func productAndTransactionDescribeThemselves() throws {
        let annual = Product(id: "pro.annual", type: .autoRenewable, displayName: "Pro \"Plus\"", description: "Every\nfeature",
                             price: Decimal(string: "29.99")!, displayPrice: "$29.99", currencyCode: "EUR",
                             subscription: Product.SubscriptionInfo(subscriptionGroupID: "pro", subscriptionPeriod: .yearly))
        #expect(annual.subscription?.winBackOffers.isEmpty == true)
        let json = try #require(JSONSerialization.jsonObject(with: annual.jsonRepresentation) as? [String: Any])
        #expect(json["id"] as? String == "pro.annual")
        let attributes = try #require(json["attributes"] as? [String: Any])
        #expect(attributes["name"] as? String == "Pro \"Plus\"")
        let offers = try #require(attributes["offers"] as? [[String: Any]])
        #expect(offers.first?["currencyCode"] as? String == "EUR")
        #expect(offers.first?["price"] as? String == "29.99")
        let transaction = StoreKit.Transaction(id: 7, productID: "seeds", productType: .consumable, purchaseDate: Date(timeIntervalSince1970: 0))
        #expect(transaction.environmentStringRepresentation == "Production")
        #expect(transaction.billingPlanType == nil)
    }
}
/// StoreKit 2's details: the signed parts of a verification result are empty, the optional
/// details of a transaction, a renewal and the app transaction are absent, promotion changes
/// throw, the small value types name themselves, and a period covers its dates.
@Suite struct StoreKitDetailTests {
    @Test func signedPartsAreEmptyAndDetailsAbsent() async throws {
        let transaction = StoreKit.Transaction(id: 9, productID: "pro", productType: .autoRenewable, purchaseDate: Date(timeIntervalSince1970: 0))
        let result = VerificationResult<StoreKit.Transaction>.verified(transaction)
        #expect(result.signedData.isEmpty && result.signatureData.isEmpty && result.payloadData.isEmpty && result.headerData.isEmpty)
        #expect(result.debugDescription.hasPrefix("verified("))
        #expect(transaction.webOrderLineItemID == nil && transaction.appTransactionID.isEmpty)
        #expect(await transaction.subscriptionStatus == nil)
        let offer = StoreKit.Transaction.Offer(id: "spring", type: .promotional, paymentMode: .oneTime, period: .everyTwoWeeks)
        #expect(offer.paymentMode == StoreKit.Transaction.Offer.PaymentMode.oneTime)
        #expect(offer.period == Product.SubscriptionPeriod(value: 2, unit: .week))
        #expect(StoreKit.Transaction.OfferType.winBack.localizedDescription == "Win-Back")
        #expect(StoreKit.Transaction.OwnershipType.familyShared.localizedDescription == "Family Shared")
        #expect(try await Product.SubscriptionInfo.status(transactionID: 9) == nil)
        #expect(await Storefront.current?.currency == nil)
        var statuses = 0
        for await _ in Product.SubscriptionInfo.Status.updates { statuses += 1 }
        #expect(statuses == 0)
    }

    @Test func promotionChangesThrowAndOrderIsEmpty() async throws {
        #expect(try await Product.PromotionInfo.currentOrder.isEmpty)
        let info = Product.PromotionInfo(productID: "pro", visibility: .hidden)
        await #expect(throws: StoreKitError.self) { try await info.update() }
        await #expect(throws: StoreKitError.self) { try await Product.PromotionInfo.updateProductOrder(byID: ["pro"]) }
        #expect(Product.PromotionInfo.Visibility(rawValue: "visible") == .visible)
        let state = Product.CollectionTaskState.success([], unavailable: ["pro"])
        #expect(state.products?.isEmpty == true)
        #expect(Product.TaskState.unavailable.product == nil)
    }

    @Test func errorsDescribeThemselves() {
        #expect(StoreKitError.unsupported.errorDescription == "The App Store is not available in a web browser.")
        #expect(Product.PurchaseError.productUnavailable.errorDescription == "The product is not available.")
        #expect(StoreKit.Transaction.RefundRequestError.failed.failureReason != nil)
        #expect(VerificationResult<StoreKit.Transaction>.VerificationError.invalidSignature.errorDescription == "The value's signature is not valid.")
        #expect(SKANError.Code(rawValue: SKANError.unsupported.rawValue) == .unsupported)
        #expect(SKANError.errorDomain == SKANErrorDomain)
    }

    @Test func periodsCoverTheirDatesAndRelationshipsCombine() throws {
        let start = Date(timeIntervalSince1970: 0)
        let range = Product.SubscriptionPeriod.everyThreeDays.dateRange(referenceDate: start)
        #expect(range.lowerBound == start)
        #expect(range.upperBound == start.addingTimeInterval(3 * 86_400))
        #expect(Product.SubscriptionPeriod.Unit.day < .year)
        let relationships: Product.SubscriptionRelationship = [.upgrade, .downgrade]
        #expect(relationships.contains(.upgrade) && !relationships.contains(.current))
        #expect(Product.SubscriptionRelationship.all.isSuperset(of: relationships))
        let style = Product.SubscriptionPeriod.Unit.FormatStyle().locale(Locale(identifier: "en_US"))
        #expect(style.format(.month) == "month")
        let data = try JSONEncoder().encode(style)
        #expect(String(decoding: data, as: UTF8.self) == "{}")
        _ = try JSONDecoder().decode(Product.SubscriptionPeriod.Unit.FormatStyle.self, from: data)
        #expect(AppStore.Platform(rawValue: "visionOS") == .visionOS)
        #expect(Message.Reason.billingIssue.localizedDescription == "Billing Issue")
    }
}
@MainActor private final class OverlayListener: SKOverlayDelegate {
    var failures = 0
    func storeOverlayDidFailToLoad(_ overlay: SKOverlay, error: any Error) { failures += 1 }
}

@Suite @MainActor struct StoreKitPromotionTests {
    @Test func adNetworkReportsUnsupported() async {
        var reported: (any Error)?
        SKAdNetwork.updatePostbackConversionValue(3, coarseValue: .high) { reported = $0 }
        #expect((reported as? SKANError)?.code == .unsupported)
        await #expect(throws: SKANError.self) { try await SKAdNetwork.updatePostbackConversionValue(3) }
        let impression = SKAdImpression()
        impression.adNetworkIdentifier = "example.skadnetwork"
        await #expect(throws: SKANError.self) { try await SKAdNetwork.startImpression(impression) }
        #expect(SKAdNetwork.CoarseConversionValue.low.rawValue == "low")
    }

    @Test func overlayFailsToLoad() {
        let configuration = SKOverlay.AppConfiguration(appIdentifier: "123456789", position: .bottomRaised)
        configuration.setAdditionalValue("spring", forKey: "campaign")
        #expect(configuration.additionalValue(forKey: "campaign") as? String == "spring")
        let overlay = SKOverlay(configuration: configuration)
        let listener = OverlayListener()
        overlay.delegate = listener
        overlay.present(in: UIWindowScene(session: UISceneSession()))
        #expect(listener.failures == 1)
    }

    @Test func productPageIsNotAvailable() async {
        let page = SKStoreProductViewController()
        var loaded: Bool?
        page.loadProduct(withParameters: [SKStoreProductParameterITunesItemIdentifier: 123456789]) { ok, _ in loaded = ok }
        #expect(loaded == false)
        await #expect(throws: SKError.self) { try await page.loadProduct(withParameters: [:]) }
    }
}

@Suite @MainActor struct StoreKitStoreStyleTests {
    @Test func purchaseActionThrowsLikeTheProduct() async {
        let purchase = EnvironmentValues().purchase
        let product = Product(id: "pro.monthly", type: .autoRenewable, displayName: "Pro", price: 1, displayPrice: "$1.99")
        await #expect(throws: Product.PurchaseError.self) { _ = try await purchase(product) }
    }

    @Test func placementsAndStylesCompose() {
        #expect(PickerSubscriptionStoreControlStyle.Placement.buttonsInBottomBar.rawValue == .buttonsInBottomBar)
        #expect(ButtonsSubscriptionStoreControlStyle.Placement.automatic != .bottomBar)
        #expect(AutomaticSubscriptionStoreControlPlacement(rawValue: .scrollView) == .scrollView)
        let view = SubscriptionStoreView(groupID: "pro")
            .subscriptionStoreControlStyle(.prominentPicker, placement: .buttonsInBottomBar)
            .subscriptionStoreControlBackground(.gradientMaterial)
            .subscriptionStoreOptionGroupStyle(.tabs)
        _ = view
        let configuration = SubscriptionStoreControlStyleConfiguration()
        #expect(configuration.options.isEmpty && configuration.sections.isEmpty)
        _ = PagedPickerSubscriptionStoreControlStyle().makeBody(configuration: configuration)
    }
}

@Suite @MainActor struct StoreKitExternalTests {
    @Test func buyingOutsideTheStoreIsNotEligible() async throws {
        #expect(await ExternalPurchase.canPresent == false)
        await #expect(throws: StoreKitError.self) { _ = try await ExternalPurchase.presentNoticeSheet() }
        #expect(await ExternalPurchaseLink.canOpen == false)
        #expect(await ExternalPurchaseLink.eligibleURLs == nil)
        #expect(await ExternalLinkAccount.canOpen == false)
        await #expect(throws: PaymentMethodBinding.PaymentMethodBindingError.invalidPinningID) { _ = try await PaymentMethodBinding(id: "") }
        let binding = try await PaymentMethodBinding(id: "pin")
        await #expect(throws: PaymentMethodBinding.PaymentMethodBindingError.notEligible) { try await binding.bind() }
    }

    @Test func arcadeChecksReportAnError() {
        var failed = false
        SKArcadeService.arcadeSubscriptionStatus(withNonce: 7) { _, _, _, _, error in failed = error != nil }
        #expect(failed)
        #expect(SKCloudServiceSetupOptionsKey.action.rawValue == "SKCloudServiceSetupOptionsActionKey")
        #expect(SKCloudServiceSetupMessageIdentifier.playMusic.rawValue == "playMusic")
    }

    @Test func entitlementStatesFlatMap() async {
        let loaded: EntitlementTaskState<Int> = .success(2)
        let doubled = await loaded.flatMap { @Sendable value -> EntitlementTaskState<Int> in .success(value * 2) }
        #expect(doubled.value == 4)
        let failed = await loaded.flatMap { @Sendable _ -> EntitlementTaskState<Int> in throw StoreKitError.unsupported }
        #expect(failed.value == nil)
    }

    @Test func offerModifiersLeaveTheViewAsItIs() {
        let view = Text("Store")
            .appStoreOverlay(isPresented: .constant(true)) {
                SKOverlay.AppConfiguration(appIdentifier: "1", position: .bottom)
            }
            .preferredSubscriptionOffer { _, _, offers in offers.first }
            .subscriptionIntroductoryOffer(applyOffer: { _, _ in true }, compactJWS: { _, _ in "jws" })
        #expect(String(describing: type(of: view)).contains("Text"))
    }
}

// The Advanced Commerce API, merchandising and product icon phases: nothing to buy, no details on
// a transaction, merchandising that closes at once, and icons drawn for an unavailable promotional
// icon.
@MainActor private final class MerchandisingLog {
    var presented = true
    var failure: (any Error)?
}

@Suite @MainActor struct StoreKitCommerceTests {
    @Test func advancedCommerceProductsDoNotLoad() async throws {
        await #expect(throws: StoreKitError.self) { _ = try await AdvancedCommerceProduct(id: "catalog.item") }
        let option = AdvancedCommerceProduct.PurchaseOption.onStorefrontChange { _ in true }
        #expect(option.debugDescription == "PurchaseOption(onStorefrontChange)")
        let transaction = StoreKit.Transaction(id: 1, productID: "pro", productType: .autoRenewable, purchaseDate: Date())
        #expect(transaction.advancedCommerceInfo == nil)
        #expect(StoreKit.Transaction.AdvancedCommerceInfo.Offer.Reason(rawValue: "WIN_BACK") == .winBack)
        #expect(StoreKit.Transaction.AdvancedCommerceInfo.Refund.RefundType.proRated.rawValue == "PRORATED")
        #expect(Product.SubscriptionInfo.RenewalInfo.AdvancedCommerceInfo.Item.PriceIncreaseInfo.Status.scheduled.rawValue == "SCHEDULED")
    }

    @Test func offerPaymentModesKeepTheirNames() {
        let offer = StoreKit.Transaction.Offer(id: nil, type: .introductory, paymentMode: .freeTrial)
        #expect(offer.paymentMode?.rawValue == "FREE_TRIAL" && offer.paymentMode?.localizedDescription == "Free Trial")
        #expect(StoreKit.Transaction.Offer.PaymentMode(rawValue: "PAY_UP_FRONT") == .payUpFront)
    }

    @Test func merchandisingClosesAndReportsUnsupported() async {
        let log = MerchandisingLog()
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Text("Store").appStoreMerchandising(
            isPresented: Binding(get: { log.presented }, set: { log.presented = $0 }), kind: .subscriptionBundle("bundle")) { result in
                if case .failure(let error) = result { log.failure = error }
            })
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        for _ in 0..<100 where log.failure == nil { await Task.yield() }
        #expect(!log.presented)
        #expect(log.failure is StoreKitError)
        #expect(AppStoreMerchandisingKind.subscriptionBundle("a") != .subscriptionBundle("b"))
    }

    @Test func productIconsAreDrawnForAnUnavailablePromotionalIcon() {
        var phases: [String] = []
        let product = Product(id: "pro.monthly", type: .autoRenewable, displayName: "Pro", price: 1, displayPrice: "$1.99")
        let view = ProductView(product) { (phase: ProductIconPhase) in
            if case .unavailable = phase { Text("No icon") } else { Text("Icon") }
        }
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(StoreView(products: [product]) { _, phase in
            let _ = phases.append(phase.promotionalIcon == nil && phase.error == nil ? "none" : "some")
            Text("Icon")
        })
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        _ = view
        #expect(phases.contains("none"))
    }

    @Test func smallerPiecesMatchTheirTypes() {
        #expect(DateComponents(subscriptionPeriod: Product.SubscriptionPeriod(value: 2, unit: .week)).day == 14)
        #expect(DateComponents(subscriptionPeriod: .yearly).year == 1)
        #expect(ExternalPurchaseCustomLink.NoticeType(rawValue: "browser") == .browser)
        #expect(PaymentMethodBinding.PaymentMethodBindingError.failed.errorDescription != nil)
        #expect(AutomaticSubscriptionStoreControlStyle.Placement.automatic.rawValue == .automatic)
        #expect(PagedPickerSubscriptionStoreControlStyle.Placement.bottomBar != .scrollView)
        let state = EntitlementTaskState<VerificationResult<StoreKit.Transaction>?>.success(
            .verified(StoreKit.Transaction(id: 3, productID: "pro", productType: .nonConsumable, purchaseDate: Date())))
        #expect(state.transaction?.id == 3)
        #expect(EntitlementTaskState<VerificationResult<StoreKit.Transaction>?>.loading.transaction == nil)
    }
}

#endif
