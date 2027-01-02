// Foundation's `Data` on wasm (decision 0017, pf-web-foundation-gaps): a byte array with the
// surface the frameworks and ordinary apps use. A slice keeps its indices, as Foundation's
// does (`data[2..<4].startIndex` is 2; `Data(slice)` starts a fresh value at zero);
// `String.Encoding` lives in StringEncoding.swift.
#if os(WASI)
import WASILibc

public struct Data: Hashable, Sendable, Codable, CustomStringConvertible, CustomDebugStringConvertible,
                    RandomAccessCollection, MutableCollection, RangeReplaceableCollection {
    public typealias Index = Int
    public typealias Element = UInt8
    public typealias SubSequence = Data

    /// The bytes, as an array (a slice's own bytes, from its `startIndex`).
    public var bytes: [UInt8]
    /// The index of the first byte: zero, or where a slice began in its source.
    public private(set) var startIndex: Int = 0
    /// A no-copy value's release, run once the last copy of the value is gone.
    private var _release: _NoCopyRelease?

    public init() { bytes = [] }
    public init(_ bytes: [UInt8]) { self.bytes = bytes }
    private init(bytes: [UInt8], startIndex: Int) {
        self.bytes = bytes
        self.startIndex = startIndex
    }
    public init<S: Sequence>(_ elements: S) where S.Element == UInt8 { bytes = Array(elements) }
    /// The older spelling of `init(_:)` (`Data(bytes: [0x89, 0x50])`), which Foundation keeps,
    /// deprecated from Swift 5 as Foundation's is.
    @available(swift, deprecated: 5, message: "use `init(_:)` instead")
    public init<S: Sequence>(bytes elements: S) where S.Element == UInt8 { bytes = Array(elements) }
    public init(repeating value: UInt8, count: Int) { bytes = Array(repeating: value, count: count) }
    public init(capacity: Int) { bytes = []; bytes.reserveCapacity(capacity) }
    /// `count` zero bytes.
    public init(count: Int) { bytes = Array(repeating: 0, count: count) }
    public init(bytes pointer: UnsafeRawPointer, count: Int) {
        self.bytes = Array(UnsafeRawBufferPointer(start: pointer, count: count))
    }
    public init(buffer: UnsafeBufferPointer<UInt8>) { bytes = Array(buffer) }
    public init(buffer: UnsafeMutableBufferPointer<UInt8>) { bytes = Array(buffer) }
    /// The bytes of a buffer of any values, in memory order (an `[Int16]`'s, two bytes each).
    public init<SourceType>(buffer: UnsafeBufferPointer<SourceType>) { bytes = Array(UnsafeRawBufferPointer(buffer)) }
    public init<SourceType>(buffer: UnsafeMutableBufferPointer<SourceType>) { bytes = Array(UnsafeRawBufferPointer(buffer)) }
    public init(_ buffer: UnsafeRawBufferPointer) { bytes = Array(buffer) }

    public var endIndex: Int { startIndex + bytes.count }
    /// The number of bytes. Setting it truncates or pads with zeros, as Foundation's does.
    public var count: Int {
        get { bytes.count }
        set {
            precondition(newValue >= 0, "count must not be negative")
            if newValue < bytes.count { bytes.removeLast(bytes.count - newValue) } else { bytes += Array(repeating: 0, count: newValue - bytes.count) }
        }
    }
    public func index(after i: Int) -> Int { i + 1 }
    public func index(before i: Int) -> Int { i - 1 }

    public subscript(position: Int) -> UInt8 {
        get { bytes[position - startIndex] }
        set { bytes[position - startIndex] = newValue }
    }
    /// A slice sharing this value's indices.
    public subscript(bounds: Range<Int>) -> Data {
        get { Data(bytes: Array(bytes[(bounds.lowerBound - startIndex)..<(bounds.upperBound - startIndex)]), startIndex: bounds.lowerBound) }
        set { bytes.replaceSubrange((bounds.lowerBound - startIndex)..<(bounds.upperBound - startIndex), with: newValue.bytes) }
    }

    /// A slice over a range of any integer type, as Foundation's takes one (an asset loader's
    /// `data[request.requestedOffset...]`, whose offsets are `Int64`: Nuke's video assets).
    public subscript<R: RangeExpression>(_ rangeExpression: R) -> Data where R.Bound: FixedWidthInteger {
        get { self[_indices(of: rangeExpression)] }
        set { self[_indices(of: rangeExpression)] = newValue }
    }

    // The range in this value's Int indices. A partial range's missing end is this value's own, so
    // `data[UInt8(250)...]` on 300 bytes is 250..<300 even though UInt8 can't hold 300. Bounds
    // convert with checked conversion, as Foundation's do: one that isn't an Int index traps.
    private func _indices<R: RangeExpression>(of rangeExpression: R) -> Range<Int> where R.Bound: FixedWidthInteger {
        if let range = rangeExpression as? Range<R.Bound> { return Int(range.lowerBound)..<Int(range.upperBound) }
        if let range = rangeExpression as? ClosedRange<R.Bound> { return Int(range.lowerBound)..<(Int(range.upperBound) + 1) }
        if let range = rangeExpression as? PartialRangeFrom<R.Bound> { return Int(range.lowerBound)..<endIndex }
        if let range = rangeExpression as? PartialRangeUpTo<R.Bound> { return startIndex..<Int(range.upperBound) }
        if let range = rangeExpression as? PartialRangeThrough<R.Bound> { return startIndex..<(Int(range.upperBound) + 1) }
        let range = rangeExpression.relative(to: R.Bound(startIndex)..<R.Bound(endIndex))
        return Int(range.lowerBound)..<Int(range.upperBound)
    }

    public mutating func replaceSubrange<C: Collection>(_ subrange: Range<Int>, with newElements: C) where C.Element == UInt8 {
        bytes.replaceSubrange((subrange.lowerBound - startIndex)..<(subrange.upperBound - startIndex), with: newElements)
    }
    public mutating func append(_ other: Data) { bytes.append(contentsOf: other.bytes) }
    public mutating func append(_ byte: UInt8) { bytes.append(byte) }
    public mutating func append<S: Sequence>(contentsOf elements: S) where S.Element == UInt8 { bytes.append(contentsOf: elements) }
    public mutating func append(_ pointer: UnsafePointer<UInt8>, count: Int) {
        bytes.append(contentsOf: UnsafeBufferPointer(start: pointer, count: count))
    }
    /// Appends the bytes of a buffer of any values, in memory order.
    public mutating func append<SourceType>(_ buffer: UnsafeBufferPointer<SourceType>) {
        bytes.append(contentsOf: UnsafeRawBufferPointer(buffer))
    }
    public mutating func append(contentsOf bytes: [UInt8]) { self.bytes.append(contentsOf: bytes) }
    public mutating func replaceSubrange(_ subrange: Range<Int>, with data: Data) {
        replaceSubrange(subrange, with: data.bytes)
    }
    /// Replaces a range with the bytes of a buffer of any values, in memory order.
    public mutating func replaceSubrange<SourceType>(_ subrange: Range<Int>, with buffer: UnsafeBufferPointer<SourceType>) {
        replaceSubrange(subrange, with: UnsafeRawBufferPointer(buffer))
    }
    public mutating func replaceSubrange(_ subrange: Range<Int>, with bytes: UnsafeRawPointer, count cnt: Int) {
        replaceSubrange(subrange, with: UnsafeRawBufferPointer(start: bytes, count: cnt))
    }
    public mutating func reserveCapacity(_ minimumCapacity: Int) { bytes.reserveCapacity(minimumCapacity) }
    public mutating func resetBytes(in range: Range<Int>) {
        for i in range { bytes[i - startIndex] = 0 }
    }
    /// The bytes in `range` (this value's indices) as a fresh value indexed from zero.
    public func subdata(in range: Range<Int>) -> Data { Data(bytes[(range.lowerBound - startIndex)..<(range.upperBound - startIndex)]) }
    public static func += (lhs: inout Data, rhs: Data) { lhs.append(rhs) }
    /// The bytes from `amount` on, as a new value indexed from 0.
    public func advanced(by amount: Int) -> Data { Data(bytes[Swift.min(Swift.max(0, amount), bytes.count)...]) }

    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try bytes.withUnsafeBytes(body)
    }
    /// The bytes as one buffer: `Data` is contiguous, so this never answers nil, as Foundation's
    /// doesn't (the collection default would, and generic code would copy the bytes instead).
    public func withContiguousStorageIfAvailable<ResultType>(_ body: (UnsafeBufferPointer<UInt8>) throws -> ResultType) rethrows -> ResultType? {
        try bytes.withUnsafeBufferPointer(body)
    }
    public mutating func withUnsafeMutableBytes<R>(_ body: (UnsafeMutableRawBufferPointer) throws -> R) rethrows -> R {
        try bytes.withUnsafeMutableBytes(body)
    }
    /// The older typed-pointer form, deprecated as Foundation's is.
    @available(swift, deprecated: 5, message: "use `withUnsafeBytes<R>(_: (UnsafeRawBufferPointer) throws -> R) rethrows -> R` instead")
    public func withUnsafeBytes<ResultType, ContentType>(_ body: (UnsafePointer<ContentType>) throws -> ResultType) rethrows -> ResultType {
        try bytes.withUnsafeBytes { raw in
            try body((raw.baseAddress ?? UnsafeRawPointer(bitPattern: MemoryLayout<ContentType>.alignment)!).assumingMemoryBound(to: ContentType.self))
        }
    }
    @available(swift, deprecated: 5, message: "use `withUnsafeMutableBytes<R>(_: (UnsafeMutableRawBufferPointer) throws -> R) rethrows -> R` instead")
    public mutating func withUnsafeMutableBytes<ResultType, ContentType>(_ body: (UnsafeMutablePointer<ContentType>) throws -> ResultType) rethrows -> ResultType {
        try bytes.withUnsafeMutableBytes { raw in
            try body((raw.baseAddress ?? UnsafeMutableRawPointer(bitPattern: MemoryLayout<ContentType>.alignment)!).assumingMemoryBound(to: ContentType.self))
        }
    }
    /// Calls `block` with the bytes as one region, from `startIndex`.
    @available(swift, deprecated: 5, message: "use `regions` or `for-in` instead")
    public func enumerateBytes(_ block: (_ buffer: UnsafeBufferPointer<UInt8>, _ byteIndex: Int, _ stop: inout Bool) -> Void) {
        var stop = false
        bytes.withUnsafeBufferPointer { block($0, startIndex, &stop) }
    }
    public func copyBytes(to pointer: UnsafeMutablePointer<UInt8>, count: Int) {
        for i in 0..<Swift.min(count, bytes.count) { pointer[i] = bytes[i] }
    }
    public func copyBytes(to pointer: UnsafeMutablePointer<UInt8>, from range: Range<Int>) {
        for (offset, i) in range.enumerated() { pointer[offset] = bytes[i - startIndex] }
    }
    /// Foundation's `firstRange(of:)`: where `other` first occurs, in this value's indices.
    public func range(of other: Data, options: SearchOptions = [], in range: Range<Int>? = nil) -> Range<Int>? {
        let bounds = range ?? startIndex..<endIndex
        let needle = other.bytes
        guard !needle.isEmpty, bounds.count >= needle.count else { return nil }
        var indices = Array(bounds.lowerBound...(bounds.upperBound - needle.count))
        if options.contains(.backwards) { indices.reverse() }
        // Anchored: only at the start of the range, or its end when searching backwards.
        if options.contains(.anchored) { indices = [indices[0]] }
        for start in indices {
            if bytes[(start - startIndex)..<(start - startIndex + needle.count)].elementsEqual(needle) { return start..<(start + needle.count) }
        }
        return nil
    }
    public struct SearchOptions: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let backwards = SearchOptions(rawValue: 1)
        public static let anchored = SearchOptions(rawValue: 2)
    }

    // Foundation compares and hashes the bytes alone, whatever a slice's indices.
    public static func == (lhs: Data, rhs: Data) -> Bool { lhs.bytes == rhs.bytes }
    public func hash(into hasher: inout Hasher) { hasher.combine(bytes) }
    /// Copies the bytes in `range` (this value's indices; all of them by default) into a buffer
    /// of any values, as many as fit, and returns how many bytes it copied.
    @discardableResult
    public func copyBytes<DestinationType>(to buffer: UnsafeMutableBufferPointer<DestinationType>, from range: Range<Int>? = nil) -> Int {
        let range = range ?? startIndex..<endIndex
        let destination = UnsafeMutableRawBufferPointer(buffer)
        let count = Swift.min(destination.count, range.count)
        guard count > 0 else { return 0 }
        bytes.withUnsafeBytes { source in
            destination.baseAddress!.copyMemory(from: source.baseAddress! + (range.lowerBound - startIndex), byteCount: count)
        }
        return count
    }

    /// Options Foundation's base64 methods take; `lineLength64Characters` and
    /// `lineLength76Characters` wrap the output, the line-ending options are accepted.
    public struct Base64EncodingOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let lineLength64Characters = Base64EncodingOptions(rawValue: 1)
        public static let lineLength76Characters = Base64EncodingOptions(rawValue: 2)
        public static let endLineWithCarriageReturn = Base64EncodingOptions(rawValue: 16)
        public static let endLineWithLineFeed = Base64EncodingOptions(rawValue: 32)
    }
    public struct Base64DecodingOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let ignoreUnknownCharacters = Base64DecodingOptions(rawValue: 1)
    }

    public func base64EncodedString(options: Base64EncodingOptions = []) -> String {
        let line = options.contains(.lineLength64Characters) ? 64 : options.contains(.lineLength76Characters) ? 76 : nil
        return _Base64.encode(bytes, lineLength: line)
    }
    public func base64EncodedData(options: Base64EncodingOptions = []) -> Data { Data(base64EncodedString(options: options).utf8) }
    public init?(base64Encoded string: String, options: Base64DecodingOptions = []) {
        guard let bytes = _Base64.decode(string.utf8, ignoreUnknown: options.contains(.ignoreUnknownCharacters)) else { return nil }
        self.bytes = bytes
    }
    public init?(base64Encoded data: Data, options: Base64DecodingOptions = []) {
        guard let bytes = _Base64.decode(data.bytes, ignoreUnknown: options.contains(.ignoreUnknownCharacters)) else { return nil }
        self.bytes = bytes
    }

    public var description: String { "\(bytes.count) bytes" }
    public var debugDescription: String { description }

    // Foundation encodes `Data` as an unkeyed container of bytes.
    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var bytes: [UInt8] = []
        if let count = container.count { bytes.reserveCapacity(count) }
        while !container.isAtEnd { bytes.append(try container.decode(UInt8.self)) }
        self.bytes = bytes
    }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(contentsOf: bytes)
    }
}

