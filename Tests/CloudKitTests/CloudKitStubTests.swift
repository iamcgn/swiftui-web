// CloudKit's requests are stubs only in a browser and the desktop app, which never have an iCloud
// account: each still answers as a signed-out device does, and warns once in the console that it
// is a stub.
import Foundation
import Testing
import CloudKit

// On wasm the SDK's Foundation and WebFoundation both declare URL; CloudKit's is WebFoundation's.
#if os(WASI)
import WebFoundation
private typealias StubURL = WebFoundation.URL
#else
private typealias StubURL = URL
#endif

/// The error a completion handler or result block got.
private final class Outcome: @unchecked Sendable {
    var error: (any Error)?
    var signedOut: Bool { (error as? CKError)?.code == .notAuthenticated }
    func take<T>(_ result: Result<T, any Error>) {
        if case .failure(let error) = result { self.error = error }
    }
}

/// Whether a call throws `CKError.notAuthenticated`.
private func throwsSignedOut(_ body: () async throws -> Void) async -> Bool {
    do {
        try await body()
        return false
    } catch {
        return (error as? CKError)?.code == .notAuthenticated
    }
}

/// Runs an operation in a container and says whether it ended signed out.
private func endsSignedOut(_ container: CKContainer, _ make: (Outcome) -> CKOperation) -> Bool {
    let outcome = Outcome()
    let operation = make(outcome)
    container.add(operation)
    return operation.isFinished && outcome.signedOut
}

/// Checks that a call's completion handler gets the signed-out error and that the call warned.
private func check(_ api: String, _ call: (Outcome) -> Void) {
    let outcome = Outcome()
    call(outcome)
    #expect(outcome.signedOut, "\(api)")
    #expect(_WebStub.hasWarned(api), "\(api)")
}

/// Checks that an async call throws the signed-out error and that it warned.
private func checkThrows(_ api: String, _ call: () async throws -> Void) async {
    let failed = await throwsSignedOut(call)
    #expect(failed, "\(api)")
    #expect(_WebStub.hasWarned(api), "\(api)")
}

/// Checks that an operation ends signed out when it runs and that its kind warned.
private func checkOperation(in container: CKContainer, _ api: String, _ make: (Outcome) -> CKOperation) {
    let ended = endsSignedOut(container, make)
    #expect(ended, "\(api)")
    #expect(_WebStub.hasWarned(api), "\(api)")
}

/// A sync engine's delegate that hears nothing of note.
private actor QuietDelegate: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {}
    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        nil
    }
}

@Suite(.serialized) struct CloudKitStubTests {
    private let container = CKContainer(identifier: "iCloud.stub")

