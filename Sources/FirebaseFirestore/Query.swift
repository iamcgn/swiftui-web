/// A query over a collection, or every collection with one name.
public class Query: NSObject, @unchecked Sendable {
    public let firestore: Firestore
    let parentPath: _Path
    let collectionName: String
    let allDescendants: Bool
    var filters: [[String: Any]] = []
    var orders: [[String: Any]] = []
    var limitCount: Int?
    var limitToLast = false
    var startCursor: [String: Any]?
    var endCursor: [String: Any]?

    init(firestore: Firestore, parent: _Path, collectionID: String, allDescendants: Bool) {
        self.firestore = firestore
        self.parentPath = parent
        self.collectionName = collectionID
        self.allDescendants = allDescendants
    }

    private func with(_ change: (Query) -> Void) -> Query {
        let query = Query(firestore: firestore, parent: parentPath, collectionID: collectionName, allDescendants: allDescendants)
        query.filters = filters
        query.orders = orders
        query.limitCount = limitCount
        query.limitToLast = limitToLast
        query.startCursor = startCursor
        query.endCursor = endCursor
        change(query)
        return query
    }

    private func field(_ field: Any, _ op: String, _ value: Any?) -> Query {
        let path = FieldPath.from(field).serverForm
        if op == "EQUAL" || op == "NOT_EQUAL", value == nil || value is NSNull {
            return with { $0.filters.append(["unaryFilter": ["op": op == "EQUAL" ? "IS_NULL" : "IS_NOT_NULL", "field": ["fieldPath": path]]]) }
        }
        var encoded = _Values.encode(value, firestore)
        if path == "__name__" {
            encoded = ["referenceValue": reference(value).map { firestore.name(of: $0) } ?? ""]
        }
        return with { $0.filters.append(["fieldFilter": ["field": ["fieldPath": path], "op": op, "value": encoded]]) }
    }

    /// A document ID or reference, as a document name filter takes it.
    private func reference(_ value: Any?) -> _Path? {
        if let reference = value as? DocumentReference { return reference.location }
        if let id = value as? String { return id.contains("/") ? _Path(id) : parentPath.appending(collectionName).appending(id) }
        return nil
    }

    public func whereField(_ field: String, isEqualTo value: Any) -> Query { self.field(field, "EQUAL", value) }
    public func whereField(_ field: String, isNotEqualTo value: Any) -> Query { self.field(field, "NOT_EQUAL", value) }
    public func whereField(_ field: String, isLessThan value: Any) -> Query { self.field(field, "LESS_THAN", value) }
    public func whereField(_ field: String, isLessThanOrEqualTo value: Any) -> Query { self.field(field, "LESS_THAN_OR_EQUAL", value) }
    public func whereField(_ field: String, isGreaterThan value: Any) -> Query { self.field(field, "GREATER_THAN", value) }
    public func whereField(_ field: String, isGreaterThanOrEqualTo value: Any) -> Query { self.field(field, "GREATER_THAN_OR_EQUAL", value) }
    public func whereField(_ field: String, arrayContains value: Any) -> Query { self.field(field, "ARRAY_CONTAINS", value) }
    public func whereField(_ field: String, arrayContainsAny values: [Any]) -> Query { self.field(field, "ARRAY_CONTAINS_ANY", values) }
    public func whereField(_ field: String, in values: [Any]) -> Query { self.field(field, "IN", values) }
    public func whereField(_ field: String, notIn values: [Any]) -> Query { self.field(field, "NOT_IN", values) }

