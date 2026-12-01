// TXT records (RFC 6763 section 6): a run of items, each a length byte and then `key` or
// `key=value`, which a service registration carries and a resolve reply hands back. Building and
// reading them needs no daemon, so these work on a page as they do on Apple's platforms.
#if os(WASI)

/// A TXT record being built. Make one with `TXTRecordCreate` and free it with `TXTRecordDeallocate`.
public struct TXTRecordRef {
    var storage: _TXTRecordStorage?
    public init() {}
}

final class _TXTRecordStorage {
    var bytes: [UInt8] = []
    private var pinned: UnsafeMutableRawPointer?

    /// The bytes at a stable address, until the record next changes.
    var pointer: UnsafeRawPointer {
        if let pinned { return UnsafeRawPointer(pinned) }
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: max(1, bytes.count), alignment: 1)
        bytes.withUnsafeBytes { if let base = $0.baseAddress { buffer.copyMemory(from: base, byteCount: $0.count) } }
        pinned = buffer
        return UnsafeRawPointer(buffer)
    }

    func changed() {
        pinned?.deallocate()
        pinned = nil
    }

    deinit { pinned?.deallocate() }
}

/// One item of a record: where its key ends and where its value starts, if it has one.
private struct TXTItem {
    var key: ArraySlice<UInt8>
    var value: Range<Int>?
    var range: Range<Int>
}

private func items(_ bytes: UnsafeRawBufferPointer) -> [TXTItem] {
    var out: [TXTItem] = []
    var i = 0
    while i < bytes.count {
        let length = Int(bytes[i])
        let start = i + 1, end = min(start + length, bytes.count)
        let body = Array(bytes[start..<end])
        if let equals = body.firstIndex(of: UInt8(ascii: "=")) {
            out.append(TXTItem(key: body[..<equals], value: (start + equals + 1)..<end, range: i..<end))
        } else {
            out.append(TXTItem(key: body[...], value: nil, range: i..<end))
        }
        i = end
    }
    return out
}

private func lowercased(_ bytes: some Sequence<UInt8>) -> [UInt8] {
    bytes.map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }
}

private func keyBytes(_ key: UnsafePointer<CChar>) -> [UInt8] {
    var out: [UInt8] = []
    var p = UnsafeRawPointer(key).assumingMemoryBound(to: UInt8.self)
    while p.pointee != 0 { out.append(p.pointee); p += 1 }
    return out
}

private func find(_ key: [UInt8], in bytes: UnsafeRawBufferPointer) -> TXTItem? {
    let wanted = lowercased(key)
    return items(bytes).first { lowercased($0.key) == wanted }
}

private func buffer(_ length: UInt16, _ record: UnsafeRawPointer?) -> UnsafeRawBufferPointer {
    UnsafeRawBufferPointer(start: record, count: record == nil ? 0 : Int(length))
}

/// Starts an empty record. The buffer is not needed: the record keeps its own.
public func TXTRecordCreate(_ txtRecord: UnsafeMutablePointer<TXTRecordRef>!, _ bufferLen: UInt16,
                            _ buffer: UnsafeMutableRawPointer!) {
    txtRecord.pointee.storage = _TXTRecordStorage()
}

/// Frees a record's storage.
public func TXTRecordDeallocate(_ txtRecord: UnsafeMutablePointer<TXTRecordRef>!) {
    txtRecord.pointee.storage = nil
}

/// Sets `key` to `valueSize` bytes of `value`, or to no value when `value` is nil, replacing any
/// item with the same key (keys match without regard to case).
public func TXTRecordSetValue(_ txtRecord: UnsafeMutablePointer<TXTRecordRef>!, _ key: UnsafePointer<CChar>!,
                              _ valueSize: UInt8, _ value: UnsafeRawPointer!) -> DNSServiceErrorType {
    guard let txtRecord, let key else { return DNSServiceErrorType(kDNSServiceErr_BadParam) }
    let name = keyBytes(key)
    guard !name.isEmpty, name.allSatisfy({ $0 >= 0x20 && $0 < 0x7F && $0 != UInt8(ascii: "=") }) else {
        return DNSServiceErrorType(kDNSServiceErr_Invalid)
    }
    var item = name
    if let value {
        item.append(UInt8(ascii: "="))
        item.append(contentsOf: UnsafeRawBufferPointer(start: value, count: Int(valueSize)))
    }
    guard item.count <= 255 else { return DNSServiceErrorType(kDNSServiceErr_Invalid) }
    let storage = txtRecord.pointee.storage ?? _TXTRecordStorage()
    txtRecord.pointee.storage = storage
    var bytes = storage.bytes
    if let existing = bytes.withUnsafeBytes({ find(name, in: $0) }) { bytes.removeSubrange(existing.range) }
    guard bytes.count + 1 + item.count <= Int(UInt16.max) else { return DNSServiceErrorType(kDNSServiceErr_NoMemory) }
    bytes.append(UInt8(item.count))
    bytes.append(contentsOf: item)
    storage.bytes = bytes
    storage.changed()
    return DNSServiceErrorType(kDNSServiceErr_NoError)
}

