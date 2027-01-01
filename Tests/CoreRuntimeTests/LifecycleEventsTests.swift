// Phase 8 step 6, sw-lifecycle: onReceive over the Combine-free publishers, the scene phase
// from the host's visibility and focus, onOpenURL and onContinueUserActivity, appear order
// (Docs/elements/Lifecycle.md).
import Testing
import SwiftUI
import WebCombine   // Combine's names: SwiftUI passes on only Published and ObservableObject
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Log { var entries: [String] = [] }

private final class Counter: ObservableObject {
    @Published var count = 0
}

private struct PhaseApp: App {
    @MainActor static let log = Log()
    @Environment(\.scenePhase) var scenePhase
    var body: some Scene {
        WindowGroup { Text("Hi") }
            .onChange(of: scenePhase) { _, phase in
                Self.log.entries.append(phase == .active ? "active" : phase == .inactive ? "inactive" : "background")
            }
    }
}

private final class SceneModel: ObservableObject {
    @Published var count = 0
}

/// Scene `onChange` over an app-level value: both action forms, with and without `initial`.
private struct CountingApp: App {
    @MainActor static let log = Log()
    @StateObject var model = SceneModel()
    var body: some Scene {
        WindowGroup { Text("Hi") }
            .onChange(of: model.count, initial: true) { old, new in Self.log.entries.append("\(old)->\(new)") }
            .onChange(of: model.count) { Self.log.entries.append("changed") }
            .onChange(of: model.count > 1) { _, big in Self.log.entries.append("big \(big)") }
    }
}

/// Scene `onChange` over a value derived from the app's phase.
private struct HiddenApp: App {
    @MainActor static let log = Log()
    @Environment(\.scenePhase) var scenePhase
    var body: some Scene {
        WindowGroup { Text("Hi") }
            .onChange(of: scenePhase == .background) { _, hidden in Self.log.entries.append("hidden \(hidden)") }
    }
}

