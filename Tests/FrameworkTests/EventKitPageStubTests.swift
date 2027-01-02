// The event store is a stub only in a page (Sources/EventKit/EventKit.swift): asking for access,
// reading events, calendars and reminders, and saving or removing them warn once in the console,
// and answer as before (not granted, nothing found, `eventStoreNotAuthorized`).
import Testing
import EventKit
import WebFoundation

@Suite struct EventKitPageStubTests {
    final class Answers: @unchecked Sendable { var granted: [Bool] = [] }

    @Test func accessWarnsAndIsNotGranted() async throws {
        let store = EKEventStore()
        let answers = Answers()
        store.requestFullAccessToEvents { granted, _ in answers.granted.append(granted) }
        #expect(_WebStub.hasWarned("EKEventStore.requestFullAccessToEvents(completion:)"))
        store.requestWriteOnlyAccessToEvents { granted, _ in answers.granted.append(granted) }
        #expect(_WebStub.hasWarned("EKEventStore.requestWriteOnlyAccessToEvents(completion:)"))
        store.requestFullAccessToReminders { granted, _ in answers.granted.append(granted) }
        #expect(_WebStub.hasWarned("EKEventStore.requestFullAccessToReminders(completion:)"))
        store.requestAccess(to: .event) { granted, _ in answers.granted.append(granted) }
        #expect(_WebStub.hasWarned("EKEventStore.requestAccess(to:completion:)"))
        #expect(answers.granted == [false, false, false, false])
        let full = try await store.requestFullAccessToEvents()
        let writeOnly = try await store.requestWriteOnlyAccessToEvents()
        let reminders = try await store.requestFullAccessToReminders()
        let any = try await store.requestAccess(to: .reminder)
        #expect(!full && !writeOnly && !reminders && !any)
    }

    @Test func readsWarnAndFindNothing() {
        let store = EKEventStore()
        #expect(store.calendars(for: .event).isEmpty)
        #expect(_WebStub.hasWarned("EKEventStore.calendars(for:)"))
        let predicate = store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 86_400), calendars: nil)
        #expect(store.events(matching: predicate).isEmpty)
        #expect(_WebStub.hasWarned("EKEventStore.events(matching:)"))
        var seen = 0
        store.enumerateEvents(matching: predicate) { _, _ in seen += 1 }
        #expect(seen == 0)
        #expect(_WebStub.hasWarned("EKEventStore.enumerateEvents(matching:using:)"))
        let found = Box()
        store.fetchReminders(matching: store.predicateForReminders(in: nil)) { found.reminders = $0 }
        #expect(found.reminders?.isEmpty == true)
        #expect(_WebStub.hasWarned("EKEventStore.fetchReminders(matching:completion:)"))
    }

    final class Box: @unchecked Sendable { var reminders: [EKReminder]? }

    @Test func savesAndRemovesWarnAndThrow() {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.save(event, span: .thisEvent) }
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.save(event, span: .thisEvent, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.save(_:span:commit:)"))
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.remove(event, span: .thisEvent) }
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.remove(event, span: .thisEvent, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.remove(_:span:commit:)"))
        let reminder = EKReminder(eventStore: store)
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.save(reminder, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.save(_:commit:)"))
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.remove(reminder, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.remove(_:commit:)"))
        let calendar = EKCalendar(for: .event, eventStore: store)
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.saveCalendar(calendar, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.saveCalendar(_:commit:)"))
        #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.removeCalendar(calendar, commit: true) }
        #expect(_WebStub.hasWarned("EKEventStore.removeCalendar(_:commit:)"))
    }
}