// MARK: - Files in memory (sw-dragdrop-os, decision 0021)

/// wasm has no file system: a file that arrives from outside (a dropped file, an opened
/// document) lives in memory under a `memory:` URL, and the app's own files (`FileManager`'s
/// directories) under `file:` URLs, which `Data(contentsOf:)` reads and `write(to:)` writes,
/// so `FileRepresentation` imports and exports and an app's documents work as they do with
/// Foundation's file URLs. The `file:` ones outside `/tmp/` and the caches go to the host after
/// every write (`_hostStore`: the browser host keeps them in localStorage, base64 under
/// `swiftuiweb.files`), so a saved document is there after a reload.
public enum _MemoryFiles {
    nonisolated(unsafe) private static var files: [String: Data] = [:]
    nonisolated(unsafe) private static var directories: Set<String> = ["file:///", "file:///Documents/", "file:///Library/", "file:///tmp/"]
    nonisolated(unsafe) private static var counter = 0
    nonisolated(unsafe) private static var dates: [String: Date] = [:]
    nonisolated(unsafe) private static var creationDates: [String: Date] = [:]
    /// Each file's identity, as an inode: it stays with the file's bytes when the file moves,
    /// so an open `FileHandle` follows the file and not its old path (#1047).
    nonisolated(unsafe) private static var identities: [String: Int] = [:]
    nonisolated(unsafe) private static var nextIdentity = 1
    /// Where the durable files live between loads: the host installs one before the app runs.
    /// `list` names every kept path, `load` gives a file's bytes as base64, `save` with nil removes.
    nonisolated(unsafe) public static var _hostStore: (list: () -> [String], load: (String) -> String?, save: (String, String?) -> Void)?

