// The event editor's save is a stub only in a page (Sources/EventKitUI): the store refuses, the
// editor warns once in the console and keeps showing its alert, as before.
import Testing
import WebFoundation
@testable import EventKitUI

@Suite @MainActor struct EventKitUIPageStubTests {
    @Test func theEditorsRefusedSaveWarns() {
        let editor = EKEventEditViewController()
        editor.eventStore = EKEventStore()
        editor.form.loadViewIfNeeded()
        editor.form.titleField.text = "Planning"
        editor._save()
        #expect((editor.presentedViewController as? UIAlertController)?.title == "Can't Save Event")
        #expect(_WebStub.hasWarned("EKEventEditViewController.eventStore"))
        #expect(_WebStub.hasWarned("EKEventStore.save(_:span:commit:)"))
        editor.dismiss(animated: false)
    }
}
