// Containers and their databases. The browser has no iCloud account, so a container reports
// `.noAccount` and every request to its databases fails with `CKError.notAuthenticated`: the
// completion handlers and result blocks run with that error before the call that starts them
// returns, and the async forms throw it. Every request here is a stub only in a browser and the
// desktop app, since iCloud needs an Apple account signed in on the device: each warns once in
// the console (`_WebStub`) and fails as above.
@_exported import WebFoundation

/// An app's iCloud container: its databases and the user's account status.
open class CKContainer: @unchecked Sendable {
    /// The app's default container.
    /// Made once, the first time it is asked for: a `static let` is initialized exactly once even
    /// when tests on several threads ask for it together.
    private static let _default = CKContainer(defaultIdentifier: Bundle.main.bundleIdentifier.map { "iCloud.\($0)" })

    /// The identifier of the container (`iCloud.` and the bundle identifier for the default one).
    public let containerIdentifier: String?
    /// The user's own records.
    public private(set) lazy var privateCloudDatabase = CKDatabase(container: self, scope: .private)
    /// Records every user of the app can read.
    public private(set) lazy var publicCloudDatabase = CKDatabase(container: self, scope: .public)
    /// Records other users shared with this one.
    public private(set) lazy var sharedCloudDatabase = CKDatabase(container: self, scope: .shared)

    public init(identifier containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }
    private init(defaultIdentifier: String?) {
        containerIdentifier = defaultIdentifier
    }

    /// The app's default container.
    open class func `default`() -> CKContainer { _default }

    /// The database of a scope.
    open func database(with databaseScope: CKDatabase.Scope) -> CKDatabase {
        switch databaseScope {
        case .public: return publicCloudDatabase
        case .private: return privateCloudDatabase
        case .shared: return sharedCloudDatabase
        }
    }