    /// Stores `data` under a fresh `memory:` URL named `name`.
    public static func store(_ data: Data, name: String) -> URL {
        counter += 1
        let safe = String(name.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" ? $0 : "_" })
        let url = URL(string: "memory:/\(counter)/\(safe.isEmpty ? "file" : safe)")!
        files[url.absoluteString] = data
        return url
    }
    public static func read(_ url: URL) -> Data? {
        let key = url.absoluteString
        if let data = files[key] { return data }
        guard isDurable(url), let text = _hostStore?.load(url.path), let data = Data(base64Encoded: text) else {
            // A package resource the build copied beside the assets (`Bundle.module`'s files).
            return Bundle._resource(at: url)
        }
        files[key] = data
        return data
    }
    /// The identity of the file at `url`, nil when there is none.
    static func identity(of url: URL) -> Int? {
        guard read(url) != nil else { return nil }
        let key = url.absoluteString
        if let identity = identities[key] { return identity }
        nextIdentity += 1
        identities[key] = nextIdentity
        return nextIdentity
    }
    /// Where the file of `identity` is now, nil once it is removed. `hint` is checked first.
    static func url(of identity: Int, hint: URL?) -> URL? {
        if let hint, identities[hint.absoluteString] == identity { return hint }
        return identities.first { $0.value == identity }.flatMap { URL(string: $0.key) }
    }
    public static func write(_ data: Data, to url: URL) { write(data, to: url, reporting: .write) }
    /// Writes the file, reporting `event` to its watchers (nil for a move onto it, whose
    /// watchers hear of it from the move).
    static func write(_ data: Data, to url: URL, reporting event: DispatchSource.FileSystemEvent?) {
        files[url.absoluteString] = data
        if identities[url.absoluteString] == nil { nextIdentity += 1; identities[url.absoluteString] = nextIdentity }
        dates[url.absoluteString] = Date()
        if creationDates[url.absoluteString] == nil { creationDates[url.absoluteString] = dates[url.absoluteString] }
        if url.isFileURL { createDirectory(url.deletingLastPathComponent()) }
        if isDurable(url) { _hostStore?.save(url.path, data.base64EncodedString()) }
        _FileWatches.report(url, event)
    }
    public static func remove(_ url: URL) { remove(url, reporting: .delete) }
    /// Removes the file, reporting `event` to its watchers (`.rename` for a move).
    static func remove(_ url: URL, reporting event: DispatchSource.FileSystemEvent) {
        files[url.absoluteString] = nil
        dates[url.absoluteString] = nil
        creationDates[url.absoluteString] = nil
        identities[url.absoluteString] = nil
        directories.remove(directoryKey(url))
        if isDurable(url) { _hostStore?.save(url.path, nil) }
        _FileWatches.report(url, event)
        if event == .delete { _FileWatches.deleted(url) }
    }
    /// Moves a file's bytes, dates and identity to `destination` (a handle open on it follows).
    static func move(_ source: URL, to destination: URL) {
        guard let data = read(source) else { return }
        let from = source.absoluteString, to = destination.absoluteString
        let identity = identities[from]
        let created = creationDates[from], modified = dates[from]
        write(data, to: destination, reporting: nil)
        remove(source, reporting: .rename)
        identities[to] = identity ?? identities[to]
        if let created { creationDates[to] = created }
        if let modified { dates[to] = modified }
    }
    /// Removes a directory and everything under it: its files (kept by the host too) and its
    /// directories (#1046).
    static func removeTree(_ url: URL) {
        let prefix = directoryKey(url)
        var keys = Set(files.keys.filter { $0.hasPrefix(prefix) })
        if url.isFileURL, let kept = _hostStore?.list() {
            for path in kept where ("file://" + path).hasPrefix(prefix) { keys.insert("file://" + path) }
        }
        for key in keys.sorted() { if let file = URL(string: key) { remove(file) } }
        for directory in directories where directory.hasPrefix(prefix) { directories.remove(directory) }
        _FileWatches.report(url, .delete)
    }
    /// The files under a directory, at any depth.
    static func filesUnder(_ url: URL) -> [URL] {
        let prefix = directoryKey(url)
        var keys = Set(files.keys.filter { $0.hasPrefix(prefix) })
        if url.isFileURL, let kept = _hostStore?.list() {
            for path in kept where ("file://" + path).hasPrefix(prefix) { keys.insert("file://" + path) }
        }
        return keys.sorted().compactMap { URL(string: $0) }
    }
    /// The directories under a directory, at any depth, itself not included.
    static func directoriesUnder(_ url: URL) -> [URL] {
        let prefix = directoryKey(url)
        return directories.filter { $0.hasPrefix(prefix) && $0 != prefix }.sorted().compactMap { URL(string: $0) }
    }

    public static func exists(_ url: URL) -> Bool {
        files[url.absoluteString] != nil || (isDurable(url) && _hostStore?.list().contains(url.path) == true)
            || Bundle._resourcePath(url) != nil
    }
    public static func isDirectory(_ url: URL) -> Bool { directories.contains(directoryKey(url)) }
    /// When the file was last written here (a file kept by the host from an earlier load has none).
    public static func modificationDate(_ url: URL) -> Date? { dates[url.absoluteString] }
    /// When the file was first written here (or the date set with `setAttributes`).
    public static func creationDate(_ url: URL) -> Date? { creationDates[url.absoluteString] ?? dates[url.absoluteString] }
    /// Sets a file's dates (`FileManager.setAttributes`); nil leaves one as it is.
    public static func setDates(_ url: URL, creation: Date?, modification: Date?) {
        if let creation { creationDates[url.absoluteString] = creation }
        if let modification { dates[url.absoluteString] = modification }
    }
    public static func createDirectory(_ url: URL) {
        var path = url.path
        var made: [String] = []
        while path != "/" && !path.isEmpty {
            directories.insert("file://" + (path.hasSuffix("/") ? path : path + "/"))
            made.append(path)
            path = URL(fileURLWithPath: path).deletingLastPathComponent().path
        }
        // The page's WASI file system (the runtime's in-memory "/"), where C code opens its files,
        // gets the folders too: SQLite opens GRDB's database (BreadBuddy's
        // Application Support/database/db.sqlite) in a folder FileManager made, as on a device.
        // A folder that exists already, or a path WASI can't make, changes nothing here.
        for folder in made.reversed() { _ = folder.withCString { mkdir($0, 0o755) } }
    }
    /// The files and directories directly under `url`.
    public static func contents(of url: URL) -> [URL] {
        let prefix = directoryKey(url)
        var paths = Set(files.keys.filter { $0.hasPrefix(prefix) })
        if url.isFileURL, let kept = _hostStore?.list() {
            for path in kept where ("file://" + path).hasPrefix(prefix) { paths.insert("file://" + path) }
        }
        var children: Set<String> = []
        for path in paths {
            let rest = path.dropFirst(prefix.count)
            if let slash = rest.firstIndex(of: "/") { children.insert(prefix + rest[..<slash] + "/") } else { children.insert(path) }
        }
        for directory in directories where directory.hasPrefix(prefix) && directory != prefix {
            let rest = directory.dropFirst(prefix.count).dropLast()
            if !rest.contains("/") { children.insert(directory) }
        }
        return children.sorted().compactMap { URL(string: $0) }
    }

    private static func directoryKey(_ url: URL) -> String {
        let text = url.absoluteString
        return text.hasSuffix("/") ? text : text + "/"
    }
    private static func isDurable(_ url: URL) -> Bool {
        url.isFileURL && !url.path.hasPrefix("/tmp/") && !url.path.hasPrefix("/Library/Caches/")
    }
}

extension Data {
    public struct _FileError: Error, CustomStringConvertible {
        public let url: URL
        public var description: String { "The file “\(url.lastPathComponent)” doesn’t exist." }
    }

