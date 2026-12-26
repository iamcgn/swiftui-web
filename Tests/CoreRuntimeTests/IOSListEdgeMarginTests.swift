// An iOS list set in from the window's edge gives up side margin (ios/list/inset-margins,
// iOS 27.2): each side keeps max(8, 16 − its distance from the window's edge).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSListEdgeMarginTests {
    private func rowX<V: View>(_ view: V, iOS: Bool = true) throws -> (minX: CGFloat, maxX: CGFloat) {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        runtime.layout(in: CGSize(width: 320, height: 200))
        let frame = try #require(runtime.probeFrames["row"])
        return (frame.minX, frame.maxX)
    }

    private var row: some View { Color.clear.frame(maxWidth: .infinity).frame(height: 10)._probe("row") }

    /// A form's row content is 36 in at the window's edge (16 to the card, 20 inside it); the
    /// card's 16 shrinks by the form's own distance from the edge, down to 8.
    @Test func aFormGivesUpMarginAsItMovesIn() throws {
        for (padding, leading) in [(0.0, 36.0), (4, 36), (8, 36), (12, 40), (16, 44), (40, 68)] {
            let x = try rowX(Form { row }.padding(.horizontal, padding))
            #expect(abs(x.minX - leading) < 0.01, "padding \(padding): \(x)")
            #expect(abs(x.maxX - (320 - leading)) < 0.01, "padding \(padding): \(x)")
        }
    }

    /// Each side on its own: 30 pt in on the leading side only.
    @Test func eachSideIsItsOwn() throws {
        let x = try rowX(Form { row }.padding(.leading, 30))
        #expect(abs(x.minX - 58) < 0.01 && abs(x.maxX - 284) < 0.01)
    }

    /// A plain list's rows start 16 in at the edge, 8 in once the list is 8 or more from it.
    @Test func aPlainListGivesUpItsContentInset() throws {
        #expect(try rowX(List { row }.listStyle(.plain)).minX.rounded() == 16)
        #expect(try rowX(List { row }.listStyle(.plain).padding(.horizontal, 12)).minX.rounded() == 20)
    }

    /// macOS lists keep their margins wherever they are.
    @Test func macOSListsAreUnchanged() throws {
        let edge = try rowX(List { row }, iOS: false), inset = try rowX(List { row }.padding(.horizontal, 12), iOS: false)
        #expect(abs(inset.minX - edge.minX - 12) < 0.01)
    }
}
#endif
