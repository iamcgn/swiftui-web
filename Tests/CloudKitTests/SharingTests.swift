// Sharing in a browser: share values an app builds and reads, and every request to look up,
// accept or join a share failing as on a signed-out device.
import Foundation
import Testing
import CloudKit

// On wasm the SDK's Foundation and WebFoundation both declare URL; CloudKit's is WebFoundation's.
#if os(WASI)
import WebFoundation
private typealias SharedURL = WebFoundation.URL
#else
private typealias SharedURL = URL
#endif

@Suite struct SharingTests {
    @Test func participantsAndRequesters() throws {
        let share = CKShare(rootRecord: CKRecord(recordType: "Note"))
        #expect(share.recordType == CKRecord.SystemType.share)
        #expect(CKRecordTypeShare == "cloudkit.share")
        #expect(CKRecord.SystemType.userRecord == "Users")
        #expect(CKShareTitleKey == CKShare.SystemFieldKey.title)
        #expect(CKShareTypeKey == CKShare.SystemFieldKey.shareType)
        #expect(CKShare(recordZoneID: CKRecordZone.ID(zoneName: "Notes")).recordID.recordName == CKRecordNameZoneWideShare)

        let guest = CKShare.Participant.oneTimeURLParticipant()
        #expect(guest.role == .privateUser)
        #expect(guest.acceptanceStatus == .pending)
        #expect(guest.userIdentity.hasiCloudAccount == false)
        #expect(guest.dateAddedToShare == nil)
        #expect(!guest.isApprovedRequester)
        #expect(guest.participantID != CKShare.Participant.oneTimeURLParticipant().participantID)
        share.addParticipant(guest)
        #expect(share.oneTimeURL(for: guest.participantID) == nil)
        #expect(share.owner.role == .owner)

        #expect(!share.allowsAccessRequests)
        #expect(share.requesters.isEmpty)
        #expect(share.blockedIdentities.isEmpty)
        share.blockRequesters([])
        #expect(share.blockedIdentities.isEmpty)
    }

    @Test func lookupInfos() {
        let byEmail = CKUserIdentity.LookupInfo.lookupInfos(withEmails: ["a@example.com", "b@example.com"])
        #expect(byEmail.map(\.emailAddress) == ["a@example.com", "b@example.com"])
        #expect(byEmail[0] == CKUserIdentity.LookupInfo(emailAddress: "a@example.com"))
        #expect(byEmail[0] != byEmail[1])
        let byPhone = CKUserIdentity.LookupInfo.lookupInfos(withPhoneNumbers: ["555-0100"])
        #expect(byPhone[0].phoneNumber == "555-0100")
        #expect(byPhone[0].emailAddress == nil)
        let recordID = CKRecord.ID(recordName: "_user")
        let byRecord = CKUserIdentity.LookupInfo.lookupInfos(with: [recordID])
        #expect(byRecord[0].userRecordID == recordID)
        #expect(Set(byEmail + byEmail).count == 2)
    }

    @Test func sharingOptions() {
        #expect(CKSharingParticipantPermissionOption.any == [.readOnly, .readWrite])
        #expect(CKSharingParticipantAccessOption.any.contains(.anyoneWithLink))
        let options = CKAllowedSharingOptions(allowedParticipantPermissionOptions: .readOnly, allowedParticipantAccessOptions: .specifiedRecipientsOnly)
        #expect(options.allowedParticipantPermissionOptions == .readOnly)
        #expect(!options.allowsParticipantsToInviteOthers)
        #expect(CKAllowedSharingOptions.standard.allowedParticipantAccessOptions == .any)
        let observer = CKSystemSharingUIObserver(container: CKContainer(identifier: "iCloud.test"))
        #expect(observer.systemSharingUIDidSaveShareBlock == nil)
        #expect(CKContainer.ApplicationPermissions.userDiscoverability.rawValue == 1)
    }

    @Test func requestsFailSignedOut() async throws {
        let container = CKContainer(identifier: "iCloud.test")
        let link = try #require(SharedURL(string: "https://www.icloud.com/share/0abc"))
        do {
            _ = try await container.shareMetadata(for: link)
            Issue.record("expected an error")
        } catch let error as CKError {
            #expect(error.code == .notAuthenticated)
        }
        do {
            _ = try await container.shareParticipant(forEmailAddress: "a@example.com")
            Issue.record("expected an error")
        } catch let error as CKError {
            #expect(error.code == .notAuthenticated)
        }
        do {
            _ = try await container.requestShareAccess(for: [link])
            Issue.record("expected an error")
        } catch let error as CKError {
            #expect(error.code == .notAuthenticated)
        }

        let participantError = Box<any Error>()
        container.fetchShareParticipant(withPhoneNumber: "555-0100") { participant, error in
            #expect(participant == nil)
            participantError.value = error
        }
        #expect((participantError.value as? CKError)?.code == .notAuthenticated)

        let status = Box<CKContainer.ApplicationPermissionStatus>()
        container.status(forApplicationPermission: .userDiscoverability) { value, _ in status.value = value }
        #expect(status.value == .couldNotComplete)
    }

    @Test func operationsEndSignedOut() throws {
        let container = CKContainer(identifier: "iCloud.test")
        let link = try #require(SharedURL(string: "https://www.icloud.com/share/0abc"))

        let metadataResult = Box<Result<Void, any Error>>()
        let perShare = Box<Bool>()
        let fetch = CKFetchShareMetadataOperation(shareURLs: [link])
        fetch.shouldFetchRootRecord = true
        fetch.perShareMetadataResultBlock = { _, _ in perShare.value = true }
        fetch.fetchShareMetadataResultBlock = { metadataResult.value = $0 }
        container.add(fetch)
        #expect(perShare.value == nil)
        if case .failure(let error)? = metadataResult.value {
            #expect((error as? CKError)?.code == .notAuthenticated)
        } else {
            Issue.record("expected a failure")
        }

        let acceptError = Box<any Error>()
        let accept = CKAcceptSharesOperation(shareMetadatas: [])
        accept.acceptSharesCompletionBlock = { acceptError.value = $0 }
        container.add(accept)
        #expect((acceptError.value as? CKError)?.code == .notAuthenticated)

        let participantsError = Box<any Error>()
        let participants = CKFetchShareParticipantsOperation(userIdentityLookupInfos: CKUserIdentity.LookupInfo.lookupInfos(withEmails: ["a@example.com"]))
        participants.fetchShareParticipantsCompletionBlock = { participantsError.value = $0 }
        container.add(participants)
        #expect((participantsError.value as? CKError)?.code == .notAuthenticated)
        #expect(participants.userIdentityLookupInfos?.count == 1)

        let accessResult = Box<Result<Void, any Error>>()
        let access = CKShareRequestAccessOperation(shareURLs: [link])
        access.shareAccessRequestResultBlock = { accessResult.value = $0 }
        container.add(access)
        if case .failure? = accessResult.value {} else { Issue.record("expected a failure") }
    }
}
