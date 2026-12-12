// Change fetches, configured runs, web auth tokens, sorting by distance and walking a record's
// fields, with no iCloud account signed in.
import Foundation
import Testing
import CloudKit

@Suite struct DatabaseChangesTests {
    @Test func changeFetchesNeedAnAccount() async {
        let database = CKContainer.default().privateCloudDatabase
        await #expect(throws: CKError.self) { _ = try await database.databaseChanges(since: nil) }
        await #expect(throws: CKError.self) {
            _ = try await database.recordZoneChanges(inZoneWith: CKRecordZone.ID(zoneName: "Notes"), since: nil)
        }
    }

    @Test func changesCompareByWhatTheyName() {
        let zone = CKRecordZone.ID(zoneName: "Notes")
        #expect(CKDatabase.DatabaseChange.Modification(zoneID: zone) == CKDatabase.DatabaseChange.Modification(zoneID: zone))
        #expect(CKDatabase.DatabaseChange.Deletion(zoneID: zone, reason: .purged) != CKDatabase.DatabaseChange.Deletion(zoneID: zone, reason: .deleted))
        let record = CKRecord(recordType: "Note")
        #expect(CKDatabase.RecordZoneChange.Modification(record: record) == CKDatabase.RecordZoneChange.Modification(record: record))
        #expect(CKDatabase.RecordZoneChange.Modification(record: record) != CKDatabase.RecordZoneChange.Modification(record: CKRecord(recordType: "Note")))
        let deletion = CKDatabase.RecordZoneChange.Deletion(recordID: record.recordID, recordType: "Note")
        #expect(deletion.recordType == "Note")
    }

    @Test func configuredRunsGetTheirTarget() async {
        let container = CKContainer.default()
        let scope = await container.privateCloudDatabase.configuredWith(group: CKOperationGroup()) { $0.databaseScope }
        #expect(scope == .private)
        let same = await container.configuredWith { $0 === container }
        #expect(same)
    }

    @Test func webAuthTokensNeedAnAccount() {
        let operation = CKFetchWebAuthTokenOperation(apiToken: "token")
        #expect(operation.apiToken == "token")
        let result = Box<Result<String, any Error>>()
        operation.fetchWebAuthTokenResultBlock = { result.value = $0 }
        CKContainer.default().privateCloudDatabase.add(operation)
        guard case .failure(let error) = result.value else { Issue.record("no failure"); return }
        #expect((error as? CKError)?.code == .notAuthenticated)
    }

    @Test func locationSortsKeepTheirPlace() {
        let place = CLLocation(latitude: 41.88, longitude: -87.63)
        let descriptor = CKLocationSortDescriptor(key: "location", relativeLocation: place)
        #expect(descriptor.key == "location")
        #expect(descriptor.relativeLocation === place)
    }

    @Test func aRecordWalksItsFields() {
        let record = CKRecord(recordType: "Note")
        record["title"] = "Milk, eggs and milk"
        record["count"] = 3
        record["tags"] = ["Dairy", "weekly"] as [String]
        var keys: [String] = []
        for (key, _) in record { keys.append(key) }
        #expect(keys == ["title", "count", "tags"])
        #expect(record.allTokens() == ["milk", "eggs", "and", "dairy", "weekly"])
        let action: CKRecord.ReferenceAction = .deleteSelf
        #expect(action.rawValue == 1)
        #expect(CKRecordZoneDefaultName == CKRecordZone.ID.defaultZoneName)
        #expect(CKError.participantAlreadyInvited.rawValue == 37)
        #expect(CKSyncEngineEventType.didSendChanges.rawValue == 11)
    }
}
