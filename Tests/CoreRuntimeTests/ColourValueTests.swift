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

    /// `ios/drawing/shadow-bases`: a gradient's inner shadow is drawn in an iPhone's canvas,
    /// and not in a Mac's.
    @Test(arguments: [false, true]) func aCanvasGradientHasItsInnerShadowOnAPhone(iOS: Bool) {
        let gradient = LinearGradient(colors: [.yellow, .red], startPoint: .leading, endPoint: .trailing)
        let canvas = Canvas { context, _ in
            context.fill(Path(CGRect(x: 10, y: 10, width: 60, height: 40)), with: .style(gradient.shadow(.inner(radius: 4, y: 3))))
        }
        #expect(commands(canvas, iOS: iOS).contains { if case .beginMask = $0 { true } else { false } } == iOS)
    }
}
#endif
