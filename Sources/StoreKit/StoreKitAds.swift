// The App Store promotion API that ad SDKs and apps call: SKAdNetwork attribution, the App Store
// overlay banner and the in-app product page (SKStoreProductViewController). The web has no App
// Store to attribute installs to or show a product from, so attribution calls report
// `SKANError.unsupported`, an overlay tells its delegate it failed to load, and a product page
// reports its product as not available. Ad SDKs that call these compile and carry on.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - SKAdNetwork

/// Install attribution for ad networks. The web has none: every call reports `unsupported`.
open class SKAdNetwork: NSObject {
    /// The coarse conversion value a postback reports.
    public struct CoarseConversionValue: RawRepresentable, Hashable, Sendable {
        public typealias RawValue = String
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let high = CoarseConversionValue(rawValue: "high")
        public static let medium = CoarseConversionValue(rawValue: "medium")
        public static let low = CoarseConversionValue(rawValue: "low")
    }

    private static var unsupported: SKANError { SKANError(.unsupported) }

    /// Registers the app for attribution. Nothing records it on the web.
    open class func registerAppForAdNetworkAttribution() {}

    /// Updates the conversion value. Nothing records it on the web.
    open class func updateConversionValue(_ conversionValue: Int) {}

    open class func updatePostbackConversionValue(_ conversionValue: Int, completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(unsupported)
    }

    open class func updatePostbackConversionValue(_ fineValue: Int, coarseValue: CoarseConversionValue,
                                                  completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(unsupported)
    }

    open class func updatePostbackConversionValue(_ fineValue: Int, coarseValue: CoarseConversionValue, lockWindow: Bool,
                                                  completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(unsupported)
    }

    public class func updatePostbackConversionValue(_ conversionValue: Int) async throws {
        throw unsupported
    }

    public class func updatePostbackConversionValue(_ fineValue: Int, coarseValue: CoarseConversionValue) async throws {
        throw unsupported
    }

    public class func updatePostbackConversionValue(_ fineValue: Int, coarseValue: CoarseConversionValue, lockWindow: Bool) async throws {
        throw unsupported
    }

    /// Starts counting a view-through impression.
    open class func startImpression(_ impression: SKAdImpression, completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(unsupported)
    }

    public class func startImpression(_ impression: SKAdImpression) async throws {
        throw unsupported
    }

    /// Stops counting a view-through impression.
    open class func endImpression(_ impression: SKAdImpression, completionHandler: ((Error?) -> Void)? = nil) {
        completionHandler?(unsupported)
    }

    public class func endImpression(_ impression: SKAdImpression) async throws {
        throw unsupported
    }
}

/// An ad impression an ad network signed, for view-through attribution.
open class SKAdImpression: NSObject, @unchecked Sendable {
    open var sourceAppStoreItemIdentifier: NSNumber = NSNumber(value: 0)
    open var advertisedAppStoreItemIdentifier: NSNumber = NSNumber(value: 0)
    open var adNetworkIdentifier: String = ""
    open var adCampaignIdentifier: NSNumber = NSNumber(value: 0)
    open var sourceIdentifier: NSNumber = NSNumber(value: 0)
    open var adImpressionIdentifier: String = ""
    open var adType: String?
    open var adDescription: String?
    open var adPurchaserName: String?
    open var timestamp: NSNumber = NSNumber(value: 0)
    open var signature: String = ""
    open var version: String = ""

    public override init() { super.init() }

    public init(sourceAppStoreItemIdentifier: NSNumber, advertisedAppStoreItemIdentifier: NSNumber,
                adNetworkIdentifier: String, adCampaignIdentifier: NSNumber, adImpressionIdentifier: String,
                timestamp: NSNumber, signature: String, version: String) {
        self.sourceAppStoreItemIdentifier = sourceAppStoreItemIdentifier
        self.advertisedAppStoreItemIdentifier = advertisedAppStoreItemIdentifier
        self.adNetworkIdentifier = adNetworkIdentifier
        self.adCampaignIdentifier = adCampaignIdentifier
        self.adImpressionIdentifier = adImpressionIdentifier
        self.timestamp = timestamp
        self.signature = signature
        self.version = version
        super.init()
    }
}

// MARK: - App Store overlay

/// A banner that shows another app's App Store listing over the bottom of the screen. The web
/// has no App Store, so presenting one tells the delegate it failed to load.
@MainActor
open class SKOverlay: NSObject {
    /// Where the banner sits.
    public enum Position: Int, Hashable, Sendable {
        case bottom = 0
        case bottomRaised = 1
    }

    /// What a banner shows.
    @MainActor
    open class Configuration: NSObject {
        fileprivate var additional: [String: Any] = [:]
    }

    /// A banner for an app.
    @MainActor
    open class AppConfiguration: Configuration {
        open var appIdentifier: String
        open var campaignToken: String?
        open var providerToken: String?
        open var customProductPageIdentifier: String?
        open var latestReleaseID: String?
        open var position: Position
        open var userDismissible: Bool = true
        private var impression: SKAdImpression?

        public init(appIdentifier: String, position: Position) {
            self.appIdentifier = appIdentifier
            self.position = position
            super.init()
        }

