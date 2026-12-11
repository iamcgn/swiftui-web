// The rest of StoreKit's edges: the App Store overlay as a view modifier, buying outside the
// App Store (ExternalPurchase, ExternalPurchaseLink, ExternalLinkAccount), binding a payment
// method, Apple Arcade checks, the Apple Music setup keys and the offer modifiers of a
// subscription store. A web page sells nothing through the App Store and has no Arcade or Apple
// Music account, so eligibility checks answer no, notices and bindings throw, and the offer
// modifiers leave the store as it is.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - Names for subscription status

public typealias SubscriptionStatus = Product.SubscriptionInfo.Status
public typealias SubscriptionRenewalInfo = Product.SubscriptionInfo.RenewalInfo
public typealias SubscriptionRenewalState = Product.SubscriptionInfo.RenewalState

// MARK: - Overlay and offers on views

extension View {
    /// Shows an App Store overlay while `isPresented` is true. The web has no listing to show,
    /// so the view is drawn as it is.
    nonisolated public func appStoreOverlay(isPresented: Binding<Bool>, configuration: @escaping () -> SKOverlay.Configuration) -> some View {
        self
    }

    /// Picks the offer a subscription store shows for each plan. The web's store lists no plans,
    /// so the closure is never called.
    nonisolated public func preferredSubscriptionOffer(
        _ selectOffer: @escaping (Product, Product.SubscriptionInfo, [Product.SubscriptionOffer]) -> Product.SubscriptionOffer?) -> some View {
        self
    }

    /// Applies a promotional offer, signed by the app's server, to a subscription store's plans.
    nonisolated public func subscriptionPromotionalOffer(
        offer: @escaping (Product, Product.SubscriptionInfo) -> Product.SubscriptionOffer?,
        compactJWS: @escaping (Product, Product.SubscriptionInfo, Product.SubscriptionOffer) async throws -> String) -> some View {
        self
    }

    /// Applies an introductory offer, signed by the app's server, to a subscription store's plans.
    nonisolated public func subscriptionIntroductoryOffer(
        applyOffer: @escaping (Product, Product.SubscriptionInfo) -> Bool,
        compactJWS: @escaping (Product, Product.SubscriptionInfo) async throws -> String) -> some View {
        self
    }
}

// MARK: - Entitlement tasks and store content

extension EntitlementTaskState {
    /// The state with its loaded value replaced by the state `transform` makes from it.
    public func flatMap<T>(_ transform: (State) async throws -> EntitlementTaskState<T>) async -> EntitlementTaskState<T> {
        switch self {
        case .loading: return .loading
        case .failure(let error): return .failure(error)
        case .success(let value):
            do { return try await transform(value) } catch { return .failure(error) }
        }
    }
}

extension StoreContentBuilder {
    public static func buildIf<C: StoreContent>(_ content: C?) -> C? { content }
}

// MARK: - Buying outside the App Store

/// A purchase made outside the App Store, after a notice the system shows. The web is not an
/// eligible storefront, so no notice can be shown.
public enum ExternalPurchase {
    /// What the customer chose in the notice.
    public enum NoticeResult: Equatable, Hashable, Sendable {
        case continuedWithExternalPurchaseToken(token: String)
        case cancelled
    }

    /// Whether the notice can be shown: never on the web.
    public static var canPresent: Bool {
        get async { false }
    }

    /// Shows the notice. The web is not eligible, so the call fails without showing anything.
    public static func presentNoticeSheet() async throws -> NoticeResult {
        throw StoreKitError.notAvailableInStorefront
    }
}

/// A link out of the app to buy on the developer's own site. The web is not an eligible
/// storefront, so no link can be opened this way; a page can link to the site itself.
public enum ExternalPurchaseLink {
    /// Whether the app may open the link: never on the web.
    public static var canOpen: Bool {
        get async { false }
    }

    /// The links the app may open: none on the web.
    public static var eligibleURLs: [URL]? {
        get async { nil }
    }

