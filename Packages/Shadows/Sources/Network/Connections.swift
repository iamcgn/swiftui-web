// Network's connections and listeners for wasm, written from Apple's documentation. A page has
// no sockets: it cannot open a TCP or UDP flow, run TLS over one, or accept connections. So the
// types are all here, with the fields and options apps and libraries set (NIOTransportServices,
// Starscream), and they behave as on a device with no route to anywhere: a started connection
// moves to preparing and then waits with `ENETDOWN` until it is cancelled, and a started listener
// fails with the same error. Pending receives and sends complete with `ECANCELED` when the
// connection is cancelled, as Apple's do. Starting a connection or a listener is a stub only in a
// page, and warns once; the desktop app could open real sockets later.
#if os(WASI)
@_exported import Security
@_exported import WASILibc
import WebFoundation

// MARK: - Errors

/// The error type `dnssd` reports with, which Network's `NWError.dns` carries.
public typealias DNSServiceErrorType = Int32

/// An error from a connection or listener.
public enum NWError: Error, Equatable, Hashable, Sendable, CustomDebugStringConvertible {
    /// An error from the POSIX layer.
    case posix(POSIXErrorCode)
    /// An error from DNS resolution.
    case dns(DNSServiceErrorType)
    /// An error from the TLS handshake or record layer.
    case tls(OSStatus)

    public var debugDescription: String {
        switch self {
        case .posix(let code): "POSIXErrorCode(rawValue: \(code.rawValue))"
        case .dns(let code): "DNSServiceErrorType(\(code))"
        case .tls(let status): "OSStatus(\(status))"
        }
    }

    /// What a page reports for every connection and listener: there is no network to use.
    static let noSockets = NWError.posix(.ENETDOWN)
    static let cancelled = NWError.posix(.ECANCELED)
}

// MARK: - Addresses

/// The fields an IP address offers, version 4 or 6.
public protocol IPAddress {
    init?(_ rawValue: Data, _ interface: NWInterface?)
    var rawValue: Data { get }
    var interface: NWInterface? { get }
    var isLoopback: Bool { get }
    var isLinkLocal: Bool { get }
    var isMulticast: Bool { get }
}

/// A version 4 IP address.
public struct IPv4Address: IPAddress, Hashable, Sendable, CustomDebugStringConvertible {
    public let rawValue: Data
    public let interface: NWInterface?

    public static let any = IPv4Address(bytes: [0, 0, 0, 0])
    public static let broadcast = IPv4Address(bytes: [255, 255, 255, 255])
    public static let loopback = IPv4Address(bytes: [127, 0, 0, 1])
    public static let allHostsGroup = IPv4Address(bytes: [224, 0, 0, 1])
    public static let allRoutersGroup = IPv4Address(bytes: [224, 0, 0, 2])
    public static let allReportsGroup = IPv4Address(bytes: [224, 0, 0, 22])
    public static let mdnsGroup = IPv4Address(bytes: [224, 0, 0, 251])

    init(bytes: [UInt8], interface: NWInterface? = nil) {
        rawValue = Data(bytes)
        self.interface = interface
    }

    /// An address from its four bytes, in network order.
    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 4 else { return nil }
        self.init(bytes: [UInt8](rawValue), interface: interface)
    }

    /// An address from its dotted-quad text, such as `192.168.1.1`.
    public init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy(\.isASCIIDigit), let byte = UInt8(part) else { return nil }
            bytes.append(byte)
        }
        self.init(bytes: bytes)
    }

    var bytes: [UInt8] { [UInt8](rawValue) }

    public var isLoopback: Bool { bytes[0] == 127 }
    public var isLinkLocal: Bool { bytes[0] == 169 && bytes[1] == 254 }
    public var isMulticast: Bool { bytes[0] & 0xF0 == 0xE0 }

    public var debugDescription: String { bytes.map { String($0) }.joined(separator: ".") }
}

/// A version 6 IP address.
public struct IPv6Address: IPAddress, Hashable, Sendable, CustomDebugStringConvertible {
    public let rawValue: Data
    public let interface: NWInterface?

