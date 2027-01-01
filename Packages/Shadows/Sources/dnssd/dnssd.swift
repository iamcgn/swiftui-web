// DNS Service Discovery (`dns_sd.h`) for wasm: Bonjour browsing, resolving and registering, and
// unicast record queries (Thunderbird's mail setup looks up SRV records with
// `DNSServiceQueryRecord`). A page has no DNS-SD daemon and no way to send a DNS query, so every
// operation that would talk to one reports `kDNSServiceErr_ServiceNotRunning`, as Apple's does
// when mDNSResponder is not running, and leaves its reference empty. Building and reading TXT
// records and constructing full names need no daemon, and work as they do on Apple's platforms.
// The operations are stubs only in a page, each warning once; the desktop app could reach the
// system's DNS-SD daemon later.
#if os(WASI)
import WASILibc
import WebFoundation

public typealias DNSServiceFlags = UInt32
public typealias DNSServiceErrorType = Int32
public typealias DNSServiceProtocol = UInt32
public typealias dnssd_sock_t = Int32
/// A connection to the DNS-SD daemon. None is ever made here.
public typealias DNSServiceRef = OpaquePointer
/// A record registered on a shared connection. None is ever made here.
public typealias DNSRecordRef = OpaquePointer

/// Any interface.
public let kDNSServiceInterfaceIndexAny: UInt32 = 0
/// The local machine only.
public let kDNSServiceInterfaceIndexLocalOnly: UInt32 = 0xFFFF_FFFF
/// Unicast DNS only.
public let kDNSServiceInterfaceIndexUnicast: UInt32 = 0xFFFF_FFFE
/// Peer-to-peer interfaces.
public let kDNSServiceInterfaceIndexP2P: UInt32 = 0xFFFF_FFFD
/// Bluetooth Low Energy.
public let kDNSServiceInterfaceIndexBLE: UInt32 = 0xFFFF_FFFC
/// The longest service instance name, in bytes, with its terminating zero.
public let kDNSServiceMaxServiceName: Int32 = 64
/// The longest full domain name, in bytes, with its terminating zero.
public let kDNSServiceMaxDomainName: Int32 = 1009
/// The daemon's version, which `DNSServiceGetProperty` reports.
public let kDNSServiceProperty_DaemonVersion = "DaemonVersion"

// MARK: - Replies

public typealias DNSServiceBrowseReply = @convention(c) (
    DNSServiceRef?, DNSServiceFlags, UInt32, DNSServiceErrorType,
    UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?
) -> Void
public typealias DNSServiceResolveReply = @convention(c) (
    DNSServiceRef?, DNSServiceFlags, UInt32, DNSServiceErrorType,
    UnsafePointer<CChar>?, UnsafePointer<CChar>?, UInt16, UInt16, UnsafePointer<UInt8>?, UnsafeMutableRawPointer?
) -> Void
public typealias DNSServiceRegisterReply = @convention(c) (
    DNSServiceRef?, DNSServiceFlags, DNSServiceErrorType,
    UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?
) -> Void
public typealias DNSServiceQueryRecordReply = @convention(c) (
    DNSServiceRef?, DNSServiceFlags, UInt32, DNSServiceErrorType,
    UnsafePointer<CChar>?, UInt16, UInt16, UInt16, UnsafeRawPointer?, UInt32, UnsafeMutableRawPointer?
) -> Void
public typealias DNSServiceGetAddrInfoReply = @convention(c) (
    DNSServiceRef?, DNSServiceFlags, UInt32, DNSServiceErrorType,
    UnsafePointer<CChar>?, UnsafePointer<sockaddr>?, UInt32, UnsafeMutableRawPointer?
) -> Void

// MARK: - Operations

/// What every operation that needs the daemon answers here.
private func notRunning(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>?) -> DNSServiceErrorType {
    sdRef?.pointee = nil
    return DNSServiceErrorType(kDNSServiceErr_ServiceNotRunning)
}

/// Browses for instances of a service type.
public func DNSServiceBrowse(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!, _ flags: DNSServiceFlags,
                             _ interfaceIndex: UInt32, _ regtype: UnsafePointer<CChar>!, _ domain: UnsafePointer<CChar>!,
                             _ callBack: DNSServiceBrowseReply!, _ context: UnsafeMutableRawPointer!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page has no DNS-SD daemon to browse Bonjour services with.
    _WebStub.pageOnly("DNSServiceBrowse(_:_:_:_:_:_:_:)", "it returns kDNSServiceErr_ServiceNotRunning and no service is found")
    return notRunning(sdRef)
}

/// Resolves a service instance to its host, port and TXT record.
public func DNSServiceResolve(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!, _ flags: DNSServiceFlags,
                              _ interfaceIndex: UInt32, _ name: UnsafePointer<CChar>!, _ regtype: UnsafePointer<CChar>!,
                              _ domain: UnsafePointer<CChar>!, _ callBack: DNSServiceResolveReply!,
                              _ context: UnsafeMutableRawPointer!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page has no DNS-SD daemon to resolve a service with.
    _WebStub.pageOnly("DNSServiceResolve(_:_:_:_:_:_:_:_:)", "it returns kDNSServiceErr_ServiceNotRunning and the reply never runs")
    return notRunning(sdRef)
}

/// Advertises a service.
public func DNSServiceRegister(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!, _ flags: DNSServiceFlags,
                               _ interfaceIndex: UInt32, _ name: UnsafePointer<CChar>!, _ regtype: UnsafePointer<CChar>!,
                               _ domain: UnsafePointer<CChar>!, _ host: UnsafePointer<CChar>!, _ port: UInt16,
                               _ txtLen: UInt16, _ txtRecord: UnsafeRawPointer!, _ callBack: DNSServiceRegisterReply!,
                               _ context: UnsafeMutableRawPointer!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page has no DNS-SD daemon to advertise a service with.
    _WebStub.pageOnly("DNSServiceRegister(_:_:_:_:_:_:_:_:_:_:_:_:)", "it returns kDNSServiceErr_ServiceNotRunning and nothing is advertised")
    return notRunning(sdRef)
}

