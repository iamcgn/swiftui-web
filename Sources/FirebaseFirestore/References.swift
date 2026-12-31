/// A document in the database.
public final class DocumentReference: NSObject, @unchecked Sendable {
    public let firestore: Firestore
    let location: _Path

    init(firestore: Firestore, path: _Path) {
        self.firestore = firestore
        self.location = path
    }

    public var documentID: String { location.last }
    public var path: String { location.string }
    public var parent: CollectionReference { CollectionReference(firestore: firestore, path: location.parent) }

    public func collection(_ collectionPath: String) -> CollectionReference {
        CollectionReference(firestore: firestore, path: location.appending(collectionPath))
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? DocumentReference else { return false }
        return other.firestore === firestore && other.location == location
    }

    public override var hash: Int { location.hashValue }

    // MARK: Reading

    /// The document as the service has it now.
    public func getDocument() async throws -> DocumentSnapshot {
        do {
            let reply = try await firestore.send("GET", firestore.url(firestore.name(of: location)))
            return DocumentSnapshot(reference: self, document: reply)
        } catch let error as FirestoreErrorCode where error.code == .notFound {
            return DocumentSnapshot(reference: self, document: nil)
        }
    }

    public func getDocument(source: FirestoreSource) async throws -> DocumentSnapshot { try await getDocument() }

    public func getDocument(completion: @escaping @Sendable (DocumentSnapshot?, Error?) -> Void) {
        let queue = firestore.callbackQueue
        Task {
            do {
                let snapshot = try await getDocument()
                queue.async { completion(snapshot, nil) }
            } catch {
                queue.async { completion(nil, error) }
            }
        }
    }

    public func getDocument(source: FirestoreSource, completion: @escaping @Sendable (DocumentSnapshot?, Error?) -> Void) {
        getDocument(completion: completion)
    }

    /// Reads the document as `T`.
    public func getDocument<T: Decodable>(as type: T.Type, with serverTimestampBehavior: ServerTimestampBehavior = .none,
                                          decoder: Firestore.Decoder = .init()) async throws -> T {
        try await getDocument().data(as: type, with: serverTimestampBehavior, decoder: decoder)
    }

    /// Calls `listener` with the document now and after every change written through this page.
    @discardableResult
    public func addSnapshotListener(_ listener: @escaping @Sendable (DocumentSnapshot?, Error?) -> Void) -> ListenerRegistration {
        let watcher = _DocumentListener(reference: self, listener: listener)
        firestore.add(watcher)
        return _Registration(firestore: firestore, listener: watcher)
    }

    @discardableResult
    public func addSnapshotListener(includeMetadataChanges: Bool,
                                    listener: @escaping @Sendable (DocumentSnapshot?, Error?) -> Void) -> ListenerRegistration {
        addSnapshotListener(listener)
    }

    // MARK: Writing

    /// Writes `documentData` over the document, or into it when `merge` is true.
    public func setData(_ documentData: [String: Any], merge: Bool = false) async throws {
        try await firestore.commit([_Writes.set(documentData, merge: merge, at: self)])
    }

    /// Writes into the document the fields `mergeFields` names.
    public func setData(_ documentData: [String: Any], mergeFields: [Any]) async throws {
        try await firestore.commit([_Writes.set(documentData, mergeFields: mergeFields, at: self)])
    }

    /// Changes the fields `fields` names (dotted paths reach into maps). The document must exist.
    public func updateData(_ fields: [AnyHashable: Any]) async throws {
        try await firestore.commit([_Writes.update(fields, at: self)])
    }

    /// Deletes the document.
    public func delete() async throws {
        try await firestore.commit([_Writes.delete(self)])
    }

    public func setData(_ documentData: [String: Any], merge: Bool = false, completion: (@Sendable (Error?) -> Void)? = nil) {
        run(_Carried(value: _Writes.set(documentData, merge: merge, at: self)), completion)
    }

    public func setData(_ documentData: [String: Any], mergeFields: [Any], completion: (@Sendable (Error?) -> Void)? = nil) {
        run(_Carried(value: _Writes.set(documentData, mergeFields: mergeFields, at: self)), completion)
    }

    public func updateData(_ fields: [AnyHashable: Any], completion: (@Sendable (Error?) -> Void)? = nil) {
        run(_Carried(value: _Writes.update(fields, at: self)), completion)
    }

    public func delete(completion: (@Sendable (Error?) -> Void)? = nil) {
        run(_Carried(value: _Writes.delete(self)), completion)
    }

    /// Encodes `value` and writes it over the document, or into it when `merge` is true.
    public func setData<T: Encodable>(from value: T, merge: Bool = false, encoder: Firestore.Encoder = Firestore.Encoder(),
                                      completion: (@Sendable (Error?) -> Void)? = nil) throws {
        setData(try encoder.encode(value), merge: merge, completion: completion)
    }

    public func setData<T: Encodable>(from value: T, merge: Bool = false, encoder: Firestore.Encoder = Firestore.Encoder()) async throws {
        try await setData(try encoder.encode(value), merge: merge)
    }

    private func run(_ write: _Carried, _ completion: (@Sendable (Error?) -> Void)?) {
        let firestore = self.firestore
        let queue = firestore.callbackQueue
        Task {
            do {
                try await firestore.commit([write.value as? [String: Any] ?? [:]])
                queue.async { completion?(nil) }
            } catch {
                queue.async { completion?(error) }
            }
        }
    }
}

/// Where a read may come from. A page has no cache, so every read goes to the service.
public enum FirestoreSource: Int, Sendable {
    case `default`
    case server
    case cache
}

/// A collection of documents.
public final class CollectionReference: Query, @unchecked Sendable {
    init(firestore: Firestore, path: _Path) {
        super.init(firestore: firestore, parent: path.parent, collectionID: path.last, allDescendants: false)
    }

    var location: _Path { parentPath.appending(collectionName) }

    public var collectionID: String { location.last }
    public var path: String { location.string }

    /// The document the collection is in, or nil at the root.
    public var parent: DocumentReference? {
        parentPath.isEmpty ? nil : DocumentReference(firestore: firestore, path: parentPath)
    }

    /// A new document with an ID made here, as Firestore's SDKs make them.
    public func document() -> DocumentReference {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        let id = String((0..<20).map { _ in letters[Int.random(in: 0..<letters.count)] })
        return document(id)
    }

    public func document(_ documentPath: String) -> DocumentReference {
        DocumentReference(firestore: firestore, path: location.appending(documentPath))
    }

    /// Adds a document with `data` under a new ID.
    @discardableResult
    public func addDocument(data: [String: Any], completion: (@Sendable (Error?) -> Void)? = nil) -> DocumentReference {
        let reference = document()
        reference.setData(data, completion: completion)
        return reference
    }

    public func addDocument(data: [String: Any]) async throws -> DocumentReference {
        let reference = document()
        try await reference.setData(data)
        return reference
    }

    /// Encodes `value` into a document under a new ID.
    @discardableResult
    public func addDocument<T: Encodable>(from value: T, encoder: Firestore.Encoder = Firestore.Encoder(),
                                          completion: (@Sendable (Error?) -> Void)? = nil) throws -> DocumentReference {
        addDocument(data: try encoder.encode(value), completion: completion)
    }

    public func addDocument<T: Encodable>(from value: T, encoder: Firestore.Encoder = Firestore.Encoder()) async throws -> DocumentReference {
        try await addDocument(data: try encoder.encode(value))
    }
}