    /// The bytes of an in-memory file (`memory:` and `file:` URLs); any other URL throws. The
    /// reading options are accepted: the file is already in memory, so there is nothing to map.
    public init(contentsOf url: URL, options: ReadingOptions = []) throws {
        guard let data = _MemoryFiles.read(url) else { throw _FileError(url: url) }
        self = data
    }

    public struct ReadingOptions: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let mappedIfSafe = ReadingOptions(rawValue: 1 << 0)
        public static let uncached = ReadingOptions(rawValue: 1 << 1)
        public static let alwaysMapped = ReadingOptions(rawValue: 1 << 3)
        /// The Objective-C era's names, which Apple's SDK still imports (to be deprecated, so
        /// they compile without a warning): `mappedIfSafe` and `uncached` by other names.
        public static let dataReadingMapped = ReadingOptions.mappedIfSafe
        public static let mappedRead = ReadingOptions.mappedIfSafe
        public static let uncachedRead = ReadingOptions.uncached
    }

    /// Writes the bytes to an in-memory file (`memory:` and `file:` URLs); any other URL throws.
    /// `.withoutOverwriting` refuses a file or directory already there (#1044).
    public func write(to url: URL, options: WritingOptions = []) throws {
        guard url.scheme == "memory" || url.isFileURL else { throw _FileError(url: url) }
        if options.contains(.withoutOverwriting), _MemoryFiles.exists(url) || _MemoryFiles.isDirectory(url) {
            throw FileManager._FileError.fileExists(url)
        }
        _MemoryFiles.write(self, to: url)
    }

