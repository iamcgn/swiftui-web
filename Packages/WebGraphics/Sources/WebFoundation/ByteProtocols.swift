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
        _copyBytes(to: pointer, count: count, from: startIndex..<endIndex)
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
        _copyBytes(to: pointer, count: Int.max, from: range.relative(to: self))
    }

    /// Copies the bytes in `range` that fit into the typed buffer, returning how many were copied.
    @_disfavoredOverload
    @discardableResult
    public func copyBytes<DestinationType, R: RangeExpression>(to pointer: UnsafeMutableBufferPointer<DestinationType>, from range: R) -> Int where R.Bound == Index {
        _copyBytes(to: UnsafeMutableRawBufferPointer(pointer), count: Int.max, from: range.relative(to: self))
    }

    /// The copies' one implementation: the bytes of `range`, no more than `count` of them and
    /// no more than the buffer holds (a typed buffer counts in bytes). The copies without a
    /// range go through `copyBytes(to:count:)`, so a conformer's own version of it serves them.
    private func _copyBytes(to pointer: UnsafeMutableRawBufferPointer, count: Int, from range: Range<Index>) -> Int {
        var copied = 0
        let limit = Swift.min(count, pointer.count)
        var position = range.lowerBound
        while copied < limit, position < range.upperBound {
            pointer[copied] = self[position]
            copied += 1
            formIndex(after: &position)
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
extension UnsafeRawBufferPointer: DataProtocol {
    @_disfavoredOverload
    public var regions: CollectionOfOne<UnsafeRawBufferPointer> { CollectionOfOne(self) }
}
// A raw buffer's slice: its regions are an array of the one slice, the same type as
// FoundationEssentials' own Slice.Regions, which is in view in this module and is what the
// associated type resolves to.
extension Slice: DataProtocol where Base == UnsafeRawBufferPointer {
    @_disfavoredOverload
    public var regions: [Slice<UnsafeRawBufferPointer>] { [self] }
}
#endif
