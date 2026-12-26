// SwiftUI forms from the coverage scan's missing keys: alerts and dialogs over an optional item
// or error binding, named tasks, swipe actions that report their presentation, AsyncImage over a
// request, and the newer accessibility and system environment values.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

#if !os(WASI)
/// Whether the caller is isolated to the main actor (and, on Apple's platforms, on the main
/// thread too; on Linux the main actor's queue is not served by the main thread).
private func _callerIsOnTheMainActor(_ isolation: isolated (any Actor)? = #isolation) -> Bool {
    #if canImport(Darwin)
    guard Thread.isMainThread else { return false }
    #endif
    return isolation === MainActor.shared
}

@Suite @MainActor struct ItemPresentationAndTaskFormsTests {
    @Observable final class Model: @unchecked Sendable {
        var item: Int?
        var error: Failure?
        var picked: [Int] = []
        var log: [String] = []
        var id = 0
        var swipes: [Bool] = []
    }

    struct Failure: LocalizedError { var errorDescription: String? { "Could not save." } }

    private let size = CGSize(width: 400, height: 300)

    private func runtime<V: View>(_ view: V, iOS: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func press(_ r: Runtime, _ probe: String) throws {
        let frame = try #require(r.probeFrames[probe])
        r.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
        r.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
        r.layout(in: size)
    }

    private func presentedTexts(_ r: Runtime) -> [String] {
        r.presentations.flatMap { $0.content.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString } }
    }

    struct ItemAlert: View {
        let model: Model
        var body: some View {
            Text("root")
                .alert("Delete?", item: Binding(get: { model.item }, set: { model.item = $0 })) { value in
                    Button("Delete \(value)") { model.picked.append(value) }._probe("delete")
                } message: { value in
                    Text("Item \(value) goes for good.")
                }
        }
    }

    @Test func anItemAlertShowsWhileTheItemHoldsAValueAndAnActionClearsIt() throws {
        let model = Model()
        let r = runtime(ItemAlert(model: model))
        #expect(r.probeFrames["delete"] == nil)
        model.item = 7
        r.layout(in: size)
        #expect(presentedTexts(r).contains("Delete?") && presentedTexts(r).contains("Item 7 goes for good."))
        try press(r, "delete")
        #expect(model.picked == [7] && model.item == nil)
        #expect(r.probeFrames["delete"] == nil)
    }

    struct ErrorAlert: View {
        let model: Model
        var body: some View {
            Text("root")
                .alert(error: Binding(get: { model.error }, set: { model.error = $0 })) { Button("OK") {}._probe("ok") }
        }
    }

    @Test func anErrorAlertIsTitledWithTheErrorAndClearsItOnDismissal() throws {
        let model = Model()
        let r = runtime(ErrorAlert(model: model))
        model.error = Failure()
        r.layout(in: size)
        #expect(presentedTexts(r).contains("Could not save."))
        try press(r, "ok")
        #expect(model.error == nil)
    }

    struct ItemDialog: View {
        let model: Model
        var body: some View {
            Text("root")
                .confirmationDialog("Share", item: Binding(get: { model.item }, set: { model.item = $0 }), titleVisibility: .visible) { value in
                    Button("Send \(value)") { model.picked.append(value) }._probe("send")
                }
        }
    }

    @Test func anItemDialogPresentsOverTheItem() throws {
        let model = Model()
        let r = runtime(ItemDialog(model: model), iOS: true)
        model.item = 3
        r.layout(in: size)
        #expect(presentedTexts(r).contains("Send 3"))
        try press(r, "send")
        #expect(model.picked == [3] && model.item == nil)
    }

    struct Named: View {
        let model: Model
        var body: some View {
            VStack {
                Text("a").task(name: "load") { model.log.append("named") }
                Text("b").task(id: model.id, name: "reload") { model.log.append("id \(model.id)") }
            }
        }
    }

