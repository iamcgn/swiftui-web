// The contact store is a stub only in a page (Sources/Contacts/Contacts.swift): asking for access
// and each fetch and save warn once in the console, and answer as before (not granted, or
// `authorizationDenied`).
import Testing
import Contacts
import WebFoundation

@Suite struct ContactsPageStubTests {
    final class Answers: @unchecked Sendable { var granted: [Bool] = [] }

    @Test func accessWarnsAndIsNotGranted() async throws {
        let store = CNContactStore()
        let answers = Answers()
        store.requestAccess(for: .contacts) { granted, _ in answers.granted.append(granted) }
        #expect(answers.granted == [false])
        #expect(_WebStub.hasWarned("CNContactStore.requestAccess(for:completionHandler:)"))
        let granted = try await store.requestAccess(for: .contacts)
        #expect(granted == false)
    }

    @Test func fetchesAndSavesWarnAndThrow() {
        let store = CNContactStore()
        let keys = [CNContactGivenNameKey as CNKeyDescriptor]
        #expect(throws: CNError(.authorizationDenied)) {
            try store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: "Ada"), keysToFetch: keys)
        }
        #expect(_WebStub.hasWarned("CNContactStore.unifiedContacts(matching:keysToFetch:)"))
        #expect(throws: CNError(.authorizationDenied)) { try store.unifiedContact(withIdentifier: "x", keysToFetch: keys) }
        #expect(_WebStub.hasWarned("CNContactStore.unifiedContact(withIdentifier:keysToFetch:)"))
        #expect(throws: CNError(.authorizationDenied)) { try store.unifiedMeContactWithKeys(toFetch: keys) }
        #expect(_WebStub.hasWarned("CNContactStore.unifiedMeContactWithKeys(toFetch:)"))
        #expect(throws: CNError(.authorizationDenied)) { try store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { _, _ in } }
        #expect(_WebStub.hasWarned("CNContactStore.enumerateContacts(with:usingBlock:)"))
        #expect(throws: CNError(.authorizationDenied)) { try store.groups(matching: nil) }
        #expect(_WebStub.hasWarned("CNContactStore.groups(matching:)"))
        #expect(throws: CNError(.authorizationDenied)) { try store.containers(matching: nil) }
        #expect(_WebStub.hasWarned("CNContactStore.containers(matching:)"))
        let request = CNSaveRequest()
        request.add(CNMutableContact(), toContainerWithIdentifier: nil)
        #expect(throws: CNError(.authorizationDenied)) { try store.execute(request) }
        #expect(_WebStub.hasWarned("CNContactStore.execute(_:)"))
    }
}
