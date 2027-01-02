// IntentsUI is a stub only in a browser and the desktop app (Sources/IntentsUI/IntentsUI.swift),
// which have no Siri to hear a phrase: the Add to Siri button and its two sheets are made as
// before, and each warns once in the console.
import Testing
import UIKit
import Intents
import IntentsUI
import WebFoundation

@Suite(.serialized) @MainActor struct IntentsUIStubTests {
    @Test func theButtonAndTheSheetsWarn() {
        let activity = NSUserActivity(activityType: "com.example.stub-phrase")
        activity.suggestedInvocationPhrase = "Stub it"
        let shortcut = INShortcut(userActivity: activity)

        let button = INUIAddVoiceShortcutButton(style: .black)
        button.shortcut = shortcut
        #expect(button.currentTitle == "Add to Siri" && button.style == .black)
        #expect(_WebStub.hasWarned("INUIAddVoiceShortcutButton(style:)"))

        let adder = INUIAddVoiceShortcutViewController(shortcut: shortcut)
        #expect(adder._shortcut == shortcut && adder.modalPresentationStyle == .formSheet)
        #expect(_WebStub.hasWarned("INUIAddVoiceShortcutViewController(shortcut:)"))

        let recorded = INVoiceShortcutCenter.shared._add("Stub it", for: shortcut)
        defer { INVoiceShortcutCenter.shared._remove(recorded.identifier) }
        let editor = INUIEditVoiceShortcutViewController(voiceShortcut: recorded)
        #expect(editor._voiceShortcut === recorded && editor.modalPresentationStyle == .formSheet)
        #expect(_WebStub.hasWarned("INUIEditVoiceShortcutViewController(voiceShortcut:)"))
        #expect(_WebStub.hasWarned("INUIAddVoiceShortcutViewController(shortcut:)"))
    }
}
