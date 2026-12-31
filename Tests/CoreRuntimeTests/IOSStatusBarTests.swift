// The iOS navigation bar under a status bar (iOS 27.2, a 375 pt phone with 20 and an iPhone 17
// with 62): the bar starts at the safe area, 54 high (106.5 with a large title); in a window
// without one it starts 10 lower.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSStatusBarTests {
    private let size = CGSize(width: 375, height: 667)

    private func mount<V: View>(top: CGFloat, _ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.safeAreaInsets = EdgeInsets(top: top, leading: 0, bottom: 0, trailing: 0)
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func rows(_ mode: NavigationBarItem.TitleDisplayMode) -> some View {
        List { Text("Row")._probe("row"); Text("Next") }.navigationTitle("Title").navigationBarTitleDisplayMode(mode)
    }

    private func titleY(_ runtime: Runtime) -> CGFloat? {
        for command in runtime.render(scale: 2).commands {
            if case .drawText("Title", _, let origin, _) = command { return origin.y }
        }
        return nil
    }

    /// Apple's first cell, 56 high: 109 and 126.5 under 20, 151 under 62, 99 and 116.5 with none.
    @Test func theFirstRowSitsWhereApplesDoes() throws {
        for (top, inline, large) in [(0, 99, 116.5), (20, 109, 126.5), (62, 151, 168.5)] as [(CGFloat, CGFloat, CGFloat)] {
            #expect(mount(top: top, NavigationStack { rows(.inline) }).probeFrames["row"]?.midY == inline + 28, "inline under \(top)")
            #expect(mount(top: top, NavigationStack { rows(.large) }).probeFrames["row"]?.midY == large + 28, "large under \(top)")
        }
    }

    /// Apple's inline title is centred 22 below the status bar, 32 below a bare window's edge.
    @Test func theTitleMovesWithTheBar() throws {
        let bare = try #require(titleY(mount(top: 0, NavigationStack { rows(.inline) })))
        #expect(try #require(titleY(mount(top: 20, NavigationStack { rows(.inline) }))) == bare + 10)
        #expect(try #require(titleY(mount(top: 62, NavigationStack { rows(.inline) }))) == bare + 52)
    }

    /// A safe area that arrives or goes after the first layout moves the bar too.
    @Test func theBarFollowsAChangedSafeArea() {
        let runtime = mount(top: 0, NavigationStack { rows(.inline) })
        runtime.safeAreaInsets.top = 20
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row"]?.midY == CGFloat(137))
        runtime.safeAreaInsets.top = 0
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row"]?.midY == CGFloat(127))
    }

    /// A stack in a tab reaches the status bar; one under other content does not.
    @Test func onlyAStackAtTheSafeAreaLosesTheGap() {
        let tabs = mount(top: 20, TabView { NavigationStack { rows(.inline) }.tabItem { Text("One") } })
        #expect(tabs.probeFrames["row"]?.midY == CGFloat(137))
        let below = mount(top: 20, VStack(spacing: 0) { Color.red.frame(height: 100); NavigationStack { rows(.inline) } })
        #expect(below.probeFrames["row"]?.midY == CGFloat(247))
    }
}
#endif