    public static let any = IPv6Address(bytes: [UInt8](repeating: 0, count: 16))
    public static let loopback = IPv6Address(bytes: [UInt8](repeating: 0, count: 15) + [1])
    public static let nodeLocalNodes = IPv6Address(bytes: [0xFF, 0x01] + [UInt8](repeating: 0, count: 13) + [1])
    public static let linkLocalNodes = IPv6Address(bytes: [0xFF, 0x02] + [UInt8](repeating: 0, count: 13) + [1])
    public static let linkLocalRouters = IPv6Address(bytes: [0xFF, 0x02] + [UInt8](repeating: 0, count: 13) + [2])

    init(bytes: [UInt8], interface: NWInterface? = nil) {
        rawValue = Data(bytes)
        self.interface = interface
    }

    /// An address from its sixteen bytes, in network order.
    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 16 else { return nil }
        self.init(bytes: [UInt8](rawValue), interface: interface)
    }

    /// An address from its text form, such as `fe80::1` or `::ffff:192.0.2.1`; a `%` zone that
    /// follows it is accepted and dropped (a page has no interfaces to scope to).
    public init?(_ string: String) {
        var characters = Array(string)
        if let percent = characters.firstIndex(of: "%") { characters.removeSubrange(percent...) }
        // Split at the one `::`, if there is one; a second is not an address.
        var gap: Int?
        var index = 0
        while index + 1 < characters.count {
            if characters[index] == ":" && characters[index + 1] == ":" {
                guard gap == nil else { return nil }
                gap = index
                index += 2
            } else {
                index += 1
            }
        }
        let groups: [UInt16]
        if let gap {
            guard let head = Self.groups(of: characters[..<gap]),
                  let tail = Self.groups(of: characters[(gap + 2)...]),
                  head.count + tail.count <= 7 else { return nil }
            groups = head + [UInt16](repeating: 0, count: 8 - head.count - tail.count) + tail
        } else {
            guard let all = Self.groups(of: characters[...]) else { return nil }
            groups = all
        }
        guard groups.count == 8 else { return nil }
        var bytes: [UInt8] = []
        for group in groups { bytes += [UInt8(group >> 8), UInt8(group & 0xFF)] }
        self.init(bytes: bytes)
    }

    /// The 16-bit groups of one side of an address; the last may be an IPv4 address.
    private static func groups(of characters: ArraySlice<Character>) -> [UInt16]? {
        if characters.isEmpty { return [] }
        let parts = characters.split(separator: ":", omittingEmptySubsequences: false)
        var result: [UInt16] = []
        for (offset, part) in parts.enumerated() {
            let text = String(part)
            if offset == parts.count - 1, part.contains(".") {
                guard let v4 = IPv4Address(text) else { return nil }
                let b = v4.bytes
                result += [UInt16(b[0]) << 8 | UInt16(b[1]), UInt16(b[2]) << 8 | UInt16(b[3])]
                continue
            }
            guard !part.isEmpty, part.count <= 4, part.allSatisfy(\.isHexDigit),
                  let group = UInt16(text, radix: 16) else { return nil }
            result.append(group)
        }
        return result
    }

    var bytes: [UInt8] { [UInt8](rawValue) }

    public var isLoopback: Bool { self == .loopback }
    public var isLinkLocal: Bool { bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80 }
    public var isMulticast: Bool { bytes[0] == 0xFF }
    /// Whether this is an IPv4 address mapped into IPv6 (`::ffff:a.b.c.d`).
    public var isIPv4Mapped: Bool { Array(bytes[..<12]) == [UInt8](repeating: 0, count: 10) + [0xFF, 0xFF] }
    /// The IPv4 address this one maps, if it maps one.
    public var asIPv4: IPv4Address? { isIPv4Mapped ? IPv4Address(bytes: Array(bytes[12...])) : nil }

    public var debugDescription: String {
        let bytes = self.bytes
        var groups: [String] = []
        var index = 0
        while index < 16 {
            groups.append(String(UInt16(bytes[index]) << 8 | UInt16(bytes[index + 1]), radix: 16))
            index += 2
        }
        return groups.joined(separator: ":")
    }
}