    public func whereField(_ path: FieldPath, isEqualTo value: Any) -> Query { field(path, "EQUAL", value) }
    public func whereField(_ path: FieldPath, isNotEqualTo value: Any) -> Query { field(path, "NOT_EQUAL", value) }
    public func whereField(_ path: FieldPath, isLessThan value: Any) -> Query { field(path, "LESS_THAN", value) }
    public func whereField(_ path: FieldPath, isLessThanOrEqualTo value: Any) -> Query { field(path, "LESS_THAN_OR_EQUAL", value) }
    public func whereField(_ path: FieldPath, isGreaterThan value: Any) -> Query { field(path, "GREATER_THAN", value) }
    public func whereField(_ path: FieldPath, isGreaterThanOrEqualTo value: Any) -> Query { field(path, "GREATER_THAN_OR_EQUAL", value) }
    public func whereField(_ path: FieldPath, arrayContains value: Any) -> Query { field(path, "ARRAY_CONTAINS", value) }
    public func whereField(_ path: FieldPath, arrayContainsAny values: [Any]) -> Query { field(path, "ARRAY_CONTAINS_ANY", values) }
    public func whereField(_ path: FieldPath, in values: [Any]) -> Query { field(path, "IN", values) }
    public func whereField(_ path: FieldPath, notIn values: [Any]) -> Query { field(path, "NOT_IN", values) }

    public func order(by field: String, descending: Bool = false) -> Query { order(by: FieldPath.from(field), descending: descending) }
    public func order(by path: FieldPath, descending: Bool = false) -> Query {
        with { $0.orders.append(["field": ["fieldPath": path.serverForm], "direction": descending ? "DESCENDING" : "ASCENDING"]) }
    }

    public func limit(to limit: Int) -> Query { with { $0.limitCount = limit; $0.limitToLast = false } }
    public func limit(toLast limit: Int) -> Query { with { $0.limitCount = limit; $0.limitToLast = true } }

    public func start(at fieldValues: [Any]) -> Query { with { $0.startCursor = $0.cursor(fieldValues, before: true) } }
    public func start(after fieldValues: [Any]) -> Query { with { $0.startCursor = $0.cursor(fieldValues, before: false) } }
    public func end(at fieldValues: [Any]) -> Query { with { $0.endCursor = $0.cursor(fieldValues, before: false) } }
    public func end(before fieldValues: [Any]) -> Query { with { $0.endCursor = $0.cursor(fieldValues, before: true) } }
    public func start(atDocument document: DocumentSnapshot) -> Query { with { $0.startCursor = $0.cursor(document, before: true) } }
    public func start(afterDocument document: DocumentSnapshot) -> Query { with { $0.startCursor = $0.cursor(document, before: false) } }
    public func end(atDocument document: DocumentSnapshot) -> Query { with { $0.endCursor = $0.cursor(document, before: false) } }
    public func end(beforeDocument document: DocumentSnapshot) -> Query { with { $0.endCursor = $0.cursor(document, before: true) } }

    private func cursor(_ values: [Any], before: Bool) -> [String: Any] {
        ["values": values.map { _Values.encode($0, firestore) }, "before": before]
    }

    /// A cursor at a document: its values for each ordering, then its name.
    private func cursor(_ document: DocumentSnapshot, before: Bool) -> [String: Any] {
        var values: [[String: Any]] = orders.compactMap { order in
            guard let path = (order["field"] as? [String: Any])?["fieldPath"] as? String, path != "__name__" else { return nil }
            return _Values.encode(document.get(path), firestore)
        }
        values.append(["referenceValue": firestore.name(of: document.reference.location)])
        return ["values": values, "before": before]
    }

    /// The query as the REST service's `StructuredQuery`.
    var structured: [String: Any] {
        var query: [String: Any] = ["from": [["collectionId": collectionName, "allDescendants": allDescendants]]]
        if filters.count == 1 {
            query["where"] = filters[0]
        } else if !filters.isEmpty {
            query["where"] = ["compositeFilter": ["op": "AND", "filters": filters]]
        }
        var ordering = orders
        var start = startCursor, end = endCursor
        if limitToLast {
            ordering = orders.map { order in
                var flipped = order
                flipped["direction"] = (order["direction"] as? String) == "DESCENDING" ? "ASCENDING" : "DESCENDING"
                return flipped
            }
            start = endCursor.map { flip($0) }
            end = startCursor.map { flip($0) }
        }
        if !ordering.isEmpty { query["orderBy"] = ordering }
        if let limitCount { query["limit"] = limitCount }
        if let start { query["startAt"] = start }
        if let end { query["endAt"] = end }
        return query
    }