    public struct WritingOptions: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let atomic = WritingOptions(rawValue: 1)
        public static let withoutOverwriting = WritingOptions(rawValue: 2)
        /// `atomic` by its Objective-C era name, which Apple's SDK still imports.
        public static let atomicWrite = WritingOptions.atomic
        /// File protection classes: accepted, as the host's store has no device lock to follow.
        public static let noFileProtection = WritingOptions(rawValue: 0x10000000)
        public static let completeFileProtection = WritingOptions(rawValue: 0x20000000)
        public static let completeFileProtectionUnlessOpen = WritingOptions(rawValue: 0x30000000)
        public static let completeFileProtectionUntilFirstUserAuthentication = WritingOptions(rawValue: 0x40000000)
        public static let completeFileProtectionWhenUserInactive = WritingOptions(rawValue: 0x50000000)
        public static let fileProtectionMask = WritingOptions(rawValue: 0xf0000000)
    }
}

/// The no-copy initialiser (SwiftNIO's `ByteBuffer` hands its storage to `Data` this way). A
/// Foundation's byte protocols: `Data` is one contiguous region.
extension Data: DataProtocol, MutableDataProtocol, ContiguousBytes {
    public var regions: CollectionOfOne<Data> { CollectionOfOne(self) }
}

/// What `dump(_:)` and a debugger show, as Foundation's mirror has it: the count, where the
/// bytes are, and the bytes themselves while there are fewer than 64 of them.
extension Data: CustomReflectable {
    public var customMirror: Mirror {
        var children: [(label: String?, value: Any)] = [(label: "count", value: count)]
        bytes.withUnsafeBytes { buffer in
            if let base = buffer.baseAddress { children.append((label: "pointer", value: base)) }
        }
        if count < 64 { children.append((label: "bytes", value: bytes)) }
        return Mirror(self, children: children, displayStyle: .struct)
    }
}

/// `Data` here is one array, so it copies the bytes in; the caller's buffer is released as
/// Foundation releases it, once the last copy of the value is gone (at once when it is empty):
/// `free` frees it, a custom deallocator runs, and `none`, `unmap` and `virtualMemory` leave it,
/// as wasm maps no memory.
extension Data {
    public enum Deallocator {
        case virtualMemory
        case unmap
        case free
        case none
        case custom((UnsafeMutableRawPointer, Int) -> Void)
    }

    public init(bytesNoCopy bytes: UnsafeMutableRawPointer, count: Int, deallocator: Deallocator) {
        self.init(bytes: UnsafeRawPointer(bytes), count: count)
        let release: () -> Void
        switch deallocator {
        case .free: release = { WASILibc.free(bytes) }
        case .custom(let block): release = { block(bytes, count) }
        case .virtualMemory, .unmap, .none: return
        }
        if count == 0 { release() } else { _release = _NoCopyRelease(release) }
    }
}
#endif