private extension Character {
    var isASCIIDigit: Bool { asciiValue.map { $0 >= 48 && $0 <= 57 } ?? false }
}

// MARK: - Endpoints

/// Where a connection goes, or where a listener listens.
public enum NWEndpoint: Hashable, Sendable, CustomDebugStringConvertible {
    /// A host and port.
    case hostPort(host: NWEndpoint.Host, port: NWEndpoint.Port)
    /// A Bonjour service.
    case service(name: String, type: String, domain: String, interface: NWInterface?)
    /// A Unix domain socket path.
    case unix(path: String)
    /// A URL whose host and port name the endpoint.
    case url(URL)

    /// A host by name or address.
    public enum Host: Hashable, Sendable, CustomDebugStringConvertible, ExpressibleByStringLiteral {
        case name(String, NWInterface?)
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)

        /// A host from text: an address when the text is one, a name otherwise.
        public init(_ string: String) {
            if let v4 = IPv4Address(string) { self = .ipv4(v4) }
            else if let v6 = IPv6Address(string) { self = .ipv6(v6) }
            else { self = .name(string, nil) }
        }

        public init(stringLiteral value: String) { self.init(value) }

        public var interface: NWInterface? {
            switch self {
            case .name(_, let interface): interface
            case .ipv4(let address): address.interface
            case .ipv6(let address): address.interface
            }
        }

        public var debugDescription: String {
            switch self {
            case .name(let name, _): name
            case .ipv4(let address): address.debugDescription
            case .ipv6(let address): address.debugDescription
            }
        }
    }

    /// A port number.
    public struct Port: Hashable, Sendable, RawRepresentable, CustomDebugStringConvertible, ExpressibleByIntegerLiteral {
        public let rawValue: UInt16

        public static let any: Port = 0
        public static let ssh: Port = 22
        public static let smtp: Port = 25
        public static let http: Port = 80
        public static let https: Port = 443
        public static let imap: Port = 143
        public static let imaps: Port = 993
        public static let socks: Port = 1080

        public init?(rawValue: UInt16) { self.rawValue = rawValue }

        public init(integerLiteral value: UInt16) { rawValue = value }

        /// A port from its number, or from a service name such as `https`.
        public init?(_ string: String) {
            if let number = UInt16(string) { rawValue = number; return }
            let names: [String: UInt16] = ["ssh": 22, "smtp": 25, "domain": 53, "http": 80, "pop3": 110, "imap": 143,
                                           "https": 443, "submission": 587, "imaps": 993, "pop3s": 995, "socks": 1080]
            guard let number = names[string.lowercased()] else { return nil }
            rawValue = number
        }

        public var debugDescription: String { String(rawValue) }
    }

    /// The interface the endpoint is scoped to, if any.
    public var interface: NWInterface? {
        switch self {
        case .hostPort(let host, _): host.interface
        case .service(_, _, _, let interface): interface
        case .unix, .url: nil
        }
    }

    public var debugDescription: String {
        switch self {
        case .hostPort(.ipv6(let address), let port): "[\(address.debugDescription)]:\(port.rawValue)"
        case .hostPort(let host, let port): "\(host.debugDescription):\(port.rawValue)"
        case .service(let name, let type, let domain, _): "\(name).\(type).\(domain)"
        case .unix(let path): path
        case .url(let url): url.absoluteString
        }
    }
}

// MARK: - Protocols and their options

/// A protocol's identity, for asking a connection for that protocol's metadata.
public final class NWProtocolDefinition: Equatable, Sendable, CustomDebugStringConvertible {
    public let name: String
    init(name: String) { self.name = name }
    public static func == (lhs: NWProtocolDefinition, rhs: NWProtocolDefinition) -> Bool { lhs.name == rhs.name }
    public var debugDescription: String { name }
}

/// The base of the protocol classes (`NWProtocolTCP`, `NWProtocolTLS`, ...).
public class NWProtocol: @unchecked Sendable {
    init() {}
}

