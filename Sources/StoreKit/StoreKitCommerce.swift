// The Advanced Commerce API's products, transaction details and renewal details (iOS 18.4),
// App Store merchandising (iOS 26), product icon phases, and smaller pieces StoreKit names
// beside them. A page has no App Store behind it: an Advanced Commerce product loads nothing
// to buy, no transaction or renewal carries Advanced Commerce details, and merchandising
// closes as soon as it opens, as the other App Store sheets do here.
#if os(WASI)
import WebFoundation
import UIKit
#else
import Foundation
#endif
import SwiftUI

// MARK: - Advanced Commerce products

/// A product the app's server describes to the App Store with a signed request, for apps with a
/// large or changing catalog.
public struct AdvancedCommerceProduct: Identifiable, Hashable, Sendable, CustomDebugStringConvertible {
    public typealias ID = String
    public typealias ProductType = Product.ProductType
    public typealias PurchaseResult = Product.PurchaseResult

    /// An option for an Advanced Commerce purchase.
    public struct PurchaseOption: Hashable, Sendable, CustomDebugStringConvertible {
        let name: String

        /// Says whether the purchase goes on when the App Store country changes during it.
        public static func onStorefrontChange(shouldContinuePurchase: @escaping @Sendable (Storefront) -> Bool) -> PurchaseOption {
            PurchaseOption(name: "onStorefrontChange")
        }

        public var debugDescription: String { "PurchaseOption(\(name))" }
    }

    public let id: ID
    public let type: ProductType

    /// The product the App Store knows by `id`. There is no App Store on the web, so this throws.
    public init(id: ID) async throws {
        throw StoreKitError.notAvailableInStorefront
    }

    /// Buys the product with the signed request the app's server made. Nothing can be bought on
    /// the web.
    public func purchase(compactJWS: String, options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        throw StoreKitError.notAvailableInStorefront
    }

    /// Every transaction for the product: none on the web.
    public var allTransactions: Transaction.Transactions { Transaction.all }
    /// The transactions that entitle the customer to the product: none on the web.
    public var currentEntitlements: Transaction.Transactions { Transaction.currentEntitlements }
    /// The newest transaction for the product: none on the web.
    public var latestTransaction: VerificationResult<Transaction>? { get async { nil } }

    public var debugDescription: String { "AdvancedCommerceProduct(id: \(id))" }

