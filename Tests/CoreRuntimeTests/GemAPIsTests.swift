// The APIs Gem (a wallet app) reaches for: `searchFocused`, which ties a focus state to the
// search field; SwiftData's `ModelConfiguration(url:)`; and Translation re-exporting the
// platform's Foundation, so a file that imports only Translation sees NSCache.
import Testing
import SwiftUI
import SwiftData
import Translation
import SwiftUIWebHeadless

@Suite struct GemAPIsTests {
    @Test func aConfigurationForAFileTakesItsNameOrTheFilesStem() {
        let url = URL(fileURLWithPath: "/tmp/stores/Gem.sqlite")
        #expect(ModelConfiguration("Wallets", url: url, cloudKitDatabase: .none).name == "Wallets")
        #expect(ModelConfiguration(url: url).name == "Gem")
        #expect(ModelConfiguration(url: URL(fileURLWithPath: "/tmp/stores/archive.v2.store")).name == "archive.v2")
    }

    @Test func translationReExportsFoundation() {
        // NSCache and NSNumber come in through `import Translation` (Gem's price cache).
        final class Key {}
        let key = Key()
        let cache = NSCache<Key, NSNumber>()
        cache.setObject(NSNumber(value: 3), forKey: key)
        #expect(cache.object(forKey: key)?.intValue == 3)
    }

    @Test func anAttributedSubstringFindsTextInItsOwnRange() throws {
        let string = AttributedString("Send BTC to bob, then send ETH")
        let first = try #require(string.range(of: "send", options: .caseInsensitive))
        #expect(String(string[first].characters) == "Send")
        let tail = string[first.upperBound...]
        let second = try #require(tail.range(of: "SEND", options: .caseInsensitive))
        #expect(String(string[second].characters) == "send")
        #expect(second.lowerBound > first.upperBound)
        #expect(tail.range(of: "doge") == nil)
    }
}

#if !os(WASI)
@MainActor private final class FocusLog { var entries: [String] = [] }

private struct FocusedSearch: View {
    let log: FocusLog
    @State private var query = ""
    @FocusState private var focused: Bool
    var body: some View {
        NavigationStack {
            List {
                Button("Focus") { focused = true }._probe("focus")
                Text(focused ? "On" : "Off")
            }
            .searchable(text: $query, prompt: "Find")
            .searchFocused($focused)
            .onChange(of: focused) { log.entries.append(focused ? "on" : "off") }
        }
    }
}

private enum Field: Hashable { case search, other }

private struct FocusedSearchEquals: View {
    let log: FocusLog
    @State private var query = ""
    @FocusState private var field: Field?
    var body: some View {
        NavigationStack {
            List {
                Button("Focus") { field = .search }._probe("focus")
            }
            .searchable(text: $query, prompt: "Find")
            .searchFocused($field, equals: .search)
            .onChange(of: field) { log.entries.append(field.map { "\($0)" } ?? "nil") }
        }
    }
}

@Suite @MainActor struct SearchFocusedTests {
    private static let body = ResolvedFont(family: "system", size: 17, weight: .regular, italic: false, textStyle: .body, profile: "iOS")
    private static let medium = ResolvedFont(family: "system", size: 17, weight: .medium, italic: false, textStyle: .body, weightOverridden: true, profile: "iOS")   // a search field's text
    private let size = CGSize(width: 320, height: 480)

    private func runtime<V: View>(_ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for word in ["Focus", "On", "Off", "Find", "Cancel"] {
            entries[RecordedTextEngine.key(font: Self.body, width: nil, string: word)] = .init(width: 40, height: 24.5, firstBaseline: 18.5, lastBaseline: 18.5)
            entries[RecordedTextEngine.key(font: Self.medium, width: nil, string: word)] = .init(width: 40, height: 24.5, firstBaseline: 18.5, lastBaseline: 18.5)
        }
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func field(_ runtime: Runtime) -> SemanticsNode? { runtime.semanticsTree().first { $0.role == .textField } }
    private func cancel(_ runtime: Runtime) -> SemanticsNode? { runtime.semanticsTree().first { $0.role == .button && $0.label == "Cancel" } }
    private func press(_ runtime: Runtime, _ point: CGPoint) {
        runtime.pointerDown(at: point)
        runtime.pointerUp(at: point)
        runtime.layout(in: size)
    }
    private func press(_ runtime: Runtime, _ node: SemanticsNode) { press(runtime, CGPoint(x: node.frame.midX, y: node.frame.midY)) }

    @Test func pressingTheFieldSetsTheStateAndCancelClearsIt() throws {
        let log = FocusLog()
        let runtime = runtime(FocusedSearch(log: log))
        #expect(cancel(runtime) == nil)
        press(runtime, try #require(field(runtime)))
        #expect(log.entries == ["on"])
        press(runtime, try #require(cancel(runtime)))
        #expect(log.entries == ["on", "off"])
        #expect(cancel(runtime) == nil)
    }

    @Test func settingTheStatePresentsTheSearch() throws {
        let log = FocusLog()
        let runtime = runtime(FocusedSearch(log: log))
        let focus = try #require(runtime.probeFrames["focus"])
        press(runtime, CGPoint(x: focus.midX, y: focus.midY))
        #expect(log.entries == ["on"])
        #expect(cancel(runtime) != nil)
    }

    @Test func anOptionalStateTakesTheValueAndReturnsToNil() throws {
        let log = FocusLog()
        let runtime = runtime(FocusedSearchEquals(log: log))
        press(runtime, try #require(field(runtime)))
        #expect(log.entries == ["search"])
        press(runtime, try #require(cancel(runtime)))
        #expect(log.entries == ["search", "nil"])
        let focus = try #require(runtime.probeFrames["focus"])
        press(runtime, CGPoint(x: focus.midX, y: focus.midY))
        #expect(log.entries == ["search", "nil", "search"])
        #expect(cancel(runtime) != nil)
    }
}
#endif
