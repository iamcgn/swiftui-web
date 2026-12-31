// swift-nio-ssl's API as apps call it (decision 0029): Thunderbird's IMAP and SMTP clients.
//
// A page can't open a TCP socket, so there is no byte stream for TLS to protect. The handlers
// refuse to carry anything: a channel that becomes active is closed with the error a device with
// no network gives (ENETDOWN), and no write ever reaches the transport, so nothing an app meant to
// encrypt can leave in plain text. The configuration and the context are kept as values.

import NIOCore

/// The TLS protocol versions, as swift-nio-ssl names them.
public enum TLSVersion: Sendable, Hashable, CaseIterable {
    case tlsv1
    case tlsv11
    case tlsv12
    case tlsv13
}

/// How a peer's certificate is checked.
public enum CertificateVerification: Sendable, Hashable {
    /// No check at all.
    case none
    /// The chain is checked, the host name is not.
    case noHostnameVerification
    /// The chain and the host name are checked.
    case fullVerification
}

/// Where the trusted root certificates come from.
public enum NIOSSLTrustRoots: Sendable, Hashable {
    /// A file or folder of PEM certificates.
    case file(String)
    /// The system's own trust store.
    case `default`
}

/// Whether the peer may renegotiate the session.
public enum NIORenegotiationSupport: Sendable, Hashable {
    case none
    case once
    case always
}

/// The settings a TLS context is made from.
public struct TLSConfiguration: Sendable, Hashable {
    /// The lowest TLS version to accept.
    public var minimumTLSVersion: TLSVersion
    /// The highest TLS version to accept, or nil for the newest.
    public var maximumTLSVersion: TLSVersion?
    /// The OpenSSL cipher list for TLS 1.2 and earlier.
    public var cipherSuites: String
    /// How the peer's certificate is checked.
    public var certificateVerification: CertificateVerification
    /// The trusted roots, or nil for none.
    public var trustRoots: NIOSSLTrustRoots?
    /// The protocols offered with ALPN, most preferred first.
    public var applicationProtocols: [String]
    /// How long a shutdown waits for the peer's close_notify.
    public var shutdownTimeout: TimeAmount
    /// Whether the peer may renegotiate.
    public var renegotiationSupport: NIORenegotiationSupport

    private init(certificateVerification: CertificateVerification) {
        self.minimumTLSVersion = .tlsv1
        self.maximumTLSVersion = nil
        self.cipherSuites = "ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:DHE+CHACHA20:ECDH+AESGCM:DH+AESGCM:ECDH+AES256:DH+AES256:RSA+AESGCM:RSA+AES:!aNULL:!MD5"
        self.certificateVerification = certificateVerification
        self.trustRoots = .default
        self.applicationProtocols = []
        self.shutdownTimeout = .seconds(5)
        self.renegotiationSupport = .none
    }

    /// A client's defaults: full verification against the system's roots.
    public static func makeClientConfiguration() -> TLSConfiguration {
        TLSConfiguration(certificateVerification: .fullVerification)
    }

    /// A client's defaults, as a value.
    public static let clientDefault = TLSConfiguration.makeClientConfiguration()
}

/// A TLS context: the configuration connections are made with.
public final class NIOSSLContext: Sendable {
    /// The configuration the context was made from.
    public let configuration: TLSConfiguration

    /// A context for `configuration`.
    public init(configuration: TLSConfiguration) throws {
        self.configuration = configuration
    }
}

/// swift-nio-ssl's errors that an app matches on.
public enum NIOSSLError: Error, Hashable {
    case writeDuringTLSShutdown
    case unableToAllocateBoringSSLObject
    case noSuchFilesystemObject
    case failedToLoadCertificate
    case failedToLoadPrivateKey
    case cannotMatchULabel
    case noCertificateToValidate
    case unableToValidateCertificate
    case cannotFindPeerIP
    case readInInvalidTLSState
    case uncleanShutdown
}