    @Test func completionHandlersWarn() {
        let container = self.container
        let database = container.privateCloudDatabase
        let record = CKRecord(recordType: "Note")
        let zone = CKRecordZone(zoneName: "Notes")
        let subscription = CKDatabaseSubscription(subscriptionID: "stub")
        let query = CKQuery(recordType: "Note", predicate: NSPredicate(value: true))
        let link = StubURL(string: "https://www.icloud.com/share/0abc")!

        let status = Box<CKAccountStatus>()
        container.accountStatus { accountStatus, _ in status.value = accountStatus }
        #expect(status.value == .noAccount)
        #expect(_WebStub.hasWarned("CKContainer.accountStatus(completionHandler:)"))

        // Each call's completion handler runs before the call returns, with the signed-out error.
        check("CKContainer.fetchUserRecordID(completionHandler:)") { o in container.fetchUserRecordID { _, e in o.error = e } }
        check("CKDatabase.fetch(withRecordID:completionHandler:)") { o in database.fetch(withRecordID: record.recordID) { _, e in o.error = e } }
        check("CKDatabase.save(_:completionHandler:)") { o in database.save(record) { _, e in o.error = e } }
        check("CKDatabase.delete(withRecordID:completionHandler:)") { o in database.delete(withRecordID: record.recordID) { _, e in o.error = e } }
        check("CKDatabase.perform(_:inZoneWith:completionHandler:)") { o in database.perform(query, inZoneWith: nil) { _, e in o.error = e } }
        check("CKDatabase.fetch(withRecordIDs:desiredKeys:completionHandler:)") { o in database.fetch(withRecordIDs: [record.recordID]) { o.take($0) } }
        check("CKDatabase.fetch(withQuery:inZoneWith:desiredKeys:resultsLimit:completionHandler:)") { o in database.fetch(withQuery: query) { o.take($0) } }
        check("CKDatabase.modifyRecords(saving:deleting:savePolicy:atomically:completionHandler:)") { o in
            database.modifyRecords(saving: [record], deleting: []) { o.take($0) }
        }
        check("CKDatabase.fetchAllRecordZones(completionHandler:)") { o in database.fetchAllRecordZones { _, e in o.error = e } }
        check("CKDatabase.fetch(withRecordZoneID:completionHandler:)") { o in database.fetch(withRecordZoneID: zone.zoneID) { _, e in o.error = e } }
        check("CKDatabase.save(_:completionHandler:)") { o in database.save(zone) { _, e in o.error = e } }
        check("CKDatabase.delete(withRecordZoneID:completionHandler:)") { o in database.delete(withRecordZoneID: zone.zoneID) { _, e in o.error = e } }
        check("CKDatabase.fetchAllSubscriptions(completionHandler:)") { o in database.fetchAllSubscriptions { _, e in o.error = e } }
        check("CKDatabase.save(_:completionHandler:)") { o in database.save(subscription) { _, e in o.error = e } }
        check("CKDatabase.delete(withSubscriptionID:completionHandler:)") { o in database.delete(withSubscriptionID: "stub") { _, e in o.error = e } }
        check("CKContainer.status(forApplicationPermission:completionHandler:)") { o in
            container.status(forApplicationPermission: .userDiscoverability) { _, e in o.error = e }
        }
        check("CKContainer.requestApplicationPermission(_:completionHandler:)") { o in
            container.requestApplicationPermission(.userDiscoverability) { _, e in o.error = e }
        }
        check("CKContainer.fetchShareMetadata(with:completionHandler:)") { o in container.fetchShareMetadata(with: link) { _, e in o.error = e } }
        check("CKContainer.fetchShareMetadatas(for:shouldFetchRootRecord:rootRecordDesiredKeys:completionHandler:)") { o in
            container.fetchShareMetadatas(for: [link]) { o.take($0) }
        }
        check("CKContainer.accept(_:completionHandler:)") { o in container.accept([CKShare.Metadata]()) { o.take($0) } }
        check("CKContainer.fetchShareParticipant(withEmailAddress:completionHandler:)") { o in
            container.fetchShareParticipant(withEmailAddress: "a@example.com") { _, e in o.error = e }
        }
        check("CKContainer.fetchShareParticipant(withPhoneNumber:completionHandler:)") { o in
            container.fetchShareParticipant(withPhoneNumber: "5550100") { _, e in o.error = e }
        }
        check("CKContainer.fetchShareParticipant(withUserRecordID:completionHandler:)") { o in
            container.fetchShareParticipant(withUserRecordID: record.recordID) { _, e in o.error = e }
        }
        check("CKContainer.fetchShareParticipants(forEmailAddresses:completionHandler:)") { o in
            container.fetchShareParticipants(forEmailAddresses: ["a@example.com"]) { o.take($0) }
        }
        check("CKContainer.fetchShareParticipants(forPhoneNumbers:completionHandler:)") { o in
            container.fetchShareParticipants(forPhoneNumbers: ["5550100"]) { o.take($0) }
        }
        check("CKContainer.fetchShareParticipants(forUserRecordIDs:completionHandler:)") { o in
            container.fetchShareParticipants(forUserRecordIDs: [record.recordID]) { o.take($0) }
        }
        check("CKContainer.fetchAllLongLivedOperationIDs(completionHandler:)") { o in container.fetchAllLongLivedOperationIDs { _, e in o.error = e } }
        check("CKContainer.fetchLongLivedOperation(withID:completionHandler:)") { o in
            container.fetchLongLivedOperation(withID: "stub") { _, e in o.error = e }
        }
        #expect(_WebStub.hasWarned("CKDatabase.save(_:completionHandler:)"))
    }

