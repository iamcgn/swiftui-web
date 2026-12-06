// The details StoreKit 2's values carry beyond the basics: the signed parts of a verification
// result, a renewal's expiration reason and price, the app transaction's identifiers, the
// promotion order of products, the localized names of the small value types, and the
// descriptions of StoreKit's errors. On the web the App Store signs nothing and sells nothing,
// so the signed parts are empty, promotion changes throw `StoreKitError.unsupported`, and the
// optional details are nil, as they are for a value the App Store left them out of.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The identifier the App Store gives a device's verification: none on the web.
private let noNonce = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

// MARK: - Verification results

extension VerificationResult: CustomDebugStringConvertible {
    /// The value's JWS payload. Nothing on the web is signed, so it is empty.
    public var payloadData: Data { Data() }
    /// The JWS header. Empty on the web.
    public var headerData: Data { Data() }
    /// The header and payload the signature covers. Empty on the web.
    public var signedData: Data { Data() }
    /// The raw signature. Empty on the web.
    public var signatureData: Data { Data() }
    /// When the App Store signed the value: never on the web, so the reference date of 1970.
    public var signedDate: Date { Date(timeIntervalSince1970: 0) }
    /// The device verification the App Store computed: empty on the web.
    public var deviceVerification: Data { Data() }
    /// The nonce of `deviceVerification`: the all-zero UUID on the web.
    public var deviceVerificationNonce: UUID { noNonce }

    public var debugDescription: String {
        switch self {
        case .verified(let value): "verified(\(value))"
        case .unverified(let value, let error): "unverified(\(value), \(error))"
        }
    }
}

extension VerificationResult.VerificationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .revokedCertificate: "The certificate that signed the value was revoked."
        case .invalidCertificateChain: "The certificate chain that signed the value is not valid."
        case .invalidDeviceVerification: "The value was signed for another device."
        case .invalidEncoding: "The signed value is not encoded correctly."
        case .invalidSignature: "The value's signature is not valid."
        case .missingRequiredProperties: "The signed value is missing required properties."
        }
    }
    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { nil }
}

// MARK: - Transactions

extension Transaction: CustomDebugStringConvertible {
    public typealias ID = UInt64

    /// The identifier of the app transaction this transaction belongs to: empty on the web.
    public var appTransactionID: String { "" }
    /// The line item the App Store's server records the purchase under: nil on the web.
    public var webOrderLineItemID: String? { nil }
    /// The device verification the App Store computed: empty on the web.
    public var deviceVerification: Data { Data() }
    /// The nonce of `deviceVerification`: the all-zero UUID on the web.
    public var deviceVerificationNonce: UUID { noNonce }
    /// The status of the subscription this transaction bought: none on the web.
    public var subscriptionStatus: Product.SubscriptionInfo.Status? { get async { nil } }

    public var debugDescription: String {
        "Transaction(id: \(id), productID: \(productID), productType: \(productType.rawValue), purchaseDate: \(purchaseDate))"
    }
}

extension Transaction.Offer {
    /// How the customer pays for the offer.
    public typealias PaymentMode = Transaction.OfferPaymentMode
}

extension Transaction.OfferPaymentMode {
    public typealias RawValue = String

    /// The payment mode's name, as the App Store shows it.
    public var localizedDescription: String {
        switch self {
        case .freeTrial: "Free Trial"
        case .payAsYouGo: "Pay As You Go"
        case .payUpFront: "Pay Up Front"
        case .oneTime: "One Time"
        default: rawValue
        }
    }
}

extension Transaction.OfferType {
    public typealias RawValue = Int

    /// The offer type's name, as the App Store shows it.
    public var localizedDescription: String {
        switch self {
        case .introductory: "Introductory"
        case .promotional: "Promotional"
        case .code: "Offer Code"
        case .winBack: "Win-Back"
        default: "Unknown"
        }
    }
}

extension Transaction.OwnershipType {
    public typealias RawValue = String

    /// The ownership type's name, as the App Store shows it.
    public var localizedDescription: String {
        self == .familyShared ? "Family Shared" : "Purchased"
    }
}

extension Transaction.Reason {
    public typealias RawValue = String
}

extension Transaction.RevocationReason {
    public typealias RawValue = Int
}

extension Transaction.Transactions.AsyncIterator {
    public typealias Element = VerificationResult<Transaction>
}

extension Transaction.RefundRequestError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .duplicateRequest: "A refund was already requested for this transaction."
        case .failed: "The refund request could not be made."
        }
    }
    public var failureReason: String? {
        switch self {
        case .duplicateRequest: "The App Store is already reviewing a refund request for this transaction."
        case .failed: "There is no App Store to ask for a refund."
        }
    }
    public var recoverySuggestion: String? { nil }
}

// MARK: - The App Store

