// Foundation's byte protocols on wasm: ContiguousBytes, DataProtocol and MutableDataProtocol,
// declared here with the members Apple documents, rather than re-exported from
// FoundationEssentials. A conformance to FoundationEssentials' protocols links the file that
// declares them, and that file reaches FoundationEssentials' own Data and collections: every
// app carried 3.25 MB of FoundationEssentials and 0.74 MB of its collections library once Data
// conformed to them (Counter 4.24 to 5.05 MB brotli, Jan 2, 2027). These protocols are this
// module's alone, so only what an app uses is linked.
#if os(WASI)

/// A type whose bytes can be read as one contiguous buffer.
public protocol ContiguousBytes {
    /// Calls `body` with the value's bytes, valid only for the call.
    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R
}

/// A collection of bytes made of one or more contiguous regions. The searches and copies are
/// requirements with default implementations, as Apple's are, so a conformer's own versions
/// are what generic code calls.
public protocol DataProtocol: RandomAccessCollection where Element == UInt8, SubSequence: DataProtocol {
    /// The regions of contiguous bytes that make up the collection, in order.
    associatedtype Regions: BidirectionalCollection
        where Regions.Element: DataProtocol & ContiguousBytes, Regions.Element.SubSequence: ContiguousBytes
    var regions: Regions { get }

    func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index
    func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index

    @discardableResult func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int
    @discardableResult func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>) -> Int
    @discardableResult func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int
    @discardableResult func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>, count: Int) -> Int
    @discardableResult func copyBytes<R: RangeExpression>(to pointer: UnsafeMutableRawBufferPointer, from range: R) -> Int where R.Bound == Index
    @discardableResult func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Index
}

/// A byte collection that can be changed in place and resized.
public protocol MutableDataProtocol: DataProtocol, MutableCollection, RangeReplaceableCollection {
    mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Index
}

extension DataProtocol {
    /// The first range of `data` in the collection, if it appears.
    @_disfavoredOverload
    public func firstRange<D: DataProtocol>(of data: D) -> Range<Index>? {
        firstRange(of: data, in: startIndex..<endIndex)
    }

    /// The first range of `data` within `range`, if it appears there.
    @_disfavoredOverload
    public func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index {
        _ByteCopies.first(Array(data), in: self, range.relative(to: self))
    }

    /// The last range of `data` in the collection, if it appears.
    @_disfavoredOverload
    public func lastRange<D: DataProtocol>(of data: D) -> Range<Index>? {
        lastRange(of: data, in: startIndex..<endIndex)
    }

    /// The last range of `data` within `range`, if it appears there.
    @_disfavoredOverload
    public func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index {
        _ByteCopies.last(Array(data), in: self, range.relative(to: self))
    }

    /// Copies as many bytes as fit into `pointer`, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int {
        copyBytes(to: pointer, count: pointer.count)
    }

    /// Copies as many bytes as fit into the typed buffer, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>) -> Int {
        let raw = UnsafeMutableRawBufferPointer(pointer)
        return copyBytes(to: raw, count: raw.count)
    }

    /// Copies up to `count` bytes into `pointer`, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int {
        _ByteCopies.copy(self, to: pointer, count: count, from: startIndex..<endIndex)
    }

    /// Copies up to `count` bytes into the typed buffer, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>, count: Int) -> Int {
        copyBytes(to: UnsafeMutableRawBufferPointer(pointer), count: count)
    }

    /// Copies the bytes in `range` that fit into `pointer`, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes<R: RangeExpression>(to pointer: UnsafeMutableRawBufferPointer, from range: R) -> Int where R.Bound == Index {
        _ByteCopies.copy(self, to: pointer, count: Int.max, from: range.relative(to: self))
    }

    /// Copies the bytes in `range` that fit into the typed buffer, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Index {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: range.relative(to: self))
    }

}

extension MutableDataProtocol {
    /// Sets the bytes in `range` to zero.
    @_disfavoredOverload
    public mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Index {
        _ByteCopies.reset(&self, range.relative(to: self))
    }
}

/// The byte protocols' implementations, shared by the defaults and by the standard library
/// buffers' own members.
@usableFromInline
enum _ByteCopies {
    /// The bytes of `range`, no more than `count` of them and no more than the buffer holds (a
    /// typed buffer counts in bytes).
    static func copy<C: Collection>(_ bytes: C, to pointer: UnsafeMutableRawBufferPointer, count: Int, from range: Range<C.Index>) -> Int where C.Element == UInt8 {
        var copied = 0
        let limit = Swift.min(count, pointer.count)
        var position = range.lowerBound
        while copied < limit, position < range.upperBound {
            pointer[copied] = bytes[position]
            copied += 1
            bytes.formIndex(after: &position)
        }
        return copied
    }

    static func first<C: Collection>(_ needle: [UInt8], in bytes: C, _ bounds: Range<C.Index>) -> Range<C.Index>? where C.Element == UInt8 {
        guard !needle.isEmpty else { return nil }
        var start = bounds.lowerBound
        while bytes.distance(from: start, to: bounds.upperBound) >= needle.count {
            let end = bytes.index(start, offsetBy: needle.count)
            if bytes[start..<end].elementsEqual(needle) { return start..<end }
            bytes.formIndex(after: &start)
        }
        return nil
    }

    static func last<C: BidirectionalCollection>(_ needle: [UInt8], in bytes: C, _ bounds: Range<C.Index>) -> Range<C.Index>? where C.Element == UInt8 {
        guard !needle.isEmpty, bytes.distance(from: bounds.lowerBound, to: bounds.upperBound) >= needle.count else { return nil }
        var start = bytes.index(bounds.upperBound, offsetBy: -needle.count)
        while true {
            let end = bytes.index(start, offsetBy: needle.count)
            if bytes[start..<end].elementsEqual(needle) { return start..<end }
            guard start > bounds.lowerBound else { return nil }
            bytes.formIndex(before: &start)
        }
    }

