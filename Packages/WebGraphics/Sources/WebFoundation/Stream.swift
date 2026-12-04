// `Stream`, `InputStream` and `OutputStream` for wasm, where FoundationEssentials has none.
// Networking packages pass upload bodies as input streams (Alamofire's multipart uploads), and
// parsers read documents from one (FeedKit's XML feeds). Streams here read from data or a file
// in the in-memory store and write to memory or a file, synchronously. The input and output
// streams are final (Foundation's are open), so the bundle drops the methods an app never calls.
#if os(WASI)

public protocol StreamDelegate: AnyObject {
    func stream(_ aStream: Stream, handle eventCode: Stream.Event)
}

extension StreamDelegate {
    public func stream(_ aStream: Stream, handle eventCode: Stream.Event) {}
}

open class Stream: _WebObjectBase, @unchecked Sendable {
    public enum Status: UInt, Sendable {
        case notOpen, opening, open, reading, writing, atEnd, closed, error
    }

    public struct Event: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let openCompleted = Event(rawValue: 1 << 0)
        public static let hasBytesAvailable = Event(rawValue: 1 << 1)
        public static let hasSpaceAvailable = Event(rawValue: 1 << 2)
        public static let errorOccurred = Event(rawValue: 1 << 3)
        public static let endEncountered = Event(rawValue: 1 << 4)
    }

    public struct PropertyKey: Hashable, RawRepresentable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let dataWrittenToMemoryStreamKey = PropertyKey("kCFStreamPropertyDataWritten")
        public static let fileCurrentOffsetKey = PropertyKey("kCFStreamPropertyFileCurrentOffset")
    }

    public weak var delegate: (any StreamDelegate)?
    public internal(set) var streamStatus: Status = .notOpen
    public internal(set) var streamError: (any Error)?
    var properties: [PropertyKey: Any] = [:]

    public override init() {}

    /// The error opening ends in, for a stream that cannot open (a socket stream from
    /// `CFStreamCreatePairWithSocketToHost`, as a page has no sockets).
    var _openFailure: (any Error)?
    /// The queue the delegate hears events on, set by `CFReadStreamSetDispatchQueue`; nil hears
    /// them at once.
    var _eventQueue: DispatchQueue?

    open func open() {
        guard streamStatus == .notOpen else { return }
        if let failure = _openFailure {
            streamStatus = .error
            streamError = failure
            _send(.errorOccurred)
            return
        }
        streamStatus = .open
        _send(.openCompleted)
    }

    /// Tells the delegate of `event`, on the stream's queue when it has one.
    func _send(_ event: Event) {
        guard let queue = _eventQueue else {
            delegate?.stream(self, handle: event)
            return
        }
        queue.async { [weak self] in
            guard let self else { return }
            self.delegate?.stream(self, handle: event)
        }
    }

    open func close() { streamStatus = .closed }

    open func property(forKey key: PropertyKey) -> Any? { properties[key] }

    @discardableResult open func setProperty(_ property: Any?, forKey key: PropertyKey) -> Bool {
        properties[key] = property
        return true
    }

    /// Streams here are synchronous, so there's no run loop to deliver events on.
    open func schedule(in aRunLoop: RunLoop, forMode mode: RunLoop.Mode) {}
    open func remove(from aRunLoop: RunLoop, forMode mode: RunLoop.Mode) {}

    /// A pair whose output's writes the input reads, at most `bufferSize` bytes waiting at once
    /// (Alamofire's streaming requests). The input is at its end once the output is closed and
    /// every byte has been read.
    public class func getBoundStreams(withBufferSize bufferSize: Int, inputStream: UnsafeMutablePointer<InputStream?>?,
                                      outputStream: UnsafeMutablePointer<OutputStream?>?) {
        let pipe = _StreamPipe(capacity: max(1, bufferSize))
        inputStream?.pointee = InputStream(pipe: pipe)
        outputStream?.pointee = OutputStream(pipe: pipe)
    }
}

#if !canImport(ObjectiveC)
/// Equal only to itself, as an `NSObject` is on Apple's platforms (with the runtime the base is
/// `NSObject`), so a value that holds a stream can be `Hashable` (Apollo's multipart body parts).
extension Stream: Hashable {
    public static func == (lhs: Stream, rhs: Stream) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
#endif

/// The bytes between a bound pair of streams.
final class _StreamPipe: @unchecked Sendable {
    let capacity: Int
    var bytes: [UInt8] = []
    var closed = false
    /// A reader waiting for more: run once, at the writer's next write or close.
    var waiter: (() -> Void)?
    init(capacity: Int) { self.capacity = capacity }
    func changed() {
        let waiting = waiter
        waiter = nil
        waiting?()
    }
}

public final class InputStream: Stream, @unchecked Sendable {
    private var data: Data
    private var position = 0
    private var pipe: _StreamPipe?

    public init(data: Data) {
        self.data = data
        super.init()
    }