@Suite @MainActor struct LifecycleEventsTests {
    private static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for word in ["active", "inactive", "background", "Hi"] {
            entries[RecordedTextEngine.key(font: Self.body, width: nil, string: word)] = .init(width: 40, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    @Test func onReceiveDeliversSubjectsNotificationsAndPublishedValues() async {
        let log = Log()
        let subject = PassthroughSubject<Int, Never>()
        let current = CurrentValueSubject<String, Never>("a")
        let counter = Counter()
        let name = Notification.Name("swiftuiweb.test")
        let runtime = runtime(Text("Hi")
            .onReceive(subject) { log.entries.append("subject \($0)") }
            .onReceive(current) { log.entries.append("current \($0)") }
            .onReceive(Just(7)) { log.entries.append("just \($0)") }
            .onReceive(NotificationCenter.default.publisher(for: name)) { log.entries.append("note \($0.name.rawValue)") }
            .onReceive(counter.$count) { log.entries.append("count \($0)") }
            .onReceive(counter.objectWillChange) { _ in log.entries.append("will change") })
        // Subscriptions are made after the mount: the current value and the Just arrive at once.
        #expect(log.entries.contains("current a") && log.entries.contains("just 7") && log.entries.contains("count 0"))
        subject.send(3)
        current.send("b")
        NotificationCenter.default.post(name: name, object: nil)
        counter.count = 5
        await Task.yield()
        await Task.yield()
        #expect(log.entries.contains("subject 3") && log.entries.contains("current b") && log.entries.contains("note swiftuiweb.test"))
        #expect(log.entries.contains("will change") && log.entries.contains("count 5"))
        // Unmounting ends the subscriptions.
        runtime.mount(Text("Hi"))
        runtime.layout(in: CGSize(width: 200, height: 100))
        let before = log.entries.count
        subject.send(4)
        #expect(log.entries.count == before)
    }

    /// #1030: after an update, the values go to the action the view made last, and another
    /// subject in its place is subscribed instead of the old one.
    @Test func onReceiveFollowsTheNewestPublisherAndAction() {
        final class Choice: ObservableObject { @Published var useB = false }
        struct Listener: View {
            let label: String
            let feed: PassthroughSubject<Int, Never>
            let fixed: PassthroughSubject<Int, Never>
            let log: Log
            var body: some View {
                Text("Hi")
                    .onReceive(feed) { log.entries.append("heard \(label) \($0)") }
                    .onReceive(fixed) { log.entries.append("fixed \(label) \($0)") }
            }
        }
        struct Parent: View {
            @ObservedObject var choice: Choice
            let a: PassthroughSubject<Int, Never>, b: PassthroughSubject<Int, Never>, fixed: PassthroughSubject<Int, Never>
            let log: Log
            var body: some View {
                Listener(label: choice.useB ? "B" : "A", feed: choice.useB ? b : a, fixed: fixed, log: log)
            }
        }
        let log = Log()
        let choice = Choice()
        let a = PassthroughSubject<Int, Never>(), b = PassthroughSubject<Int, Never>(), fixed = PassthroughSubject<Int, Never>()
        let runtime = runtime(Parent(choice: choice, a: a, b: b, fixed: fixed, log: log))
        a.send(1)
        fixed.send(1)
        #expect(log.entries == ["heard A 1", "fixed A 1"])
        choice.useB = true
        runtime.layout(in: CGSize(width: 200, height: 100))
        a.send(2)
        b.send(2)
        fixed.send(3)
        #expect(log.entries == ["heard A 1", "fixed A 1", "heard B 2", "fixed B 3"])
    }

    @Test func timersPublishDates() async {
        let log = Log()
        // The runtime stays alive: unmounting cancels the subscription.
        let runtime = runtime(Text("Hi").onReceive(Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()) { _ in log.entries.append("tick") })
        // The main actor may be busy with other suites: wait up to two seconds for two ticks.
        for _ in 0..<50 where log.entries.count < 2 { try? await Task.sleep(nanoseconds: 40_000_000) }
        #expect(log.entries.count >= 2 && runtime.root.isMounted)
    }

    @Test func scenePhaseFollowsVisibilityAndFocus() {
        struct Phase: View {
            @Environment(\.scenePhase) private var phase
            var body: some View { Text(phase == .active ? "active" : phase == .inactive ? "inactive" : "background") }
        }
        let runtime = runtime(Phase())
        func shown() -> String? {
            runtime.render(scale: 2).commands.map(\.description).first { $0.hasPrefix("drawText(") }?.split(separator: "\"").dropFirst().first.map(String.init)
        }
        #expect(shown() == "active")
        runtime.hostIsFocused = false
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(shown() == "inactive" && runtime.scenePhase == .inactive)
        runtime.hostIsVisible = false
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(shown() == "background")
        runtime.hostIsVisible = true
        runtime.hostIsFocused = true
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(shown() == "active")
    }

    /// An app's `onChange(of: scenePhase)` on its window group (SimpleScores saves from the
    /// one-parameter form, which shares the path): it runs as the page is hidden and shown again.
    @Test func aScenesOnChangeOfItsPhaseRuns() {
        PhaseApp.log.entries = []
        _ = PhaseApp._windows()
        let runtime = Runtime()
        runtime.hostIsVisible = false
        runtime.hostIsVisible = true
        runtime.hostIsFocused = false
        #expect(PhaseApp.log.entries == ["background", "active", "inactive"])
        runtime.hostIsFocused = true
    }

    /// A scene's `onChange` runs when its value differs between readings of the app's body
    /// (an app-level state change re-reads it), and on the first reading with `initial`.
    @Test func aScenesOnChangeRunsAsItsValueChangesBetweenReads() {
        CountingApp._resetInstance()
        CountingApp.log.entries = []
        _ = CountingApp._windows()
        #expect(CountingApp.log.entries == ["0->0"])
        _ = CountingApp._windows()
        #expect(CountingApp.log.entries == ["0->0"])
        CountingApp._instance.model.count = 1
        _ = CountingApp._windows()
        #expect(CountingApp.log.entries == ["0->0", "0->1", "changed"])
        CountingApp._instance.model.count = 3
        _ = CountingApp._windows()
        #expect(CountingApp.log.entries == ["0->0", "0->1", "changed", "1->3", "changed", "big true"])
        CountingApp._resetInstance()
    }

    /// The app's `scenePhase` follows the page, so an `onChange` of a value made from it runs
    /// with that value as the page is hidden and shown.
    @Test func aScenesOnChangeSeesTheAppsPhase() {
        HiddenApp.log.entries = []
        _ = HiddenApp._windows()
        let runtime = Runtime()
        runtime.hostIsFocused = false
        runtime.hostIsFocused = true
        HiddenApp.log.entries = []
        runtime.hostIsVisible = false
        runtime.hostIsVisible = true
        runtime.hostIsFocused = false
        #expect(HiddenApp.log.entries == ["hidden true", "hidden false"])
        runtime.hostIsFocused = true
    }

    @Test func urlsAndActivitiesReachTheirHandlers() {
        let log = Log()
        let runtime = runtime(VStack {
            Text("Hi").onOpenURL { log.entries.append("outer \($0.absoluteString)") }
            Text("Hi").onOpenURL { log.entries.append("inner \($0.absoluteString)") }
                .onContinueUserActivity("com.example.view") { log.entries.append("activity \($0.activityType)") }
        })
        runtime.handleOpenURL("https://example.com/#detail")
        #expect(log.entries == ["outer https://example.com/#detail", "inner https://example.com/#detail"])
        let activity = NSUserActivity(activityType: "com.example.view")
        #expect(runtime.continueUserActivity(activity))
        #expect(!runtime.continueUserActivity(NSUserActivity(activityType: "com.example.other")))
        #expect(log.entries.last == "activity com.example.view")
    }

    @Test func childrenAppearBeforeTheirParents() {
        let log = Log()
        _ = runtime(VStack {
            Text("Hi").onAppear { log.entries.append("child") }
        }.onAppear { log.entries.append("parent") })
        #expect(log.entries == ["child", "parent"])
    }
}
#endif
