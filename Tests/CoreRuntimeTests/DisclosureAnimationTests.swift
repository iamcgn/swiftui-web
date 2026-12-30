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
        runtime.pointerDown(at: CGPoint(x: row.minX + 20, y: row.midY))
        runtime.pointerUp(at: CGPoint(x: row.minX + 20, y: row.midY))
        runtime.layout(in: CGSize(width: 200, height: 200))
        // The binding flipped under an animation: the group is 40 taller (its frames tween), the
        // content is uncovered from the top at full strength and the chevrons crossfade.
        #expect(model.expanded && runtime.isAnimating)
        #expect(runtime.probeFrames["group"]!.height == row.height + 40)
        _ = runtime.advanceAnimations(elapsed: 0.1)
        let commands = runtime.render(scale: 2).commands.map(\.description)
        // The content's own clip is 40 tall; the one that uncovers it starts at the same top and is shorter.
        let clips = commands.filter { $0.hasPrefix("clipRect(80, 101.5, 40, ") }
        let heights = clips.compactMap { Double($0.dropFirst("clipRect(80, 101.5, 40, ".count).dropLast()) }
        #expect(heights.count == 2 && heights.max() == 40 && (heights.min() ?? 40) < 40, "\(commands)")
        #expect(commands.contains { $0.contains("#FF383C") && !$0.contains("opacity") }, "\(commands)")
        _ = runtime.advanceAnimations(elapsed: 2)
        #expect(!runtime.isAnimating)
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
}
#endif
