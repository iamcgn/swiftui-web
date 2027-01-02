// The contact picker and a card's save are stubs only in a page (Sources/ContactsUI): each warns
// once in the console and answers as before (no contacts to pick, a refused save's alert).
import Testing
import WebFoundation
@testable import ContactsUI

@Suite @MainActor struct ContactsUIPageStubTests {
    @Test func thePickerWarnsAndListsNoContacts() {
        let picker = CNContactPickerViewController()
        picker.loadViewIfNeeded()
        picker.list.loadViewIfNeeded()
        #expect(picker.list.tableView.numberOfRows(inSection: 0) == 0)
        #expect(_WebStub.hasWarned("CNContactPickerViewController()"))
    }

    @Test func aRefusedSaveWarns() {
        let card = CNContactViewController(forNewContact: nil)
        card.contactStore = CNContactStore()
        card.loadViewIfNeeded()
        card.form.loadViewIfNeeded()
        card.form.givenField.text = "Grace"
        card._save()
        #expect((card.presentedViewController as? UIAlertController)?.title == "Can't Save Contact")
        #expect(_WebStub.hasWarned("CNContactViewController.contactStore"))
        #expect(_WebStub.hasWarned("CNContactStore.execute(_:)"))
        card.dismiss(animated: false)
    }
}