    init(pipe: _StreamPipe) {
        data = Data()
        self.pipe = pipe
        super.init()
    }

    /// Fails when `url` names no file in the store.
    public init?(url: URL) {
        guard let contents = _MemoryFiles.read(url) else { return nil }
        data = contents
        super.init()
    }

    public convenience init?(fileAtPath path: String) { self.init(url: URL(fileURLWithPath: path)) }

    public var hasBytesAvailable: Bool {
        if let pipe { return streamStatus == .open && !pipe.bytes.isEmpty }
        return streamStatus == .open && position < data.count
    }

    /// Copies up to `len` bytes into `buffer`; returns how many, 0 at the end, -1 if not open.
    public func read(_ buffer: UnsafeMutablePointer<UInt8>, maxLength len: Int) -> Int {
        guard streamStatus == .open || streamStatus == .atEnd else { return -1 }
        if let pipe {
            let count = min(len, pipe.bytes.count)
            for offset in 0..<count { buffer[offset] = pipe.bytes[offset] }
            pipe.bytes.removeFirst(count)
            if pipe.bytes.isEmpty, pipe.closed, streamStatus != .atEnd {
                streamStatus = .atEnd
                delegate?.stream(self, handle: .endEncountered)
            }
            return count
        }
        let count = min(len, data.count - position)
        for offset in 0..<max(0, count) { buffer[offset] = data[data.startIndex + position + offset] }
        position += max(0, count)
        if position >= data.count {
            streamStatus = .atEnd
            delegate?.stream(self, handle: .endEncountered)
        }
        return max(0, count)
    }

    /// Whether a `read` that returned 0 only means a bound stream's writer hasn't written yet
    /// (it is still open); `resume` then runs at its next write or close.
    func _waitForBytes(_ resume: @escaping () -> Void) -> Bool {
        guard let pipe, !pipe.closed, pipe.bytes.isEmpty, streamStatus == .open else { return false }
        pipe.waiter = resume
        return true
    }

    /// No direct buffer access: callers fall back to `read(_:maxLength:)`.
    public func getBuffer(_ buffer: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>, length len: UnsafeMutablePointer<Int>) -> Bool { false }
}

public final class OutputStream: Stream, @unchecked Sendable {
    // Where the bytes go: a file when `file` is set, a caller's buffer when `destination` is,
    // memory otherwise. Plain fields rather than an enum with a URL payload, whose value
    // witnesses would stay in the bundle even when nothing makes a stream.
    private let file: URL?
    private let destination: UnsafeMutablePointer<UInt8>?
    private let capacity: Int
    private var written = Data()
    private var pipe: _StreamPipe?

    init(pipe: _StreamPipe) {
        file = nil
        destination = nil
        capacity = .max
        self.pipe = pipe
        super.init()
    }

    public init(toMemory: ()) {
        file = nil
        destination = nil
        capacity = .max
        super.init()
        properties[.dataWrittenToMemoryStreamKey] = written
    }

    public init(toBuffer buffer: UnsafeMutablePointer<UInt8>, capacity: Int) {
        file = nil
        destination = buffer
        self.capacity = capacity
        super.init()
    }

    /// Writes to the file at `url`, after its current contents when `shouldAppend`. The file is
    /// created (or emptied) here rather than on `open()`.
    public init?(url: URL, append shouldAppend: Bool) {
        file = url
        destination = nil
        capacity = .max
        if shouldAppend, let existing = _MemoryFiles.read(url) { written = existing }
        super.init()
        _MemoryFiles.write(written, to: url)
    }

    public convenience init?(toFileAtPath path: String, append shouldAppend: Bool) {
        self.init(url: URL(fileURLWithPath: path), append: shouldAppend)
    }

    public static func toMemory() -> OutputStream { OutputStream(toMemory: ()) }

    public override func close() {
        pipe?.closed = true
        super.close()
        pipe?.changed()
    }

    public var hasSpaceAvailable: Bool {
        if let pipe { return streamStatus == .open && pipe.bytes.count < pipe.capacity }
        return streamStatus == .open && written.count < capacity
    }

    /// Appends up to `len` bytes; returns how many, or -1 if not open.
    public func write(_ buffer: UnsafePointer<UInt8>, maxLength len: Int) -> Int {
        guard streamStatus == .open else { return -1 }
        if let pipe {
            let count = max(0, min(len, pipe.capacity - pipe.bytes.count))
            pipe.bytes.append(contentsOf: UnsafeBufferPointer(start: buffer, count: count))
            if count > 0 { pipe.changed() }
            return count
        }
        let count = max(0, min(len, capacity - written.count))
        if let destination {
            for offset in 0..<count { destination[written.count + offset] = buffer[offset] }
        }
        written.append(contentsOf: UnsafeBufferPointer(start: buffer, count: count))
        if let file {
            _MemoryFiles.write(written, to: file)
        } else if destination == nil {
            properties[.dataWrittenToMemoryStreamKey] = written
        }
        return count
    }
}
#endif