/// The base of each protocol's options.
public class NWProtocolOptions: @unchecked Sendable {
    init() {}
}

/// The base of each protocol's metadata on a connection or message.
public class NWProtocolMetadata: @unchecked Sendable {
    init() {}
    /// The protocol the metadata belongs to, for looking it up by definition.
    var _definition: NWProtocolDefinition? { nil }
}

/// TCP's options and metadata.
public final class NWProtocolTCP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "tcp")

    public final class Options: NWProtocolOptions, @unchecked Sendable {
        public var noDelay = false
        public var noPush = false
        public var noOptions = false
        public var enableKeepalive = false
        public var keepaliveCount = 0
        public var keepaliveIdle = 0
        public var keepaliveInterval = 0
        public var maximumSegmentSize = 0
        public var connectionTimeout = 0
        public var persistTimeout = 0
        public var connectionDropTime = 0
        public var retransmitFinDrop = false
        public var disableAckStretching = false
        public var enableFastOpen = false
        public var disableECN = false
        public override init() { super.init() }
    }

    public final class Metadata: NWProtocolMetadata, @unchecked Sendable {
        override var _definition: NWProtocolDefinition? { NWProtocolTCP.definition }
        public var availableReceiveBuffer: UInt32 { 0 }
        public var availableSendBuffer: UInt32 { 0 }
    }
}

/// UDP's options and metadata.
public final class NWProtocolUDP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "udp")

    public final class Options: NWProtocolOptions, @unchecked Sendable {
        public var preferNoChecksum = false
        public override init() { super.init() }
    }

    public final class Metadata: NWProtocolMetadata, @unchecked Sendable {
        override var _definition: NWProtocolDefinition? { NWProtocolUDP.definition }
        public override init() { super.init() }
    }
}

/// TLS's options and metadata, over Security's `sec_protocol` objects.
public final class NWProtocolTLS: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "tls")

    public final class Options: NWProtocolOptions, @unchecked Sendable {
        public let securityProtocolOptions: sec_protocol_options_t = sec_protocol_options_t()
        public override init() { super.init() }
    }

    public final class Metadata: NWProtocolMetadata, @unchecked Sendable {
        override var _definition: NWProtocolDefinition? { NWProtocolTLS.definition }
        public let securityProtocolMetadata: sec_protocol_metadata_t = sec_protocol_metadata_t()
    }
}

/// IP's options and metadata.
public final class NWProtocolIP: NWProtocol, @unchecked Sendable {
    public static let definition = NWProtocolDefinition(name: "ip")

    public final class Options: NWProtocolOptions, @unchecked Sendable {
        public enum Version: Hashable, Sendable { case any, v4, v6 }
        public enum AddressPreference: Hashable, Sendable { case `default`, temporary, stable }
        public var version: Version = .any
        public var hopLimit: UInt8 = 0
        public var useMinimumMTU = false
        public var disableFragmentation = false
        public var shouldCalculateReceiveTime = false
        public var localAddressPreference: AddressPreference = .default
        public var disableMulticastLoopback = false
        public override init() { super.init() }
    }

    /// Explicit congestion notification on a packet.
    public enum ECN: Hashable, Sendable { case nonECT, ect0, ect1, ce }

    public final class Metadata: NWProtocolMetadata, @unchecked Sendable {
        override var _definition: NWProtocolDefinition? { NWProtocolIP.definition }
        public var ecn: ECN = .nonECT
        public var serviceClass: NWParameters.ServiceClass = .bestEffort
        public var hopLimit: UInt8 { 0 }
        public var receiveTime: UInt64 { 0 }
        public override init() { super.init() }
    }
}

// MARK: - Parameters

/// What a connection or listener uses: its protocols, and where and how it may run.
public final class NWParameters: @unchecked Sendable, CustomDebugStringConvertible {
    /// How a connection may use more than one interface at once.
    public enum MultipathServiceType: Hashable, Sendable { case disabled, handover, interactive, aggregate }

