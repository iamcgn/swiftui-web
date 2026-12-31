/// Where a snapshot came from. A page has no cache, so always from the service, with no writes pending.
public final class SnapshotMetadata: NSObject, @unchecked Sendable {
    public var hasPendingWrites: Bool { false }
    public var isFromCache: Bool { false }
}

/// A document as it was read.
public class DocumentSnapshot: NSObject, @unchecked Sendable {
    public let reference: DocumentReference
    let fields: [String: Any]?
    let updateTime: String?

    init(reference: DocumentReference, document: [String: Any]?) {
        self.reference = reference
        self.fields = document.map { _Values.data($0["fields"] as? [String: Any] ?? [:], reference.firestore) }
        self.updateTime = document?["updateTime"] as? String
    }

    public var documentID: String { reference.documentID }
    public var exists: Bool { fields != nil }
    public var metadata: SnapshotMetadata { SnapshotMetadata() }

    /// The document's fields, or nil when it doesn't exist.
    public func data() -> [String: Any]? { fields }
    public func data(with serverTimestampBehavior: ServerTimestampBehavior) -> [String: Any]? { fields }

    /// The value at `field`, a name, a dotted path or a `FieldPath`.
    public func get(_ field: Any) -> Any? {
        var current: Any? = fields
        for segment in FieldPath.from(field).segments {
            current = (current as? [String: Any])?[segment]
        }
        return current
    }

    public func get(_ field: Any, serverTimestampBehavior: ServerTimestampBehavior) -> Any? { get(field) }

    public subscript(key: Any) -> Any? { self.get(key) }

    /// The document decoded as `T`.
    public func data<T: Decodable>(as type: T.Type, with serverTimestampBehavior: ServerTimestampBehavior = .none,
                                   decoder: Firestore.Decoder = .init()) throws -> T {
        guard let fields else {
            throw DecodingError.valueNotFound(type, DecodingError.Context(codingPath: [], debugDescription: "The document \(reference.path) doesn't exist."))
        }
        return try decoder.decode(type, from: fields, in: reference)
    }
}

/// A document a query returned, which always exists.
public final class QueryDocumentSnapshot: DocumentSnapshot, @unchecked Sendable {
    public override func data() -> [String: Any] { fields ?? [:] }
    public override func data(with serverTimestampBehavior: ServerTimestampBehavior) -> [String: Any] { fields ?? [:] }
}

/// How a document changed between two snapshots of a query.
public enum DocumentChangeType: Int, Sendable {
    case added
    case modified
    case removed
}

/// One document's change between two snapshots of a query.
public final class DocumentChange: NSObject, @unchecked Sendable {
    public let type: DocumentChangeType
    public let document: QueryDocumentSnapshot
    public let oldIndex: UInt
    public let newIndex: UInt

    init(type: DocumentChangeType, document: QueryDocumentSnapshot, oldIndex: UInt, newIndex: UInt) {
        self.type = type
        self.document = document
        self.oldIndex = oldIndex
        self.newIndex = newIndex
    }
}

/// A query's results as they were read.
public final class QuerySnapshot: NSObject, @unchecked Sendable {
    public let query: Query
    public let documents: [QueryDocumentSnapshot]
    public let documentChanges: [DocumentChange]
    public var metadata: SnapshotMetadata { SnapshotMetadata() }
    public var count: Int { documents.count }
    public var isEmpty: Bool { documents.isEmpty }

    init(query: Query, documents: [QueryDocumentSnapshot], previous: QuerySnapshot?) {
        self.query = query
        self.documents = documents
        let old = previous?.documents ?? []
        var changes: [DocumentChange] = []
        let oldIndex = Dictionary(old.enumerated().map { ($0.element.reference.path, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let newPaths = Set(documents.map(\.reference.path))
        for (index, document) in old.enumerated() where !newPaths.contains(document.reference.path) {
            changes.append(DocumentChange(type: .removed, document: document, oldIndex: UInt(index), newIndex: UInt.max))
        }
        for (index, document) in documents.enumerated() {
            if let before = oldIndex[document.reference.path] {
                if old[before].updateTime != document.updateTime || before != index {
                    changes.append(DocumentChange(type: .modified, document: document, oldIndex: UInt(before), newIndex: UInt(index)))
                }
            } else {
                changes.append(DocumentChange(type: .added, document: document, oldIndex: UInt.max, newIndex: UInt(index)))
            }
        }
        self.documentChanges = changes
    }

    public func documentChanges(includeMetadataChanges: Bool) -> [DocumentChange] { documentChanges }
}
