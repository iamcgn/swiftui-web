// A press on a slider's thumb grabs it: the value stays until the finger moves, and then moves
// from that value by the share of the travel the finger covers (#1343: on iOS the 37 pt thumb's
// centre is rounded to a whole point, and the press used to map back through a 19 pt inset, a
// step away; #1364: a drag mapped that rounded centre back, so a small move left could raise it). A very fine step draws no
// dots and never converts its step count to an Int that overflows (#1128).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct SliderThumbInputTests {
    private final class Box { var value: Double; init(_ value: Double) { self.value = value } }

    private func mount(_ box: Box, step: Double?, iOS: Bool = true, rightToLeft: Bool = false) -> (Runtime, CGRect) {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if rightToLeft { environment.layoutDirection = .rightToLeft }
        let runtime = Runtime(environment: environment)
        let binding = Binding(get: { box.value }, set: { box.value = $0 })
        if let step {
            runtime.mount(Slider(value: binding, in: 0...1, step: step).frame(width: 100)._probe("slider").frame(width: 320, height: 100, alignment: .topLeading))
        } else {
            runtime.mount(Slider(value: binding, in: 0...1).frame(width: 100)._probe("slider").frame(width: 320, height: 100, alignment: .topLeading))
        }
        runtime.layout(in: CGSize(width: 320, height: 100))
        return (runtime, runtime.probeFrames["slider"]!)
    }

    /// The thumb's drawn centre: the white capsule's midpoint.
    private func thumbCenterX(_ runtime: Runtime, width: CGFloat) -> CGFloat? {
        for command in runtime.render(scale: 2).commands {
            if case .fillRRect(let rect, _, _) = command, rect.width == width { return rect.midX }
        }
        return nil
    }

    @Test func pressingTheThumbCentreKeepsASteppedValue() throws {
        for rightToLeft in [false, true] {
            let box = Box(0.5)
            let (runtime, frame) = mount(box, step: 0.01, rightToLeft: rightToLeft)
            let center = try #require(thumbCenterX(runtime, width: 37))
            #expect(abs(center - (frame.minX + 50.5)) < 1e-9, "\(center) in \(frame)")
            runtime.pointerDown(at: CGPoint(x: center, y: frame.midY))
            #expect(box.value == 0.5)
            runtime.pointerUp(at: CGPoint(x: center, y: frame.midY))
            #expect(box.value == 0.5, "rightToLeft: \(rightToLeft)")
        }
    }

    @Test func aGrabbedThumbFollowsTheFinger() throws {
        for step: Double? in [nil, 0.01] {
            let box = Box(0.5)
            let (runtime, frame) = mount(box, step: step)
            let center = try #require(thumbCenterX(runtime, width: 37))
            // Grabbed off-centre, the thumb moves by what the finger moves: 6.3 pt is a tenth of
            // the 63 pt travel.
            runtime.pointerDown(at: CGPoint(x: center + 10, y: frame.midY))
            #expect(box.value == 0.5)
            runtime.pointerMoved(to: CGPoint(x: center + 16.3, y: frame.midY))
            #expect(abs(box.value - 0.6) < 1e-9, "\(box.value), step \(String(describing: step))")
            runtime.pointerMoved(to: CGPoint(x: center + 3.7, y: frame.midY))
            #expect(abs(box.value - 0.4) < 1e-9, "\(box.value), step \(String(describing: step))")
            // Back where it started, the value is the one it had.
            runtime.pointerMoved(to: CGPoint(x: center + 10, y: frame.midY))
            #expect(box.value == 0.5)
            runtime.pointerUp(at: CGPoint(x: center + 10, y: frame.midY))
        }
    }

    @Test func aSmallDragNeverMovesTheWrongWay() throws {
        for rightToLeft in [false, true] {
            for step: Double? in [nil, 0.01] {
                let box = Box(0.5)
                let (runtime, frame) = mount(box, step: step, rightToLeft: rightToLeft)
                let center = try #require(thumbCenterX(runtime, width: 37))
                runtime.pointerDown(at: CGPoint(x: center, y: frame.midY))
                // A tenth of a point left is under half a step: a stepped value stays, and a
                // continuous one moves the way the finger did (down, or up from the trailing end).
                runtime.pointerMoved(to: CGPoint(x: center - 0.1, y: frame.midY))
                let label = "rightToLeft \(rightToLeft), step \(String(describing: step)): \(box.value)"
                if step != nil {
                    #expect(box.value == 0.5, "\(label)")
                } else {
                    #expect(abs(box.value - (rightToLeft ? 0.5 + 0.1 / 63 : 0.5 - 0.1 / 63)) < 1e-9, "\(label)")
                }
                runtime.pointerMoved(to: CGPoint(x: center + 6.3, y: frame.midY))
                #expect(abs(box.value - (rightToLeft ? 0.4 : 0.6)) < 1e-9, "\(label)")
                runtime.pointerUp(at: CGPoint(x: center + 6.3, y: frame.midY))
            }
        }
    }

    @Test func aPressOnTheTrackStillJumpsThere() {
        let box = Box(0.5)
        let (runtime, frame) = mount(box, step: 0.01)
        // Off the thumb: the track maps with the thumb's half width at each end, as it's drawn.
        runtime.pointerDown(at: CGPoint(x: frame.minX + 18.5 + 63 * 0.9, y: frame.midY))
        #expect(abs(box.value - 0.9) < 1e-9, "\(box.value)")
        runtime.pointerUp(at: CGPoint(x: frame.minX + 18.5 + 63 * 0.9, y: frame.midY))
        // The macOS slider grabs its 20 pt knob the same way.
        let mac = Box(0.5)
        let (macRuntime, macFrame) = mount(mac, step: 0.01, iOS: false)
        let knob = 10 + 80 * 0.5
        macRuntime.pointerDown(at: CGPoint(x: macFrame.minX + knob + 4, y: macFrame.midY))
        #expect(mac.value == 0.5)
        macRuntime.pointerUp(at: CGPoint(x: macFrame.minX + knob + 4, y: macFrame.midY))
    }

    @Test func aVeryFineStepDrawsNoDots() {
        for iOS in [true, false] {
            let fine = Box(0.5), coarse = Box(0.5)
            let (fineRuntime, _) = mount(fine, step: 0.000_000_000_1, iOS: iOS)
            let (coarseRuntime, _) = mount(coarse, step: 0.25, iOS: iOS)
            let fineRects = fineRuntime.render(scale: 2).commands.filter { if case .fillRRect = $0 { return true }; return false }.count
            let coarseRects = coarseRuntime.render(scale: 2).commands.filter { if case .fillRRect = $0 { return true }; return false }.count
            // Track, fill and thumb; the coarse slider adds its five dots.
            #expect(fineRects == 3, "iOS \(iOS)")
            #expect(coarseRects == 3 + 5, "iOS \(iOS)")
        }
        // The tick builder's count is checked before it becomes an Int too.
        let built = Slider(value: .constant(0.5), in: 0...1, step: 0.000_000_000_1, neutralValue: nil, enabledBounds: nil,
                           label: { EmptyView() }, currentValueLabel: { EmptyView() },
                           minimumValueLabel: { EmptyView() }, maximumValueLabel: { EmptyView() },
                           tick: { SliderTick($0) })
        #expect(built.ticks?.isEmpty == true)
    }

    /// slider/sizes (macOS 27.0.1): a mini slider's knob is 16 wide and travels 8 in from each
    /// end; with steps it is 8 wide and travels 4 in. Presses use the same travel.
    @Test func aMiniSliderPressesAlongItsOwnTravel() {
        func press(at x: CGFloat, step: Double?) -> Double {
            let box = Box(0.5)
            let binding = Binding(get: { box.value }, set: { box.value = $0 })
            let runtime = Runtime(environment: EnvironmentValues())
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(Group {
                if let step { Slider(value: binding, in: 0...1, step: step) } else { Slider(value: binding, in: 0...1) }
            }.controlSize(.mini).frame(width: 216, height: 40))
            runtime.layout(in: CGSize(width: 216, height: 40))
            runtime.pointerDown(at: CGPoint(x: x, y: 20)); runtime.pointerUp(at: CGPoint(x: x, y: 20))
            return box.value
        }
        #expect(abs(press(at: 58, step: nil) - 0.25) < 0.0001)
        #expect(press(at: 212, step: 0.01) == 1)
        #expect(abs(press(at: 160, step: 0.01) - 0.75) < 0.0001)
    }
}
#endif
