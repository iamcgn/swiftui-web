// The iOS navigation bar over a pushed screen (Docs/elements/iOS.md): the back button that
// pops, the slide of a push and a pop, screens under their own bars, and
// navigationBarBackButtonHidden. Layout against goldens is in GoldenFrameTests (ios/nav/push*).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSNavigationTests {
    private static let body = ResolvedFont(family: "system", size: 17, weight: .regular, italic: false, textStyle: .body, profile: "iOS")
    private static let headline = ResolvedFont(family: "system", size: 17, weight: .semibold, italic: false, textStyle: .headline, profile: "iOS")
    private static let largeTitle = ResolvedFont(family: "system", size: 34, weight: .bold, italic: false, textStyle: .largeTitle, weightOverridden: true, profile: "iOS")

    private func engine() -> RecordedTextEngine {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("Root", 37.0), ("Detail", 46.0), ("Pushed", 57.5)] {
            entries[RecordedTextEngine.key(font: Self.body, width: nil, string: word)] = .init(width: width, height: 24.5, firstBaseline: 18, lastBaseline: 18)
        }
        entries[RecordedTextEngine.key(font: Self.headline, width: nil, string: "Detail")] = .init(width: 48, height: 24.5, firstBaseline: 18, lastBaseline: 18)
        entries[RecordedTextEngine.key(font: Self.largeTitle, width: nil, string: "Settings")] = .init(width: 131, height: 48.5, firstBaseline: 35.5, lastBaseline: 35.5)
        entries[RecordedTextEngine.key(font: Self.headline, width: nil, string: "Settings")] = .init(width: 66, height: 24.5, firstBaseline: 18, lastBaseline: 18)
        return RecordedTextEngine(entries: entries)
    }

    private func runtime<V: View>(_ view: V, profile: PlatformProfile = .iOS, size: CGSize = CGSize(width: 320, height: 480)) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = engine()
        runtime.hostPlatformProfile = profile
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }

    /// The y of the first text drawn in `font`.
    private func commandY(_ commands: [String], font: String) -> Double? {
        guard let command = commands.first(where: { $0.hasPrefix("drawText(") && $0.contains(font) }),
              let range = command.range(of: " at ") else { return nil }
        let coordinates = command[range.upperBound...].split(separator: " ").first?.split(separator: ",") ?? []
        return coordinates.count == 2 ? Double(coordinates[1]) : nil
    }

    private func texts(_ r: Runtime) -> [String] {
        commands(r).compactMap { command in
            guard command.hasPrefix("drawText(\"") else { return nil }
            return String(command.dropFirst(10).prefix { $0 != "\"" })
        }
    }

    /// A settings root with a large title and a titled detail screen.
    private func stack(_ box: _IOSPathBox, detail: @escaping (Int) -> AnyView) -> some View {
        NavigationStack(path: Binding(get: { box.path }, set: { box.path = $0 })) {
            VStack(spacing: 12) {
                Text("Root")._probe("root")
                NavigationLink("Detail", value: 1)._probe("link")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { number in detail(number) }
        }
        ._probe("nav")
    }

    @Test func aDetailLinkPushesLikeAnyOtherLink() {
        let box = _IOSPathBox()
        let r = runtime(NavigationStack(path: Binding(get: { box.path }, set: { box.path = $0 })) {
            NavigationLink("Detail", value: 1).isDetailLink(false)
                .navigationDestination(for: Int.self) { _ in Text("Pushed")._probe("pushed") }
        })
        #expect(texts(r) == ["Detail"])
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 1)
        #expect(texts(r) == ["Pushed"])
    }

    @Test func aPushedScreenGetsABackButtonThatPops() {
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in AnyView(Text("Pushed")._probe("pushed").navigationTitle("Detail")) })
        #expect(!r.semanticsTree().contains { $0.label == "Back" })
        #expect(texts(r) == ["Root", "Detail", "Settings"])
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 1)
        // The detail inherits the large title: its content sits under a 116.5 pt bar, centred.
        #expect(r.probeFrames["pushed"] == CGRect(x: 131.25, y: 286, width: 57.5, height: 24.5))
        #expect(texts(r) == ["Pushed", "Detail"])
        let back = r.semanticsTree().first { $0.label == "Back" }
        #expect(back?.role == .button && back?.frame == CGRect(x: 15.5, y: 10, width: 44, height: 44))
        // The circle where a bar item's glass is, then the chevron in the label colour (iOS 27.2).
        #expect(commands(r).contains { $0.hasPrefix("fillRRect(15.5, 10, 44, 44) r=22 #F6F6F6@0.66") })
        #expect(commands(r).contains { $0.hasPrefix("strokePath(3 elements) w=3") && $0.hasSuffix("#0F0F0F") })
        // Pressing it pops through the binding.
        r.pointerDown(at: CGPoint(x: 32, y: 32)); r.pointerUp(at: CGPoint(x: 32, y: 32))
        #expect(box.path == [])
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 1)
        #expect(texts(r) == ["Root", "Detail", "Settings"])
        #expect(!r.semanticsTree().contains { $0.label == "Back" })
    }

    @Test func aPushSlidesTheNewScreenInOverTheOldOne() {
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in AnyView(Text("Pushed").navigationTitle("Detail")) })
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        #expect(r.isAnimating)
        // Half way (the curve's midpoint): both screens paint, the old one shifted left under a
        // dimming and the new one arriving from the right.
        r.advanceAnimations(elapsed: 0.175)
        let midway = commands(r)
        #expect(texts(r).contains("Root") && texts(r).contains("Pushed"))
        #expect(midway.contains { $0.hasPrefix("clipRect(0, 0, 320, 480)") })
        let shifts = midway.filter { $0.hasPrefix("concat(") }
        #expect(shifts.count == 2, "\(shifts)")
        let dim = midway.first { $0.hasPrefix("fillRect(0, 0, 320, 480) #000000@") } ?? ""
        let dimAlpha = Double(dim.split(separator: "@").last ?? "") ?? 0
        #expect(abs(dimAlpha - 0.05) < 1e-6, "\(dim)")
        // Settled: only the new screen and its bar remain.
        r.advanceAnimations(elapsed: 1)
        #expect(!r.isAnimating)
        #expect(texts(r) == ["Pushed", "Detail"])
        #expect(!commands(r).contains { $0.hasPrefix("concat(") })
        // A pop slides the old screen back out and unmounts it when the slide ends.
        box.path = []
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 0.175)
        #expect(texts(r).contains("Root") && texts(r).contains("Pushed"))
        r.advanceAnimations(elapsed: 1)
        #expect(texts(r) == ["Root", "Detail", "Settings"])
    }

    @Test func screensKeepTheirOwnBars() {
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in
            AnyView(Text("Pushed")._probe("pushed").frame(maxWidth: .infinity, maxHeight: .infinity).navigationTitle("Detail").navigationBarTitleDisplayMode(.inline))
        })
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 1)
        // An inline bar is 64 pt: the content centres below it (ios/nav/push-inline).
        #expect(r.probeFrames["pushed"] == CGRect(x: 131.25, y: 259.75, width: 57.5, height: 24.5))
        // The root keeps its large bar beneath.
        #expect(abs((r.probeFrames["root"]?.minY ?? 0) - (116.5 + (363.5 - 24.5 - 12 - 24.5) / 2)) < 1e-9)
    }

    /// `navigationSubtitle` (ios/nav/subtitle-inline): the inline title drops to 15 pt semibold
    /// and a 12 pt subtitle in the secondary colour sits under it, each centred in the bar.
    @Test func anInlineBarDrawsTheSubtitleUnderTheTitle() throws {
        let inline = commands(runtime(NavigationStack {
            Text("Body").navigationTitle("Detail").navigationSubtitle("3 unread").navigationBarTitleDisplayMode(.inline)
        }))
        #expect(commandY(inline, font: "system 15 w600") == 28.25)
        #expect(commandY(inline, font: "system 12 w400") == 48.25)
        #expect(inline.contains { $0.hasPrefix("drawText(\"3 unread\" system 12 w400") })
        #expect(!inline.contains { $0.contains("system 17 w600") })
        // Without a subtitle the title is the 17 pt one, centred alone.
        let alone = commands(runtime(NavigationStack { Text("Body").navigationTitle("Detail").navigationBarTitleDisplayMode(.inline) }))
        #expect(alone.contains { $0.hasPrefix("drawText(\"Detail\" system 17 w600") })
    }

    /// `navigationSubtitle` under a large title (ios/nav/subtitle): the bar is 22.5 taller, the
    /// title 4.5 lower and the 11 pt medium subtitle's baseline 18 under the title's.
    @Test func aLargeBarGrowsByItsSubtitle() throws {
        let plain = runtime(NavigationStack { List { Text("Row") }.navigationTitle("Settings")._probe("list") }, size: CGSize(width: 320, height: 480))
        let r = runtime(NavigationStack { List { Text("Row") }.navigationTitle("Settings").navigationSubtitle("3 unread")._probe("list") }, size: CGSize(width: 320, height: 480))
        #expect(plain.probeFrames["list"] == CGRect(x: 0, y: 116.5, width: 320, height: 363.5))
        #expect(r.probeFrames["list"] == CGRect(x: 0, y: 139, width: 320, height: 341))
        let titleY = try #require(commandY(commands(r), font: "system 34 w700"))
        #expect(titleY == commandY(commands(plain), font: "system 34 w700")! + 4.5)
        #expect(commandY(commands(r), font: "system 11 w500") == titleY + 18)
        // An empty subtitle is none.
        let empty = runtime(NavigationStack { List { Text("Row") }.navigationTitle("Settings").navigationSubtitle("")._probe("list") }, size: CGSize(width: 320, height: 480))
        #expect(empty.probeFrames["list"] == CGRect(x: 0, y: 116.5, width: 320, height: 363.5))
    }

    /// ios/nav/list-scroll: scrollTo in a list scrolls to the row's cell, as UIKit does, so the
    /// 56 pt cell's top sits under the collapsed bar and its text 15.75 lower.
    @Test func scrollToInAListLandsTheRowsCellUnderTheBar() throws {
        final class Box { var proxy: ScrollViewProxy? }
        let box = Box()
        let size = CGSize(width: 320, height: 400)
        let r = runtime(NavigationStack {
            ScrollViewReader { proxy in
                let _ = (box.proxy = proxy)
                List {
                    ForEach(0..<20, id: \.self) { index in Text("Row")._probe("row\(index)").id(index) }
                }
                .navigationTitle("Settings")
            }
        }, size: size)
        // Row 0's text sits as far into its cell as any row's, and its cell starts the list; the
        // bar collapses by 52.5, so a row whose cell is under the bar has its text 52.5 higher
        // than row 0's was.
        let first = try #require(r.probeFrames["row0"]?.minY)
        #expect(r.probeFrames["row2"]?.minY == first + 112)
        box.proxy?.scrollTo(8, anchor: .top)
        r.layout(in: size)
        r.layout(in: size)   // the collapse the scroll set off
        #expect(r.probeFrames["row8"]?.minY == first - 52.5)
        box.proxy?.scrollTo(3, anchor: .top)
        r.layout(in: size)
        #expect(r.probeFrames["row3"]?.minY == first - 52.5)
    }

    /// ios/nav/subtitle-scroll: the subtitle scrolls with the large title, and the bar
    /// collapses once the content has scrolled both lines away (75 pt, not 52.5).
    @Test func scrollingCollapsesTheLargeTitleAndItsSubtitle() throws {
        let r = runtime(NavigationStack {
            ScrollView {
                VStack(spacing: 0) { ForEach(0..<20, id: \.self) { _ in Text("Root").frame(maxWidth: .infinity).frame(height: 40) } }
            }
            .navigationTitle("Settings")
            .navigationSubtitle("3 unread")
            ._probe("scroll")
        }, size: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 139, width: 320, height: 261))
        let subtitleY = try #require(commandY(commands(r), font: "system 11 w500"))
        // 60 pt is past a bare large title's 52.5 but not past the title and its subtitle.
        r.scrollWheel(by: CGSize(width: 0, height: 60), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 139, width: 320, height: 261))
        #expect(commandY(commands(r), font: "system 11 w500") == subtitleY - 60)
        r.scrollWheel(by: CGSize(width: 0, height: 20), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 64, width: 320, height: 336))
        let collapsed = commands(r)
        #expect(collapsed.contains { $0.hasPrefix("drawText(\"Settings\" system 15 w600") })
        #expect(collapsed.contains { $0.hasPrefix("drawText(\"3 unread\" system 12 w400") })
        #expect(!collapsed.contains { $0.contains("system 34") || $0.contains("system 11 ") })
        r.scrollWheel(by: CGSize(width: 0, height: -200), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 139, width: 320, height: 261))
    }

    @Test func hidingTheBackButtonOnAnUntitledScreenRemovesTheBar() {
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in
            AnyView(Text("Pushed")._probe("pushed").frame(maxWidth: .infinity, maxHeight: .infinity).navigationBarBackButtonHidden())
        })
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        r.advanceAnimations(elapsed: 1)
        #expect(r.probeFrames["pushed"] == CGRect(x: 131.25, y: 227.75, width: 57.5, height: 24.5))
        #expect(!r.semanticsTree().contains { $0.label == "Back" })
        #expect(texts(r) == ["Pushed"])
    }

    @Test func aStackFillsItsProposalOnIOS() {
        let r = runtime(VStack(spacing: 8) { NavigationStack { Text("Root")._probe("small") }._probe("nav"); Text("Root") }, size: CGSize(width: 320, height: 300))
        #expect(r.probeFrames["nav"] == CGRect(x: 0, y: 0, width: 320, height: 267.5))
        #expect(r.probeFrames["small"] == CGRect(x: 141.5, y: 121.5, width: 37, height: 24.5))
    }

    @Test func aNewRootAfterAPopStillPaints() {
        // The gallery mounts fixtures one after another in one runtime (Tier B).
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in AnyView(Text("Pushed").navigationTitle("Detail")) })
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480)); _ = commands(r)
        r.advanceAnimations(elapsed: 1); r.layout(in: CGSize(width: 320, height: 480)); _ = commands(r)
        box.path = []
        r.layout(in: CGSize(width: 320, height: 480)); _ = commands(r)
        r.advanceAnimations(elapsed: 1); r.layout(in: CGSize(width: 320, height: 480)); _ = commands(r)
        #expect(!r.isAnimating)
        r.mount(Text("Pushed"))
        r.advanceAnimations(elapsed: 0.016)
        r.layout(in: CGSize(width: 320, height: 480))
        #expect(texts(r) == ["Pushed"])
    }

    @Test func scrollingCollapsesTheLargeTitle() {
        // ios/nav/scroll: a scroll view of 40 pt rows under a large title.
        let r = runtime(NavigationStack {
            ScrollView {
                VStack(spacing: 0) { ForEach(0..<20, id: \.self) { _ in Text("Root").frame(maxWidth: .infinity).frame(height: 40) } }
            }
            .navigationTitle("Settings")
            ._probe("scroll")
        }, size: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 116.5, width: 320, height: 283.5))
        let titleY = commandY(commands(r), font: "system 34 w700")!
        #expect(!commands(r).contains { $0.hasPrefix("beginFilter(blur") })
        // 40 pt: the bar stays large; the title slides up sharp in its own colour with nothing
        // over it (iOS 27.2; 26.0 blurred it under a tint, see the next test).
        r.scrollWheel(by: CGSize(width: 0, height: 40), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 116.5, width: 320, height: 283.5))
        let sliding = commands(r)
        #expect(!sliding.contains { $0.hasPrefix("fillGradient") })
        #expect(sliding.contains { $0.hasPrefix("drawText(\"Settings\" system 34 w700") && !$0.contains("@") })
        #expect(!sliding.contains { $0.hasPrefix("beginFilter(blur") })
        #expect(!sliding.contains { $0.hasPrefix("backdropBlur") })
        #expect(commandY(sliding, font: "system 34 w700") == titleY - 40)
        // Past the title: the inline bar, the content frame grows and its offset is reduced by
        // the difference, so the rows on screen stay where they were.
        r.scrollWheel(by: CGSize(width: 0, height: 100), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 64, width: 320, height: 336))
        let collapsed = commands(r)
        #expect(collapsed.contains { $0.hasPrefix("drawText(\"Settings\" system 17 w600") })
        #expect(!collapsed.contains { $0.contains("system 34") })
        // The collapsed bar is a material over the top 64 pt with a hairline under it.
        #expect(collapsed.contains { $0.hasPrefix("backdropBlur") })
        #expect(collapsed.contains { $0.hasPrefix("fillRect(0.0, 63.5, 320.0, 0.5") || $0.hasPrefix("fillRect(0, 63.5, 320, 0.5") })
        #expect(!collapsed.contains { $0.hasPrefix("fillGradient") })
        // Back at the top it expands again.
        r.scrollWheel(by: CGSize(width: 0, height: -200), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        #expect(r.probeFrames["scroll"] == CGRect(x: 0, y: 116.5, width: 320, height: 283.5))
    }

    @Test func theDarkCollapsedBarHasItsOwnFillAndHairline() {
        // ios/dark/nav-scroll `row8` (iOS 27.2): black content reads 8 through the bar, and the
        // hairline 33.
        let r = runtime(NavigationStack {
            ScrollView {
                VStack(spacing: 0) { ForEach(0..<20, id: \.self) { _ in Text("Root").frame(maxWidth: .infinity).frame(height: 40) } }
            }
            .navigationTitle("Settings")
        }.environment(\.colorScheme, .dark), size: CGSize(width: 320, height: 400))
        r.scrollWheel(by: CGSize(width: 0, height: 140), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        let collapsed = commands(r)
        #expect(collapsed.contains { $0.hasPrefix("backdropBlur") })
        #expect(collapsed.contains { $0.hasPrefix("fillRect(0") && $0.contains("64") && $0.contains("#0C0C0C@0.69") })
        #expect(collapsed.contains { $0.hasPrefix("fillRect(0") && $0.contains("63.5") && $0.contains("#FFFFFF@\(26.0 / 255)") })
    }

    @Test func thePreviousBaselineKeepsIOS26sGlass() {
        // Fixtures still on the iOS 26.0 goldens (decision 0028): the sliding title blurred
        // under a tint, and the same tint over the collapsed bar.
        let r = runtime(NavigationStack {
            ScrollView {
                VStack(spacing: 0) { ForEach(0..<20, id: \.self) { _ in Text("Root").frame(maxWidth: .infinity).frame(height: 40) } }
            }
            .navigationTitle("Settings")
        }, profile: .iOS26, size: CGSize(width: 320, height: 400))
        r.scrollWheel(by: CGSize(width: 0, height: 40), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        let sliding = commands(r)
        #expect(sliding.contains { $0.hasPrefix("fillGradient") })
        #expect(sliding.contains { $0.hasPrefix("beginFilter(blur(1.5)") })
        r.scrollWheel(by: CGSize(width: 0, height: 100), at: CGPoint(x: 160, y: 200))
        r.layout(in: CGSize(width: 320, height: 400))
        let collapsed = commands(r)
        #expect(collapsed.contains { $0.hasPrefix("fillGradient") })
        #expect(!collapsed.contains { $0.hasPrefix("backdropBlur") })
    }

    @Test func macOSPushesStayInstantWithoutABackButton() {
        let box = _IOSPathBox()
        let r = runtime(stack(box) { _ in AnyView(Text("Pushed").navigationTitle("Detail")) }, profile: .macOS)
        box.path = [1]
        r.layout(in: CGSize(width: 320, height: 480))
        #expect(!r.isAnimating)
        #expect(!r.semanticsTree().contains { $0.label == "Back" })
        #expect(!commands(r).contains { $0.hasPrefix("concat(") })
    }
}

@Observable private final class _IOSPathBox: @unchecked Sendable { var path: [Int] = [] }
#endif