        open func setAdditionalValue(_ value: Any?, forKey key: String) { additional[key] = value }
        open func additionalValue(forKey key: String) -> Any? { additional[key] }
        open func setAdImpression(_ impression: SKAdImpression) { self.impression = impression }
    }

    /// A banner for the app's full version, shown from its App Clip.
    @MainActor
    open class AppClipConfiguration: Configuration {
        open var campaignToken: String?
        open var providerToken: String?
        open var customProductPageIdentifier: String?
        open var latestReleaseID: String?
        open var position: Position

        public init(position: Position) {
            self.position = position
            super.init()
        }

        open func setAdditionalValue(_ value: Any?, forKey key: String) { additional[key] = value }
        open func additionalValue(forKey key: String) -> Any? { additional[key] }
    }

    /// The frames a banner moves between, for animations alongside it.
    @MainActor
    open class TransitionContext: NSObject {
        open private(set) var startFrame: CGRect = .zero
        open private(set) var endFrame: CGRect = .zero
        private var animations: [() -> Void] = []

        open func addAnimation(_ block: @escaping () -> Void) { animations.append(block) }
    }

    public let configuration: Configuration
    open weak var delegate: (any SKOverlayDelegate)?

    public init(configuration: Configuration) {
        self.configuration = configuration
        super.init()
    }

    /// Shows the banner in `scene`. The web has no listing to show: the delegate hears that it
    /// failed to load.
    open func present(in scene: UIWindowScene) {
        delegate?.storeOverlayDidFailToLoad(self, error: SKError(.storeProductNotAvailable))
    }

    /// Hides the banner in `scene`. None is showing on the web.
    open class func dismiss(in scene: UIWindowScene) {}
}

/// Hears an App Store overlay load, appear and go away.
@MainActor
public protocol SKOverlayDelegate: AnyObject {
    func storeOverlayDidFailToLoad(_ overlay: SKOverlay, error: any Error)
    func storeOverlayWillStartPresentation(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext)
    func storeOverlayDidFinishPresentation(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext)
    func storeOverlayWillStartDismissal(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext)
    func storeOverlayDidFinishDismissal(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext)
}

extension SKOverlayDelegate {
    public func storeOverlayDidFailToLoad(_ overlay: SKOverlay, error: any Error) {}
    public func storeOverlayWillStartPresentation(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {}
    public func storeOverlayDidFinishPresentation(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {}
    public func storeOverlayWillStartDismissal(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {}
    public func storeOverlayDidFinishDismissal(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {}
}

// MARK: - Product page

// The keys of the parameters an app passes to `SKStoreProductViewController.loadProduct`.
public let SKStoreProductParameterITunesItemIdentifier = "id"
public let SKStoreProductParameterProductIdentifier = "productIdentifier"
public let SKStoreProductParameterCustomProductPageIdentifier = "ppid"
public let SKStoreProductParameterAffiliateToken = "at"
public let SKStoreProductParameterCampaignToken = "ct"
public let SKStoreProductParameterProviderToken = "pt"
public let SKStoreProductParameterAdvertisingPartnerToken = "advp"
public let SKStoreProductParameterAdNetworkIdentifier = "adNetworkId"
public let SKStoreProductParameterAdNetworkCampaignIdentifier = "adNetworkCampaignId"
public let SKStoreProductParameterAdNetworkTimestamp = "adNetworkTimestamp"
public let SKStoreProductParameterAdNetworkNonce = "adNetworkNonce"
public let SKStoreProductParameterAdNetworkAttributionSignature = "adNetworkAttributionSignature"
public let SKStoreProductParameterAdNetworkSourceAppStoreIdentifier = "adNetworkSourceAppStoreIdentifier"
public let SKStoreProductParameterAdNetworkSourceIdentifier = "adNetworkSourceIdentifier"
public let SKStoreProductParameterAdNetworkVersion = "adNetworkVersion"

/// An App Store product page shown inside the app. The web has no App Store, so loading a
/// product reports it as not available, and an app that presents the page anyway shows an
/// empty controller its delegate can close.
open class SKStoreProductViewController: UIViewController {
    open weak var delegate: (any SKStoreProductViewControllerDelegate)?

    private var notAvailable: SKError { SKError(.storeProductNotAvailable) }

    open func loadProduct(withParameters parameters: [String: Any], completionBlock: ((Bool, (any Error)?) -> Void)? = nil) {
        completionBlock?(false, notAvailable)
    }

    open func loadProduct(withParameters parameters: [String: Any], impression: SKAdImpression,
                          completionBlock: ((Bool, (any Error)?) -> Void)? = nil) {
        completionBlock?(false, notAvailable)
    }

    public func loadProduct(withParameters parameters: [String: Any]) async throws {
        throw notAvailable
    }

    public func loadProduct(withParameters parameters: [String: Any], impression: SKAdImpression) async throws {
        throw notAvailable
    }
}

/// Hears that the customer closed a product page.
@MainActor
public protocol SKStoreProductViewControllerDelegate: AnyObject {
    func productViewControllerDidFinish(_ viewController: SKStoreProductViewController)
}

extension SKStoreProductViewControllerDelegate {
    public func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {}
}

// MARK: - Receipts

/// Ends an app whose receipt is invalid. The web has no receipt to check, so the page goes on.
public func SKTerminateForInvalidReceipt() {}
