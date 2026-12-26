// Probe, not for main: on main as it stands, does a view that reads a focused value and also sets
// one inside its own body settle, or does it keep invalidating itself until the update scheduler
// gives up? Asked about an outside pull request's fix; this checks the bug by behaviour, with
// none of that pull request's code.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
extension FocusedValues {
    @Entry var probeDocumentTitle: String?
}

/// Reads the title and, inside the same body, publishes one from a button below it.
private struct TitleReaderAboveItsWriter: View {
    @FocusedValue(\.probeDocumentTitle) private var title
    var body: some View {
        VStack {
            let _ = title
            Text("Hi")
            Button("One") {}.focusedValue(\.probeDocumentTitle, "draft")
        }
    }
}

/// The same reader and writer as siblings: the writer is not rebuilt when the reader updates.
private struct TitleReader: View {
    @FocusedValue(\.probeDocumentTitle) private var title
    let seen: Seen
    var body: some View {
        let _ = seen.titles.append(title ?? "none")
        return Text("Hi")
    }
}

private final class Seen { var titles: [String] = [] }

@Suite struct FocusedValueLoopProbe {
    private static let font = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)

    @MainActor private static func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [RecordedTextEngine.key(font: font, width: nil, string: "Hi"): .init(width: 16, height: 16, firstBaseline: 13, lastBaseline: 13)])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }

    @MainActor static func showReaderAboveItsWriter() {
        let runtime = runtime(TitleReaderAboveItsWriter())
        _ = runtime.moveFocus(forward: true)
        runtime.layout(in: CGSize(width: 200, height: 100))
    }

    /// Expected to fail on main if the loop is real: the child process traps on the scheduler's
    /// 1000-pass limit. If main already settles, the process exits cleanly and this test fails.
    @Test func aReaderAboveItsOwnWriterTrapsOnMain() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            await MainActor.run { FocusedValueLoopProbe.showReaderAboveItsWriter() }
        }
        if let result {
            let stderr = String(decoding: result.standardErrorContent, as: UTF8.self)
            print("probe child stderr: \(stderr.suffix(400))")
            #expect(stderr.contains("updates keep invalidating nodes"))
        }
    }

    /// Control: a reader beside the writer settles and follows focus.
    @Test @MainActor func aReaderBesideTheWriterSettles() {
        let seen = Seen()
        let runtime = Self.runtime(VStack {
            TitleReader(seen: seen)
            Button("One") {}.focusedValue(\.probeDocumentTitle, "draft")
        })
        #expect(runtime.moveFocus(forward: true))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(seen.titles.last == "draft")
        #expect(seen.titles.count < 10)
    }
}
#endif
