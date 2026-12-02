// Foundation's index path (decision 0017): FoundationEssentials' member carries the attributed
// string, calendar and file manager code with it.
#if os(WASI)
public struct IndexPath: Hashable, Sendable, Comparable, ExpressibleByArrayLiteral, CustomStringConvertible,
                         RandomAccessCollection, MutableCollection {
    public var indexes: [Int]
    public init() { indexes = [] }
    public init(indexes: [Int]) { self.indexes = indexes }
    public init(indexes: some Sequence<Int>) { self.indexes = Array(indexes) }
    public init(index: Int) { indexes = [index] }
    public init(arrayLiteral elements: Int...) { indexes = elements }
    public var startIndex: Int { 0 }
    public var endIndex: Int { indexes.count }
    public subscript(position: Int) -> Int {
        get { indexes[position] }
        set { indexes[position] = newValue }
    }
    public subscript(bounds: Range<Int>) -> IndexPath {
        get { IndexPath(indexes: indexes[bounds]) }
        set { indexes.replaceSubrange(bounds, with: newValue.indexes) }
    }
    public func index(after i: Int) -> Int { i + 1 }
    public func index(before i: Int) -> Int { i - 1 }
    public mutating func append(_ other: Int) { indexes.append(other) }
    public mutating func append(_ other: IndexPath) { indexes.append(contentsOf: other.indexes) }
    public mutating func append(_ other: [Int]) { indexes.append(contentsOf: other) }
    public func appending(_ other: Int) -> IndexPath { IndexPath(indexes: indexes + [other]) }
    public func appending(_ other: IndexPath) -> IndexPath { IndexPath(indexes: indexes + other.indexes) }
    public func appending(_ other: [Int]) -> IndexPath { IndexPath(indexes: indexes + other) }
    public func dropLast() -> IndexPath { IndexPath(indexes: indexes.dropLast()) }
    public static func < (lhs: IndexPath, rhs: IndexPath) -> Bool { lhs.indexes.lexicographicallyPrecedes(rhs.indexes) }
    public static func + (lhs: IndexPath, rhs: IndexPath) -> IndexPath { lhs.appending(rhs) }
    public static func += (lhs: inout IndexPath, rhs: IndexPath) { lhs.append(rhs) }
    public var description: String { "[" + indexes.map(String.init).joined(separator: ", ") + "]" }
}

#if canImport(ObjectiveC)
/// An index path as an object, Foundation's `NSIndexPath`. With an Objective-C runtime (decision
/// 0023) it lives here, beside the value it bridges, so `UIKitWebCore` (which imports only
/// WebFoundation) can declare `@objc` methods that take an index path: the table view data
/// source's `cellForRowAt`. Without the runtime it is WebFoundationFormats' (NSObjects.swift).
public final class NSIndexPath: NSObject, @unchecked Sendable {
    public let _webValue: IndexPath
    public init(_webValue: IndexPath) {
        self._webValue = _webValue
        super.init()
    }
    public convenience init(index: Int) { self.init(_webValue: IndexPath(index: index)) }
    public convenience init(indexes: [Int]) { self.init(_webValue: IndexPath(indexes: indexes)) }
    public convenience init(row: Int, section: Int) { self.init(_webValue: IndexPath(indexes: [section, row])) }
    public convenience init(item: Int, section: Int) { self.init(_webValue: IndexPath(indexes: [section, item])) }
    public var length: Int { _webValue.count }
    public func index(atPosition position: Int) -> Int { _webValue[position] }
    public var section: Int { _webValue.count > 0 ? _webValue[0] : NSNotFound }
    public var row: Int { _webValue.count > 1 ? _webValue[1] : NSNotFound }
    public var item: Int { row }
    public override func isEqual(_ object: Any?) -> Bool { (object as? NSIndexPath)?._webValue == _webValue }
    public override var hash: Int { _webValue.hashValue }
}

extension IndexPath: _ObjectiveCBridgeable {
    public typealias _ObjectiveCType = NSIndexPath
    public func _bridgeToObjectiveC() -> NSIndexPath { NSIndexPath(_webValue: self) }
    public static func _forceBridgeFromObjectiveC(_ source: NSIndexPath, result: inout IndexPath?) { result = source._webValue }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSIndexPath, result: inout IndexPath?) -> Bool {
        result = source._webValue
        return true
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSIndexPath?) -> IndexPath { source!._webValue }
}
#endif
#endif
