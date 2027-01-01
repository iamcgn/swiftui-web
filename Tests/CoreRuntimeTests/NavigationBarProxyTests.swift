// SwiftUI's iOS navigation bar follows UIKit's appearance proxy, as on a phone: EasyCrypto gives
// `UINavigationBar.appearance()` white title attributes and a dark appearance background and
// draws its bars with a SwiftUI NavigationStack, whose titles then read white on the dark bar.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import SwiftUIWebUIKit
import UIKitWebCore

#if !os(WASI)
@Suite @MainActor struct NavigationBarProxyTests {
    private static let headline = ResolvedFont(family: "system", size: 17, weight: .semibold, italic: false, textStyle: .headline, profile: "iOS")
    private static let largeTitle = ResolvedFont(family: "system", size: 34, weight: .bold, italic: false, textStyle: .largeTitle, weightOverridden: true, profile: "iOS")
    private static let body = ResolvedFont(family: "system", size: 17, weight: .regular, italic: false, textStyle: .body, profile: "iOS")

    private func runtime<V: View>(_ view: V) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        entries[RecordedTextEngine.key(font: Self.largeTitle, width: nil, string: "Markets")] = .init(width: 130, height: 48.5, firstBaseline: 35.5, lastBaseline: 35.5)
        entries[RecordedTextEngine.key(font: Self.headline, width: nil, string: "Markets")] = .init(width: 66, height: 24.5, firstBaseline: 18, lastBaseline: 18)
        entries[RecordedTextEngine.key(font: Self.body, width: nil, string: "Coins")] = .init(width: 45, height: 24.5, firstBaseline: 18, lastBaseline: 18)
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.hostPlatformProfile = .iOS
        UIKitScene.shared.removeAllWindows()
        runtime.mount(view)
        _SwiftUISceneWindow.install(for: runtime)
        runtime.layout(in: CGSize(width: 320, height: 480))
        return runtime
    }

    /// The colour of the first text `word` is drawn in.
    private func ink(_ r: Runtime, _ word: String) -> String? {
        r.render(scale: 2).commands.map(\.description).first { $0.hasPrefix("drawText(\"\(word)\"") }.flatMap { c in c.range(of: "#").map { String(c[$0.lowerBound...].prefix(7)) } }
    }

    @Test func theTitlesTakeTheProxysColours() {
        defer {
            _UIAppearanceRegistry.shared.removeAll()
            UIKitScene.shared.removeAllWindows()
        }
        let plain = runtime(NavigationStack { Text("Coins").navigationTitle("Markets") })
        #expect(ink(plain, "Markets") == "#000000", "no proxy: the primary colour")
        UINavigationBar.appearance().largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().titleTextAttributes = [.foregroundColor: UIColor.white]
        let large = runtime(NavigationStack { Text("Coins").navigationTitle("Markets") })
        #expect(ink(large, "Markets") == "#FFFFFF", "the large title")
        let inline = runtime(NavigationStack { Text("Coins").navigationTitle("Markets").navigationBarTitleDisplayMode(.inline) })
        #expect(ink(inline, "Markets") == "#FFFFFF", "the inline title")
        #expect(ink(inline, "Coins") == "#000000", "the content keeps its colour")
    }

    @Test func anAppearanceObjectColoursTheBar() {
        defer {
            _UIAppearanceRegistry.shared.removeAll()
            UIKitScene.shared.removeAllWindows()
        }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(red: 0, green: 0, blue: 0.2, alpha: 1)
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        let r = runtime(NavigationStack { Text("Coins").navigationTitle("Markets") })
        #expect(ink(r, "Markets") == "#FFFFFF")
        let fills = r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRect(") }
        #expect(fills.contains { $0.contains("#000033") }, "\(fills)")
    }
}
#endif
