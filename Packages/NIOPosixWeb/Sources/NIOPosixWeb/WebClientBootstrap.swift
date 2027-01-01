// NIOPosix's ClientBootstrap on WASI, where swift-nio builds none (decision 0029).
//
// STUB ONLY: a browser page can't open a TCP connection, so every connect logs a message and fails
// with ENETDOWN, the error a device with no network gives, which apps already handle (Thunderbird's
// IMAP client reports it as a connection failure). The setup calls are kept so an app's code builds
// and runs; none of them reaches a network.
#if os(WASI) || SWIFTUIWEB_NIOPOSIX_WEB
import NIOCore

// ENETDOWN, without a C library import (wasi-libc's errno macros don't reach Swift).
#if os(WASI)
let _networkIsDown: CInt = 38
#elseif os(Linux) || os(Android)
let _networkIsDown: CInt = 100
#else
let _networkIsDown: CInt = 50
#endif

/// Connects TCP clients. Stub only in a browser: see the top of this file.
public final class ClientBootstrap: @unchecked Sendable {
    private let group: EventLoopGroup

    /// A bootstrap on `group`'s loops.
    public convenience init(group: EventLoopGroup) {
        self.init(validatingGroup: group)!
    }

    /// A bootstrap on `group`'s loops; a page takes any group.
    public init?(validatingGroup group: EventLoopGroup) {
        self.group = group
    }

    /// Kept for the app's code: no channel is made for it to set up.
    @preconcurrency public func channelInitializer(_ handler: @escaping @Sendable (Channel) -> EventLoopFuture<Void>) -> Self { self }

    /// Kept for the app's code: no channel is made for them.
    @preconcurrency public func protocolHandlers(_ handlers: @escaping @Sendable () -> [ChannelHandler]) -> Self { self }

    /// Kept for the app's code: no channel is made for the option.
    public func channelOption<Option: ChannelOption>(_ option: Option, value: Option.Value) -> Self { self }

    /// Kept for the app's code: a connect fails at once.
    public func connectTimeout(_ timeout: TimeAmount) -> Self { self }

    /// A connection to `host` and `port`: fails with ENETDOWN (stub only).
    public func connect(host: String, port: Int) -> EventLoopFuture<Channel> {
        refuse("\(host):\(port)")
    }

    /// A connection to `address`: fails with ENETDOWN (stub only).
    public func connect(to address: SocketAddress) -> EventLoopFuture<Channel> {
        refuse("\(address)")
    }

    /// A connection to a Unix domain socket: fails with ENETDOWN (stub only).
    public func connect(unixDomainSocketPath: String) -> EventLoopFuture<Channel> {
        refuse(unixDomainSocketPath)
    }

    /// A connection to `host` and `port` whose channel `channelInitializer` sets up: fails with
    /// ENETDOWN (stub only).
    public func connect<Output: Sendable>(
        host: String, port: Int,
        channelInitializer: @escaping @Sendable (Channel) -> EventLoopFuture<Output>
    ) async throws -> Output {
        log("\(host):\(port)")
        throw Self.unavailable
    }

    static var unavailable: IOError {
        IOError(errnoCode: _networkIsDown, reason: "a browser page can't open a TCP connection")
    }

    private func refuse(_ target: String) -> EventLoopFuture<Channel> {
        log(target)
        return group.next().makeFailedFuture(Self.unavailable)
    }

    private func log(_ target: String) {
        print("SwiftUIWeb stub: ClientBootstrap can't connect to \(target) in a browser page (ENETDOWN)")
    }
}
#endif
