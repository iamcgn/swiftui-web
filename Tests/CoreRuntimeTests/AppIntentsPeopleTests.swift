// AppIntents people, payments and donations (sw-frameworks): a person known only by a handle
// shows that handle; handles, labels and pictures keep what the app gave them; a payment method
// and an image round-trip; and donations are kept for the page's life, so deleting the ones that
// match an intent type, an entity or an identifier leaves the rest.
import Testing
import Foundation
import SwiftUI
import AppIntents
#if os(Linux)
import WebFoundation   // LocalizedStringResource
#endif

#if !os(WASI)
private struct Room: AppEntity {
    let id: String
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Room" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: id)) }
    static var defaultQuery: RoomQuery { RoomQuery() }
}

private struct RoomQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Room] { identifiers.map(Room.init(id:)) }
}

private struct LightsIntent: AppIntent {
    static var title: LocalizedStringResource { "Lights" }
    @Parameter(title: "Room") var room: Room
    func perform() async throws -> some IntentResult { .result() }
}

private struct NoteIntent: AppIntent {
    static var title: LocalizedStringResource { "Note" }
    func perform() async throws -> some IntentResult { .result() }
}

private struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NoteIntent(), phrases: ["Note in \(.applicationName)"])
    }
    static var negativePhrases: NegativeAppShortcutPhrases {
        NegativeAppShortcutPhrases(phrases: ["Delete a note in \(.applicationName)"])
    }
}

@Suite struct AppIntentsPeopleTests {
    @Test func aPersonShowsTheirNameOrHowToReachThem() throws {
        let email = IntentPerson.Handle(emailAddress: "sam@example.com", label: .work)
        #expect(email.value == .emailAddress("sam@example.com") && email.label == .work)
        #expect(IntentPerson.Handle(phoneNumber: "555-0100").value == .phoneNumber("555-0100"))
        #expect(IntentPerson.Handle(applicationDefined: "@sam", label: .custom("Club")).label?.rawValue == "Club")
        #expect(IntentPerson.Handle(.phoneNumber("1"), label: .mobile).label == .mobile)

        let stranger = IntentPerson(handle: email)
        #expect(stranger.identifier == .unknown && stranger.name == .unknown)
        #expect(stranger.displayRepresentation.title.key == "sam@example.com")

        let picture = DisplayRepresentation.Image(url: URL(string: "https://example.com/sam.png")!, width: 40, height: 40)
        let sam = IntentPerson(identifier: .contact("1"), name: .displayName("Sam"), image: picture)
        #expect(sam.displayRepresentation.title.key == "Sam")
        #expect(sam.displayRepresentation.image == picture && picture.width == 40)
        #expect(IntentPerson.ParameterMode(rawValue: "email") == .email)

        let copy = try JSONDecoder().decode(IntentPerson.self, from: JSONEncoder().encode(sam))
        #expect(copy == sam)
    }

    @Test func aPaymentMethodAndAConfirmationVerbKeepWhatTheyWereGiven() {
        let card = IntentPaymentMethod(type: .credit, name: "Travel card", identificationHint: "1234")
        #expect(card.paymentType == .credit && card.name == "Travel card" && card.identificationHint == "1234")
        _ = [ConfirmationActionName.call, .do, .filter, .find, .get, .open, .request, .search, .toggle, .view]
        #expect(Shortcuts.negativePhrases.phrases == ["Delete a note in ${applicationName}"])
    }

    @Test func donationsAreKeptUntilDeleted() async throws {
        let manager = IntentDonationManager.shared
        let lights = IntentDonationMatchingPredicate.intentType(LightsIntent.self)
        let notes = IntentDonationMatchingPredicate.intentType(NoteIntent.self)
        try await manager.deleteDonations(matching: lights)
        try await manager.deleteDonations(matching: notes)

        let kitchen = LightsIntent()
        kitchen.room = Room(id: "kitchen")
        let hall = LightsIntent()
        hall.room = Room(id: "hall")
        let kitchenDonation = try await manager.donate(intent: kitchen)
        try await hall.donate()
        let note = try await manager.donate(intent: NoteIntent(), result: .result())
        #expect(manager._donationCount(matching: lights) == 2 && manager._donationCount(matching: notes) == 1)

        let kitchenRoom = EntityIdentifier(for: Room(id: "kitchen"))
        #expect(manager._donationCount(matching: .entityIdentifier(kitchenRoom)) == 1)
        try await manager.deleteDonations(matching: .intentType(LightsIntent.self, entityIdentifier: kitchenRoom))
        #expect(manager._donationCount(matching: lights) == 1)
        #expect(manager._donationCount(matching: .donationIdentifier(kitchenDonation)) == 0)
        try await manager.deleteDonations(matching: .entityIdentifier(EntityIdentifier(for: Room(id: "hall"))))
        #expect(manager._donationCount(matching: lights) == 0)
        try await manager.deleteDonations(matching: .donationIdentifiers([note]))
        #expect(manager._donationCount(matching: notes) == 0)
    }
}
#endif
