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

/// A collection of bytes made of one or more contiguous regions.
public protocol DataProtocol: RandomAccessCollection where Element == UInt8, SubSequence: DataProtocol {
    /// The regions of contiguous bytes that make up the collection, in order.
    associatedtype Regions: BidirectionalCollection
        where Regions.Element: DataProtocol & ContiguousBytes, Regions.Element.SubSequence: ContiguousBytes
    var regions: Regions { get }
}

/// A byte collection that can be changed in place and resized.
public protocol MutableDataProtocol: DataProtocol, MutableCollection, RangeReplaceableCollection {}

extension DataProtocol {
    /// The first range of `data` in the collection, if it appears.
    @_disfavoredOverload
    public func firstRange<D: DataProtocol>(of data: D) -> Range<Index>? {
        firstRange(of: data, in: startIndex..<endIndex)
    }

    /// The first range of `data` within `range`, if it appears there.
    @_disfavoredOverload
    public func firstRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index {
        let bounds = range.relative(to: self)
        let needle = Array(data)
        guard !needle.isEmpty else { return nil }
        var start = bounds.lowerBound
        while distance(from: start, to: bounds.upperBound) >= needle.count {
            let end = index(start, offsetBy: needle.count)
            if self[start..<end].elementsEqual(needle) { return start..<end }
            formIndex(after: &start)
        }
        return nil
    }

    /// The last range of `data` in the collection, if it appears.
    @_disfavoredOverload
    public func lastRange<D: DataProtocol>(of data: D) -> Range<Index>? {
        lastRange(of: data, in: startIndex..<endIndex)
    }

    /// The last range of `data` within `range`, if it appears there.
    @_disfavoredOverload
    public func lastRange<D: DataProtocol, R: RangeExpression>(of data: D, in range: R) -> Range<Index>? where R.Bound == Index {
        let bounds = range.relative(to: self)
        let needle = Array(data)
        guard !needle.isEmpty, distance(from: bounds.lowerBound, to: bounds.upperBound) >= needle.count else { return nil }
        var start = index(bounds.upperBound, offsetBy: -needle.count)
        while true {
            let end = index(start, offsetBy: needle.count)
            if self[start..<end].elementsEqual(needle) { return start..<end }
            guard start > bounds.lowerBound else { return nil }
            formIndex(before: &start)
        }
    }

    /// Copies as many bytes as fit into `pointer`, returning how many were copied.
    @discardableResult
    @_disfavoredOverload
    public func copyBytes(to pointer: UnsafeMutableRawBufferPointer) -> Int {
        copyBytes(to: pointer, count: pointer.count)
    }

    /// Copies up to `count` bytes into `pointer`, returning how many were copied.
    @discardableResult
    @_disfavoredOverload
    public func copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int) -> Int {
        var copied = 0
        for byte in prefix(Swift.min(count, pointer.count)) {
            pointer[copied] = byte
            copied += 1
        }
        return copied
    }
}

extension MutableDataProtocol {
    /// Sets the bytes in `range` to zero.
    @_disfavoredOverload
    public mutating func resetBytes<R: RangeExpression>(in range: R) where R.Bound == Index {
        let bounds = range.relative(to: self)
        var position = bounds.lowerBound
        while position < bounds.upperBound {
            self[position] = 0
            formIndex(after: &position)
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
}
extension ArraySlice: DataProtocol where Element == UInt8 {
    @_disfavoredOverload
    public var regions: CollectionOfOne<ArraySlice<UInt8>> { CollectionOfOne(self) }
}
extension ContiguousArray: DataProtocol where Element == UInt8 {
    @_disfavoredOverload
    public var regions: CollectionOfOne<ContiguousArray<UInt8>> { CollectionOfOne(self) }
}
extension Array: MutableDataProtocol where Element == UInt8 {}
extension ArraySlice: MutableDataProtocol where Element == UInt8 {}
extension ContiguousArray: MutableDataProtocol where Element == UInt8 {}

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
// FoundationEssentials' own Slice.Regions (for its protocol), in view in this module, collides
// with any Regions a conformance names. Generic code reads a raw buffer through ContiguousBytes
// or as a collection of bytes.
#endif