extension AppStore {
    /// The platform an app was first bought on.
    public struct Platform: RawRepresentable, Equatable, Hashable, Sendable {
        public typealias RawValue = String
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let iOS = Platform(rawValue: "iOS")
        public static let macOS = Platform(rawValue: "macOS")
        public static let tvOS = Platform(rawValue: "tvOS")
        public static let visionOS = Platform(rawValue: "visionOS")
    }

    /// The age rating of the app on the App Store: none on the web.
    public static var ageRatingCode: Int? { get async { nil } }

    /// The identifier the App Store uses to verify this device: none on the web.
    public static var deviceVerificationID: UUID? { nil }
}

extension AppStore.Environment {
    public typealias RawValue = String
}

extension AppTransaction: CustomDebugStringConvertible {
    /// The app's App Store identifier: nil outside the production App Store.
    public var appID: UInt64? { nil }
    /// The app transaction's identifier: empty on the web.
    public var appTransactionID: String { "" }
    /// The identifier of the app version on the App Store: nil outside the production App Store.
    public var appVersionID: UInt64? { nil }
    /// The device verification the App Store computed: empty on the web.
    public var deviceVerification: Data { Data() }
    /// The nonce of `deviceVerification`: the all-zero UUID on the web.
    public var deviceVerificationNonce: UUID { noNonce }
    /// The app transaction's JSON: empty, as nothing on the web is signed.
    public var jsonRepresentation: Data { Data() }
    /// The platform the customer first got the app on.
    public var originalPlatform: AppStore.Platform { .iOS }
    /// When the customer preordered the app: nil when they didn't.
    public var preorderDate: Date? { nil }

    public var debugDescription: String {
        "AppTransaction(bundleID: \(bundleID), appVersion: \(appVersion), environment: \(environment.rawValue))"
    }
}

extension StoreKitError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknown: "An unknown error occurred."
        case .userCancelled: "The customer cancelled."
        case .networkError(let error): "A network error occurred: \(error.localizedDescription)"
        case .systemError(let error): "A system error occurred: \(error.localizedDescription)"
        case .notAvailableInStorefront: "The product is not available in this storefront."
        case .notEntitled: "The app is not entitled to this."
        case .unsupported: "The App Store is not available in a web browser."
        }
    }
    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { nil }
}

// MARK: - Products

extension Product: CustomDebugStringConvertible {
    public var debugDescription: String {
        "Product(id: \(id), type: \(type.rawValue), displayName: \(displayName), displayPrice: \(displayPrice))"
    }

    /// The transactions that entitle the customer to this product now: none on the web.
    public var currentEntitlements: Transaction.Transactions { Transaction.Transactions() }

    /// The state of loading several products, as a `storeProductsTask` reports it.
    public enum CollectionTaskState: Sendable {
        case loading
        case success([Product], unavailable: [Product.ID])
        case failure(any Error)

        /// The products that loaded: nil until they have.
        public var products: [Product]? {
            if case .success(let products, _) = self { return products }
            return nil
        }
    }

    /// The order and visibility of the app's promoted in-app purchases on its App Store page.
    /// The web has no App Store page: there are none to read, and changes throw
    /// `StoreKitError.unsupported`.
    public struct PromotionInfo: Equatable, Hashable, Sendable {
        /// Whether the App Store shows a promoted product.
        public enum Visibility: String, Equatable, Hashable, Sendable {
            public typealias RawValue = String
            case appStoreConnectDefault
            case visible
            case hidden
        }

        public let productID: Product.ID
        public var visibility: Visibility

        public init(productID: Product.ID, visibility: Visibility) {
            self.productID = productID
            self.visibility = visibility
        }

        /// The promoted products in the order the App Store shows them: none on the web.
        public static var currentOrder: [PromotionInfo] { get async throws { [] } }

        /// Saves this product's visibility (throws on the web).
        public func update() async throws { throw StoreKitError.unsupported }

        /// Saves the order and visibility of every promoted product (throws on the web).
        public static func updateAll(_ promotionOrder: some Collection<PromotionInfo>) async throws {
            throw StoreKitError.unsupported
        }

        /// Saves the order of the promoted products (throws on the web).
        public static func updateProductOrder(byID productIDs: some Collection<Product.ID>) async throws {
            throw StoreKitError.unsupported
        }

        /// Saves one product's visibility (throws on the web).
        public static func updateProductVisibility(_ visibility: Visibility, for productID: Product.ID) async throws {
            throw StoreKitError.unsupported
        }
    }
}

extension Product.ProductType {
    public typealias RawValue = String
}

extension Product.TaskState {
    /// The product that loaded: nil until it has.
    public var product: Product? {
        if case .success(let product) = self { return product }
        return nil
    }
}