    /// The user's iCloud account status: there is no account in the browser.
    open func accountStatus(completionHandler: @escaping @Sendable (CKAccountStatus, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKContainer.accountStatus(completionHandler:)", "it reports .noAccount")
        completionHandler(.noAccount, nil)
    }
    /// The user's iCloud account status: there is no account in the browser.
    open func accountStatus() async throws -> CKAccountStatus {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKContainer.accountStatus()", "it reports .noAccount")
        return .noAccount
    }

    /// The current user's record ID: with no account, the request fails.
    open func fetchUserRecordID(completionHandler: @escaping @Sendable (CKRecord.ID?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKContainer.fetchUserRecordID(completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    /// The current user's record ID: with no account, the request throws.
    open func userRecordID() async throws -> CKRecord.ID {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKContainer.userRecordID()", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }

    /// Runs an operation against the container (its database operations run against the
    /// private database).
    open func add(_ operation: CKOperation) {
        if operation.configuration.container == nil { operation.configuration.container = self }
        if let operation = operation as? CKDatabaseOperation, operation.database == nil { operation.database = privateCloudDatabase }
        operation.start()
    }
}

/// One of a container's databases.
open class CKDatabase: @unchecked Sendable {
    /// Which of the container's databases.
    public enum Scope: Int, Sendable, Hashable, CustomStringConvertible {
        case `public` = 1
        case `private` = 2
        case shared = 3
        public var description: String {
            switch self {
            case .public: "public"
            case .private: "private"
            case .shared: "shared"
            }
        }
    }

    public let container: CKContainer
    public let databaseScope: Scope

    init(container: CKContainer, scope: Scope) {
        self.container = container
        databaseScope = scope
    }

    /// Runs an operation against this database.
    open func add(_ operation: CKDatabaseOperation) {
        operation.database = self
        if operation.configuration.container == nil { operation.configuration.container = container }
        operation.start()
    }

    // MARK: Records

    open func fetch(withRecordID recordID: CKRecord.ID, completionHandler: @escaping @Sendable (CKRecord?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetch(withRecordID:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func save(_ record: CKRecord, completionHandler: @escaping @Sendable (CKRecord?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func delete(withRecordID recordID: CKRecord.ID, completionHandler: @escaping @Sendable (CKRecord.ID?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.delete(withRecordID:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func perform(_ query: CKQuery, inZoneWith zoneID: CKRecordZone.ID?, completionHandler: @escaping @Sendable ([CKRecord]?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.perform(_:inZoneWith:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func fetch(withRecordIDs recordIDs: [CKRecord.ID], desiredKeys: [CKRecord.FieldKey]? = nil,
                    completionHandler: @escaping @Sendable (Result<[CKRecord.ID: Result<CKRecord, any Error>], any Error>) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetch(withRecordIDs:desiredKeys:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(.failure(CKError._signedOut))
    }
    open func fetch(withQuery query: CKQuery, inZoneWith zoneID: CKRecordZone.ID? = nil, desiredKeys: [CKRecord.FieldKey]? = nil,
                    resultsLimit: Int = CKQueryOperation.maximumResults,
                    completionHandler: @escaping @Sendable (Result<(matchResults: [(CKRecord.ID, Result<CKRecord, any Error>)], queryCursor: CKQueryOperation.Cursor?), any Error>) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetch(withQuery:inZoneWith:desiredKeys:resultsLimit:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(.failure(CKError._signedOut))
    }
    open func modifyRecords(saving recordsToSave: [CKRecord], deleting recordIDsToDelete: [CKRecord.ID],
                            savePolicy: CKModifyRecordsOperation.RecordSavePolicy = .ifServerRecordUnchanged, atomically: Bool = true,
                            completionHandler: @escaping @Sendable (Result<(saveResults: [CKRecord.ID: Result<CKRecord, any Error>], deleteResults: [CKRecord.ID: Result<Void, any Error>]), any Error>) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.modifyRecords(saving:deleting:savePolicy:atomically:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(.failure(CKError._signedOut))
    }

    open func record(for recordID: CKRecord.ID) async throws -> CKRecord {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.record(for:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func records(for ids: [CKRecord.ID], desiredKeys: [CKRecord.FieldKey]? = nil) async throws -> [CKRecord.ID: Result<CKRecord, any Error>] {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.records(for:desiredKeys:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func save(_ record: CKRecord) async throws -> CKRecord {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func deleteRecord(withID recordID: CKRecord.ID) async throws -> CKRecord.ID {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.deleteRecord(withID:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func modifyRecords(saving recordsToSave: [CKRecord], deleting recordIDsToDelete: [CKRecord.ID],
                            savePolicy: CKModifyRecordsOperation.RecordSavePolicy = .ifServerRecordUnchanged,
                            atomically: Bool = true) async throws -> (saveResults: [CKRecord.ID: Result<CKRecord, any Error>], deleteResults: [CKRecord.ID: Result<Void, any Error>]) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.modifyRecords(saving:deleting:savePolicy:atomically:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func records(matching query: CKQuery, inZoneWith zoneID: CKRecordZone.ID? = nil, desiredKeys: [CKRecord.FieldKey]? = nil,
                      resultsLimit: Int = CKQueryOperation.maximumResults) async throws -> (matchResults: [(CKRecord.ID, Result<CKRecord, any Error>)], queryCursor: CKQueryOperation.Cursor?) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.records(matching:inZoneWith:desiredKeys:resultsLimit:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func records(continuingMatchFrom queryCursor: CKQueryOperation.Cursor, desiredKeys: [CKRecord.FieldKey]? = nil,
                      resultsLimit: Int = CKQueryOperation.maximumResults) async throws -> (matchResults: [(CKRecord.ID, Result<CKRecord, any Error>)], queryCursor: CKQueryOperation.Cursor?) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.records(continuingMatchFrom:desiredKeys:resultsLimit:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }

    // MARK: Zones

    open func fetchAllRecordZones(completionHandler: @escaping @Sendable ([CKRecordZone]?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetchAllRecordZones(completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func fetch(withRecordZoneID zoneID: CKRecordZone.ID, completionHandler: @escaping @Sendable (CKRecordZone?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetch(withRecordZoneID:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func save(_ zone: CKRecordZone, completionHandler: @escaping @Sendable (CKRecordZone?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func delete(withRecordZoneID zoneID: CKRecordZone.ID, completionHandler: @escaping @Sendable (CKRecordZone.ID?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.delete(withRecordZoneID:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }

    open func allRecordZones() async throws -> [CKRecordZone] {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.allRecordZones()", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func recordZone(for zoneID: CKRecordZone.ID) async throws -> CKRecordZone {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.recordZone(for:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func save(_ zone: CKRecordZone) async throws -> CKRecordZone {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func deleteRecordZone(withID zoneID: CKRecordZone.ID) async throws -> CKRecordZone.ID {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.deleteRecordZone(withID:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func modifyRecordZones(saving recordZonesToSave: [CKRecordZone], deleting recordZoneIDsToDelete: [CKRecordZone.ID]) async throws
        -> (saveResults: [CKRecordZone.ID: Result<CKRecordZone, any Error>], deleteResults: [CKRecordZone.ID: Result<Void, any Error>]) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.modifyRecordZones(saving:deleting:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }

    // MARK: Subscriptions

    open func fetchAllSubscriptions(completionHandler: @escaping @Sendable ([CKSubscription]?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.fetchAllSubscriptions(completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func save(_ subscription: CKSubscription, completionHandler: @escaping @Sendable (CKSubscription?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }
    open func delete(withSubscriptionID subscriptionID: CKSubscription.ID, completionHandler: @escaping @Sendable (CKSubscription.ID?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.delete(withSubscriptionID:completionHandler:)", "its completion handler gets CKError.notAuthenticated")
        completionHandler(nil, CKError._signedOut)
    }

    open func allSubscriptions() async throws -> [CKSubscription] {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.allSubscriptions()", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func subscription(for subscriptionID: CKSubscription.ID) async throws -> CKSubscription {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.subscription(for:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func save(_ subscription: CKSubscription) async throws -> CKSubscription {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.save(_:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
    open func deleteSubscription(withID subscriptionID: CKSubscription.ID) async throws -> CKSubscription.ID {
        // Stub only (SwiftUI Web): iCloud needs an Apple account signed in on the device, which a page and the desktop app never have.
        _WebStub.used("CKDatabase.deleteSubscription(withID:)", "it throws CKError.notAuthenticated")
        throw CKError._signedOut
    }
}
