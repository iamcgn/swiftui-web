// AppIntents' asks of the system are stubs only in a browser and the desktop app
// (Sources/AppIntents/Shortcuts.swift, Intent.swift, UIKitViews.swift), which have no Siri or
// Shortcuts: updating the shortcuts' parameters, donating, the Siri tip and the Shortcuts link
// answer as before, and each warns once in the console.
import Testing
import SwiftUI
import UIKit
import AppIntents
import WebFoundation

#if !os(WASI)
private struct StubDonationIntent: AppIntent {
    static var title: LocalizedStringResource { "Stub" }
    func perform() async throws -> some IntentResult { .result() }
}

private struct StubDonationShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StubDonationIntent(), phrases: ["Stub \(.applicationName)"])
    }
}

@Suite(.serialized) struct AppIntentsStubTests {
    @Test @MainActor func theSiriAndShortcutsCallsWarn() {

        StubDonationShortcuts.updateAppShortcutParameters()
        #expect(StubDonationShortcuts.appShortcuts.count == 1)
        #expect(_WebStub.hasWarned("AppShortcutsProvider.updateAppShortcutParameters()"))

        let donated = StubDonationIntent().donate()
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(donated)) == 1)
        #expect(_WebStub.hasWarned("AppIntent.donate()"))
        let withResult = StubDonationIntent().donate(result: .result())
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(withResult)) == 1)
        #expect(_WebStub.hasWarned("AppIntent.donate(result:)"))
        let managed = IntentDonationManager.shared.donate(intent: StubDonationIntent())
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(managed)) == 1)
        #expect(_WebStub.hasWarned("IntentDonationManager.donate(intent:)"))

        #expect(type(of: SiriTipView(intent: StubDonationIntent()).body) == EmptyView.self)
        #expect(_WebStub.hasWarned("SiriTipView(intent:isVisible:)"))
        #expect(type(of: ShortcutsLink().body) == EmptyView.self)
        #expect(_WebStub.hasWarned("ShortcutsLink(action:)"))

        let tip = SiriTipUIView(style: .dark)
        tip.setIntent(intent: StubDonationIntent())
        #expect(tip.isHidden && tip.intentIdentifier == StubDonationIntent.persistentIdentifier)
        #expect(_WebStub.hasWarned("SiriTipUIView.setIntent(intent:)"))
        let button = ShortcutsUIButton(style: .dark)
        button.addTarget(action: { _ in }, for: .touchUpInside)
        #expect(button.isHidden && button.sizeThatFits(CGSize(width: 200, height: 50)) == .zero)
        #expect(_WebStub.hasWarned("ShortcutsUIButton.addTarget(_:action:for:)"))
        #expect(_WebStub.hasWarned("AppShortcutsProvider.updateAppShortcutParameters()"))
    }

    @Test func theAsyncDonationsWarnToo() async throws {
        let donated = try await StubDonationIntent().donate()
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(donated)) == 1)
        #expect(_WebStub.hasWarned("AppIntent.donate()"))
        let withResult = try await StubDonationIntent().donate(result: .result())
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(withResult)) == 1)
        #expect(_WebStub.hasWarned("AppIntent.donate(result:)"))
        let managed = try await IntentDonationManager.shared.donate(intent: StubDonationIntent())
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(managed)) == 1)
        #expect(_WebStub.hasWarned("IntentDonationManager.donate(intent:)"))
        let managedWithResult = try await IntentDonationManager.shared.donate(intent: StubDonationIntent(), result: .result())
        #expect(IntentDonationManager.shared._donationCount(matching: .donationIdentifier(managedWithResult)) == 1)
        #expect(_WebStub.hasWarned("IntentDonationManager.donate(intent:result:)"))
        #expect(_WebStub.hasWarned("IntentDonationManager.donate(intent:result:)"))
    }
}
#endif
