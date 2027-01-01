// Core Telephony on the web (OldOS's status bar and phone): a page can't read a SIM, so the network
// info answers no carrier, as an iPhone with no SIM does. Where the browser reports its link (the
// Network Information API: Chrome, on Android phones), a cellular link is one data service whose
// radio technology stands for the link's effective speed (slow-2g GPRS, 2g EDGE, 3g HSDPA, 4g
// LTE; the browser names nothing faster, so 5G reads as LTE), and a change of it posts the radio
// technology notifications and calls the notifier. Cellular data is reported as not restricted,
// as the browser decides what the network allows.
// The carrier information (`serviceSubscriberCellularProviders`, `subscriberCellularProvider`)
// is a stub only in a browser and the desktop app, which have no SIM: each warns once in the
// console (`_WebStub`) and answers nil. The radio technology is not marked, since a browser
// reports its own link's.
#if os(WASI)
@_exported import WebFoundation
#else
import Foundation
import WebFoundation   // also _WebStub
#endif

/// The radio technologies Core Telephony names (`CTRadioAccessTechnologyLTE` and the rest).
public let CTRadioAccessTechnologyGPRS = "CTRadioAccessTechnologyGPRS"
public let CTRadioAccessTechnologyEdge = "CTRadioAccessTechnologyEdge"
public let CTRadioAccessTechnologyWCDMA = "CTRadioAccessTechnologyWCDMA"
public let CTRadioAccessTechnologyHSDPA = "CTRadioAccessTechnologyHSDPA"
public let CTRadioAccessTechnologyHSUPA = "CTRadioAccessTechnologyHSUPA"
public let CTRadioAccessTechnologyCDMA1x = "CTRadioAccessTechnologyCDMA1x"
public let CTRadioAccessTechnologyCDMAEVDORev0 = "CTRadioAccessTechnologyCDMAEVDORev0"
public let CTRadioAccessTechnologyCDMAEVDORevA = "CTRadioAccessTechnologyCDMAEVDORevA"
public let CTRadioAccessTechnologyCDMAEVDORevB = "CTRadioAccessTechnologyCDMAEVDORevB"
public let CTRadioAccessTechnologyeHRPD = "CTRadioAccessTechnologyeHRPD"
public let CTRadioAccessTechnologyLTE = "CTRadioAccessTechnologyLTE"
public let CTRadioAccessTechnologyNRNSA = "CTRadioAccessTechnologyNRNSA"
public let CTRadioAccessTechnologyNR = "CTRadioAccessTechnologyNR"

extension Notification.Name {
    /// Posted when a service's radio technology changes, with the service identifier as object.
    public static let CTServiceRadioAccessTechnologyDidChange = Notification.Name("kCTServiceRadioAccessTechnologyDidChangeNotification")
    /// Posted when the radio technology changes, with the technology as object.
    public static let CTRadioAccessTechnologyDidChange = Notification.Name("kCTRadioAccessTechnologyDidChangeNotification")
}

/// A cellular service provider's details. A page has no SIM, so none is ever made here.
open class CTCarrier: NSObject, @unchecked Sendable {
    open var carrierName: String? { nil }
    open var mobileCountryCode: String? { nil }
    open var mobileNetworkCode: String? { nil }
    open var isoCountryCode: String? { nil }
    open var allowsVOIP: Bool { false }
}

/// Hears that a service's radio technology changed.
public protocol CTTelephonyNetworkInfoDelegate: AnyObject {
    func dataServiceIdentifierDidChange(_ identifier: String)
}

extension CTTelephonyNetworkInfoDelegate {
    public func dataServiceIdentifierDidChange(_ identifier: String) {}
}

/// The device's cellular services: on the web, the browser's cellular link when it reports one.
open class CTTelephonyNetworkInfo: NSObject, @unchecked Sendable {
    /// The one service a page can see, named as an iPhone names its first SIM's.
    static let serviceIdentifier = "0000000100000001"

    /// The browser's link, as the host reports it (`navigator.connection`); nil where it has none.
    nonisolated(unsafe) public static var _connection: (() -> _WebConnection?)? = {
        #if os(WASI)
        _WebNetworkStatus.connection?()
        #else
        nil
        #endif
    }

    private var technology: String?
    private var observer: Int?

    public override init() {
        super.init()
        technology = Self._connection?()?.radioAccessTechnology
        #if os(WASI)
        observer = _WebNetworkStatus.addObserver { [weak self] in self?._connectionChanged() }
        #endif
    }

    deinit {
        #if os(WASI)
        if let observer { _WebNetworkStatus.removeObserver(observer) }
        #endif
    }

    /// The host's report that the link changed: a new radio technology posts the notifications.
    public func _connectionChanged() {
        let now = Self._connection?()?.radioAccessTechnology
        guard now != technology else { return }
        technology = now
        let service = Self.serviceIdentifier
        NotificationCenter.default.post(name: .CTServiceRadioAccessTechnologyDidChange, object: service)
        NotificationCenter.default.post(name: .CTRadioAccessTechnologyDidChange, object: now)
        serviceSubscriberCellularProvidersDidUpdateNotifier?(service)
    }

    /// Each service's provider, by service identifier (nil: a page reads no SIM).
    open var serviceSubscriberCellularProviders: [String: CTCarrier]? {
        // Stub only (SwiftUI Web): a browser and the desktop app have no SIM, so no carrier to describe.
        _WebStub.used("CTTelephonyNetworkInfo.serviceSubscriberCellularProviders", "nil, as on an iPhone with no SIM")
        return nil
    }
    /// Called with the service's identifier when its link changes.
    open var serviceSubscriberCellularProvidersDidUpdateNotifier: ((String) -> Void)?
    /// Each service's radio technology, by service identifier (nil off a cellular link).
    open var serviceCurrentRadioAccessTechnology: [String: String]? { technology.map { [Self.serviceIdentifier: $0] } }
    /// The identifier of the service that carries data (nil off a cellular link).
    open var dataServiceIdentifier: String? { technology == nil ? nil : Self.serviceIdentifier }
    open weak var delegate: (any CTTelephonyNetworkInfoDelegate)?
    /// The provider of the one service (deprecated on iOS for the per-service dictionary).
    open var subscriberCellularProvider: CTCarrier? {
        // Stub only (SwiftUI Web): a browser and the desktop app have no SIM, so no carrier to describe.
        _WebStub.used("CTTelephonyNetworkInfo.subscriberCellularProvider", "nil, as on an iPhone with no SIM")
        return nil
    }
    /// Called when the provider changes (never, here).
    open var subscriberCellularProviderDidUpdateNotifier: ((CTCarrier) -> Void)?
    /// The radio technology of the one service (deprecated on iOS for the per-service dictionary).
    open var currentRadioAccessTechnology: String? { technology }
}

/// Whether the app may use cellular data.
public enum CTCellularDataRestrictedState: UInt, Sendable {
    case restrictedStateUnknown, restricted, notRestricted
}

/// The app's cellular data setting: not restricted, as the browser decides what the network allows.
open class CTCellularData: NSObject, @unchecked Sendable {
    open var restrictedState: CTCellularDataRestrictedState { .notRestricted }
    /// Called when the setting changes (never, here).
    open var cellularDataRestrictionDidUpdateNotifier: ((CTCellularDataRestrictedState) -> Void)?
}
