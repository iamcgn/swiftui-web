// The iOS medium-detent sheet as `ios/sheet/medium` (the iPhone SE on iOS 27.0) measures it: a
// card 8 in from the sides, from 312.5 to 659.5 of the 667 pt window, that is the window-wide
// sheet drawn smaller — its content laid out 375 wide and scaled by 359/375 about the card's
// centre — with a 57 × 4 grabber 5.5 down. Pixels: NativePixelTests `ios/sheet/medium`.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSMediumSheetTests {
    @Observable final class Model { var taps = 0 }

    /// Widths proportional to the point size.
    final class ProportionalTextEngine: TextEngine {
        func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
            let string = runs.map(\.string).joined()
            let size = runs.first?.font.size ?? 17
            let w = CGFloat(string.count) * size * 0.55
            let height = size * 1.3, baseline = size
            let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: w, baseline: baseline, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: w)])
            return TextLayout(size: CGSize(width: w, height: height), firstBaseline: baseline, lastBaseline: baseline, lines: [line])
        }
        func metrics(for font: ResolvedFont) -> FontMetrics { FontMetrics(lineHeight: font.size * 1.3, spacingBelow: 0, spacingAbove: 0, textToText: 0) }
    }

    struct Presenter: View {
        let model: Model
        var detents: Set<PresentationDetent> = [.medium]
        var indicator: Visibility = .visible
        var body: some View {
            Color.white.sheet(isPresented: .constant(true)) {
                Button("Tap") { model.taps += 1 }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .presentationDetents(detents)
                    .presentationDragIndicator(indicator)
            }
        }
    }

    private func runtime(_ view: Presenter, profile: PlatformProfile = .iOS) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = profile
        let runtime = Runtime(environment: environment)
        runtime.textEngine = ProportionalTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 375, height: 667))
        runtime.layout(in: CGSize(width: 375, height: 667))
        return runtime
    }

    @Test func theCardFloatsEightInAndSevenAndAHalfUp() throws {
        let r = runtime(Presenter(model: Model()))
        let sheet = try #require(r.presentations.first)
        #expect(sheet.panel == CGRect(x: 8, y: 312.5, width: 359, height: 347))
        #expect(abs(sheet.floatingContentScale - 359.0 / 375) < 1e-9)
    }

    /// The content is laid out for the window's width (frames stay unscaled, as SwiftUI reports
    /// them) and centred on the card.
    @Test func theContentIsLaidOutWindowWideAboutTheCardsCentre() throws {
        let r = runtime(Presenter(model: Model()))
        let sheet = try #require(r.presentations.first)
        #expect(abs(sheet.contentFrame.width - 375) < 0.01)
        #expect(abs(sheet.contentFrame.height - 347 * 375.0 / 359) < 0.01)
        #expect(abs(sheet.contentFrame.midX - sheet.panel.midX) < 0.01)
        #expect(abs(sheet.contentFrame.midY - sheet.panel.midY) < 0.01)
    }

    @Test func theContentIsDrawnScaledAndTheGrabberIsNot() throws {
        let commands = runtime(Presenter(model: Model())).render(scale: 2).commands.map(\.description)
        let concat = try #require(commands.first { $0.hasPrefix("concat(") })
        #expect(concat.hasPrefix("concat(0.957"))
        // 57 × 4, centred, 5.5 under the card's top; drawn before the content's transform.
        let grabber = try #require(commands.firstIndex { $0.hasPrefix("fillRRect(159, 318, 57, 4) r=2") })
        #expect(grabber < (try #require(commands.firstIndex(of: concat))))
        #expect(commands.contains { $0.hasPrefix("backdropBlur(") })
    }

    @Test func aHiddenIndicatorDrawsNoGrabber() {
        let commands = runtime(Presenter(model: Model(), indicator: .hidden)).render(scale: 2).commands.map(\.description)
        #expect(!commands.contains { $0.hasPrefix("fillRRect(159, 318") })
    }

    /// The button is 28.05 wide at the content's leading edge: on screen it spans 8 ... 34.9,
    /// so a press at x 31 lands on it only through the card's scale.
    @Test func pressesReachTheScaledContent() {
        let model = Model()
        let r = runtime(Presenter(model: model))
        r.pointerDown(at: CGPoint(x: 31, y: 320)); r.pointerUp(at: CGPoint(x: 31, y: 320))
        #expect(model.taps == 1)
        r.pointerDown(at: CGPoint(x: 37, y: 320)); r.pointerUp(at: CGPoint(x: 37, y: 320))
        #expect(model.taps == 1)
    }

    @Observable final class Spot { var location: CGPoint? }

    struct TapPad: View {
        let spot: Spot
        var body: some View {
            Color.white.sheet(isPresented: .constant(true)) {
                Color.red.frame(width: 200, height: 100)
                    .onTapGesture { spot.location = $0 }
                    ._probe("pad")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .presentationDetents([.medium])
            }
        }
    }

    /// #1157: a control in the card hears the press in its own unscaled space, where it is
    /// drawn, not the window point less its unscaled origin.
    @Test func aPressInTheCardHasTheContentsCoordinates() throws {
        let spot = Spot()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = ProportionalTextEngine()
        r.mount(TapPad(spot: spot))
        r.layout(in: CGSize(width: 375, height: 667))
        r.layout(in: CGSize(width: 375, height: 667))
        let sheet = try #require(r.presentations.first)
        let pad = try #require(r.probeFrames["pad"])
        let scale = sheet.floatingContentScale
        #expect(scale < 1)
        let screen = CGPoint(x: 150, y: 360)
        r.pointerDown(at: screen); r.pointerUp(at: screen)
        let expected = CGPoint(x: (screen.x - sheet.panel.midX) / scale + sheet.panel.midX - pad.minX,
                               y: (screen.y - sheet.panel.midY) / scale + sheet.panel.midY - pad.minY)
        let got = try #require(spot.location)
        #expect(abs(got.x - expected.x) < 0.01 && abs(got.y - expected.y) < 0.01, "\(got) \(expected)")
    }

    /// A sheet that offers `large` keeps the full-width card and its content unscaled.
    @Test func theLargeDetentIsNotScaled() throws {
        let r = runtime(Presenter(model: Model(), detents: [.medium, .large]))
        let sheet = try #require(r.presentations.first)
        #expect(sheet.panel == CGRect(x: 0, y: 21, width: 375, height: 646))
        #expect(sheet.floatingContentScale == 1)
        #expect(!r.render(scale: 2).commands.map(\.description).contains { $0.hasPrefix("concat(0.957") })
    }
}
#endif
