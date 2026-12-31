// Analytics on the web (decision 0029): the Apple SDK's API. An iOS app's GoogleService-Info.plist
// names no web data stream (Google Analytics measures a page under its own measurement ID), so
// events go nowhere: they are written to the console at Firebase's debug log level, as the SDK's
// debug view would show them, and dropped. Collection settings and the user ID are kept.
@_exported import FirebaseCore
import SwiftUI

/// Google Analytics for Firebase.
public final class Analytics: NSObject, @unchecked Sendable {
    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var enabled = true
        var userID: String?
        var properties: [String: String] = [:]
        var defaults: [String: Any] = [:]
        let instanceID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    }
    private static let state = State()

    /// Logs an event with its parameters.
    public static func logEvent(_ name: String, parameters: [String: Any]?) {
        let (enabled, defaults) = state.lock.withLock { (state.enabled, state.defaults) }
        guard enabled, FirebaseConfiguration.shared.loggerLevel == .debug else { return }
        let merged = defaults.merging(parameters ?? [:]) { _, new in new }
        print("[FirebaseAnalytics] Logging event: \(name), params: \(merged)")
    }

    public static func setUserID(_ userID: String?) { state.lock.withLock { state.userID = userID } }

    public static func setUserProperty(_ value: String?, forName name: String) {
        state.lock.withLock { state.properties[name] = value }
    }

    public static func setAnalyticsCollectionEnabled(_ analyticsCollectionEnabled: Bool) {
        state.lock.withLock { state.enabled = analyticsCollectionEnabled }
    }

    public static func setSessionTimeoutInterval(_ sessionTimeoutInterval: TimeInterval) {}

    public static func setDefaultEventParameters(_ parameters: [String: Any]?) {
        state.lock.withLock { state.defaults = parameters ?? [:] }
    }

    public static func appInstanceID() -> String? { state.instanceID }

    public static func resetAnalyticsData() {
        state.lock.withLock {
            state.userID = nil
            state.properties = [:]
        }
    }

    public static func sessionID() async throws -> Int64 { 0 }

    public static func setConsent(_ consentSettings: [ConsentType: ConsentStatus]) {}
}

public struct ConsentType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let adStorage = ConsentType(rawValue: "ad_storage")
    public static let analyticsStorage = ConsentType(rawValue: "analytics_storage")
    public static let adUserData = ConsentType(rawValue: "ad_user_data")
    public static let adPersonalization = ConsentType(rawValue: "ad_personalization")
}

public struct ConsentStatus: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let granted = ConsentStatus(rawValue: "granted")
    public static let denied = ConsentStatus(rawValue: "denied")
}

extension View {
    /// Logs a screen view when the view appears.
    public func analyticsScreen(name: String, class screenClass: String = "View", extraParameters: [String: Any] = [:]) -> some View {
        let parameters = _Carried(value: extraParameters.merging([AnalyticsParameterScreenName: name, AnalyticsParameterScreenClass: screenClass]) { _, new in new })
        return onAppear { Analytics.logEvent(AnalyticsEventScreenView, parameters: parameters.value as? [String: Any]) }
    }
}

struct _Carried: @unchecked Sendable { let value: Any }

public let AnalyticsEventAddPaymentInfo = "add_payment_info"
public let AnalyticsEventAddShippingInfo = "add_shipping_info"
public let AnalyticsEventAddToCart = "add_to_cart"
public let AnalyticsEventAddToWishlist = "add_to_wishlist"
public let AnalyticsEventAppOpen = "app_open"
public let AnalyticsEventBeginCheckout = "begin_checkout"
public let AnalyticsEventEarnVirtualCurrency = "earn_virtual_currency"
public let AnalyticsEventGenerateLead = "generate_lead"
public let AnalyticsEventJoinGroup = "join_group"
public let AnalyticsEventLevelEnd = "level_end"
public let AnalyticsEventLevelStart = "level_start"
public let AnalyticsEventLevelUp = "level_up"
public let AnalyticsEventLogin = "login"
public let AnalyticsEventPostScore = "post_score"
public let AnalyticsEventPurchase = "purchase"
public let AnalyticsEventRefund = "refund"
public let AnalyticsEventRemoveFromCart = "remove_from_cart"
public let AnalyticsEventScreenView = "screen_view"
public let AnalyticsEventSearch = "search"
public let AnalyticsEventSelectContent = "select_content"
public let AnalyticsEventSelectItem = "select_item"
public let AnalyticsEventSelectPromotion = "select_promotion"
public let AnalyticsEventShare = "share"
public let AnalyticsEventSignUp = "sign_up"
public let AnalyticsEventSpendVirtualCurrency = "spend_virtual_currency"
public let AnalyticsEventTutorialBegin = "tutorial_begin"
public let AnalyticsEventTutorialComplete = "tutorial_complete"
public let AnalyticsEventUnlockAchievement = "unlock_achievement"
public let AnalyticsEventViewCart = "view_cart"
public let AnalyticsEventViewItem = "view_item"
public let AnalyticsEventViewItemList = "view_item_list"
public let AnalyticsEventViewPromotion = "view_promotion"
public let AnalyticsEventViewSearchResults = "view_search_results"

public let AnalyticsParameterAchievementID = "achievement_id"
public let AnalyticsParameterAffiliation = "affiliation"
public let AnalyticsParameterCharacter = "character"
public let AnalyticsParameterContent = "content"
public let AnalyticsParameterContentType = "content_type"
public let AnalyticsParameterCoupon = "coupon"
public let AnalyticsParameterCurrency = "currency"
public let AnalyticsParameterDiscount = "discount"
public let AnalyticsParameterGroupID = "group_id"
public let AnalyticsParameterItemCategory = "item_category"
public let AnalyticsParameterItemID = "item_id"
public let AnalyticsParameterItemListID = "item_list_id"
public let AnalyticsParameterItemListName = "item_list_name"
public let AnalyticsParameterItemName = "item_name"
public let AnalyticsParameterItems = "items"
public let AnalyticsParameterLevel = "level"
public let AnalyticsParameterLevelName = "level_name"
public let AnalyticsParameterLocation = "location"
public let AnalyticsParameterMethod = "method"
public let AnalyticsParameterPrice = "price"
public let AnalyticsParameterQuantity = "quantity"
public let AnalyticsParameterScore = "score"
public let AnalyticsParameterScreenClass = "screen_class"
public let AnalyticsParameterScreenName = "screen_name"
public let AnalyticsParameterSearchTerm = "search_term"
public let AnalyticsParameterShipping = "shipping"
public let AnalyticsParameterSuccess = "success"
public let AnalyticsParameterTax = "tax"
public let AnalyticsParameterTransactionID = "transaction_id"
public let AnalyticsParameterValue = "value"
public let AnalyticsParameterVirtualCurrencyName = "virtual_currency_name"
public let AnalyticsUserPropertySignUpMethod = "sign_up_method"
public let AnalyticsUserPropertyAllowAdPersonalizationSignals = "allow_personalized_ads"