extension Product.PurchaseOption: CustomDebugStringConvertible {
    public var debugDescription: String { "PurchaseOption(\(name): \(value))" }

    /// Asks the app whether to go on with a purchase when the storefront changes during it.
    /// The storefront never changes on the web, so the app is never asked.
    public static func onStorefrontChange(shouldContinuePurchase: @escaping (Storefront) -> Bool) -> Product.PurchaseOption {
        Product.PurchaseOption(name: "onStorefrontChange", value: "")
    }
}

extension Product.PurchaseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidQuantity: "The quantity is not valid."
        case .productUnavailable: "The product is not available."
        case .purchaseNotAllowed: "The customer can't make purchases."
        case .ineligibleForOffer: "The customer is not eligible for the offer."
        case .invalidOfferIdentifier: "The offer identifier is not valid."
        case .invalidOfferPrice: "The offer price is not valid."
        case .invalidOfferSignature: "The offer signature is not valid."
        case .missingOfferParameters: "The offer is missing parameters."
        case .paymentMethodBindingConfigurationRequired: "The purchase needs a payment method set up first."
        }
    }
    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { nil }
}

extension Product.SubscriptionOffer.OfferType {
    public typealias RawValue = String

    /// The offer type's name, as the App Store shows it.
    public var localizedDescription: String {
        switch self {
        case .introductory: "Introductory"
        case .promotional: "Promotional"
        case .winBack: "Win-Back"
        default: rawValue
        }
    }
}

extension Product.SubscriptionOffer.PaymentMode {
    public typealias RawValue = String

    /// The payment mode's name, as the App Store shows it.
    public var localizedDescription: String {
        switch self {
        case .freeTrial: "Free Trial"
        case .payAsYouGo: "Pay As You Go"
        case .payUpFront: "Pay Up Front"
        default: rawValue
        }
    }
}

extension Product.SubscriptionInfo {
    /// The statuses of the subscription a transaction bought: none on the web.
    public static func status(transactionID: Transaction.ID) async throws -> Product.SubscriptionInfo.Status? { nil }
}

extension Product.SubscriptionInfo.RenewalState {
    public typealias RawValue = Int
}

extension Product.SubscriptionInfo.RenewalInfo: CustomDebugStringConvertible {
    /// Why a subscription expired.
    public struct ExpirationReason: RawRepresentable, Equatable, Hashable, Sendable {
        public typealias RawValue = Int
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let autoRenewDisabled = ExpirationReason(rawValue: 1)
        public static let billingError = ExpirationReason(rawValue: 2)
        public static let didNotConsentToPriceIncrease = ExpirationReason(rawValue: 3)
        public static let productUnavailable = ExpirationReason(rawValue: 4)
        public static let unknown = ExpirationReason(rawValue: 5)

        /// The reason's name, as the App Store shows it.
        public var localizedDescription: String {
            switch self {
            case .autoRenewDisabled: "Auto-Renew Disabled"
            case .billingError: "Billing Error"
            case .didNotConsentToPriceIncrease: "Did Not Consent to Price Increase"
            case .productUnavailable: "Product Unavailable"
            default: "Unknown"
            }
        }
    }

    /// Whether the customer agreed to a subscription's price increase.
    public enum PriceIncreaseStatus: Equatable, Hashable, Sendable {
        case noIncreasePending
        case pending
        case agreed

        /// The status's name, as the App Store shows it.
        public var localizedDescription: String {
            switch self {
            case .noIncreasePending: "No Increase Pending"
            case .pending: "Pending"
            case .agreed: "Agreed"
            }
        }
    }

    /// Why the subscription expired: nil while it is active.
    public var expirationReason: ExpirationReason? { nil }
    /// Whether the customer agreed to a price increase.
    public var priceIncreaseStatus: PriceIncreaseStatus { .noIncreasePending }
    /// The token the app gave the purchase: none on the web.
    public var appAccountToken: UUID? { nil }
    /// The identifier of the app transaction: empty on the web.
    public var appTransactionID: String { "" }
    /// The currency of `renewalPrice`: nil when the App Store didn't say.
    public var currency: Locale.Currency? { nil }
    /// The price the subscription renews at: nil when the App Store didn't say.
    public var renewalPrice: Decimal? { nil }
    /// The offer the subscription renews with: none on the web.
    public var offer: Transaction.Offer? { nil }
    /// The server environment the renewal details come from.
    public var environment: AppStore.Environment { .production }
    /// The start of the customer's latest unbroken run of the subscription.
    public var recentSubscriptionStartDate: Date { renewalDate ?? Date(timeIntervalSince1970: 0) }
    /// When the App Store signed the renewal details: never on the web, so 1970.
    public var signedDate: Date { Date(timeIntervalSince1970: 0) }
    /// The renewal details' JSON: empty, as nothing on the web is signed.
    public var jsonRepresentation: Data { Data() }
    /// The device verification the App Store computed: empty on the web.
    public var deviceVerification: Data { Data() }
    /// The nonce of `deviceVerification`: the all-zero UUID on the web.
    public var deviceVerificationNonce: UUID { noNonce }

