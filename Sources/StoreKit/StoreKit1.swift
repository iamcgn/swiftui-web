// The original StoreKit API: product requests, the payment queue, the review prompt and Apple
// Music capabilities. On the web the store has no products and payments are not allowed, so a
// product request lists every identifier as invalid, a payment added to the queue fails, and a
// restore finishes with nothing restored. Callbacks run before the call that starts them
// returns (the App Store answers later on a device). These are stubs only in a browser and the
// desktop app, since neither can reach the App Store or Apple Music: each call that asks one
// warns once in the console (`_WebStub`) and answers as above.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import SwiftUI

// MARK: - Errors

/// An error from the App Store.
public struct SKError: Error, Hashable, @unchecked Sendable {
    public enum Code: Int, Hashable, Sendable {
        case unknown = 0
        case clientInvalid = 1
        case paymentCancelled = 2
        case paymentInvalid = 3
        case paymentNotAllowed = 4
        case storeProductNotAvailable = 5
        case cloudServicePermissionDenied = 6
        case cloudServiceNetworkConnectionFailed = 7
        case cloudServiceRevoked = 8
        case privacyAcknowledgementRequired = 9
        case unauthorizedRequestData = 10
        case invalidOfferIdentifier = 11
        case invalidSignature = 12
        case missingOfferParams = 13
        case invalidOfferPrice = 14
        case overlayCancelled = 15
        case overlayInvalidConfiguration = 16
        case overlayTimeout = 17
        case ineligibleForOffer = 18
        case unsupportedPlatform = 19
        case overlayPresentedInBackgroundScene = 20
        case paymentMethodBindingConfigurationRequired = 21
    }

    public let code: Code
    /// What the store said about the error, as Foundation's `userInfo`.
    public let userInfo: [String: Any]
    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }
    /// The App Store error an `NSError` of `SKErrorDomain` stands for, as Foundation's bridged
    /// errors are made (SwiftyStoreKit's `SKError(_nsError: error)`); an unknown code reads as
    /// `.unknown`.
    public init(_nsError error: NSError) {
        self.init(Code(rawValue: error.code) ?? .unknown, userInfo: error.userInfo)
    }
    /// The error's code, as Foundation's `errorCode`.
    public var errorCode: Int { code.rawValue }
    public static var errorDomain: String { SKErrorDomain }

    public static func == (lhs: SKError, rhs: SKError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var unknown: Code { .unknown }
    public static var clientInvalid: Code { .clientInvalid }
    public static var paymentCancelled: Code { .paymentCancelled }
    public static var paymentInvalid: Code { .paymentInvalid }
    public static var paymentNotAllowed: Code { .paymentNotAllowed }
    public static var storeProductNotAvailable: Code { .storeProductNotAvailable }
    public static var cloudServicePermissionDenied: Code { .cloudServicePermissionDenied }
    public static var cloudServiceNetworkConnectionFailed: Code { .cloudServiceNetworkConnectionFailed }
    public static var cloudServiceRevoked: Code { .cloudServiceRevoked }
    public static var privacyAcknowledgementRequired: Code { .privacyAcknowledgementRequired }
    public static var unauthorizedRequestData: Code { .unauthorizedRequestData }
    public static var invalidOfferIdentifier: Code { .invalidOfferIdentifier }
    public static var invalidSignature: Code { .invalidSignature }
    public static var missingOfferParams: Code { .missingOfferParams }
    public static var invalidOfferPrice: Code { .invalidOfferPrice }
    public static var overlayCancelled: Code { .overlayCancelled }
    public static var overlayInvalidConfiguration: Code { .overlayInvalidConfiguration }
    public static var overlayTimeout: Code { .overlayTimeout }
    public static var ineligibleForOffer: Code { .ineligibleForOffer }
    public static var unsupportedPlatform: Code { .unsupportedPlatform }
    public static var overlayPresentedInBackgroundScene: Code { .overlayPresentedInBackgroundScene }
    public static var paymentMethodBindingConfigurationRequired: Code { .paymentMethodBindingConfigurationRequired }
}

