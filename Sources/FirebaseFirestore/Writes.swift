/// The REST service's `Write`s for each kind of change.
enum _Writes {
    /// Field paths to the leaves of `data` (nested maps are merged, not replaced) and its transforms.
    private static func split(_ data: [String: Any], prefix: [String] = [], firestore: Firestore,
                              into masks: inout [String], transforms: inout [[String: Any]]) {
        for (key, value) in data {
            let path = prefix + [key]
            if let transform = value as? FieldValue {
                if case .delete = transform.kind { masks.append(FieldPath(path).serverForm) } else {
                    transforms.append(self.transform(transform, at: FieldPath(path).serverForm, firestore))
                }
            } else if let nested = value as? [String: Any], !nested.isEmpty {
                split(nested, prefix: path, firestore: firestore, into: &masks, transforms: &transforms)
            } else {
                masks.append(FieldPath(path).serverForm)
            }
        }
    }

    /// The fields of `data` without its transforms, nested maps included.
    private static func plain(_ data: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (key, value) in data where !(value is FieldValue) {
            if let nested = value as? [String: Any] { out[key] = plain(nested) } else { out[key] = value }
        }
        return out
    }

    private static func transform(_ value: FieldValue, at path: String, _ firestore: Firestore) -> [String: Any] {
        switch value.kind {
        case .serverTimestamp: return ["fieldPath": path, "setToServerValue": "REQUEST_TIME"]
        case .increment(let amount): return ["fieldPath": path, "increment": _Values.encode(amount, firestore)]
        case .arrayUnion(let values): return ["fieldPath": path, "appendMissingElements": ["values": values.map { _Values.encode($0, firestore) }]]
        case .arrayRemove(let values): return ["fieldPath": path, "removeAllFromArray": ["values": values.map { _Values.encode($0, firestore) }]]
        case .delete: return ["fieldPath": path]
        }
    }

    static func set(_ data: [String: Any], merge: Bool, at reference: DocumentReference) -> [String: Any] {
        let firestore = reference.firestore
        var masks: [String] = [], transforms: [[String: Any]] = []
        split(data, firestore: firestore, into: &masks, transforms: &transforms)
        var write: [String: Any] = ["update": ["name": firestore.name(of: reference.location), "fields": _Values.fields(plain(data), firestore)]]
        if merge { write["updateMask"] = ["fieldPaths": masks] }
        if !transforms.isEmpty { write["updateTransforms"] = transforms }
        return write
    }

    static func set(_ data: [String: Any], mergeFields: [Any], at reference: DocumentReference) -> [String: Any] {
        var write = set(data, merge: true, at: reference)
        let named = mergeFields.map { FieldPath.from($0).serverForm }
        write["updateMask"] = ["fieldPaths": named]
        if let transforms = write["updateTransforms"] as? [[String: Any]] {
            write["updateTransforms"] = transforms.filter { named.contains($0["fieldPath"] as? String ?? "") }
        }
        return write
    }

    /// An update: each key is a field path; the document must exist.
    static func update(_ fields: [AnyHashable: Any], at reference: DocumentReference) -> [String: Any] {
        let firestore = reference.firestore
        var nested: [String: Any] = [:]
        var masks: [String] = [], transforms: [[String: Any]] = []
        for (key, value) in fields {
            let path = FieldPath.from(key.base)
            if let transform = value as? FieldValue {
                if case .delete = transform.kind { masks.append(path.serverForm) } else {
                    transforms.append(self.transform(transform, at: path.serverForm, firestore))
                }
                continue
            }
            masks.append(path.serverForm)
            insert(value, at: path.segments[...], into: &nested)
        }
        var write: [String: Any] = ["update": ["name": firestore.name(of: reference.location), "fields": _Values.fields(nested, firestore)],
                                    "updateMask": ["fieldPaths": masks], "currentDocument": ["exists": true]]
        if !transforms.isEmpty { write["updateTransforms"] = transforms }
        return write
    }

    private static func insert(_ value: Any, at path: ArraySlice<String>, into map: inout [String: Any]) {
        guard let first = path.first else { return }
        if path.count == 1 {
            map[first] = value
        } else {
            var inner = map[first] as? [String: Any] ?? [:]
            insert(value, at: path.dropFirst(), into: &inner)
            map[first] = inner
        }
    }

    static func delete(_ reference: DocumentReference) -> [String: Any] {
        ["delete": reference.firestore.name(of: reference.location)]
    }
}

/// Writes committed together.
public final class WriteBatch: NSObject, @unchecked Sendable {
    private let firestore: Firestore
    private let lock = NSLock()
    private var writes: [[String: Any]] = []

    init(firestore: Firestore) { self.firestore = firestore }

    private func add(_ write: [String: Any]) -> WriteBatch {
        lock.withLock { writes.append(write) }
        return self
    }

    @discardableResult
    public func setData(_ data: [String: Any], forDocument document: DocumentReference) -> WriteBatch {
        add(_Writes.set(data, merge: false, at: document))
    }

    @discardableResult
    public func setData(_ data: [String: Any], forDocument document: DocumentReference, merge: Bool) -> WriteBatch {
        add(_Writes.set(data, merge: merge, at: document))
    }

    @discardableResult
    public func setData<T: Encodable>(from value: T, forDocument document: DocumentReference, merge: Bool = false,
                                      encoder: Firestore.Encoder = Firestore.Encoder()) throws -> WriteBatch {
        add(_Writes.set(try encoder.encode(value), merge: merge, at: document))
    }

    @discardableResult
    public func updateData(_ fields: [AnyHashable: Any], forDocument document: DocumentReference) -> WriteBatch {
        add(_Writes.update(fields, at: document))
    }

    @discardableResult
    public func deleteDocument(_ document: DocumentReference) -> WriteBatch {
        add(_Writes.delete(document))
    }

    /// Sends the writes as one commit.
    public func commit() async throws {
        let pending = lock.withLock { writes }
        try await firestore.commit(pending)
    }

    public func commit(completion: (@Sendable (Error?) -> Void)? = nil) {
        let pending = _Carried(value: lock.withLock { writes })
        let firestore = self.firestore
        let queue = firestore.callbackQueue
        Task {
            do {
                try await firestore.commit(pending.value as? [[String: Any]] ?? [])
                queue.async { completion?(nil) }
            } catch {
                queue.async { completion?(error) }
            }
        }
    }
}