    static func reset<C: MutableCollection>(_ bytes: inout C, _ bounds: Range<C.Index>) where C.Element == UInt8 {
        var position = bounds.lowerBound
        while position < bounds.upperBound {
            bytes[position] = 0
            bytes.formIndex(after: &position)
        }
    }
}

// The standard library's byte buffers, as Foundation makes them conform. FoundationEssentials
// gives them the same members for its own protocols, and those stay in view wherever it is
// linked, so ours are disfavoured: a call on a concrete buffer takes FoundationEssentials' as it
// did before, and generic code over these protocols, or our Data, reaches only ours.

extension Array: ContiguousBytes where Element == UInt8 {}
extension ArraySlice: ContiguousBytes where Element == UInt8 {}
extension ContiguousArray: ContiguousBytes where Element == UInt8 {}

extension Array: DataProtocol where Element == UInt8 {
    @_disfavoredOverload
    public var regions: CollectionOfOne<Array<UInt8>> { CollectionOfOne(self) }
    // Members of its own, so the conformance's witnesses aren't torn between these protocols'
    // defaults and FoundationEssentials' for its own.
    public func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.first(Swift.Array(data), in: self, range.relative(to: self))
    }
    public func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.last(Swift.Array(data), in: self, range.relative(to: self))
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int {
        _ByteCopies.copy(self, to: pointer, count: pointer.count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int {
        _ByteCopies.copy(self, to: pointer, count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>, count: Int) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<R: RangeExpression>(to pointer: UnsafeMutableRawBufferPointer, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: pointer, count: Int.max, from: range.relative(to: self))
    }
    @discardableResult public func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: range.relative(to: self))
    }
}
extension ArraySlice: DataProtocol where Element == UInt8 {
    @_disfavoredOverload
    public var regions: CollectionOfOne<ArraySlice<UInt8>> { CollectionOfOne(self) }
    // Members of its own, so the conformance's witnesses aren't torn between these protocols'
    // defaults and FoundationEssentials' for its own.
    public func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.first(Swift.Array(data), in: self, range.relative(to: self))
    }
    public func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.last(Swift.Array(data), in: self, range.relative(to: self))
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int {
        _ByteCopies.copy(self, to: pointer, count: pointer.count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int {
        _ByteCopies.copy(self, to: pointer, count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>, count: Int) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<R: RangeExpression>(to pointer: UnsafeMutableRawBufferPointer, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: pointer, count: Int.max, from: range.relative(to: self))
    }
    @discardableResult public func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: range.relative(to: self))
    }
}
extension ContiguousArray: DataProtocol where Element == UInt8 {
    @_disfavoredOverload
    public var regions: CollectionOfOne<ContiguousArray<UInt8>> { CollectionOfOne(self) }
    // Members of its own, so the conformance's witnesses aren't torn between these protocols'
    // defaults and FoundationEssentials' for its own.
    public func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.first(Swift.Array(data), in: self, range.relative(to: self))
    }
    public func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Int>? where R.Bound == Int {
        _ByteCopies.last(Swift.Array(data), in: self, range.relative(to: self))
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int {
        _ByteCopies.copy(self, to: pointer, count: pointer.count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int {
        _ByteCopies.copy(self, to: pointer, count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<DestinationType>(to pointer: UnsafeMutableBufferPointer<DestinationType>, count: Int) -> Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: count, from: startIndex..<endIndex)
    }
    @discardableResult public func copyBytes<R: RangeExpression>(to pointer: UnsafeMutableRawBufferPointer, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: pointer, count: Int.max, from: range.relative(to: self))
    }
    @discardableResult public func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Int {
        _ByteCopies.copy(self, to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: range.relative(to: self))
    }
}
extension Array: MutableDataProtocol where Element == UInt8 {
    public mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Int {
        _ByteCopies.reset(&self, range.relative(to: self))
    }
}
extension ArraySlice: MutableDataProtocol where Element == UInt8 {
    public mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Int {
        _ByteCopies.reset(&self, range.relative(to: self))
    }
}
extension ContiguousArray: MutableDataProtocol where Element == UInt8 {
    public mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Int {
        _ByteCopies.reset(&self, range.relative(to: self))
    }
}

extension UnsafeRawBufferPointer: ContiguousBytes {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try body(self) }
}
extension UnsafeMutableRawBufferPointer: ContiguousBytes {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try body(UnsafeRawBufferPointer(self)) }
}
extension UnsafeBufferPointer: ContiguousBytes where Element == UInt8 {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try body(UnsafeRawBufferPointer(self)) }
}
extension UnsafeMutableBufferPointer: ContiguousBytes where Element == UInt8 {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try body(UnsafeRawBufferPointer(self)) }
}
extension EmptyCollection: ContiguousBytes where Element == UInt8 {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try body(UnsafeRawBufferPointer(start: nil, count: 0))
    }
}
extension CollectionOfOne: ContiguousBytes where Element == UInt8 {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        var byte = self[startIndex]
        return try Swift.withUnsafeBytes(of: &byte) { try body($0) }
    }
}

extension Slice: ContiguousBytes where Base == UnsafeRawBufferPointer {
    @_disfavoredOverload
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try body(UnsafeRawBufferPointer(rebasing: self))
    }
}
// A raw buffer is not a DataProtocol here: its SubSequence, Slice, would have to be one, and
// FoundationEssentials' own Slice.Regions (for its protocol), in view in this module, is a
// generic type no conformance here can match. Generic code reads a raw buffer through
// ContiguousBytes or as a collection of bytes.
#endif
