// EventKit and AudioToolbox on the web: the event store answers as a person who declined access
// (not granted, no calendar, a save throws), and system sounds play silently and complete.
import Testing
import EventKit
@testable import AudioToolbox
import AVFAudioHost
import WebFoundation

@Suite struct EventKitAudioToolboxTests {
    final class Answers: @unchecked Sendable { var granted: [Bool] = [] }

    @Test func eventStoreDeclinesAndSavingThrows() async throws {
        let store = EKEventStore()
        let answers = Answers()
        store.requestWriteOnlyAccessToEvents { granted, error in answers.granted.append(granted); #expect(error == nil) }
        store.requestAccess(to: .event) { granted, _ in answers.granted.append(granted) }
        #expect(answers.granted == [false, false])
        #expect(try await store.requestFullAccessToEvents() == false)
        #expect(EKEventStore.authorizationStatus(for: .event) == .denied)
        #expect(store.defaultCalendarForNewEvents == nil && store.calendars(for: .event).isEmpty)

        let event = EKEvent(eventStore: store)
        event.title = "Focus"
        event.startDate = Date(timeIntervalSince1970: 0)
        event.endDate = Date(timeIntervalSince1970: 1500)
        event.isAllDay = false
        event.calendar = store.defaultCalendarForNewEvents
        #expect(event.title == "Focus" && event.endDate.timeIntervalSince(event.startDate) == 1500)
        #expect(throws: EKError.self) { try store.save(event, span: .thisEvent) }

        // A new calendar (Shift's app calendar) takes a source and a colour, and saving it throws.
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = "Clendar"
        calendar.source = store.defaultCalendarForNewEvents?.source
        calendar.cgColor = .init(red: 1, green: 0, blue: 0, alpha: 1)
        #expect(calendar.allowedEntityTypes == .event && calendar.source == nil && calendar.cgColor.alpha == 1)
        #expect(store.sources.isEmpty && store.calendar(withIdentifier: calendar.calendarIdentifier) == nil)
        #expect(throws: EKError.self) { try store.saveCalendar(calendar, commit: true) }
        #expect(Set([calendar, calendar]).count == 1)

        // A query for a range of events (Shift's day view) matches none without access.
        let query = store.predicateForEvents(withStart: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 86_400), calendars: nil)
        #expect(store.events(matching: query).isEmpty)
        var visited = 0
        store.enumerateEvents(matching: query) { _, _ in visited += 1 }
        #expect(visited == 0)
    }

    @Test func systemSoundsCompleteSilently() {
        final class Done: @unchecked Sendable { var count = 0 }
        let done = Done()
        AudioServicesPlaySystemSound(SystemSoundID(1002))
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        AudioServicesPlaySystemSoundWithCompletion(1104) { done.count += 1 }
        AudioServicesPlayAlertSoundWithCompletion(1005) { done.count += 1 }
        #expect(done.count == 2 && kSystemSoundID_Vibrate == 4095)
    }

    final class FakeSound: _AVAudioPlayback {
        var played = 0
        var currentTime: Double = 0
        var duration: Double { 0.2 }
        var volume: Double = 1
        var rate: Double = 1
        var loops = 0
        var isPlaying = false
        var onFinished: (@MainActor () -> Void)?
        func play() { played += 1; isPlaying = true }
        func pause() { isPlaying = false }
        func stop() { isPlaying = false }
    }

    /// A sound registered from the app's file plays through the host each time, its completion
    /// waits for the end, and the vibrate ID and alerts vibrate.
    @Test @MainActor func registeredSoundsPlayTheirFiles() throws {
        final class Log: @unchecked Sendable {
            var sounds: [FakeSound] = []
            var urls: [URL] = []
            var vibrations: [[Int]] = []
            var finished = 0
        }
        let log = Log()
        let makePlayer: (URL) -> (any _AVAudioPlayback)? = { url in
            let sound = FakeSound()
            log.urls.append(url)
            log.sounds.append(sound)
            return sound
        }
        let vibrate: ([Int]) -> Void = { log.vibrations.append($0) }
        let url = try #require(URL(string: "assets/tap.wav"))
        let id = _registerSystemSound(url)
        #expect(id > kSystemSoundID_Vibrate)
        _playSystemSound(id, alert: false, { log.finished += 1 }, makePlayer: makePlayer, vibrate: vibrate)
        _playSystemSound(id, alert: false, nil, makePlayer: makePlayer, vibrate: vibrate)
        // Two plays, two players over the same file; neither has ended yet.
        #expect(log.urls == [url, url] && log.sounds.map(\.played) == [1, 1] && log.finished == 0 && log.vibrations.isEmpty)
        log.sounds[0].onFinished?()
        #expect(log.finished == 1)
        // The vibrate ID and an alert vibrate for 400 ms; a built-in sound finishes at once.
        _playSystemSound(kSystemSoundID_Vibrate, alert: false, { log.finished += 1 }, makePlayer: makePlayer, vibrate: vibrate)
        _playSystemSound(1005, alert: true, nil, makePlayer: makePlayer, vibrate: vibrate)
        #expect(log.vibrations == [[400], [400]] && log.finished == 2 && log.sounds.count == 2)
        // Disposed, the identifier is silent.
        _registeredSystemSounds[id] = nil
        _playSystemSound(id, alert: false, nil, makePlayer: makePlayer, vibrate: vibrate)
        #expect(log.sounds.count == 2)
    }
}
