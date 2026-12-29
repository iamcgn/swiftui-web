// The iOS bottom tab bar is as wide as its tabs need (iPhone SE simulator: the committed
// ios/tabs/basic and ios/tabs/badges, and one to five tabs measured on iOS 27.0).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct IOSTabBarWidthTests {
    private func bar(tabs count: Int, selected: Int = 0, width: CGFloat = 375) -> (bar: CGRect, pills: [CGRect]) {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.mount(TabView(selection: .constant(selected)) {
            ForEach(0..<count, id: \.self) { index in
                Text("Content").tabItem { Label("Tab", systemImage: "house") }.tag(index)
            }
        })
        runtime.layout(in: CGSize(width: width, height: 667))
        guard let node = runtime.root.descendants(where: { $0 is TabViewNode }).first as? TabViewNode else { return (.zero, []) }
        return (node.bar, node.tabs.map(\.segment))
    }

    @Test func threeTabsKeepTheMeasuredCapsule() {
        // ios/tabs/basic: the capsule 52.5 in from both sides, pills 93.5 wide and 86.25 apart.
        let (bar, pills) = bar(tabs: 3)
        #expect(bar.minX == 52.5 && bar.width == 270)
        #expect(pills.map(\.midX) == [101.25, 187.5, 273.75])
        #expect(pills.allSatisfy { $0.width == 93.5 })
    }

    @Test func fewerTabsMakeANarrowerCapsule() {
        // One pill and its edges; two pills overlapping like three do. Centred in the window.
        let one = bar(tabs: 1)
        #expect(one.bar.width == 97.5 && one.bar.midX == 187.5)
        #expect(one.pills.map(\.midX) == [187.5])
        let two = bar(tabs: 2)
        #expect(two.bar.width == 183.75 && two.bar.midX == 187.5)
        #expect(two.pills[1].midX - two.pills[0].midX == 86.25)
    }

    @Test func fiveTabsFillTheWindowAndNarrowTheirPills() {
        // ios/tabs/badges, ios/tabs/five (iOS 27.2): the capsule 23 in from both sides; the
        // pills overlap by 19.5 at the most, so five are 80.6 wide and 61.1 apart (Apple's
        // labels are 61 to 61.25 apart, the first centred at 65.5).
        let (bar, pills) = bar(tabs: 5, selected: 2)
        #expect(bar.minX == 23 && bar.width == 329)
        #expect(abs(pills[0].width - 80.6) < 0.01)
        #expect(abs(pills[1].midX - pills[0].midX - 61.1) < 0.01)
        #expect(abs(pills[0].midX - 65.5) < 0.5 && abs(pills[4].midX - 309.75) < 0.5)
        #expect(abs(pills[2].midX - 187.5) < 0.01)
    }

    @Test func fourTabsOverlapMoreAndKeepTheirWidth() {
        // ios/tabs/four (iOS 27.2): four full pills do not fit, so they close up (Apple's
        // labels are 77 apart, the pill still 93.5); they narrow only past the most they may
        // overlap, as a narrower window shows.
        let geometry = TabViewNode.bottomBarGeometry(count: 4, labelWidth: 30, windowWidth: 375)
        #expect(geometry.barWidth == 329)
        #expect(geometry.pillWidth == 93.5 && abs(geometry.pitch - 231.5 / 3) < 0.01)
        let narrow = TabViewNode.bottomBarGeometry(count: 4, labelWidth: 30, windowWidth: 320)
        #expect(abs(narrow.pillWidth - narrow.pitch - 19.5) < 0.01)
        #expect(abs(2 * 2 + narrow.pillWidth + 3 * narrow.pitch - 274) < 0.01)
        // A wider window holds them at their own width.
        let wide = TabViewNode.bottomBarGeometry(count: 4, labelWidth: 30, windowWidth: 430)
        #expect(wide.pillWidth == 93.5 && wide.pitch == 86.25)
    }

    @Test func theLongestLabelWidensEveryPill() {
        // "Notifications" (63.5 wide at 10 pt medium) makes each of three pills 101.5 wide.
        let geometry = TabViewNode.bottomBarGeometry(count: 3, labelWidth: 63.5, windowWidth: 375)
        #expect(geometry.pillWidth == 101.5)
        #expect(abs(geometry.pitch - 94.25) < 0.01)
        #expect(abs(geometry.barWidth - 294) < 0.01)
    }
}