/// The domain of App Store errors.
public let SKErrorDomain = "SKErrorDomain"

/// Matches an error against an App Store error code (`catch SKError.paymentCancelled`).
public func ~= (code: SKError.Code, error: any Error) -> Bool {
    (error as? SKError)?.code == code
}

// MARK: - Products

/// A product's subscription period in the original StoreKit API.
open class SKProductSubscriptionPeriod: NSObject {
    public let numberOfUnits: Int
    public let unit: SKProduct.PeriodUnit
    package init(numberOfUnits: Int, unit: SKProduct.PeriodUnit) {
        self.numberOfUnits = numberOfUnits
        self.unit = unit
        super.init()
    }
}

/// A product in the original StoreKit API.
open class SKProduct: NSObject {
    public enum PeriodUnit: UInt, Sendable {
        case day = 0, week, month, year
    }

    open private(set) var productIdentifier: String
    open private(set) var localizedTitle: String
    open private(set) var localizedDescription: String
    open private(set) var price: NSDecimalNumber
    open private(set) var priceLocale: Locale
    open private(set) var isDownloadable = false
    /// The sizes in bytes of the product's hosted content files: none on the web.
    open private(set) var downloadContentLengths: [NSNumber] = []
    /// The version of the product's hosted content.
    open private(set) var downloadContentVersion = ""
    @available(*, deprecated, renamed: "downloadContentLengths")
    open var contentLengths: [NSNumber] { downloadContentLengths }
    @available(*, deprecated, renamed: "downloadContentVersion")
    open var contentVersion: String { downloadContentVersion }
    open private(set) var isFamilyShareable = false
    open private(set) var subscriptionPeriod: SKProductSubscriptionPeriod?
    open private(set) var subscriptionGroupIdentifier: String?
    /// The product's introductory offer, if it has one.
    open private(set) var introductoryPrice: SKProductDiscount?
    /// The product's promotional offers.
    open private(set) var discounts: [SKProductDiscount] = []

    /// A product with these details. The App Store makes products; on the web none load.
    package init(productIdentifier: String, localizedTitle: String, localizedDescription: String = "",
                 price: NSDecimalNumber, priceLocale: Locale) {
        self.productIdentifier = productIdentifier
        self.localizedTitle = localizedTitle
        self.localizedDescription = localizedDescription
        self.price = price
        self.priceLocale = priceLocale
        super.init()
    }
}

/// The App Store's answer to a products request.
open class SKProductsResponse: NSObject {
    /// The products the store offers: none on the web.
    open private(set) var products: [SKProduct]
    /// The identifiers the store doesn't recognize: all of them on the web.
    open private(set) var invalidProductIdentifiers: [String]

    package init(products: [SKProduct], invalidProductIdentifiers: [String]) {
        self.products = products
        self.invalidProductIdentifiers = invalidProductIdentifiers
        super.init()
    }
}

/// The callbacks of a request to the App Store.
public protocol SKRequestDelegate: AnyObject {
    func requestDidFinish(_ request: SKRequest)
    func request(_ request: SKRequest, didFailWithError error: any Error)
}

extension SKRequestDelegate {
    public func requestDidFinish(_ request: SKRequest) {}
    public func request(_ request: SKRequest, didFailWithError error: any Error) {}
}

/// The callback with a products request's answer.
public protocol SKProductsRequestDelegate: SKRequestDelegate {
    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse)
}

/// A request to the App Store.
open class SKRequest: NSObject {
    /// The object told when the request finishes or fails. A products request's delegate is an
    /// `SKProductsRequestDelegate`, which also hears the response.
    open weak var delegate: (any SKRequestDelegate)?
    /// Sends the request.
    open func start() {}
    /// Cancels the request.
    open func cancel() {}
}

/// A request for products by identifier. On the web the answer lists no products, and every
/// identifier as invalid.
open class SKProductsRequest: SKRequest {
    public let productIdentifiers: Set<String>
    private var cancelled = false