    private func flip(_ cursor: [String: Any]) -> [String: Any] {
        var flipped = cursor
        flipped["before"] = !((cursor["before"] as? Bool) ?? false)
        return flipped
    }

    // MARK: Reading

    /// The documents that match, as the service has them now.
    public func getDocuments() async throws -> QuerySnapshot {
        let parent = firestore.name(of: parentPath)
        let reply = try await firestore.send("POST", firestore.url("\(parent):runQuery"), body: ["structuredQuery": structured])
        var documents = (reply["items"] as? [[String: Any]] ?? []).compactMap { $0["document"] as? [String: Any] }
        if limitToLast { documents.reverse() }
        return QuerySnapshot(query: self, documents: documents.map {
            QueryDocumentSnapshot(reference: reference(named: $0["name"] as? String ?? ""), document: $0)
        }, previous: nil)
    }

    public func getDocuments(source: FirestoreSource) async throws -> QuerySnapshot { try await getDocuments() }

    public func getDocuments(completion: @escaping @Sendable (QuerySnapshot?, Error?) -> Void) {
        let queue = firestore.callbackQueue
        Task {
            do {
                let snapshot = try await getDocuments()
                queue.async { completion(snapshot, nil) }
            } catch {
                queue.async { completion(nil, error) }
            }
        }
    }

    public func getDocuments(source: FirestoreSource, completion: @escaping @Sendable (QuerySnapshot?, Error?) -> Void) {
        getDocuments(completion: completion)
    }

    /// Calls `listener` with the results now and after every change written through this page.
    @discardableResult
    public func addSnapshotListener(_ listener: @escaping @Sendable (QuerySnapshot?, Error?) -> Void) -> ListenerRegistration {
        let watcher = _QueryListener(query: self, listener: listener)
        firestore.add(watcher)
        return _Registration(firestore: firestore, listener: watcher)
    }

    @discardableResult
    public func addSnapshotListener(includeMetadataChanges: Bool,
                                    listener: @escaping @Sendable (QuerySnapshot?, Error?) -> Void) -> ListenerRegistration {
        addSnapshotListener(listener)
    }

    func reference(named name: String) -> DocumentReference {
        let prefix = firestore.root + "/"
        return DocumentReference(firestore: firestore, path: _Path(name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name))
    }

    /// Whether a write to `path` can change the query's results.
    func covers(_ path: _Path) -> Bool {
        guard path.segments.count >= 2, path.parent.last == collectionName else { return false }
        return allDescendants || path.parent.parent == parentPath
    }
}

final class _QueryListener: _Listener, @unchecked Sendable {
    private let query: Query
    private let listener: @Sendable (QuerySnapshot?, Error?) -> Void
    private let lock = NSLock()
    private var last: QuerySnapshot?

    init(query: Query, listener: @escaping @Sendable (QuerySnapshot?, Error?) -> Void) {
        self.query = query
        self.listener = listener
    }

    override func watches(_ path: _Path) -> Bool { query.covers(path) }

    override func refresh() {
        let queue = query.firestore.callbackQueue
        Task {
            do {
                let fetched = try await query.getDocuments()
                let snapshot = lock.withLock { () -> QuerySnapshot in
                    let diffed = QuerySnapshot(query: query, documents: fetched.documents, previous: last)
                    last = diffed
                    return diffed
                }
                queue.async { self.listener(snapshot, nil) }
            } catch {
                queue.async { self.listener(nil, error) }
            }
        }
    }
}

final class _DocumentListener: _Listener, @unchecked Sendable {
    private let reference: DocumentReference
    private let listener: @Sendable (DocumentSnapshot?, Error?) -> Void

    init(reference: DocumentReference, listener: @escaping @Sendable (DocumentSnapshot?, Error?) -> Void) {
        self.reference = reference
        self.listener = listener
    }

    override func watches(_ path: _Path) -> Bool { path == reference.location }

    override func refresh() {
        let queue = reference.firestore.callbackQueue
        Task {
            do {
                let snapshot = try await reference.getDocument()
                queue.async { self.listener(snapshot, nil) }
            } catch {
                queue.async { self.listener(nil, error) }
            }
        }
    }
}