    @Test func asyncCallsWarn() async throws {
        let container = self.container
        let database = container.privateCloudDatabase
        let record = CKRecord(recordType: "Note")
        let id = record.recordID
        let zone = CKRecordZone(zoneName: "Notes")
        let subscription = CKDatabaseSubscription(subscriptionID: "stub")
        let query = CKQuery(recordType: "Note", predicate: NSPredicate(value: true))
        let link = StubURL(string: "https://www.icloud.com/share/0abc")!

        #expect(try await container.accountStatus() == .noAccount)
        #expect(_WebStub.hasWarned("CKContainer.accountStatus()"))

        await checkThrows("CKContainer.userRecordID()") { _ = try await container.userRecordID() }
        await checkThrows("CKDatabase.record(for:)") { _ = try await database.record(for: id) }
        await checkThrows("CKDatabase.records(for:desiredKeys:)") { _ = try await database.records(for: [id]) }
        await checkThrows("CKDatabase.save(_:)") { _ = try await database.save(record) }
        await checkThrows("CKDatabase.deleteRecord(withID:)") { _ = try await database.deleteRecord(withID: id) }
        await checkThrows("CKDatabase.modifyRecords(saving:deleting:savePolicy:atomically:)") { _ = try await database.modifyRecords(saving: [record], deleting: []) }
        await checkThrows("CKDatabase.records(matching:inZoneWith:desiredKeys:resultsLimit:)") { _ = try await database.records(matching: query) }
        await checkThrows("CKDatabase.allRecordZones()") { _ = try await database.allRecordZones() }
        await checkThrows("CKDatabase.recordZone(for:)") { _ = try await database.recordZone(for: zone.zoneID) }
        await checkThrows("CKDatabase.save(_:)") { _ = try await database.save(zone) }
        await checkThrows("CKDatabase.deleteRecordZone(withID:)") { _ = try await database.deleteRecordZone(withID: zone.zoneID) }
        await checkThrows("CKDatabase.modifyRecordZones(saving:deleting:)") { _ = try await database.modifyRecordZones(saving: [zone], deleting: []) }
        await checkThrows("CKDatabase.allSubscriptions()") { _ = try await database.allSubscriptions() }
        await checkThrows("CKDatabase.subscription(for:)") { _ = try await database.subscription(for: "stub") }
        await checkThrows("CKDatabase.save(_:)") { _ = try await database.save(subscription) }
        await checkThrows("CKDatabase.deleteSubscription(withID:)") { _ = try await database.deleteSubscription(withID: "stub") }
        await checkThrows("CKDatabase.databaseChanges(since:resultsLimit:)") { _ = try await database.databaseChanges(since: nil) }
        await checkThrows("CKDatabase.recordZoneChanges(inZoneWith:since:desiredKeys:resultsLimit:)") {
            _ = try await database.recordZoneChanges(inZoneWith: zone.zoneID, since: nil)
        }
        await checkThrows("CKContainer.shareMetadata(for:shouldFetchRootRecord:rootRecordDesiredKeys:)") { _ = try await container.shareMetadata(for: link) }
        await checkThrows("CKContainer.shareMetadatas(for:shouldFetchRootRecord:rootRecordDesiredKeys:)") { _ = try await container.shareMetadatas(for: [link]) }
        await checkThrows("CKContainer.accept(_:)") { _ = try await container.accept([CKShare.Metadata]()) }
        await checkThrows("CKContainer.requestShareAccess(for:)") { _ = try await container.requestShareAccess(for: [link]) }
        await checkThrows("CKContainer.shareParticipant(forEmailAddress:)") { _ = try await container.shareParticipant(forEmailAddress: "a@example.com") }
        await checkThrows("CKContainer.shareParticipant(forPhoneNumber:)") { _ = try await container.shareParticipant(forPhoneNumber: "5550100") }
        await checkThrows("CKContainer.shareParticipant(forUserRecordID:)") { _ = try await container.shareParticipant(forUserRecordID: id) }
        await checkThrows("CKContainer.shareParticipants(forEmailAddresses:)") { _ = try await container.shareParticipants(forEmailAddresses: ["a@example.com"]) }
        await checkThrows("CKContainer.shareParticipants(forPhoneNumbers:)") { _ = try await container.shareParticipants(forPhoneNumbers: ["5550100"]) }
        await checkThrows("CKContainer.shareParticipants(forUserRecordIDs:)") { _ = try await container.shareParticipants(forUserRecordIDs: [id]) }
        await checkThrows("CKContainer.shareParticipants(for:)") {
            _ = try await container.shareParticipants(for: [CKUserIdentity.LookupInfo(emailAddress: "a@example.com")])
        }
        await checkThrows("CKContainer.allLongLivedOperationIDs()") { _ = try await container.allLongLivedOperationIDs() }
        await checkThrows("CKContainer.longLivedOperation(for:)") { _ = try await container.longLivedOperation(for: "stub") }

        #expect(_WebStub.hasWarned("CKDatabase.record(for:)"))
    }

