// Darwin's socket names that the wasm C library leaves out, which packages reach through Apple's
// Foundation and Network (both re-export Darwin).
//
// The BSD length fields of the socket address structs: Darwin's `sockaddr`s have them and WASI's
// don't. Reachability code sets them before it hands an address to
// `SCNetworkReachabilityCreateWithAddress` (Alamofire's zero address), and NIOTransportServices
// sets them as it turns an `NWEndpoint` into a socket address. An address's length is its
// struct's size, and setting it changes nothing.
//
// The socket option names code written against Network's options matches on
// (NIOTransportServices maps `TCP_NODELAY` and the rest onto `NWProtocolTCP.Options`). The C
// library declares only `SOL_SOCKET`, `SO_TYPE` and the `IPPROTO_` levels for WASI preview 1. No socket ever takes these, so only their being distinct matters: the shared names
// keep the numbers Linux and WASI preview 2 use, and the Darwin-only TCP names keep Darwin's.
#if os(WASI)
import WASILibc

extension sockaddr {
    public var sa_len: UInt8 {
        get { UInt8(MemoryLayout<sockaddr>.size) }
        set {}
    }
}

extension sockaddr_in {
    public var sin_len: UInt8 {
        get { UInt8(MemoryLayout<sockaddr_in>.size) }
        set {}
    }
}

extension sockaddr_in6 {
    public var sin6_len: UInt8 {
        get { UInt8(MemoryLayout<sockaddr_in6>.size) }
        set {}
    }
}

extension sockaddr_un {
    /// Darwin's path field (104 bytes). WASI's struct has none: it reads as empty, and a write
    /// is dropped, as no socket takes the address.
    public var sun_path: (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar) {
        get { (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) }
        set {}
    }
}

public let SO_REUSEADDR: Int32 = 2
public let SO_KEEPALIVE: Int32 = 9
public let SO_REUSEPORT: Int32 = 15

public let TCP_NODELAY: Int32 = 0x01
public let TCP_MAXSEG: Int32 = 0x02
public let TCP_NOPUSH: Int32 = 0x04
public let TCP_NOOPT: Int32 = 0x08
public let TCP_KEEPALIVE: Int32 = 0x10
public let TCP_CONNECTIONTIMEOUT: Int32 = 0x20
public let TCP_RXT_CONNDROPTIME: Int32 = 0x80
public let TCP_RXT_FINDROP: Int32 = 0x100
public let TCP_KEEPINTVL: Int32 = 0x101
public let TCP_KEEPCNT: Int32 = 0x102
public let TCP_SENDMOREACKS: Int32 = 0x103
#endif
