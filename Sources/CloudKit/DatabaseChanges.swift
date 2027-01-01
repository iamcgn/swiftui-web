// Fetching changes with async calls, the configured scope of a run of requests, web auth
// tokens and sorting by distance. Every request still needs an iCloud account, so the fetches
// throw `CKError.notAuthenticated` here, as the other database calls do. Those fetches are stubs
// only in a browser and the desktop app, with no iCloud account to reach: each warns once in the
// console (`_WebStub`).
@_exported import WebFoundation
@_exported import CoreLocation
#if os(WASI)
// Exported here as in Records.swift: a plain scoped import of the same class in one file can
// drop the module's re-export of it, depending on how the compiler orders the files.
@_exported import class WebCoreData.NSSortDescriptor
#endif

// MARK: - Database and zone changes

extension CKDatabase {
    /// What changed among a database's zones.
    public enum DatabaseChange {
        /// A zone whose records changed.
        public struct Modification: Hashable, Sendable {
            public var zoneID: CKRecordZone.ID
            public init(zoneID: CKRecordZone.ID) { self.zoneID = zoneID }
        }

        /// A zone that went away.
        public struct Deletion: Hashable, Sendable {
            /// Why a zone went away.
            public enum Reason: Hashable, Sendable {
                /// Deleted, and its deletion can sync.
                case deleted
                /// Purged: the user removed its data from iCloud settings.
                case purged
                /// The user reset their encrypted data.
                case encryptedDataReset
            }
            public var zoneID: CKRecordZone.ID
            public var reason: Reason
            public init(zoneID: CKRecordZone.ID, reason: Reason) {
                self.zoneID = zoneID
                self.reason = reason
            }
        }
    }

    /// What changed among a zone's records.
    public enum RecordZoneChange {
        /// A record that was saved.
        public struct Modification: Hashable, Sendable {
            public var record: CKRecord
            public init(record: CKRecord) { self.record = record }
            public static func == (lhs: Self, rhs: Self) -> Bool { lhs.record === rhs.record }
            public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(record)) }
        }

        /// A record that was deleted.
        public struct Deletion: Hashable, Sendable {
            public var recordID: CKRecord.ID
            public var recordType: CKRecord.RecordType
            public init(recordID: CKRecord.ID, recordType: CKRecord.RecordType) {
                self.recordID = recordID
                self.recordType = recordType
            }
        }
    }

    /// The zones that changed since a token: with no account, the request throws.
    public func databaseChanges(since changeToken: CKServerChangeToken?, resultsLimit: Int? = nil) async throws
        -> (modifications: [DatabaseChange.Modification], deletions: [DatabaseChange.Deletion], changeToken: CKServerChangeToken, moreComing: Bool) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.databaseChanges(since:resultsLimit:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }

    /// The records of a zone that changed since a token: with no account, the request throws.
    public func recordZoneChanges(inZoneWith zoneID: CKRecordZone.ID, since changeToken: CKServerChangeToken?,
                                  desiredKeys: [CKRecord.FieldKey]? = nil, resultsLimit: Int? = nil) async throws
        -> (modificationResultsByID: [CKRecord.ID: Result<RecordZoneChange.Modification, any Error>], deletions: [RecordZoneChange.Deletion],
            changeToken: CKServerChangeToken, moreComing: Bool) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.recordZoneChanges(inZoneWith:since:desiredKeys:resultsLimit:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }

    /// Runs the requests `body` makes with one configuration and group. The database's calls
    /// take no per-request settings here, so `body` gets the database itself.
    public func configuredWith<R>(configuration: CKOperation.Configuration? = nil, group: CKOperationGroup? = nil,
                                  body: (CKDatabase) async throws -> R) async rethrows -> R {
        try await body(self)
    }
}

extension CKContainer {
    /// Runs the requests `body` makes with one configuration and group. The container's calls
    /// take no per-request settings here, so `body` gets the container itself.
    public func configuredWith<R>(configuration: CKOperation.Configuration? = nil, group: CKOperationGroup? = nil,
                                  body: (CKContainer) async throws -> R) async rethrows -> R {
        try await body(self)
    }
}

// MARK: - Web auth tokens

/// Fetches a token that lets CloudKit JS or web services act for the user: with no account,
/// the operation fails.
open class CKFetchWebAuthTokenOperation: CKDatabaseOperation, @unchecked Sendable {
    /// The API token from the CloudKit console that the web token is made for.
    open var apiToken: String?
    open var fetchWebAuthTokenResultBlock: (@Sendable (Result<String, any Error>) -> Void)?
    open var fetchWebAuthTokenCompletionBlock: (@Sendable (String?, (any Error)?) -> Void)?

    public required init() { super.init() }
    public convenience init(apiToken: String) {
        self.init()
        self.apiToken = apiToken
    }

    override func _finish(with error: CKError) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKFetchWebAuthTokenOperation", "it ends with CKError.notAuthenticated in its result and completion blocks")
        fetchWebAuthTokenResultBlock?(.failure(error))
        fetchWebAuthTokenCompletionBlock?(nil, error)
    }
}

// MARK: - Sorting by distance

#if os(WASI)
/// Orders records by how far a location field is from a place, nearest first.
open class CKLocationSortDescriptor: NSSortDescriptor, @unchecked Sendable {
    /// The place distances are measured from.
    public let relativeLocation: CLLocation

    public init(key: String, relativeLocation: CLLocation) {
        self.relativeLocation = relativeLocation
        super.init(key: key, ascending: true)
    }
}
#elseif canImport(Darwin)
/// Orders records by how far a location field is from a place, nearest first.
open class CKLocationSortDescriptor: NSSortDescriptor, @unchecked Sendable {
    /// The place distances are measured from.
    public let relativeLocation: CLLocation

    public init(key: String, relativeLocation: CLLocation) {
        self.relativeLocation = relativeLocation
        super.init(key: key, ascending: true, selector: nil)
    }

    /// Foundation's own initializers land here (its `init(key:ascending:)` calls it): a
    /// descriptor made that way measures from latitude and longitude zero.
    public override init(key: String?, ascending: Bool, selector: Selector?) {
        relativeLocation = CLLocation(latitude: 0, longitude: 0)
        super.init(key: key, ascending: ascending, selector: selector)
    }

    /// An archived descriptor can't be read back: CloudKit's archive keeps the location in a
    /// form only Apple's framework reads.
    public required init?(coder: NSCoder) { return nil }
}
#else
/// Orders records by how far a location field is from a place, nearest first. Linux's
/// Foundation sorts only by key paths, so here the descriptor keeps its key itself.
open class CKLocationSortDescriptor: NSObject, @unchecked Sendable {
    /// The place distances are measured from.
    public let relativeLocation: CLLocation
    /// The location field the records are ordered by.
    public let key: String?
    /// Nearest first.
    public let ascending = true

    public init(key: String, relativeLocation: CLLocation) {
        self.relativeLocation = relativeLocation
        self.key = key
        super.init()
    }
}
#endif
