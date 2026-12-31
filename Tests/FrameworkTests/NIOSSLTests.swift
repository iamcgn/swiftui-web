#if os(Linux) || os(macOS)
import NIOCore
import NIOEmbedded
import NIOPosix
import NIOSSL
import Testing

/// swift-nio-ssl's web version (decision 0029): a page has no socket, so the client handler
/// carries nothing, and no write leaves in plain text.
@Suite struct NIOSSLTests {
    @Test func aClientConfigurationVerifiesEverything() throws {
        let configuration = TLSConfiguration.makeClientConfiguration()
        #expect(configuration.certificateVerification == .fullVerification)
        #expect(configuration.trustRoots == .default)
        #expect(TLSConfiguration.clientDefault == configuration)
        let context = try NIOSSLContext(configuration: configuration)
        #expect(context.configuration == configuration)
    }

    @Test func aWriteNeverReachesTheTransport() throws {
        let context = try NIOSSLContext(configuration: .makeClientConfiguration())
        let channel = EmbeddedChannel()
        try channel.pipeline.syncOperations.addHandler(NIOSSLClientHandler(context: context, serverHostname: "imap.example.invalid"))
        let promise = channel.eventLoop.makePromise(of: Void.self)
        channel.writeAndFlush(channel.allocator.buffer(string: "a1 LOGIN user secret\r\n"), promise: promise)
        #expect(throws: IOError.self) { try promise.futureResult.wait() }
        #expect(try channel.readOutbound(as: ByteBuffer.self) == nil)
        #expect(throws: IOError.self) { try channel.throwIfErrorCaught() }
    }

    @Test func anActiveChannelIsClosedWithNetworkDown() throws {
        let context = try NIOSSLContext(configuration: .makeClientConfiguration())
        let channel = EmbeddedChannel()
        try channel.pipeline.syncOperations.addHandler(NIOSSLClientHandler(context: context, serverHostname: "smtp.example.invalid"))
        // The connection itself may report the refusal too; what counts is what follows it.
        _ = try? channel.connect(to: SocketAddress(ipAddress: "127.0.0.1", port: 993)).wait()
        #expect(!channel.isActive)
        #expect(throws: IOError.self) { try channel.throwIfErrorCaught() }
    }

    @Test func aUniversalBootstrapTakesTheProvider() throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        defer { try? group.syncShutdownGracefully() }
        let context = try NIOSSLContext(configuration: .makeClientConfiguration())
        let provider = try NIOSSLClientTLSProvider<ClientBootstrap>(context: context, serverHostname: "imap.example.invalid")
        _ = NIOClientTCPBootstrap(ClientBootstrap(group: group), tls: provider).enableTLS()
    }
}
#endif