    public init(productIdentifiers: Set<String>) {
        self.productIdentifiers = productIdentifiers
        super.init()
    }

    open override func start() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKProductsRequest.start()", "no product loads: every identifier is listed as invalid")
        guard !cancelled, let delegate else { return }
        let response = SKProductsResponse(products: [], invalidProductIdentifiers: productIdentifiers.sorted())
        (delegate as? any SKProductsRequestDelegate)?.productsRequest(self, didReceive: response)
        delegate.requestDidFinish(self)
    }

    open override func cancel() { cancelled = true }
}

/// A request to refresh the app's App Store receipt. The web has no App Store to issue one, so
/// the request fails (`SKError.Code.unknown`) and `Bundle.main.appStoreReceiptURL` stays `nil`.
open class SKReceiptRefreshRequest: SKRequest {
    /// The properties of a test receipt to make (in the sandbox on iOS); unused on the web.
    public let receiptProperties: [String: Any]?
    private var cancelled = false

    public init(receiptProperties: [String: Any]? = nil) {
        self.receiptProperties = receiptProperties
        super.init()
    }

    open override func start() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKReceiptRefreshRequest.start()", "the request fails with SKError.Code.unknown and no receipt is issued")
        guard !cancelled, let delegate else { return }
        delegate.request(self, didFailWithError: SKError(.unknown))
    }

    open override func cancel() { cancelled = true }
}

/// Keys of a test receipt's properties.
public let SKReceiptPropertyIsExpired = "expired"
public let SKReceiptPropertyIsRevoked = "revoked"
public let SKReceiptPropertyIsVolumePurchase = "vpp"

// MARK: - Payments

/// A request to buy a product.
open class SKPayment: NSObject {
    package var storedProductIdentifier: String
    package var storedQuantity: Int
    package var storedApplicationUsername: String?
    package var storedPaymentDiscount: SKPaymentDiscount?
    package var storedSimulatesAskToBuyInSandbox = false

    open var productIdentifier: String { storedProductIdentifier }
    open var quantity: Int { storedQuantity }
    open var applicationUsername: String? { storedApplicationUsername }
    /// The signed promotional offer to apply to the purchase.
    open var paymentDiscount: SKPaymentDiscount? { storedPaymentDiscount }
    open var simulatesAskToBuyInSandbox: Bool { storedSimulatesAskToBuyInSandbox }

    public convenience init(product: SKProduct) {
        self.init(productIdentifier: product.productIdentifier, quantity: 1)
    }

    package init(productIdentifier: String, quantity: Int, applicationUsername: String? = nil) {
        self.storedProductIdentifier = productIdentifier
        self.storedQuantity = quantity
        self.storedApplicationUsername = applicationUsername
        super.init()
    }
}

/// A payment request the app can change before adding it to the queue.
open class SKMutablePayment: SKPayment {
    open override var productIdentifier: String {
        get { storedProductIdentifier }
        set { storedProductIdentifier = newValue }
    }
    open override var quantity: Int {
        get { storedQuantity }
        set { storedQuantity = newValue }
    }
    open override var applicationUsername: String? {
        get { storedApplicationUsername }
        set { storedApplicationUsername = newValue }
    }
    open override var paymentDiscount: SKPaymentDiscount? {
        get { storedPaymentDiscount }
        set { storedPaymentDiscount = newValue }
    }
    open override var simulatesAskToBuyInSandbox: Bool {
        get { storedSimulatesAskToBuyInSandbox }
        set { storedSimulatesAskToBuyInSandbox = newValue }
    }
}

/// The state of a payment transaction.
public enum SKPaymentTransactionState: Int, Sendable {
    case purchasing = 0
    case purchased = 1
    case failed = 2
    case restored = 3
    case deferred = 4
}