    /// The kind of traffic, for scheduling.
    public enum ServiceClass: Hashable, Sendable {
        case bestEffort, background, interactiveVideo, interactiveVoice, responsiveData, signaling
    }

    /// Whether answers past their time to live may be used.
    public enum ExpiredDNSBehavior: Hashable, Sendable { case systemDefault, allow, prohibit, persistent }

    /// The protocols a connection runs, from the application's down to IP.
    public final class ProtocolStack: @unchecked Sendable {
        public var applicationProtocols: [NWProtocolOptions]
        public var transportProtocol: NWProtocolOptions?
        public var internetProtocol: NWProtocolOptions?

        init(application: [NWProtocolOptions], transport: NWProtocolOptions?) {
            applicationProtocols = application
            transportProtocol = transport
            internetProtocol = NWProtocolIP.Options()
        }
    }

    public var requiredInterface: NWInterface?
    public var requiredInterfaceType: NWInterface.InterfaceType = .other
    public var prohibitedInterfaces: [NWInterface]?
    public var prohibitedInterfaceTypes: [NWInterface.InterfaceType]?
    public var prohibitExpensivePaths = false
    public var prohibitConstrainedPaths = false
    public var preferNoProxies = false
    public var requiredLocalEndpoint: NWEndpoint?
    public var allowLocalEndpointReuse = false
    public var acceptLocalOnly = false
    public var includePeerToPeer = false
    public var allowFastOpen = false
    public var multipathServiceType: MultipathServiceType = .disabled
    public var serviceClass: ServiceClass = .bestEffort
    public var expiredDNSBehavior: ExpiredDNSBehavior = .systemDefault
    public var attribution: Attribution = .developer
    public var defaultProtocolStack: ProtocolStack

    /// Who a connection's traffic is for.
    public enum Attribution: Hashable, Sendable { case developer, user }

    /// TLS over TCP, or plain TCP when `tls` is nil.
    public init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = NWProtocolTCP.Options()) {
        defaultProtocolStack = ProtocolStack(application: tls.map { [$0] } ?? [], transport: tcp)
    }

    /// DTLS over UDP, or plain UDP when `dtls` is nil.
    public init(dtls: NWProtocolTLS.Options?, udp: NWProtocolUDP.Options = NWProtocolUDP.Options()) {
        defaultProtocolStack = ProtocolStack(application: dtls.map { [$0] } ?? [], transport: udp)
    }

    /// Parameters with no protocols chosen yet.
    public init() {
        defaultProtocolStack = ProtocolStack(application: [], transport: nil)
    }

    public static var tcp: NWParameters { NWParameters(tls: nil) }
    public static var udp: NWParameters { NWParameters(dtls: nil) }
    public static var tls: NWParameters { NWParameters(tls: NWProtocolTLS.Options()) }
    public static var dtls: NWParameters { NWParameters(dtls: NWProtocolTLS.Options()) }

    /// A copy whose later changes leave this one alone.
    public func copy() -> NWParameters {
        let copy = NWParameters()
        copy.defaultProtocolStack = ProtocolStack(application: defaultProtocolStack.applicationProtocols,
                                                  transport: defaultProtocolStack.transportProtocol)
        copy.defaultProtocolStack.internetProtocol = defaultProtocolStack.internetProtocol
        copy.requiredInterface = requiredInterface
        copy.requiredInterfaceType = requiredInterfaceType
        copy.prohibitedInterfaces = prohibitedInterfaces
        copy.prohibitedInterfaceTypes = prohibitedInterfaceTypes
        copy.prohibitExpensivePaths = prohibitExpensivePaths
        copy.prohibitConstrainedPaths = prohibitConstrainedPaths
        copy.preferNoProxies = preferNoProxies
        copy.requiredLocalEndpoint = requiredLocalEndpoint
        copy.allowLocalEndpointReuse = allowLocalEndpointReuse
        copy.acceptLocalOnly = acceptLocalOnly
        copy.includePeerToPeer = includePeerToPeer
        copy.allowFastOpen = allowFastOpen
        copy.multipathServiceType = multipathServiceType
        copy.serviceClass = serviceClass
        copy.expiredDNSBehavior = expiredDNSBehavior
        copy.attribution = attribution
        return copy
    }

    public var debugDescription: String {
        let transport = defaultProtocolStack.transportProtocol is NWProtocolUDP.Options ? "udp" : "tcp"
        return defaultProtocolStack.applicationProtocols.isEmpty ? transport : "tls, \(transport)"
    }
}

