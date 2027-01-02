#if os(Linux) || os(macOS)
import NIOCore
import NIOPosixWeb
import Testing

/// NIOPosix's group and client bootstrap as a web build has them (decision 0029): the loop runs
/// work and timers; a connection fails with the error a device with no network gives.
@Suite struct NIOPosixWebTests {
    @Test func theLoopRunsWorkAndCompletesPromises() async throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 4)
        let loop = group.next()
        #expect(loop === group.any())  // a page has one thread, so one loop however many are asked for
        #expect(loop !== MultiThreadedEventLoopGroup(numberOfThreads: 1).next())
        let promise = loop.makePromise(of: Int.self)
        loop.execute { promise.succeed(42) }
        #expect(try await promise.futureResult.get() == 42)
        #expect(try await loop.submit { 7 }.get() == 7)
    }

    @Test func aScheduledTaskRunsAfterItsDelayAndACancelledOneFails() async throws {
        let loop = MultiThreadedEventLoopGroup(numberOfThreads: 1).next()
        let start = NIODeadline.now()
        let ran = loop.scheduleTask(in: .milliseconds(20)) { "ran" }
        #expect(try await ran.futureResult.get() == "ran")
        #expect(NIODeadline.now() - start >= .milliseconds(20))
        let cancelled = loop.scheduleTask(in: .seconds(60)) { "never" }
        cancelled.cancel()
        await #expect(throws: EventLoopError.self) { try await cancelled.futureResult.get() }
    }

    @Test func aGroupShutsDownOnce() async {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let first: Error? = await withCheckedContinuation { done in group.shutdownGracefully { done.resume(returning: $0) } }
        #expect(first == nil)
        let second: Error? = await withCheckedContinuation { done in group.shutdownGracefully { done.resume(returning: $0) } }
        #expect(second is EventLoopError)
    }

    @Test func aConnectionFailsWithNetworkDown() async throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let bootstrap = ClientBootstrap(group: group)
            .connectTimeout(.seconds(5))
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in channel.eventLoop.makeSucceededVoidFuture() }
        await #expect(throws: IOError.self) { try await bootstrap.connect(host: "imap.example.invalid", port: 993).get() }
        await #expect(throws: IOError.self) {
            try await bootstrap.connect(host: "smtp.example.invalid", port: 465) { channel in channel.eventLoop.makeSucceededFuture(1) }
        }
        do {
            _ = try await bootstrap.connect(unixDomainSocketPath: "/tmp/none").get()
        } catch let error as IOError {
            #expect(error.description.contains("a browser page can't open a TCP connection"))
        }
    }
}
#endif
