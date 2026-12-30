// The colours emitted where they were a few levels off Apple's, too few for the pixel tests.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ColourValueTests {
    private func commands<V: View>(_ view: V, iOS: Bool = false) -> [DisplayCommand] {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2).commands
    }

    /// `ios/drawing/shadow-bases`: a translucent colour's drop shadow is masked out under the
    /// colour on an iPhone as on a Mac; an opaque colour's is not.
    @Test(arguments: [false, true]) func aTranslucentFillHidesItsShadow(iOS: Bool) {
        func masks(_ color: Color) -> Int {
            commands(Rectangle().fill(color.shadow(.drop(radius: 3, y: 4))), iOS: iOS).filter { if case .beginMask = $0 { true } else { false } }.count
        }
        #expect(masks(Color.blue.opacity(0.4)) == 1)
        #expect(masks(.blue) == 0)
    }
}
#endif
