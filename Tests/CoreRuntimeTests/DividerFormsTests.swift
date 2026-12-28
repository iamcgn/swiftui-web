// A divider under a foreground style and a tint (`layout/divider-forms`, Docs/elements/Layout.md).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct DividerFormsTests {
    private func line<V: View>(_ view: V) -> [String] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRect(") }
    }

    /// 18 % of a foreground colour; a tint changes nothing.
    @Test func aDividerTakesAForegroundStyleAndNoTint() {
        #expect(line(Divider().frame(width: 100).foregroundStyle(Color(red: 1, green: 0, blue: 0))) == ["fillRect(50, 49.5, 100, 1) #FF0000@0.18"])
        #expect(line(Divider().frame(width: 100).tint(.red)) == ["fillRect(50, 49.5, 100, 1) #000000@\(25.0 / 255)"])
    }
}
#endif
