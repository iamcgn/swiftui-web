// Intents is a stub only in a browser and the desktop app (Sources/Intents/Intents.swift), which
// have no Siri: authorization is denied, donations are accepted and go nowhere, and voice
// shortcuts are the page's own, as before, and each of these warns once in the console.
import Testing
import Intents
import WebFoundation

@Suite(.serialized) struct IntentsStubTests {
    @Test @MainActor func siriAuthorizationDonationsAndVoiceShortcutsWarn() {

        #expect(INPreferences.siriAuthorizationStatus() == .denied)
        #expect(_WebStub.hasWarned("INPreferences.siriAuthorizationStatus()"))
        var status: INSiriAuthorizationStatus?
        INPreferences.requestSiriAuthorization { status = $0 }
        #expect(status == .denied)
        #expect(_WebStub.hasWarned("INPreferences.requestSiriAuthorization(_:)"))

        let intent = INIntent()
        var donated = false
        INInteraction(intent: intent, response: nil).donate { error in donated = error == nil }
        #expect(donated && intent.identifier != nil)
        #expect(_WebStub.hasWarned("INInteraction.donate(completion:)"))
        var deletes = 0
        INInteraction.delete(with: ["stub"]) { error in if error == nil { deletes += 1 } }
        INInteraction.delete(with: "stub-group") { error in if error == nil { deletes += 1 } }
        #expect(_WebStub.hasWarned("INInteraction.delete(with:completion:)"))
        INInteraction.deleteAll { error in if error == nil { deletes += 1 } }
        #expect(deletes == 3)
        #expect(_WebStub.hasWarned("INInteraction.deleteAll(completion:)"))

        let center = INVoiceShortcutCenter.shared
        var listed: [INVoiceShortcut]?
        center.getAllVoiceShortcuts { shortcuts, error in
            #expect(error == nil)
            listed = shortcuts
        }
        #expect(listed != nil)
        #expect(_WebStub.hasWarned("INVoiceShortcutCenter.getAllVoiceShortcuts(completion:)"))
        var found: INVoiceShortcut?
        var answered = false
        center.getVoiceShortcut(with: UUID()) { shortcut, error in
            #expect(error == nil)
            found = shortcut
            answered = true
        }
        #expect(answered && found == nil)
        #expect(_WebStub.hasWarned("INVoiceShortcutCenter.getVoiceShortcut(with:completion:)"))
        let shortcut = INShortcut(userActivity: NSUserActivity(activityType: "com.example.stub-suggestion"))
        center.setShortcutSuggestions([shortcut])
        #expect(center._suggestions == [shortcut])
        #expect(_WebStub.hasWarned("INVoiceShortcutCenter.setShortcutSuggestions(_:)"))
        #expect(_WebStub.hasWarned("INPreferences.siriAuthorizationStatus()"))
    }

    @Test func theAsyncFormsWarnToo() async throws {
        _ = try await INVoiceShortcutCenter.shared.allVoiceShortcuts()
        #expect(_WebStub.hasWarned("INVoiceShortcutCenter.getAllVoiceShortcuts(completion:)"))
        #expect(try await INVoiceShortcutCenter.shared.voiceShortcut(with: UUID()) == nil)
        #expect(_WebStub.hasWarned("INVoiceShortcutCenter.getVoiceShortcut(with:completion:)"))
        try await INInteraction(intent: INIntent(), response: nil).donate()
        #expect(_WebStub.hasWarned("INInteraction.donate(completion:)"))
        #expect(_WebStub.hasWarned("INInteraction.donate(completion:)"))
    }
}