/// A payment in the queue.
open class SKPaymentTransaction: NSObject {
    open private(set) var payment: SKPayment
    open private(set) var transactionState: SKPaymentTransactionState
    open private(set) var transactionIdentifier: String?
    open private(set) var transactionDate: Date?
    open private(set) var error: (any Error)?
    open private(set) var original: SKPaymentTransaction?
    /// The hosted content the purchase downloads: none on the web, where nothing is bought.
    open private(set) var downloads: [SKDownload] = []

    package init(payment: SKPayment, state: SKPaymentTransactionState, error: (any Error)?) {
        self.payment = payment
        self.transactionState = state
        self.error = error
        super.init()
    }
}

/// The callbacks of the payment queue.
public protocol SKPaymentTransactionObserver: AnyObject {
    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction])
    func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction])
    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error)
    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue)
    func paymentQueue(_ queue: SKPaymentQueue, shouldAddStorePayment payment: SKPayment, for product: SKProduct) -> Bool
    func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue)
    func paymentQueue(_ queue: SKPaymentQueue, updatedDownloads downloads: [SKDownload])
    func paymentQueue(_ queue: SKPaymentQueue, didRevokeEntitlementsForProductIdentifiers productIdentifiers: [String])
}

extension SKPaymentTransactionObserver {
    public func paymentQueue(_ queue: SKPaymentQueue, removedTransactions transactions: [SKPaymentTransaction]) {}
    public func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: any Error) {}
    public func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {}
    public func paymentQueue(_ queue: SKPaymentQueue, shouldAddStorePayment payment: SKPayment, for product: SKProduct) -> Bool { true }
    public func paymentQueueDidChangeStorefront(_ queue: SKPaymentQueue) {}
    public func paymentQueue(_ queue: SKPaymentQueue, updatedDownloads downloads: [SKDownload]) {}
    public func paymentQueue(_ queue: SKPaymentQueue, didRevokeEntitlementsForProductIdentifiers productIdentifiers: [String]) {}
}

// MARK: - Hosted content

/// Where a download of hosted content stands.
public enum SKDownloadState: Int, Sendable {
    case waiting = 0
    case active = 1
    case paused = 2
    case finished = 3
    case failed = 4
    case cancelled = 5
}

/// The time remaining of a download whose end can't be told.
public let SKDownloadTimeRemainingUnknown: TimeInterval = -1

/// Hosted content a purchase downloads from the App Store. The web buys nothing, so no
/// transaction has downloads; the queue's start, pause, resume and cancel still move a download's
/// state and tell the observers, as on a device.
open class SKDownload: NSObject {
    open private(set) var transaction: SKPaymentTransaction
    open private(set) var contentIdentifier: String
    open private(set) var contentVersion: String
    open private(set) var expectedContentLength: Int64
    open fileprivate(set) var state: SKDownloadState = .waiting
    open fileprivate(set) var progress: Float = 0
    open fileprivate(set) var timeRemaining: TimeInterval = SKDownloadTimeRemainingUnknown
    /// Where the downloaded content is, once it has finished.
    open private(set) var contentURL: URL?
    open private(set) var error: (any Error)?

    @available(*, deprecated, renamed: "state")
    open var downloadState: SKDownloadState { state }
    @available(*, deprecated, renamed: "expectedContentLength")
    open var contentLength: Int64 { expectedContentLength }
    open class var timeRemainingUnknown: TimeInterval { SKDownloadTimeRemainingUnknown }

    package init(transaction: SKPaymentTransaction, contentIdentifier: String, contentVersion: String = "1.0",
                 expectedContentLength: Int64 = 0) {
        self.transaction = transaction
        self.contentIdentifier = contentIdentifier
        self.contentVersion = contentVersion
        self.expectedContentLength = expectedContentLength
        super.init()
    }
}

/// The queue of payments the App Store processes. On the web payments are not allowed: a
/// payment added fails with `SKError.paymentNotAllowed`.
open class SKPaymentQueue: NSObject {
    private struct WeakObserver { weak var observer: (any SKPaymentTransactionObserver)? }
    private var observerBoxes: [WeakObserver] = []

