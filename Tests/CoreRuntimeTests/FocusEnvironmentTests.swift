// `isFocused` follows real focus: a view inside a `focusable` reads `true` while it holds
// focus and `false` once focus moves away; a view outside it never does (Clendar's pinned
// widget row, issue 601).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class FocusLog { var seen: [Bool] = [] }

private struct FocusReader: View {
    @Environment(\.isFocused) private var isFocused
    let log: FocusLog
    var body: some View {
        log.seen.append(isFocused)
        return Color.red.frame(width: 40, height: 20)
    }
}

@Suite @MainActor struct FocusEnvironmentTests {
    @Test func isFocusedFollowsTheNearestFocusableAncestor() throws {
        let inside = FocusLog(), outside = FocusLog()
        let runtime = Runtime()
        runtime.mount(HStack { FocusReader(log: inside).focusable(); FocusReader(log: outside) })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(inside.seen.last == false && outside.seen.last == false)
        let focusable = try #require(runtime.semanticsTree().first { $0.isFocusable })
        runtime.focus(semanticsIdentifier: focusable.identifier)
        runtime.flush()
        #expect(inside.seen.last == true && outside.seen.last == false)
        runtime.focus(semanticsIdentifier: nil)
        runtime.flush()
        #expect(inside.seen.last == false && outside.seen.last == false)
    }
}
#endif