    /// Waits for `condition`, up to 30 s (a loaded CI runner gets to the tasks late), and
    /// returns as soon as it holds.
    private func settle(until condition: @escaping @MainActor () -> Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(30))
        while clock.now < deadline {
            if condition() { return }
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    struct NamedThreads: View {
        let model: Model
        var body: some View {
            VStack {
                Text("a").task(name: "load") { model.log.append(_callerIsOnTheMainActor() ? "main" : "off main") }
                Text("b").task(id: model.id, name: "reload") { model.log.append(_callerIsOnTheMainActor() ? "main" : "off main") }
            }
        }
    }

    /// The named forms take their closure with `@_inheritActorContext`, as Apple's do: written
    /// in a view's body, it runs on the main actor. Without it the two closures ran off it at
    /// once and one append to the model could be lost (the flake this test file had).
    @Test func namedTasksRunOnTheBodysActor() async {
        let model = Model()
        _ = runtime(NamedThreads(model: model))
        await settle(until: { model.log.count >= 2 })
        #expect(model.log == ["main", "main"])
    }

    @Test func namedTasksRunAndRestartLikeTheUnnamedOnes() async {
        let model = Model()
        let r = runtime(Named(model: model))
        await settle(until: { Set(model.log).isSuperset(of: ["named", "id 0"]) })
        #expect(Set(model.log) == ["named", "id 0"])
        model.id = 1
        r.layout(in: size)
        await settle(until: { model.log.contains("id 1") })
        #expect(model.log.contains("id 1"))
        if #available(macOS 15.0, *) {
            _ = Color.red.task(name: "work", executorPreference: globalConcurrentExecutor) {}
        }
    }

    struct Swiped: View {
        let model: Model
        var body: some View {
            List {
                ForEach(["Apple", "Banana"], id: \.self) { item in
                    Text(item)._probe(item)
                        .swipeActions {
                            Button("Flag") {}
                        } onPresentationChanged: { model.swipes.append($0) }
                }
            }
            .swipeActionsContainer()
        }
    }

    /// macOS: a trackpad's sideways scroll opens and shuts the row; each reports once.
    @Test func swipeActionsReportWhenTheyComeIntoViewAndGo() throws {
        let model = Model()
        let r = runtime(Swiped(model: model))
        let apple = try #require(r.probeFrames["Apple"])
        func wheel(_ dx: CGFloat) {
            r.scrollWheel(by: CGSize(width: dx, height: 0), at: CGPoint(x: 150, y: apple.midY))
            r.layout(in: size)
            for _ in 0..<4 { _ = r.advanceAnimations(elapsed: 0.1); r.layout(in: size) }
        }
        wheel(-20); wheel(-20)
        #expect(r.probeFrames["Apple"]!.minX < apple.minX, "the row opened")
        #expect(model.swipes.last == true)
        wheel(40)
        #expect(r.probeFrames["Apple"]!.minX == apple.minX, "the row shut")
        #expect(model.swipes.last == false)
        // Each change is reported once: the reports alternate.
        #expect(zip(model.swipes, model.swipes.dropFirst()).allSatisfy { $0 != $1 } && model.swipes.first == true)
    }

    @Test func anAsyncImageOverARequestLoadsItsURL() {
        let url = URL(string: "https://example.com/a.png")!
        #expect(AsyncImage(request: URLRequest(url: url)).url == url)
        #expect(AsyncImage(request: URLRequest(url: url), scale: 2) { $0 } placeholder: { Color.gray }.url == url)
        #expect(AsyncImage(request: nil) { phase in phase.image ?? Image(systemName: "photo") }.url == nil)
        _ = Text("x").asyncImageURLSession(URLSession.shared)
    }

    @Test func theNewerEnvironmentValuesDefaultToOff() {
        var environment = EnvironmentValues()
        #expect(!environment.accessibilityReduceHighlightingEffects)
        #expect(!environment.accessibilityPrefersCrossFadeTransitions && !environment.systemPrefersReducedResourceUsage)
        environment.accessibilityPrefersCrossFadeTransitions = true
        environment.systemPrefersReducedResourceUsage = true
        #expect(environment.accessibilityPrefersCrossFadeTransitions && environment.systemPrefersReducedResourceUsage)
    }
}
#endif