    nonisolated(unsafe) private static let shared = SKPaymentQueue()

    /// The app's payment queue.
    open class func `default`() -> SKPaymentQueue { shared }

    /// Whether the customer can make payments: never on the web.
    open class func canMakePayments() -> Bool {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.canMakePayments()", "it is false")
        return false
    }

    /// The transactions waiting in the queue.
    open private(set) var transactions: [SKPaymentTransaction] = []

    /// The object the queue asks before it continues a transaction.
    open weak var delegate: (any SKPaymentQueueDelegate)?

    /// The App Store storefront the queue uses: none on the web, where there is no store.
    open private(set) var storefront: SKStorefront?

    /// The observers registered with the queue.
    open var transactionObservers: [any SKPaymentTransactionObserver] { observerBoxes.compactMap(\.observer) }

    open func add(_ observer: any SKPaymentTransactionObserver) {
        observerBoxes.removeAll { $0.observer == nil || $0.observer === observer }
        observerBoxes.append(WeakObserver(observer: observer))
    }

    open func remove(_ observer: any SKPaymentTransactionObserver) {
        observerBoxes.removeAll { $0.observer == nil || $0.observer === observer }
    }

    /// Adds a payment. It fails at once: there is no store to pay on the web.
    open func add(_ payment: SKPayment) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.add(_:)", "every payment fails with SKError.paymentNotAllowed")
        let transaction = SKPaymentTransaction(payment: payment, state: .failed, error: SKError(.paymentNotAllowed))
        transactions.append(transaction)
        for observer in transactionObservers {
            observer.paymentQueue(self, updatedTransactions: [transaction])
        }
    }

    /// Removes a finished transaction from the queue.
    open func finishTransaction(_ transaction: SKPaymentTransaction) {
        guard let index = transactions.firstIndex(where: { $0 === transaction }) else { return }
        transactions.remove(at: index)
        for observer in transactionObservers {
            observer.paymentQueue(self, removedTransactions: [transaction])
        }
    }

    /// Restores the customer's purchases: there are none on the web, so the restore finishes
    /// with nothing restored.
    open func restoreCompletedTransactions() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.restoreCompletedTransactions()", "the restore finishes with nothing restored")
        for observer in transactionObservers {
            observer.paymentQueueRestoreCompletedTransactionsFinished(self)
        }
    }

    open func restoreCompletedTransactions(withApplicationUsername username: String?) {
        restoreCompletedTransactions()
    }

    /// Starts downloading hosted content. Nothing is hosted for the web, so each download
    /// that has not ended fails at once.
    open func start(_ downloads: [SKDownload]) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.start(_:)", "each download that has not ended fails")
        update(downloads) { $0.state = .failed }
    }

    /// Pauses downloads that are waiting or under way.
    open func pause(_ downloads: [SKDownload]) {
        update(downloads.filter { $0.state == .waiting || $0.state == .active }) { $0.state = .paused }
    }

    /// Resumes paused downloads: like starting them, they fail on the web.
    open func resume(_ downloads: [SKDownload]) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.resume(_:)", "each paused download fails")
        update(downloads.filter { $0.state == .paused }) { $0.state = .failed }
    }

    /// Cancels downloads that have not ended.
    open func cancel(_ downloads: [SKDownload]) {
        update(downloads) { $0.state = .cancelled }
    }

    private func update(_ downloads: [SKDownload], _ change: (SKDownload) -> Void) {
        let open = downloads.filter { ![.finished, .failed, .cancelled].contains($0.state) }
        guard !open.isEmpty else { return }
        for download in open {
            change(download)
            download.timeRemaining = 0
        }
        for observer in transactionObservers {
            observer.paymentQueue(self, updatedDownloads: open)
        }
    }

    /// Shows the App Store's offer code redemption (none on the web). An Objective-C method,
    /// as Apple's is, so `#selector(SKPaymentQueue.presentCodeRedemptionSheet)` names it
    /// (RevenueCat's StoreKit workarounds).
    #if canImport(ObjectiveC)
    @objc open func presentCodeRedemptionSheet() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.presentCodeRedemptionSheet()", "no sheet shows")
    }
    #else
    open func presentCodeRedemptionSheet() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.presentCodeRedemptionSheet()", "no sheet shows")
    }
    #endif

    /// Asks the customer to consent to a subscription's price increase when the App Store has
    /// one waiting (RevenueCat's deferred price-consent sheet). The web has none, so nothing shows.
    open func showPriceConsentIfNeeded() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKPaymentQueue.showPriceConsentIfNeeded()", "no consent sheet shows")
    }
}