    public static func == (lhs: AdvancedCommerceProduct, rhs: AdvancedCommerceProduct) -> Bool { lhs.id == rhs.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

#if os(WASI)
extension AdvancedCommerceProduct {
    /// Buys the product, confirming in `scene`: nothing can be bought on the web.
    public func purchase(compactJWS: String, confirmIn scene: some UIScene, options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        try await purchase(compactJWS: compactJWS, options: options)
    }
}
#endif

// MARK: - Advanced Commerce details of a transaction

extension Transaction {
    /// The Advanced Commerce details of the transaction: none on the web, where no transaction
    /// exists.
    public var advancedCommerceInfo: AdvancedCommerceInfo? { nil }

    /// What an Advanced Commerce purchase bought, its price and its tax.
    public struct AdvancedCommerceInfo: Hashable, Sendable {
        public let description: String
        public let displayName: String
        public let estimatedTax: Decimal
        public let items: [Item]
        public let period: Product.SubscriptionPeriod?
        public let requestReferenceID: String
        public let taxCode: String
        public let taxExclusivePrice: Decimal
        public let taxRate: Decimal

        /// One item of the purchase.
        public struct Item: Hashable, Sendable {
            public let details: Details
            public let refunds: [Refund]?
            public let revocationDate: Date?

            /// The item's name, SKU, price and offer.
            public struct Details: Hashable, Sendable {
                public let description: String
                public let displayName: String
                public let offer: Offer?
                public let price: Decimal
                public let sku: String
            }
        }

        /// A discount on an item.
        public struct Offer: Hashable, Sendable {
            /// Why the item is discounted.
            public enum Reason: String, Hashable, Sendable {
                case acquisition = "ACQUISITION"
                case retention = "RETENTION"
                case winBack = "WIN_BACK"
            }

            public let period: Product.SubscriptionPeriod
            public let periodCount: Int
            public let price: Decimal
            public let reason: Reason
        }

        /// Money given back for an item.
        public struct Refund: Hashable, Sendable {
            /// Why the item was refunded.
            public enum Reason: String, Hashable, Sendable {
                case legal = "LEGAL"
                case modifyItems = "MODIFY_ITEMS"
                case other = "OTHER"
                case unfulfilled = "UNFULFILLED"
                case unintended = "UNINTENDED"
                case unsatisfied = "UNSATISFIED"
            }

            /// How much of the item was refunded.
            public enum RefundType: String, Hashable, Sendable {
                case custom = "CUSTOM"
                case full = "FULL"
                case proRated = "PRORATED"
            }

            public let amount: Decimal
            public let date: Date
            public let reason: Reason
            public let type: RefundType
        }
    }
}

// MARK: - Advanced Commerce details of a renewal

extension Product.SubscriptionInfo.RenewalInfo {
    /// The Advanced Commerce details of the next renewal: none on the web, where nothing renews.
    public var advancedCommerceInfo: AdvancedCommerceInfo? { nil }

    /// What the next renewal of an Advanced Commerce subscription will bill.
    public struct AdvancedCommerceInfo: Hashable, Sendable {
        public let consistencyToken: String
        public let description: String
        public let displayName: String
        public let items: [Item]
        public let period: Product.SubscriptionPeriod
        public let requestReferenceID: String
        public let taxCode: String

        /// One item of the renewal.
        public struct Item: Hashable, Sendable {
            public typealias Details = Transaction.AdvancedCommerceInfo.Item.Details

            /// A price increase for the item.
            public struct PriceIncreaseInfo: Hashable, Sendable {
                /// Where the price increase stands.
                public enum Status: String, Hashable, Sendable {
                    case accepted = "ACCEPTED"
                    case pending = "PENDING"
                    case scheduled = "SCHEDULED"
                }

                public let dependentSKUs: [String]
                public let price: Decimal
                public let status: Status
            }

            public let details: Details
            public let priceIncreaseInfo: PriceIncreaseInfo?
        }
    }
}

// MARK: - Offers' payment modes

extension Transaction.Offer {
    /// How the customer pays for an offer.
    public struct PaymentMode: RawRepresentable, Hashable, Sendable {
        public typealias RawValue = String
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let freeTrial = PaymentMode(rawValue: "FREE_TRIAL")
        public static let payAsYouGo = PaymentMode(rawValue: "PAY_AS_YOU_GO")
        public static let payUpFront = PaymentMode(rawValue: "PAY_UP_FRONT")
        public static let oneTime = PaymentMode(rawValue: "ONE_TIME")

        /// The payment mode's name, as the App Store shows it.
        public var localizedDescription: String { Transaction.OfferPaymentMode(rawValue: rawValue).localizedDescription }
    }
}

// MARK: - Merchandising

/// A kind of App Store merchandising an app can show.
public struct AppStoreMerchandisingKind: Hashable, Sendable {
    let name: String
    let id: String

    /// A bundle of subscriptions, by its identifier.
    public static func subscriptionBundle(_ id: String) -> AppStoreMerchandisingKind {
        AppStoreMerchandisingKind(name: "subscriptionBundle", id: id)
    }

    /// How the merchandising ended.
    public enum PresentationResult: Sendable {
        case dismissed
        case purchaseCompleted(VerificationResult<Transaction>)
    }
}

#if os(WASI)
extension AppStore {
    /// Shows App Store merchandising. There is no App Store on the web, so this throws.
    @MainActor
    public static func presentMerchandising(_ kind: AppStoreMerchandisingKind, from scene: some UIScene) async throws
        -> AppStoreMerchandisingKind.PresentationResult {
        throw StoreKitError.unsupported
    }
}
#endif

extension View {
    /// Shows App Store merchandising while `isPresented` is true. There is none on the web: it
    /// closes as soon as it opens and `onDismiss` gets `StoreKitError.unsupported`.
    nonisolated public func appStoreMerchandising(
        isPresented: Binding<Bool>, kind: AppStoreMerchandisingKind,
        onDismiss: (@MainActor (Result<AppStoreMerchandisingKind.PresentationResult, any Error>) async -> Void)? = nil
    ) -> some View {
        modifier(_UnavailableStoreSheet(isPresented: isPresented, closed: {
            guard let onDismiss else { return }
            Task { @MainActor in await onDismiss(.failure(StoreKitError.unsupported)) }
        }))
    }
}

// MARK: - Product icons

/// Where loading a product's promotional icon stands, for a product view's icon closure.
public enum ProductIconPhase: Sendable {
    case loading
    case success(Image)
    /// The product has no promotional icon (on the web, none does).
    case unavailable
    case failure(any Error)

    /// The promotional icon, once loaded.
    public var promotionalIcon: Image? {
        if case .success(let image) = self { return image }
        return nil
    }

    /// The error loading failed with.
    public var error: (any Error)? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

// MARK: - Smaller pieces

/// A request the App Store refused as malformed.
public struct InvalidRequestError: Error, Hashable, Sendable {
    public let code: Int
    public let message: String
}

extension PaymentMethodBinding {
    public typealias ID = String
}

extension PaymentMethodBinding.PaymentMethodBindingError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidPinningID: "The payment method's identifier is invalid."
        case .notEligible: "The payment method can't be bound."
        case .failed: "Binding the payment method failed."
        }
    }

    public var failureReason: String? {
        switch self {
        case .invalidPinningID: "The identifier names no payment method."
        case .notEligible: "The customer isn't eligible to bind a payment method here."
        case .failed: "The App Store couldn't bind the payment method."
        }
    }

    public var recoverySuggestion: String? { nil }
}

extension DateComponents {
    /// The length of a subscription period, to add to a date with a calendar.
    public init(subscriptionPeriod: Product.SubscriptionPeriod) {
        self.init()
        switch subscriptionPeriod.unit {
        case .day: day = subscriptionPeriod.value
        case .week: day = subscriptionPeriod.value * 7
        case .month: month = subscriptionPeriod.value
        case .year: year = subscriptionPeriod.value
        }
    }
}

extension EntitlementTaskState where State == VerificationResult<Transaction>? {
    /// The verified transaction that entitles the customer, once loaded.
    public var transaction: Transaction? {
        guard case .success(let result?) = self else { return nil }
        return try? result.payloadValue
    }
}
