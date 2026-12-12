// A record's encrypted values, copies and archived system fields, and the container's
// long-lived operations failing as on a signed-out device.
import Foundation
import Testing
import CloudKit

#if os(WASI)
import WebFoundation
#endif

@Suite struct RecordValuesTests {
    @Test func encryptedValuesStayApart() {
        let record = CKRecord(recordType: "Note")
        record["title"] = "Groceries"
        record.encryptedValues["pin"] = "1234"
        let pin: String? = record.encryptedValues["pin"]
        #expect(pin == "1234")
        #expect(record.object(forKey: "pin") == nil)
        #expect(record.allKeys() == ["title"])
        #expect(record.encryptedValues.allKeys() == ["pin"])
        #expect(record.encryptedValues.changedKeys() == ["pin"])
        record.encryptedValues["pin"] = nil
        #expect(record.encryptedValues.allKeys().isEmpty)

        let fields: any CKRecordKeyValueSetting = record
        fields["body"] = "Milk"
        let body: String? = fields["body"]
        #expect(body == "Milk")
        #expect(record.allKeys() == ["title", "body"])
    }

    @Test func copiesKeepEverything() throws {
        let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "n1", zoneID: CKRecordZone.ID(zoneName: "Notes")))
        record["title"] = "Groceries"
        record.encryptedValues["pin"] = "1234"
        let copy = try #require(record.copy() as? CKRecord)
        #expect(copy !== record)
        #expect(copy.recordID == record.recordID)
        #expect(copy.recordType == "Note")
        let title: String? = copy["title"]
        #expect(title == "Groceries")
        let pin: String? = copy.encryptedValues["pin"]
        #expect(pin == "1234")
        copy["title"] = "Errands"
        let original: String? = record["title"]
        #expect(original == "Groceries")

        let share = CKShare(rootRecord: record)
        share.publicPermission = .readOnly
        share.allowsAccessRequests = true
        share[CKShare.SystemFieldKey.title] = "Groceries"
        let shareCopy = try #require(share.copy() as? CKShare)
        #expect(shareCopy.recordID == share.recordID)
        #expect(shareCopy.publicPermission == .readOnly)
        #expect(shareCopy.allowsAccessRequests)
        let shareTitle: String? = shareCopy[CKShare.SystemFieldKey.title]
        #expect(shareTitle == "Groceries")
    }

    @Test func zonesEncryptPerRecord() {
        let zone = CKRecordZone(zoneName: "Notes")
        #expect(zone.encryptionScope == .perRecord)
        zone.encryptionScope = .perZone
        #expect(zone.encryptionScope.rawValue == 1)
    }

    #if os(WASI)
    @Test func systemFieldsNeedAnArchive() {
        // A bare coder holds no values, as an empty archive would.
        #expect(CKRecord(coder: WebFoundation.NSCoder()) == nil)
        #expect(CKShare(coder: WebFoundation.NSCoder()) == nil)
    }
    #else
    @Test func systemFieldsArchive() throws {
        let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "n1", zoneID: CKRecordZone.ID(zoneName: "Notes")))
        record["title"] = "Groceries"
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        record.encodeSystemFields(with: archiver)
        archiver.finishEncoding()

        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        let restored = try #require(CKRecord(coder: unarchiver))
        #expect(restored.recordType == "Note")
        #expect(restored.recordID == record.recordID)
        #expect(restored.recordChangeTag == nil)
        #expect(restored.creationDate == nil)
        #expect(restored.allKeys().isEmpty)
    }
    #endif

    @Test func longLivedOperationsNeedAnAccount() async {
        let container = CKContainer(identifier: "iCloud.test")
        await #expect(throws: CKError(.notAuthenticated)) { _ = try await container.allLongLivedOperationIDs() }
        await #expect(throws: CKError(.notAuthenticated)) { _ = try await container.longLivedOperation(for: "op") }

        let ids = Box<any Error>()
        container.fetchAllLongLivedOperationIDs { _, error in ids.value = error }
        #expect((ids.value as? CKError)?.code == .notAuthenticated)
        let operation = Box<any Error>()
        container.fetchLongLivedOperation(withID: "op") { _, error in operation.value = error }
        #expect((operation.value as? CKError)?.code == .notAuthenticated)

        let fetch = CKFetchRecordZonesOperation.fetchAllRecordZonesOperation()
        fetch.configuration.isLongLived = true
        fetch.longLivedOperationWasPersistedBlock = { Issue.record("nothing is saved to run on") }
        #expect(fetch.longLivedOperationWasPersistedBlock != nil)
    }
}