/// Queries for records of a type and class under a name (SRV, MX, TXT and the rest).
public func DNSServiceQueryRecord(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!, _ flags: DNSServiceFlags,
                                  _ interfaceIndex: UInt32, _ fullname: UnsafePointer<CChar>!, _ rrtype: UInt16,
                                  _ rrclass: UInt16, _ callBack: DNSServiceQueryRecordReply!,
                                  _ context: UnsafeMutableRawPointer!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page can't send a DNS query and has no DNS-SD daemon.
    _WebStub.pageOnly("DNSServiceQueryRecord(_:_:_:_:_:_:_:_:)", "it returns kDNSServiceErr_ServiceNotRunning and no record is found")
    return notRunning(sdRef)
}

/// Looks up a host's addresses.
public func DNSServiceGetAddrInfo(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!, _ flags: DNSServiceFlags,
                                  _ interfaceIndex: UInt32, _ protocol: DNSServiceProtocol, _ hostname: UnsafePointer<CChar>!,
                                  _ callBack: DNSServiceGetAddrInfoReply!, _ context: UnsafeMutableRawPointer!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page can't send a DNS query and has no DNS-SD daemon.
    _WebStub.pageOnly("DNSServiceGetAddrInfo(_:_:_:_:_:_:_:)", "it returns kDNSServiceErr_ServiceNotRunning and no address is found")
    return notRunning(sdRef)
}

/// Opens a connection that several operations can share.
public func DNSServiceCreateConnection(_ sdRef: UnsafeMutablePointer<DNSServiceRef?>!) -> DNSServiceErrorType {
    // Stub only (SwiftUI Web): a page has no DNS-SD daemon to connect to.
    _WebStub.pageOnly("DNSServiceCreateConnection(_:)", "it returns kDNSServiceErr_ServiceNotRunning and the reference stays empty")
    return notRunning(sdRef)
}

/// Reads a property of the daemon.
public func DNSServiceGetProperty(_ property: UnsafePointer<CChar>!, _ result: UnsafeMutableRawPointer!,
                                  _ size: UnsafeMutablePointer<UInt32>!) -> DNSServiceErrorType {
    DNSServiceErrorType(kDNSServiceErr_ServiceNotRunning)
}

/// The socket a connection's replies arrive on: none, as no connection is ever made.
public func DNSServiceRefSockFD(_ sdRef: DNSServiceRef!) -> dnssd_sock_t { -1 }

/// Reads and dispatches a connection's pending replies.
public func DNSServiceProcessResult(_ sdRef: DNSServiceRef!) -> DNSServiceErrorType {
    DNSServiceErrorType(kDNSServiceErr_BadReference)
}

/// Delivers a connection's replies on `queue`.
public func DNSServiceSetDispatchQueue(_ service: DNSServiceRef!, _ queue: DispatchQueue!) -> DNSServiceErrorType {
    DNSServiceErrorType(kDNSServiceErr_BadReference)
}

/// Ends an operation and closes its connection.
public func DNSServiceRefDeallocate(_ sdRef: DNSServiceRef!) {}

/// Writes `service.regtype.domain.` into `fullName` (at least `kDNSServiceMaxDomainName` bytes),
/// with the dots and backslashes of the instance name escaped, and bytes outside printable ASCII
/// written as `\DDD`.
public func DNSServiceConstructFullName(_ fullName: UnsafeMutablePointer<CChar>!, _ service: UnsafePointer<CChar>?,
                                        _ regtype: UnsafePointer<CChar>!, _ domain: UnsafePointer<CChar>!) -> DNSServiceErrorType {
    guard let fullName, let regtype, let domain else { return DNSServiceErrorType(kDNSServiceErr_BadParam) }
    var out: [UInt8] = []
    if let service {
        var p = UnsafeRawPointer(service).assumingMemoryBound(to: UInt8.self)
        while p.pointee != 0 {
            let byte = p.pointee
            if byte == UInt8(ascii: ".") || byte == UInt8(ascii: "\\") {
                out.append(UInt8(ascii: "\\"))
                out.append(byte)
            } else if byte < 0x20 || byte == 0x7F {
                out.append(UInt8(ascii: "\\"))
                out.append(contentsOf: [byte / 100, byte / 10 % 10, byte % 10].map { $0 + UInt8(ascii: "0") })
            } else {
                out.append(byte)
            }
            p += 1
        }
        out.append(UInt8(ascii: "."))
    }
    for part in [regtype, domain] {
        var p = UnsafeRawPointer(part).assumingMemoryBound(to: UInt8.self)
        let start = out.count
        while p.pointee != 0 { out.append(p.pointee); p += 1 }
        if out.count == start { return DNSServiceErrorType(kDNSServiceErr_BadParam) }
        if out.last != UInt8(ascii: ".") { out.append(UInt8(ascii: ".")) }
    }
    guard out.count < Int(kDNSServiceMaxDomainName) else { return DNSServiceErrorType(kDNSServiceErr_BadParam) }
    out.withUnsafeBytes { bytes in
        UnsafeMutableRawPointer(fullName).copyMemory(from: bytes.baseAddress!, byteCount: bytes.count)
    }
    fullName[out.count] = 0
    return DNSServiceErrorType(kDNSServiceErr_NoError)
}
#endif
