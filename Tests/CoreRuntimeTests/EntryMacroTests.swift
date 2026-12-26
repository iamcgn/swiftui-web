// Phase 8 step 6, sw-entry-macro: `@Entry` on EnvironmentValues, FocusedValues and Transaction
// extensions, and focused values following keyboard focus.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
extension EnvironmentValues {
    @Entry var accentWord: String = "plain"
    @Entry var entryDepth: Int = 1
    // A non-Sendable class and a closure: Harbour's `ErrorHandler` and `PresentIndicatorAction`.
    @Entry var entryCounter: EntryCounter = EntryCounter()
    @Entry var entryAction: (String) -> Void = { _ in }
    // Optionals with no initializer default to nil (Mlem's `@Entry var postContext: Post?`).
    @Entry var entryContext: String?
    @Entry var entryHandler: ((Int) -> Void)?
    // No type written: it comes from the default (IcySky's `@Entry public var hideMoreActions = false`).
    @Entry var entryInferredFlag = false
    @Entry var entryInferredCount = 2
    @Entry var entryInferredName = "fresh"
    @Entry var entryInferredCounter = EntryCounter()
}

/// A non-Sendable class an `@Entry` defaults to.
final class EntryCounter { var count = 0 }

extension FocusedValues {
    @Entry var selectedName: String?
    @Entry var counter: Binding<Int>?
}

extension Transaction {
    @Entry var tracksCompletion: Bool = false
}

@MainActor private final class Log { var seen: [String] = [] }
@Observable private final class Model { var count = 3 }

private struct Reader: View {
    @Environment(\.accentWord) private var word
    @Environment(\.entryDepth) private var depth
    let log: Log
    var body: some View {
        let _ = log.seen.append("\(word) \(depth)")
        return Text("Hi")
    }
}

private struct Watcher: View {
    @FocusedValue(\.selectedName) private var name
    @FocusedBinding(\.counter) private var counter
    let log: Log
    var body: some View {
        let _ = log.seen.append("name=\(name ?? "none") counter=\(counter.map(String.init) ?? "none")")
        return Text("Hi")
    }
}

/// A view that reads a focused value and publishes one itself below: updating it updates the
/// publisher, which must not invalidate the reader again when the value is unchanged.
private struct PublishingWatcher: View {
    @FocusedValue(\.selectedName) private var name
    let log: Log
    var body: some View {
        let _ = log.seen.append("name=\(name ?? "none")")
        return Button("Own") {}.focusedValue(\.selectedName, "own")
    }
}

/// An observable object published by type (OscarWeather's `@FocusedValue(NowPresentationCoordinator.self)`).
@Observable private final class Coordinator { var tab = "forecast"; init(_ tab: String) { self.tab = tab } }

private struct CoordinatorWatcher: View {
    @FocusedValue(Coordinator.self) private var coordinator
    let log: Log
    var body: some View {
        let _ = log.seen.append("tab=\(coordinator?.tab ?? "none")")
        return Text("Hi")
    }
}

@Suite @MainActor struct EntryMacroTests {
    private static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [RecordedTextEngine.key(font: Self.body, width: nil, string: "Hi"): .init(width: 16, height: 16, firstBaseline: 13, lastBaseline: 13)])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    @Test func entriesWithNoTypeWrittenTakeTheirDefaultsType() {
        var values = EnvironmentValues()
        #expect(values.entryInferredFlag == false && values.entryInferredCount == 2 && values.entryInferredName == "fresh")
        values.entryInferredFlag = true
        values.entryInferredCount = 7
        #expect(values.entryInferredFlag && values.entryInferredCount == 7)
        let counter = EntryCounter()
        values.entryInferredCounter = counter
        #expect(values.entryInferredCounter === counter && EnvironmentValues().entryInferredCounter !== counter)
    }

    @Test func environmentAndTransactionEntries() {
        var values = EnvironmentValues()
        #expect(values.accentWord == "plain" && values.entryDepth == 1)
        values.accentWord = "bold"
        #expect(values.accentWord == "bold")
        // A non-Sendable default compiles in the Swift 6 mode and is made afresh for each read, as on Apple.
        let first = EnvironmentValues().entryCounter
        first.count = 5
        #expect(EnvironmentValues().entryCounter.count == 0)
        var said: [String] = []
        values.entryAction = { said.append($0) }
        values.entryAction("hi")
        EnvironmentValues().entryAction("unheard")
        #expect(said == ["hi"])
        let log = Log()
        _ = runtime(Reader(log: log).environment(\.entryDepth, 4).environment(\.accentWord, "deep"))
        #expect(log.seen.last == "deep 4")
        #expect(values.entryContext == nil && values.entryHandler == nil)
        values.entryContext = "post"
        #expect(values.entryContext == "post")
        var transaction = Transaction()
        #expect(!transaction.tracksCompletion)
        transaction.tracksCompletion = true
        #expect(transaction.tracksCompletion)
    }

    @Test func focusedValuesFollowFocus() {
        let log = Log()
        let model = Model()
        let runtime = runtime(VStack {
            Watcher(log: log)
            Button("One") {}.focusedValue(\.selectedName, "one").focusedValue(\.counter, Binding(get: { model.count }, set: { model.count = $0 }))
            Button("Two") {}.focusedValue(\.selectedName, "two")
        }.focusedSceneValue(\.selectedName, "scene"))
        // Nothing focused: the scene value shows.
        #expect(log.seen.last == "name=scene counter=none")
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "name=one counter=3")
        #expect(runtime.focusedValues.counter?.wrappedValue == 3)
        runtime.focusedValues.counter?.wrappedValue = 5
        #expect(model.count == 5)
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "name=two counter=none")
    }

    @Test func aReaderThatPublishesBelowSettles() {
        let log = Log()
        let runtime = runtime(PublishingWatcher(log: log))
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "name=own")
        let reads = log.seen.count
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.count == reads)
    }

    @Test func focusedObjectsAreFoundByType() {
        let log = Log()
        let scene = Coordinator("scene"), first = Coordinator("one")
        let none: Coordinator? = nil
        let runtime = runtime(VStack {
            CoordinatorWatcher(log: log)
            Button("One") {}.focusedValue(first)
            Button("Two") {}.focusedValue(none)
        }.focusedSceneValue(scene))
        // Nothing focused: the scene's object shows.
        #expect(log.seen.last == "tab=scene")
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "tab=one")
        // An optional nil clears the scene's object while its view has focus.
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(log.seen.last == "tab=none")
    }
}
#endif
