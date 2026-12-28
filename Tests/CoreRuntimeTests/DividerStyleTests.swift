// A divider under a foreground style or a tint (layout/divider-forms on macOS 27.0.1;
// ios/divider/styled shows iOS 27.2 ignoring both; Docs/elements/Layout.md).
import Testing
import SwiftUI

@Suite @MainActor struct DividerStyleTests {
    private func fills(_ view: some View) -> [String] {
        let runtime = Runtime()
        runtime.mount(view.frame(width: 100, height: 20))
        runtime.layout(in: CGSize(width: 100, height: 20))
        return runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRect") }
    }

    @Test func aForegroundStyleColoursTheLineAndATintDoesNot() {
        let plain = fills(Divider())
        #expect(plain.count == 1)
        #expect(fills(Divider().tint(.red)) == plain)
        let styled = fills(Divider().foregroundStyle(.red))
        #expect(styled.count == 1 && styled != plain, "\(styled) \(plain)")
        #expect(fills(Divider().foregroundColor(.red)) == styled)
    }
}