    /// Opens the link. The web is not eligible, so the call fails.
    public static func open() async throws {
        throw StoreKitError.notAvailableInStorefront
    }

    /// Opens one of the eligible links. None is eligible on the web.
    public static func open(url: URL) async throws {
        throw StoreKitError.notAvailableInStorefront
    }
}

/// A link out of a reader app to make or manage an account. Not available on the web.
public enum ExternalLinkAccount {
    /// Whether the app may open the link: never on the web.
    public static var canOpen: Bool {
        get async { false }
    }

    /// Opens the link. The web is not eligible, so the call fails.
    public static func open() async throws {
        throw StoreKitError.notAvailableInStorefront
    }
}

// MARK: - Payment method binding

/// Binds a payment method to the customer's App Store account. There is no account on the web,
/// so binding fails as not eligible.
public struct PaymentMethodBinding: Hashable, Sendable {
    /// Why a binding failed.
    public enum PaymentMethodBindingError: Error, Equatable, Hashable, Sendable {
        case invalidPinningID
        case notEligible
        case failed
    }

    public let id: String

    /// A binding for the payment method a pinning identifier names. An empty identifier is
    /// invalid.
    public init(id: String) async throws {
        guard !id.isEmpty else { throw PaymentMethodBindingError.invalidPinningID }
        self.id = id
    }

    /// Binds the payment method. Nothing on the web is eligible.
    public func bind() async throws {
        throw PaymentMethodBindingError.notEligible
    }
}

// MARK: - Apple Arcade

/// Checks an Apple Arcade game's subscription. The web has no Arcade account, so every check
/// reports an error.
open class SKArcadeService: NSObject {
    open class func registerArcadeAppWithRandom(fromLib randomFromLib: Data, randomFromLibLength: UInt32,
                                                resultHandler: @escaping (Data?, UInt32, Data?, UInt32, (any Error)?) -> Void) {
        resultHandler(nil, 0, nil, 0, SKError(.unknown))
    }

    open class func arcadeSubscriptionStatus(withNonce nonce: UInt64,
                                             resultHandler: @escaping (Data?, UInt32, Data?, UInt32, (any Error)?) -> Void) {
        resultHandler(nil, 0, nil, 0, SKError(.unknown))
    }

    open class func repairArcadeApp() {}
}

// MARK: - Apple Music setup

/// The keys of the options an Apple Music setup view takes.
public struct SKCloudServiceSetupOptionsKey: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let action = SKCloudServiceSetupOptionsKey(rawValue: "SKCloudServiceSetupOptionsActionKey")
    public static let iTunesItemIdentifier = SKCloudServiceSetupOptionsKey(rawValue: "SKCloudServiceSetupOptionsITunesItemIdentifierKey")
    public static let affiliateToken = SKCloudServiceSetupOptionsKey(rawValue: "SKCloudServiceSetupOptionsAffiliateTokenKey")
    public static let campaignToken = SKCloudServiceSetupOptionsKey(rawValue: "SKCloudServiceSetupOptionsCampaignTokenKey")
    public static let messageIdentifier = SKCloudServiceSetupOptionsKey(rawValue: "SKCloudServiceSetupOptionsMessageIdentifierKey")
}

/// What an Apple Music setup view offers the customer.
public struct SKCloudServiceSetupAction: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let subscribe = SKCloudServiceSetupAction(rawValue: "subscribe")
}

/// The message an Apple Music setup view shows.
public struct SKCloudServiceSetupMessageIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let join = SKCloudServiceSetupMessageIdentifier(rawValue: "join")
    public static let connect = SKCloudServiceSetupMessageIdentifier(rawValue: "connect")
    public static let addMusic = SKCloudServiceSetupMessageIdentifier(rawValue: "addMusic")
    public static let playMusic = SKCloudServiceSetupMessageIdentifier(rawValue: "playMusic")
}