// MARK: - Connections

/// A two-way flow of data with an endpoint. A page has no sockets, so a started connection waits
/// with `ENETDOWN` until it is cancelled.
public final class NWConnection: @unchecked Sendable, CustomDebugStringConvertible {
    /// Where a connection is in its life.
    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case preparing
        case ready
        case failed(NWError)
        case cancelled
    }

    /// How a send's completion is reported.
    public enum SendCompletion: Sendable {
        /// Called once the stack has taken the content, or with the error that stopped it.
        case contentProcessed(@Sendable (NWError?) -> Void)
        /// The content may be sent more than once, and no completion is wanted.
        case idempotent
    }

    /// The context a message is sent or received in.
    public final class ContentContext: @unchecked Sendable {
        public let identifier: String
        public let expirationMilliseconds: UInt64
        public let relativePriority: Double
        public let isFinal: Bool
        public let antecedent: ContentContext?
        public let protocolMetadata: [NWProtocolMetadata]

        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                    antecedent: ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            self.identifier = identifier
            expirationMilliseconds = expiration
            relativePriority = priority
            self.isFinal = isFinal
            self.antecedent = antecedent
            protocolMetadata = metadata ?? []
        }

        /// The metadata of one protocol on this message, if any: the first the message was given
        /// for that protocol.
        public func protocolMetadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            for metadata in protocolMetadata where metadata._definition == definition { return metadata }
            return nil
        }

        /// A single message, complete in itself.
        public static let defaultMessage = ContentContext(identifier: "Default Message")
        /// The last message: sending it closes the sending side.
        public static let finalMessage = ContentContext(identifier: "Final Message", isFinal: true)
        /// Content on a stream that does not end with this send.
        public static let defaultStream = ContentContext(identifier: "Default Stream", priority: 0.5)
    }

    /// How a connection was set up: never produced here, as no connection becomes ready.
    public struct EstablishmentReport: Sendable {
        public let duration: TimeInterval
        public let attemptStartedAfterInterval: TimeInterval
        public let previousAttemptCount: Int
        public let usedProxy: Bool
        public let proxyConfigured: Bool
        public let proxyEndpoint: NWEndpoint?
    }

    /// The data a connection moved over a span of time.
    public struct DataTransferReport: Sendable {
        /// The data that went over one path.
        public struct PathReport: Sendable {
            public let interface: NWInterface?
            public let receivedIPPacketCount: UInt64
            public let sentIPPacketCount: UInt64
            public let receivedTransportByteCount: UInt64
            public let sentTransportByteCount: UInt64
            public let receivedApplicationByteCount: UInt64
            public let sentApplicationByteCount: UInt64
            public let transportSmoothedRTT: TimeInterval
            public let transportMinimumRTT: TimeInterval
            public let transportRTTVariance: TimeInterval

            static let empty = PathReport(interface: nil, receivedIPPacketCount: 0, sentIPPacketCount: 0,
                                          receivedTransportByteCount: 0, sentTransportByteCount: 0,
                                          receivedApplicationByteCount: 0, sentApplicationByteCount: 0,
                                          transportSmoothedRTT: 0, transportMinimumRTT: 0, transportRTTVariance: 0)
        }

        public let duration: TimeInterval
        public let pathReports: [PathReport]
        public var aggregatePathReport: PathReport { pathReports.first ?? .empty }
    }

    /// A data transfer report still being collected.
    public final class PendingDataTransferReport: @unchecked Sendable {
        private let started = Date()
        init() {}

        /// Ends the span and reports it on `queue`: nothing moved, as nothing can.
        public func collect(queue: DispatchQueue, completion: @escaping @Sendable (DataTransferReport) -> Void) {
            let report = DataTransferReport(duration: Date().timeIntervalSince(started), pathReports: [])
            queue.async { completion(report) }
        }
    }

    public let endpoint: NWEndpoint
    public let parameters: NWParameters
    public private(set) var state: State = .setup
    public private(set) var queue: DispatchQueue?

    public var stateUpdateHandler: (@Sendable (State) -> Void)?
    public var pathUpdateHandler: (@Sendable (NWPath) -> Void)?
    public var viabilityUpdateHandler: (@Sendable (Bool) -> Void)?
    public var betterPathUpdateHandler: (@Sendable (Bool) -> Void)?

    private typealias Receive = @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void
    private var pendingReceives: [Receive] = []
    private var pendingSends: [@Sendable (NWError?) -> Void] = []

    public init(to endpoint: NWEndpoint, using parameters: NWParameters) {
        self.endpoint = endpoint
        self.parameters = parameters
    }

    public convenience init(host: NWEndpoint.Host, port: NWEndpoint.Port, using parameters: NWParameters) {
        self.init(to: .hostPort(host: host, port: port), using: parameters)
    }

    /// The path the connection would use, once it is started.
    public var currentPath: NWPath? {
        queue == nil ? nil : NWPath(online: _WebNetworkStatus.online, requiredType: nil)
    }

    /// The largest datagram a send can carry: none, until a connection is ready.
    public var maximumDatagramSize: Int { 0 }

    /// Starts the connection on `queue`; it prepares, then waits, as there is no route.
    public func start(queue: DispatchQueue) {
        guard self.queue == nil, state == .setup else { return }
        // Stub only (SwiftUI Web): a page can't open a TCP or UDP socket, so there is no route to connect over.
        _WebStub.pageOnly("NWConnection.start(queue:)", "it never connects and the state becomes .waiting(ENETDOWN)")
        self.queue = queue
        move(to: .preparing)
        move(to: .waiting(.noSockets))
        report(viable: false)
    }

    /// Tries again: a waiting connection prepares and waits once more.
    public func restart() {
        guard case .waiting = state else { return }
        move(to: .preparing)
        move(to: .waiting(.noSockets))
    }

    /// Ends the connection; pending sends and receives complete with `ECANCELED`.
    public func cancel() {
        guard state != .cancelled else { return }
        let receives = pendingReceives
        let sends = pendingSends
        pendingReceives = []
        pendingSends = []
        let queue = queue ?? .main
        for receive in receives { queue.async { receive(nil, nil, false, .cancelled) } }
        for send in sends { queue.async { send(.cancelled) } }
        move(to: .cancelled)
    }

    /// Ends the connection at once, as `cancel` does.
    public func forceCancel() { cancel() }

    /// Gives up on the endpoint being tried, as there is no other to try.
    public func cancelCurrentEndpoint() {}

    /// Reads at least `minimumIncompleteLength` and at most `maximumLength` bytes. Nothing ever
    /// arrives, so the completion runs when the connection is cancelled.
    public func receive(minimumIncompleteLength: Int, maximumLength: Int,
                        completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {
        enqueue(receive: completion)
    }

    /// Reads one whole message: as `receive`, it completes when the connection is cancelled.
    public func receiveMessage(completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {
        enqueue(receive: completion)
    }

    /// Sends `content`. It waits for a ready connection, so its completion runs when the
    /// connection is cancelled.
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage, isComplete: Bool = true,
                     completion: SendCompletion) {
        guard case .contentProcessed(let done) = completion else { return }
        if state == .cancelled {
            (queue ?? .main).async { done(.cancelled) }
        } else {
            pendingSends.append(done)
        }
    }

    /// Runs `block`, whose sends and receives would be handled together.
    public func batch(_ block: () -> Void) { block() }

    /// The metadata a protocol keeps for the connection: none, as no protocol runs.
    public func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? { nil }

    /// Reports how the connection was set up; it never was, so the report is nil.
    public func requestEstablishmentReport(queue: DispatchQueue, completion: @escaping @Sendable (EstablishmentReport?) -> Void) {
        queue.async { completion(nil) }
    }

    /// Starts a report of the data the connection moves.
    public func startDataTransferReport() -> PendingDataTransferReport { PendingDataTransferReport() }

    public var debugDescription: String { "[\(endpoint.debugDescription) \(parameters.debugDescription)]" }

    private func enqueue(receive: @escaping Receive) {
        if state == .cancelled {
            (queue ?? .main).async { receive(nil, nil, false, .cancelled) }
        } else {
            pendingReceives.append(receive)
        }
    }

    private func move(to newState: State) {
        state = newState
        guard let handler = stateUpdateHandler else { return }
        (queue ?? .main).async { handler(newState) }
    }

    private func report(viable: Bool) {
        guard let handler = viabilityUpdateHandler else { return }
        (queue ?? .main).async { handler(viable) }
    }
}

