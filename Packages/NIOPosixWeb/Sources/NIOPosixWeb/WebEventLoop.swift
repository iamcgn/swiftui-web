// NIOPosix's event loop group on WASI, where swift-nio builds none (decision 0029). A page runs one
// thread, so the group holds one loop, which runs its work as Swift tasks on the page's executor and
// its scheduled work after a task's sleep. This part is real: futures, promises and timers work.
#if os(WASI) || SWIFTUIWEB_NIOPOSIX_WEB
import NIOCore
#if canImport(Dispatch)
import Dispatch
#endif

/// NIOPosix's group of event loops. A page has one thread, so however many threads are asked for,
/// the group has one loop.
public final class MultiThreadedEventLoopGroup: EventLoopGroup, @unchecked Sendable {
    private let loop = _WebEventLoop()

    /// A group for `numberOfThreads` threads; a page runs one.
    public init(numberOfThreads: Int) {}

    /// The group apps share, as NIOPosix's `singleton` is.
    public static let singleton = MultiThreadedEventLoopGroup(numberOfThreads: 1)

    public func next() -> EventLoop { loop }
    public func any() -> EventLoop { loop }
    public func makeIterator() -> EventLoopIterator { EventLoopIterator([loop]) }

    #if canImport(Dispatch)
    @preconcurrency public func shutdownGracefully(queue: DispatchQueue, _ callback: @escaping @Sendable (Error?) -> Void) {
        loop.shutdownGracefully(queue: queue, callback)
    }
    #endif
}

/// One loop on the page's thread. Work handed to it runs as a task, so a caller never runs it
/// inside its own call, as on NIOPosix's loops.
final class _WebEventLoop: EventLoop, @unchecked Sendable {
    private var isShutDown = false

    var inEventLoop: Bool { true }  // a page has one thread

    func execute(_ task: @escaping @Sendable () -> Void) {
        Task { task() }
    }

    func scheduleTask<T>(deadline: NIODeadline, _ task: @escaping @Sendable () throws -> T) -> Scheduled<T> {
        let promise = makePromise(of: T.self)
        let once = _Once(promise)
        let work = Task {
            let wait = (deadline - .now()).nanoseconds
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait))
            }
            guard !Task.isCancelled else { return }
            once.complete { try task() }
        }
        return Scheduled(promise: promise) {
            work.cancel()
            once.fail(EventLoopError.cancelled)
        }
    }

    func scheduleTask<T>(in amount: TimeAmount, _ task: @escaping @Sendable () throws -> T) -> Scheduled<T> {
        scheduleTask(deadline: .now() + amount, task)
    }

    #if canImport(Dispatch)
    @preconcurrency func shutdownGracefully(queue: DispatchQueue, _ callback: @escaping @Sendable (Error?) -> Void) {
        let error: Error? = isShutDown ? EventLoopError.shutdown : nil
        isShutDown = true
        queue.async { callback(error) }
    }
    #endif
}

/// A promise completed once: a scheduled task that runs and is cancelled after completes it one way.
private final class _Once<T>: @unchecked Sendable {
    private let promise: EventLoopPromise<T>
    private var done = false

    init(_ promise: EventLoopPromise<T>) { self.promise = promise }

    func complete(_ body: () throws -> T) {
        guard !done else { return }
        done = true
        do { promise.succeed(try body()) } catch { promise.fail(error) }
    }

    func fail(_ error: Error) {
        guard !done else { return }
        done = true
        promise.fail(error)
    }
}
#endif
