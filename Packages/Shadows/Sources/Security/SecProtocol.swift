// Security's TLS configuration objects for wasm (`sec_protocol_options_t`, the metadata of a
// handshake, `sec_trust_t`), which Network's `NWProtocolTLS` carries and libraries configure
// (NIOTransportServices' ALPN, Starscream's certificate pinning). A page runs no TLS of its own
// (its connections are the browser's), so the options are kept but no handshake ever reads them,
// and a handshake's metadata reports nothing negotiated.
#if os(WASI)
import WebFoundation

/// A TLS version, by its wire value.
public enum tls_protocol_version_t: UInt16, Sendable {
    case TLSv10 = 0x0301
    case TLSv11 = 0x0302
    case TLSv12 = 0x0303
    case TLSv13 = 0x0304
    case DTLSv10 = 0xFEFF
    case DTLSv12 = 0xFEFD
}

/// The TLS options of a connection or listener.
public final class OS_sec_protocol_options: @unchecked Sendable {
    var applicationProtocols: [String] = []
    var serverName: String?
    var minimumVersion: tls_protocol_version_t?
    var maximumVersion: tls_protocol_version_t?
    var peerAuthenticationRequired = false
    var verifyBlock: sec_protocol_verify_t?
    var verifyQueue: DispatchQueue?
    package init() {}
}

/// What a TLS handshake negotiated.
public final class OS_sec_protocol_metadata: @unchecked Sendable {
    package init() {}
}

/// A trust object a TLS handshake hands its verify block.
public final class OS_sec_trust: @unchecked Sendable {
    let trust: SecTrust
    init(trust: SecTrust) { self.trust = trust }
}

public typealias sec_protocol_options_t = OS_sec_protocol_options
public typealias sec_protocol_metadata_t = OS_sec_protocol_metadata
public typealias sec_trust_t = OS_sec_trust

/// Answers a verify block: whether the peer is trusted.
public typealias sec_protocol_verify_complete_t = (Bool) -> Void
/// Decides whether a handshake's peer is trusted, and answers through the completion.
public typealias sec_protocol_verify_t = (sec_protocol_metadata_t, sec_trust_t, @escaping sec_protocol_verify_complete_t) -> Void

/// Wraps `trust` for a verify block.
public func sec_trust_create(_ trust: SecTrust) -> sec_trust_t? { OS_sec_trust(trust: trust) }

/// The trust inside `trust`, retained for the caller.
public func sec_trust_copy_ref(_ trust: sec_trust_t) -> Unmanaged<SecTrust> { .passRetained(trust.trust) }

/// Adds an ALPN protocol to offer.
public func sec_protocol_options_add_tls_application_protocol(_ options: sec_protocol_options_t,
                                                              _ applicationProtocol: UnsafePointer<CChar>) {
    options.applicationProtocols.append(String(cString: applicationProtocol))
}

/// Sets the server name to send.
public func sec_protocol_options_set_tls_server_name(_ options: sec_protocol_options_t, _ serverName: UnsafePointer<CChar>) {
    options.serverName = String(cString: serverName)
}

/// Sets the lowest TLS version to accept.
public func sec_protocol_options_set_min_tls_protocol_version(_ options: sec_protocol_options_t, _ version: tls_protocol_version_t) {
    options.minimumVersion = version
}

/// Sets the highest TLS version to accept.
public func sec_protocol_options_set_max_tls_protocol_version(_ options: sec_protocol_options_t, _ version: tls_protocol_version_t) {
    options.maximumVersion = version
}

/// Sets whether the peer must present a certificate.
public func sec_protocol_options_set_peer_authentication_required(_ options: sec_protocol_options_t, _ required: Bool) {
    options.peerAuthenticationRequired = required
}

/// Sets the block that decides whether a peer is trusted, run on `queue`.
public func sec_protocol_options_set_verify_block(_ options: sec_protocol_options_t,
                                                  _ verifyBlock: @escaping sec_protocol_verify_t,
                                                  _ queue: DispatchQueue) {
    options.verifyBlock = verifyBlock
    options.verifyQueue = queue
}

/// The ALPN protocol the handshake settled on: none, as there is no handshake.
public func sec_protocol_metadata_get_negotiated_protocol(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? { nil }

/// The TLS version the handshake settled on.
public func sec_protocol_metadata_get_negotiated_tls_protocol_version(_ metadata: sec_protocol_metadata_t) -> tls_protocol_version_t {
    .TLSv13
}

/// The server name the client sent: none, as there is no handshake.
public func sec_protocol_metadata_get_server_name(_ metadata: sec_protocol_metadata_t) -> UnsafePointer<CChar>? { nil }
#endif
