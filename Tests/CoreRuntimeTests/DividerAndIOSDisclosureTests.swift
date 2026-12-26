// The divider's line (layout/divider, dark/divider, ios/divider/basic, ios/dark/divider) and iOS's
// disclosure group (ios/disclosure/basic, ios/disclosure/form).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct DividerAndIOSDisclosureTests {
    private func runtime<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 600))
        return runtime
    }

    private func gap(_ r: Runtime, _ a: String, _ b: String) throws -> CGFloat {
        let first = try #require(r.probeFrames[a]), second = try #require(r.probeFrames[b])
        return ((second.minY - first.maxY) * 1000).rounded() / 1000
    }

    /// The divider fills its frame: the ink at 25/255 on macOS, UIKit's separator on iOS.
    @Test func aDividerPaintsItsLine() {
        func line(_ r: Runtime) -> [String] {
            r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRect(") }
        }
        let view = Divider().frame(width: 100)
        #expect(line(runtime(view)) == ["fillRect(110, 299.5, 100, 1) #000000@\(25.0 / 255)"])
        #expect(line(runtime(view, dark: true)) == ["fillRect(110, 299.5, 100, 1) #FFFFFF@\(25.0 / 255)"])
        #expect(line(runtime(view, iOS: true)) == ["fillRect(110, 300, 100, 0.5) #3C3C43@\(74.0 / 255)"])
        #expect(line(runtime(view, iOS: true, dark: true)) == ["fillRect(110, 300, 100, 0.5) #545458@0.6"])
    }

    /// iOS (ios/disclosure/basic): the row is the label's height and 4 above and below, as wide
    /// as it is offered, and stands 8 from the next group whatever its label is; the content
    /// follows directly, centred.
    @Test func onIOSADisclosureRowKeepsTheDefaultDistances() throws {
        let r = runtime(VStack(alignment: .leading) {
            Text("A")._probe("text")
            DisclosureGroup("Closed") { Text("Hidden") }._probe("closed")
            DisclosureGroup("Open", isExpanded: .constant(true)) { Text("Shown")._probe("shown") }._probe("open")
        }.padding(), iOS: true)
        let text = try #require(r.probeFrames["text"]), closed = try #require(r.probeFrames["closed"])
        let open = try #require(r.probeFrames["open"]), shown = try #require(r.probeFrames["shown"])
        #expect(closed.width == 288 && closed.height == text.height + 8)
        #expect(try gap(r, "closed", "open") == 8)
        #expect(shown.minY == open.minY + closed.height && shown.midX == 160)
        #expect(open.height == closed.height + shown.height)
        // The chevron is stroked 2 pt at the trailing edge, once per group.
        let strokes = r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("strokePath(") }
        #expect(strokes.count == 2)
    }

    /// iOS (ios/disclosure/form): in a form the label is a row as wide as the content and each
    /// child a row of its own, 20 further in.
    @Test func onIOSADisclosureGroupsChildrenAreRowsFurtherIn() throws {
        let r = runtime(Form {
            DisclosureGroup("Open", isExpanded: .constant(true)) { Text("Shown")._probe("shown") }._probe("open")
            Text("Apple")._probe("row")
        }, iOS: true)
        let shown = try #require(r.probeFrames["shown"]), row = try #require(r.probeFrames["row"])
        #expect(shown.minX == row.minX + 20)
        #expect(shown.minY < row.minY)
    }
}
#endif