// MARK: - Listeners

/// Accepts incoming connections. A page cannot accept any, so a started listener fails with
/// `ENETDOWN`.
public final class NWListener: @unchecked Sendable, CustomDebugStringConvertible {
    /// Where a listener is in its life.
    public enum State: Equatable, Sendable {
        case setup
        case waiting(NWError)
        case ready
        case failed(NWError)
        case cancelled
    }

    /// A Bonjour service a listener advertises.
    public struct Service: Equatable, Sendable {
        public let name: String?
        public let type: String
        public let domain: String?
        public let txtRecord: Data?

        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: Data? = nil) {
            self.name = name
            self.type = type
            self.domain = domain
            self.txtRecord = txtRecord
        }
    }

    /// No limit on the connections a listener accepts.
    public static let InfiniteConnectionLimit = -1

    public let parameters: NWParameters
    public var service: Service?
    public private(set) var state: State = .setup
    public private(set) var queue: DispatchQueue?
    public var newConnectionLimit = NWListener.InfiniteConnectionLimit

    public var stateUpdateHandler: (@Sendable (State) -> Void)?
    public var newConnectionHandler: (@Sendable (NWConnection) -> Void)?
    public var serviceRegistrationUpdateHandler: (@Sendable (ServiceRegistrationChange) -> Void)?

    /// A change in the services a listener has registered.
    public enum ServiceRegistrationChange: Sendable {
        case add(NWEndpoint)
        case remove(NWEndpoint)
    }

    private let requestedPort: NWEndpoint.Port

    /// A listener on `port`, any free one by default.
    public init(using parameters: NWParameters, on port: NWEndpoint.Port = .any) throws {
        self.parameters = parameters
        requestedPort = port
    }

    /// A listener that advertises `service`.
    public convenience init(service: Service, using parameters: NWParameters) throws {
        try self.init(using: parameters)
        self.service = service
    }

    /// The port a ready listener listens on: none, as none becomes ready.
    public var port: NWEndpoint.Port? { state == .ready ? requestedPort : nil }

    /// Starts the listener on `queue`; it fails, as a page cannot accept connections.
    public func start(queue: DispatchQueue) {
        guard self.queue == nil, state == .setup else { return }
        // Stub only (SwiftUI Web): a page can't listen on a port or accept a connection.
        _WebStub.pageOnly("NWListener.start(queue:)", "it accepts no connection and the state becomes .failed(ENETDOWN)")
        self.queue = queue
        move(to: .failed(.noSockets))
    }

    /// Stops the listener.
    public func cancel() {
        guard state != .cancelled else { return }
        move(to: .cancelled)
    }

    public var debugDescription: String { "[listener \(parameters.debugDescription)]" }

    private func move(to newState: State) {
        state = newState
        guard let handler = stateUpdateHandler else { return }
        (queue ?? .main).async { handler(newState) }
    }
}

extension NWPath {
    /// The local end of the path's connection: none, as no connection is made.
    public var localEndpoint: NWEndpoint? { nil }
    /// The remote end of the path's connection: none, as no connection is made.
    public var remoteEndpoint: NWEndpoint? { nil }
    /// The gateways the path routes through: a page sees none.
    public var gateways: [NWEndpoint] { [] }
}
#endif
