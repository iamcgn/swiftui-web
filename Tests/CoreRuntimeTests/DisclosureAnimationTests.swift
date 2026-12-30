// Phase 8 step 6, sw-disclosure: the row's press animates the expansion (the group grows while
// the content fades in) (Docs/elements/DisclosureGroup.md).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Observable private final class Model { var expanded = false }

private struct Group: View {
    let model: Model
    var body: some View {
        VStack(spacing: 0) {
            DisclosureGroup("Details", isExpanded: Binding(get: { model.expanded }, set: { model.expanded = $0 })) {
                Color.red.frame(width: 40, height: 40)._probe("inside")
            }
            ._probe("group")
            Text("Below")._probe("below")
        }
    }
}

@Suite @MainActor struct DisclosureAnimationTests {
    private static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)

    @Test func pressingTheRowAnimatesTheExpansion() {
        let model = Model()
        let runtime = Runtime()
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for word in ["Details", "Below"] {
            entries[RecordedTextEngine.key(font: Self.body, width: nil, string: word)] = .init(width: 40, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.mount(Group(model: model))
        runtime.layout(in: CGSize(width: 200, height: 200))
        let collapsed = runtime.probeFrames["below"]!
        let row = runtime.probeFrames["group"]!
        // One chevron at rest, both while the group changes over (they crossfade).
        func chevrons() -> Int { runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("strokePath(") }.count }
        #expect(chevrons() == 1)
        runtime.pointerDown(at: CGPoint(x: row.minX + 20, y: row.midY))
        runtime.pointerUp(at: CGPoint(x: row.minX + 20, y: row.midY))
        runtime.layout(in: CGSize(width: 200, height: 200))
        // The binding flipped under an animation: the group is 40 taller (its frames tween), the
        // content is uncovered from the top at full strength and the chevrons crossfade.
        #expect(model.expanded && runtime.isAnimating)
        #expect(runtime.probeFrames["group"]!.height == row.height + 40)
        _ = runtime.advanceAnimations(elapsed: 0.1)
        #expect(chevrons() == 2)
        let commands = runtime.render(scale: 2).commands.map(\.description)
        // The content's own clip is 40 tall; the one that uncovers it starts at the same top and is shorter.
        let clips = commands.filter { $0.hasPrefix("clipRect(80, 101.5, 40, ") }
        let heights = clips.compactMap { Double($0.dropFirst("clipRect(80, 101.5, 40, ".count).dropLast()) }
        #expect(heights.count == 2 && heights.max() == 40 && (heights.min() ?? 40) < 40, "\(commands)")
        #expect(commands.contains { $0.contains("#FF383C") && !$0.contains("opacity") }, "\(commands)")
        _ = runtime.advanceAnimations(elapsed: 2)
        #expect(!runtime.isAnimating && chevrons() == 1)
        // Closing takes the content away at once; the group's end moves up with the animation.
        withAnimation(.linear(duration: 1)) { model.expanded = false }
        runtime.layout(in: CGSize(width: 200, height: 200))
        _ = runtime.advanceAnimations(elapsed: 0.1)
        #expect(runtime.isAnimating && !runtime.render(scale: 2).commands.map(\.description).contains { $0.contains("#FF383C") })
        _ = runtime.advanceAnimations(elapsed: 2)
        model.expanded = true
        runtime.layout(in: CGSize(width: 200, height: 200))
        // A binding changed outside a transaction snaps.
        model.expanded = false
        runtime.layout(in: CGSize(width: 200, height: 200))
        #expect(!runtime.isAnimating && runtime.probeFrames["below"]!.minY == collapsed.minY && runtime.probeFrames["group"]!.height == row.height)
    }

    /// iOS 27.2: the content is uncovered and goes as on macOS; the one chevron turns.
    @Test func onIOSTheChevronTurns() {
        let model = Model()
        let runtime = Runtime()
        runtime.mount(DisclosureGroup(isExpanded: Binding(get: { model.expanded }, set: { model.expanded = $0 })) {
            Color.red.frame(width: 40, height: 40)
        } label: { Color.gray.frame(width: 40, height: 16) }.environment(\.platformProfile, .iOS))
        let size = CGSize(width: 200, height: 200)
        runtime.layout(in: size)
        withAnimation(.linear(duration: 1)) { model.expanded = true }
        runtime.layout(in: size)
        _ = runtime.advanceAnimations(elapsed: 0.5)
        let opening = runtime.render(scale: 2).commands.map(\.description)
        let shown = opening.compactMap { command -> Double? in
            guard command.hasPrefix("clipRect("), let height = command.dropLast().split(separator: " ").last else { return nil }
            return Double(height)
        }
        #expect(shown.contains(20) && shown.contains(40) && !opening.contains { $0.hasPrefix("beginGroup(") }, "\(opening)")
        #expect(opening.filter { $0.hasPrefix("strokePath(") }.count == 1)
        _ = runtime.advanceAnimations(elapsed: 2)
        withAnimation(.linear(duration: 1)) { model.expanded = false }
        runtime.layout(in: size)
        _ = runtime.advanceAnimations(elapsed: 0.1)
        #expect(!runtime.render(scale: 2).commands.map(\.description).contains { $0.hasPrefix("clipRect(") })
        // At rest the two chevrons as measured; half way one arm stands upright over the tip, the other lies level.
        func points(_ turn: Double) -> [CGPoint] {
            _DisclosureChevronShape.trailingPath(maxX: 100, midY: 10, turn: turn).elements.compactMap {
                switch $0 { case .move(let p), .line(let p): return p; default: return nil }
            }
        }
        #expect(points(0) == [CGPoint(x: 93, y: 5.25), CGPoint(x: 98, y: 10.25), CGPoint(x: 93, y: 15.25)])
        #expect(points(1) == [CGPoint(x: 89.5, y: 8.25), CGPoint(x: 94.25, y: 13.75), CGPoint(x: 99, y: 8.25)])
        let half = points(0.5)
        #expect(half[1].x > 94.5 && half[1].y > 10.25 && abs(half[0].x - half[1].x) < 0.5 && abs(half[2].y - half[1].y) < 0.5, "\(half)")
    }
}
#endif
