// Aggregation queries: `query.count.getAggregation(source: .server)`, which Firestore answers
// with the count alone (`runAggregationQuery`), without sending the documents.

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum AggregateSource: Sendable { case server }

/// A query's count, to be read from the server.
public final class AggregateQuery: NSObject, @unchecked Sendable {
    public let query: Query

    init(query: Query) { self.query = query }

    public func getAggregation(source: AggregateSource) async throws -> AggregateQuerySnapshot {
        let firestore = query.firestore
        let body: [String: Any] = ["structuredAggregationQuery": [
            "structuredQuery": query.structured,
            "aggregations": [["alias": "count", "count": [String: Any]()]],
        ]]
        let reply = try await firestore.send("POST", firestore.url("\(firestore.name(of: query.parentPath)):runAggregationQuery"), body: body)
        let fields = (reply["items"] as? [[String: Any]])?.lazy.compactMap { ($0["result"] as? [String: Any])?["aggregateFields"] as? [String: Any] }.first
        let value = (fields?["count"] as? [String: Any])?["integerValue"]
        let count = (value as? String).flatMap(Int.init) ?? (value as? Int) ?? 0
        return AggregateQuerySnapshot(query: self, count: count)
    }

    public func getAggregation(source: AggregateSource, completion: @escaping @Sendable (AggregateQuerySnapshot?, Error?) -> Void) {
        Task {
            do { completion(try await getAggregation(source: source), nil) } catch { completion(nil, error) }
        }
    }
}

public final class AggregateQuerySnapshot: NSObject, @unchecked Sendable {
    public let query: AggregateQuery
    /// How many documents match the query.
    public let count: NSNumber

    init(query: AggregateQuery, count: Int) {
        self.query = query
        self.count = NSNumber(value: count)
    }
}

extension Query {
    /// The query's count, without its documents.
    public var count: AggregateQuery { AggregateQuery(query: self) }
}