/// Removes the item with `key`.
public func TXTRecordRemoveValue(_ txtRecord: UnsafeMutablePointer<TXTRecordRef>!,
                                 _ key: UnsafePointer<CChar>!) -> DNSServiceErrorType {
    guard let txtRecord, let key, let storage = txtRecord.pointee.storage else {
        return DNSServiceErrorType(kDNSServiceErr_NoSuchKey)
    }
    guard let existing = storage.bytes.withUnsafeBytes({ find(keyBytes(key), in: $0) }) else {
        return DNSServiceErrorType(kDNSServiceErr_NoSuchKey)
    }
    storage.bytes.removeSubrange(existing.range)
    storage.changed()
    return DNSServiceErrorType(kDNSServiceErr_NoError)
}

/// The record's length in bytes.
public func TXTRecordGetLength(_ txtRecord: UnsafePointer<TXTRecordRef>!) -> UInt16 {
    UInt16(txtRecord?.pointee.storage?.bytes.count ?? 0)
}

/// The record's bytes, valid until it next changes.
public func TXTRecordGetBytesPtr(_ txtRecord: UnsafePointer<TXTRecordRef>!) -> UnsafeRawPointer! {
    txtRecord?.pointee.storage?.pointer ?? UnsafeRawPointer(emptyRecord)
}

/// The bytes of a record that was never created: none, at an address that stays valid.
nonisolated(unsafe) private let emptyRecord = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

/// Whether the record holds `key`: 1 if it does, 0 if not.
public func TXTRecordContainsKey(_ txtLen: UInt16, _ txtRecord: UnsafeRawPointer!, _ key: UnsafePointer<CChar>!) -> Int32 {
    guard let key else { return 0 }
    return find(keyBytes(key), in: buffer(txtLen, txtRecord)) == nil ? 0 : 1
}

/// The value of `key` and its length, or nil when the record lacks the key or holds it with no value.
public func TXTRecordGetValuePtr(_ txtLen: UInt16, _ txtRecord: UnsafeRawPointer!, _ key: UnsafePointer<CChar>!,
                                 _ valueLen: UnsafeMutablePointer<UInt8>!) -> UnsafeRawPointer! {
    guard let key, let record = txtRecord, let item = find(keyBytes(key), in: buffer(txtLen, record)),
          let value = item.value else { return nil }
    valueLen?.pointee = UInt8(value.count)
    return record + value.lowerBound
}

/// How many items the record holds.
public func TXTRecordGetCount(_ txtLen: UInt16, _ txtRecord: UnsafeRawPointer!) -> UInt16 {
    UInt16(items(buffer(txtLen, txtRecord)).count)
}

/// The key (copied into `key`, with a terminating zero) and value of the item at `itemIndex`.
public func TXTRecordGetItemAtIndex(_ txtLen: UInt16, _ txtRecord: UnsafeRawPointer!, _ itemIndex: UInt16,
                                    _ keyBufLen: UInt16, _ key: UnsafeMutablePointer<CChar>!,
                                    _ valueLen: UnsafeMutablePointer<UInt8>!,
                                    _ value: UnsafeMutablePointer<UnsafeRawPointer?>!) -> DNSServiceErrorType {
    let all = items(buffer(txtLen, txtRecord))
    guard Int(itemIndex) < all.count, let key, let record = txtRecord else {
        return DNSServiceErrorType(kDNSServiceErr_Invalid)
    }
    let item = all[Int(itemIndex)]
    guard item.key.count < Int(keyBufLen) else { return DNSServiceErrorType(kDNSServiceErr_NoMemory) }
    for (offset, byte) in item.key.enumerated() { key[offset] = CChar(bitPattern: byte) }
    key[item.key.count] = 0
    if let range = item.value {
        valueLen?.pointee = UInt8(range.count)
        value?.pointee = record + range.lowerBound
    } else {
        valueLen?.pointee = 0
        value?.pointee = nil
    }
    return DNSServiceErrorType(kDNSServiceErr_NoError)
}
#endif