    @Test func operationsWarnWhenTheyRun() {
        let container = self.container
        let query = CKQuery(recordType: "Note", predicate: NSPredicate(value: true))
        let zone = CKRecordZone(zoneName: "Notes")
        let link = StubURL(string: "https://www.icloud.com/share/0abc")!

        checkOperation(in: container, "CKQueryOperation") { o in
            let operation = CKQueryOperation(query: query)
            operation.queryResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchRecordsOperation") { o in
            let operation = CKFetchRecordsOperation.fetchCurrentUserRecordOperation()
            operation.fetchRecordsResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKModifyRecordsOperation") { o in
            let operation = CKModifyRecordsOperation(recordsToSave: [CKRecord(recordType: "Note")], recordIDsToDelete: nil)
            operation.modifyRecordsResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchRecordZonesOperation") { o in
            let operation = CKFetchRecordZonesOperation.fetchAllRecordZonesOperation()
            operation.fetchRecordZonesResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKModifyRecordZonesOperation") { o in
            let operation = CKModifyRecordZonesOperation(recordZonesToSave: [zone], recordZoneIDsToDelete: nil)
            operation.modifyRecordZonesResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchDatabaseChangesOperation") { o in
            let operation = CKFetchDatabaseChangesOperation(previousServerChangeToken: nil)
            operation.fetchDatabaseChangesResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchRecordZoneChangesOperation") { o in
            let operation = CKFetchRecordZoneChangesOperation(recordZoneIDs: [zone.zoneID])
            operation.fetchRecordZoneChangesResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKModifySubscriptionsOperation") { o in
            let operation = CKModifySubscriptionsOperation(subscriptionsToSave: [CKDatabaseSubscription(subscriptionID: "stub")],
                                                           subscriptionIDsToDelete: nil)
            operation.modifySubscriptionsResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchSubscriptionsOperation") { o in
            let operation = CKFetchSubscriptionsOperation.fetchAllSubscriptionsOperation()
            operation.fetchSubscriptionsResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchWebAuthTokenOperation") { o in
            let operation = CKFetchWebAuthTokenOperation(apiToken: "stub")
            operation.fetchWebAuthTokenResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchShareMetadataOperation") { o in
            let operation = CKFetchShareMetadataOperation(shareURLs: [link])
            operation.fetchShareMetadataResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKAcceptSharesOperation") { o in
            let operation = CKAcceptSharesOperation(shareMetadatas: [])
            operation.acceptSharesResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKFetchShareParticipantsOperation") { o in
            let operation = CKFetchShareParticipantsOperation(userIdentityLookupInfos: [CKUserIdentity.LookupInfo(emailAddress: "a@example.com")])
            operation.fetchShareParticipantsResultBlock = { o.take($0) }
            return operation
        }
        checkOperation(in: container, "CKShareRequestAccessOperation") { o in
            let operation = CKShareRequestAccessOperation(shareURLs: [link])
            operation.shareAccessRequestResultBlock = { o.take($0) }
            return operation
        }
    }

    @Test func syncEngineAndPushesWarn() async throws {
        let delegate = QuietDelegate()
        let engine = CKSyncEngine(.init(database: container.privateCloudDatabase, stateSerialization: nil, delegate: delegate))
        #expect(_WebStub.hasWarned("CKSyncEngine.init(_:)"))
        let fetchFailed = await throwsSignedOut { try await engine.fetchChanges() }
        #expect(fetchFailed)
        #expect(_WebStub.hasWarned("CKSyncEngine.fetchChanges(_:)"))
        let sendFailed = await throwsSignedOut { try await engine.sendChanges() }
        #expect(sendFailed)
        #expect(_WebStub.hasWarned("CKSyncEngine.sendChanges(_:)"))

        #expect(CKNotification(fromRemoteNotificationDictionary: [:]) == nil)
        #expect(_WebStub.hasWarned("CKNotification.init(fromRemoteNotificationDictionary:)"))
    }
}
