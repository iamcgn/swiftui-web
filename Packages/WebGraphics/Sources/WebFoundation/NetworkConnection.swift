// The browser's connection as the Network Information API reports it (`navigator.connection`,
// Chrome; on Android most fully), which Network's paths and Core Telephony's radio technology
// read on wasm. Plain values, so both readings are tested natively.

/// `navigator.connection`: the kind of link ("cellular", "wifi", "ethernet", "bluetooth",
/// "wimax", "mixed", "none", "other", "unknown"; Chrome on a desktop names none), its effective
/// speed ("slow-2g", "2g", "3g", "4g") and whether the person asked to save data.
public struct _WebConnection: Sendable, Equatable {
    public var type: String?
    public var effectiveType: String?
    public var saveData: Bool

    public init(type: String?, effectiveType: String? = nil, saveData: Bool = false) {
        self.type = type
        self.effectiveType = effectiveType
        self.saveData = saveData
    }

    /// The kind of interface a path runs over, as Network names them.
    public enum Interface: Sendable, Equatable {
        case wifi, cellular, wiredEthernet, other
    }

    /// The interface the link is, nil when the browser doesn't say (or says "unknown").
    public var interface: Interface? {
        switch type {
        case "wifi": return .wifi
        case "cellular": return .cellular
        case "ethernet": return .wiredEthernet
        case "bluetooth", "wimax", "mixed", "other": return .other
        default: return nil
        }
    }

    /// Whether the browser says there is no link at all.
    public var isNone: Bool { type == "none" }

    /// The radio technology a cellular link stands for, as Core Telephony names it: the effective
    /// speed's usual technology (GPRS, EDGE, HSDPA, LTE; the browser tops out at "4g", so 5G reads
    /// as LTE), nil off cellular or when the speed isn't given.
    public var radioAccessTechnology: String? {
        guard type == "cellular" else { return nil }
        switch effectiveType {
        case "slow-2g": return "CTRadioAccessTechnologyGPRS"
        case "2g": return "CTRadioAccessTechnologyEdge"
        case "3g": return "CTRadioAccessTechnologyHSDPA"
        case "4g": return "CTRadioAccessTechnologyLTE"
        default: return nil
        }
    }
}