    public var debugDescription: String {
        "RenewalInfo(originalTransactionID: \(originalTransactionID), currentProductID: \(currentProductID), willAutoRenew: \(willAutoRenew))"
    }
}

// MARK: - Subscription periods

extension Product.SubscriptionPeriod: CustomDebugStringConvertible {
    public static let everyThreeDays = Product.SubscriptionPeriod(value: 3, unit: .day)
    public static let everyTwoWeeks = Product.SubscriptionPeriod(value: 2, unit: .week)

    /// The dates one period covers, from `referenceDate`.
    public func dateRange(referenceDate: Date = Date()) -> Range<Date> {
        let component: Calendar.Component
        switch unit {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        case .year: component = .year
        }
        let end = Calendar(identifier: .gregorian).date(byAdding: component, value: value, to: referenceDate) ?? referenceDate
        return referenceDate..<max(end, referenceDate)
    }

    public var debugDescription: String { "SubscriptionPeriod(value: \(value), unit: \(unit))" }
}

extension Product.SubscriptionPeriod.Unit: Comparable, CustomDebugStringConvertible {
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    public var debugDescription: String { localizedDescription.lowercased() }
}

extension Product.SubscriptionPeriod.Unit.FormatStyle {
    public typealias FormatInput = Product.SubscriptionPeriod.Unit
    public typealias FormatOutput = String

    /// The style in another locale. Units are named in English on the web, so it is unchanged.
    public func locale(_ locale: Locale) -> Self { self }
}

#if os(WASI)
extension Product.SubscriptionPeriod {
    /// The dates one period covers from `referenceDate`, in a date-range format.
    public func formatted<S: WebFoundation.FormatStyle>(_ format: S, referenceDate: Date = Date()) -> S.FormatOutput
        where S.FormatInput == Range<Date> {
        format.format(dateRange(referenceDate: referenceDate))
    }
}
#else
extension Product.SubscriptionPeriod {
    /// The dates one period covers from `referenceDate`, in a date-range format.
    public func formatted<S: Foundation.FormatStyle>(_ format: S, referenceDate: Date = Date()) -> S.FormatOutput
        where S.FormatInput == Range<Date> {
        format.format(dateRange(referenceDate: referenceDate))
    }
}
#endif

// MARK: - Messages and purchase intents

extension Message.Reason {
    public typealias RawValue = String

    /// The reason's name, as the App Store shows it.
    public var localizedDescription: String {
        switch self {
        case .priceIncreaseConsent: "Price Increase Consent"
        case .billingIssue: "Billing Issue"
        case .winBackOffer: "Win-Back Offer"
        default: "Generic"
        }
    }
}

extension Message.Messages.AsyncIterator {
    public typealias Element = Message
}

extension PurchaseIntent {
    public typealias ID = Product.ID
}

extension PurchaseIntent.PurchaseIntents.AsyncIterator {
    public typealias Element = PurchaseIntent
}

// MARK: - SKAdNetwork

/// The error domain of SKAdNetwork's errors.
public let SKANErrorDomain = "SKANErrorDomain"

/// An error SKAdNetwork reports. The web has no ad network attribution: its calls report
/// `unsupported`.
public struct SKANError: Error, Equatable, Hashable, Sendable {
    public static var errorDomain: String { SKANErrorDomain }

    public enum Code: Int, Equatable, Hashable, Sendable {
        case impressionMissingRequiredValue
        case unsupported
        case unknown
        case invalidCampaignId
        case invalidConversionValue
        case invalidSourceAppId
        case invalidAdvertisedAppId
        case invalidVersion
        case mismatchedSourceAppId
        case impressionNotFound
        case impressionTooShort
        case adNetworkIdMissing
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var impressionMissingRequiredValue: Code { .impressionMissingRequiredValue }
    public static var unsupported: Code { .unsupported }
    public static var unknown: Code { .unknown }
    public static var invalidCampaignId: Code { .invalidCampaignId }
    public static var invalidConversionValue: Code { .invalidConversionValue }
    public static var invalidSourceAppId: Code { .invalidSourceAppId }
    public static var invalidAdvertisedAppId: Code { .invalidAdvertisedAppId }
    public static var invalidVersion: Code { .invalidVersion }
    public static var mismatchedSourceAppId: Code { .mismatchedSourceAppId }
    public static var impressionNotFound: Code { .impressionNotFound }
    public static var impressionTooShort: Code { .impressionTooShort }
    public static var adNetworkIdMissing: Code { .adNetworkIdMissing }
}