// MARK: - Review prompt

/// The App Store rating prompt. The web has none, so asking shows nothing.
open class SKStoreReviewController: NSObject {
    open class func requestReview() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKStoreReviewController.requestReview()", "no rating prompt shows")
    }
    open class func requestReview(in windowScene: UIWindowScene) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SKStoreReviewController.requestReview(in:)", "no rating prompt shows")
    }
}

// MARK: - Apple Music

/// What the customer's Apple Music account can do.
public struct SKCloudServiceCapability: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let musicCatalogPlayback = SKCloudServiceCapability(rawValue: 1 << 0)
    public static let musicCatalogSubscriptionEligible = SKCloudServiceCapability(rawValue: 1 << 1)
    public static let addToCloudMusicLibrary = SKCloudServiceCapability(rawValue: 1 << 8)
}

/// Whether the app may use the customer's Apple Music account.
public enum SKCloudServiceAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case denied = 1
    case restricted = 2
    case authorized = 3
}

/// The customer's Apple Music account. A web page can't reach one: there are no capabilities
/// and access is restricted.
open class SKCloudServiceController: NSObject {
    public override init() { super.init() }

    open class func authorizationStatus() -> SKCloudServiceAuthorizationStatus { .restricted }

    open class func requestAuthorization(_ handler: @escaping (SKCloudServiceAuthorizationStatus) -> Void) {
        // Stub only (SwiftUI Web): Apple Music needs a device signed in to an Apple Music account, which a page and the desktop app lack.
        _WebStub.used("SKCloudServiceController.requestAuthorization(_:)", "the answer is .restricted")
        handler(.restricted)
    }

    open func requestCapabilities(completionHandler: @escaping (SKCloudServiceCapability, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): Apple Music needs a device signed in to an Apple Music account, which a page and the desktop app lack.
        _WebStub.used("SKCloudServiceController.requestCapabilities(completionHandler:)", "the answer is no capabilities")
        completionHandler([], nil)
    }

    open func requestStorefrontCountryCode(completionHandler: @escaping (String?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): Apple Music needs a device signed in to an Apple Music account, which a page and the desktop app lack.
        _WebStub.used("SKCloudServiceController.requestStorefrontCountryCode(completionHandler:)", "it fails with SKError.cloudServiceNetworkConnectionFailed")
        completionHandler(nil, SKError(.cloudServiceNetworkConnectionFailed))
    }

    open func requestStorefrontIdentifier(completionHandler: @escaping (String?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): Apple Music needs a device signed in to an Apple Music account, which a page and the desktop app lack.
        _WebStub.used("SKCloudServiceController.requestStorefrontIdentifier(completionHandler:)", "it fails with SKError.cloudServiceNetworkConnectionFailed")
        completionHandler(nil, SKError(.cloudServiceNetworkConnectionFailed))
    }

    open func requestUserToken(forDeveloperToken developerToken: String, completionHandler: @escaping (String?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): Apple Music needs a device signed in to an Apple Music account, which a page and the desktop app lack.
        _WebStub.used("SKCloudServiceController.requestUserToken(forDeveloperToken:completionHandler:)", "it fails with SKError.cloudServicePermissionDenied")
        completionHandler(nil, SKError(.cloudServicePermissionDenied))
    }
}
