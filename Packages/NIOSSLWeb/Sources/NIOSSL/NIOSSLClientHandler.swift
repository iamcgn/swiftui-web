import NIOCore

// ENETDOWN, without a C library import (wasi-libc's errno macros don't reach Swift).
#if os(WASI)
let networkIsDown: CInt = 38
#elseif os(Linux) || os(Android)
let networkIsDown: CInt = 100
#else
let networkIsDown: CInt = 50
#endif

/// A TLS client handler. A page has no socket for it to protect, so it refuses the connection:
/// once the channel is active it reports ENETDOWN and closes it, and every write fails without
/// reaching the transport.
public final class NIOSSLClientHandler: ChannelInboundHandler, ChannelOutboundHandler, RemovableChannelHandler {
    public typealias InboundIn = ByteBuffer
    public typealias InboundOut = ByteBuffer
    public typealias OutboundIn = ByteBuffer
    public typealias OutboundOut = ByteBuffer

    /// The host name sent with SNI and checked against the certificate.
    public let serverHostname: String?
    private let sslContext: NIOSSLContext
    private var refused = false

    /// The error a connection gets: the one a device with no network gives.
    static var unavailable: IOError {
        IOError(errnoCode: networkIsDown, reason: "TLS needs a TCP socket, which a browser page can't open")
    }

    /// A handler for a connection to `serverHostname` made with `context`.
    public init(context: NIOSSLContext, serverHostname: String?) throws {
        self.sslContext = context
        self.serverHostname = serverHostname
    }

    public func handlerAdded(context: ChannelHandlerContext) {
        if context.channel.isActive {
            refuse(context)
        }
    }

    public func channelActive(context: ChannelHandlerContext) {
        refuse(context)
    }

    public func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        // Nothing arrives decrypted: what comes in is not passed on.
        refuse(context)
    }

    public func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        // Nothing goes out in plain text.
        promise?.fail(Self.unavailable)
        refuse(context)
    }

    public func flush(context: ChannelHandlerContext) {}

    private func refuse(_ context: ChannelHandlerContext) {
        guard !refused else { return }
        refused = true
        context.fireErrorCaught(Self.unavailable)
        context.close(promise: nil)
    }
}

/// Adds a TLS client handler to a universal bootstrap's connections.
public struct NIOSSLClientTLSProvider<Bootstrap: NIOClientTCPBootstrapProtocol>: NIOClientTLSProvider, Sendable {
    public typealias Bootstrap = Bootstrap

    let context: NIOSSLContext
    let serverHostname: String?

    /// A provider for connections to `serverHostname` made with `context`.
    public init(context: NIOSSLContext, serverHostname: String?) throws {
        self.context = context
        self.serverHostname = serverHostname
    }

    public func enableTLS(_ bootstrap: Bootstrap) -> Bootstrap {
        let context = self.context
        let serverHostname = self.serverHostname
        return bootstrap.protocolHandlers {
            // The initializer throws nothing here.
            [try! NIOSSLClientHandler(context: context, serverHostname: serverHostname)]
        }
    }
}
