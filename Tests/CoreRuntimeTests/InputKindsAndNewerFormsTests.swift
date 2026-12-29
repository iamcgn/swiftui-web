// More forms from the coverage scan's missing keys: gestures limited to kinds of input, the
// aligned ignoresSafeArea, the document launch title and subtitle, hinge contexts, alignment
// merging, optional anchor sources and corner insets.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct InputKindsAndNewerFormsTests {
    final class Log { var events: [String] = [] }

    private let size = CGSize(width: 200, height: 200)

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    private func tap(_ r: Runtime, _ type: PointerType, at point: CGPoint = CGPoint(x: 100, y: 100), time: Double) {
        r.pointerDown(at: point, type: type, time: time)
        r.pointerUp(at: point, time: time + 0.05)
        r.layout(in: size)
    }

    @Test func aTapLimitedToTouchesIgnoresTheMouse() {
        let log = Log()
        let r = runtime(Color.red.frame(width: 200, height: 200).onTapGesture(inputKinds: .directTouch) { _ in log.events.append("tap") })
        tap(r, .mouse, time: 0)
        #expect(log.events.isEmpty)
        tap(r, .touch, time: 1)
        #expect(log.events == ["tap"])
        tap(r, .pen, time: 2)
        #expect(log.events == ["tap"])
    }

    /// #1201: a pinch limited to a trackpad ignores two fingers on the screen, and one limited
    /// to the screen ignores the trackpad; a pinch whose source the host does not give reaches either.
    @Test func aPinchLimitedToAnInputKindTakesOnlyIt() {
        func pinches(_ kinds: GestureInputKinds, directTouch: Bool?) -> Int {
            let log = Log()
            let r = runtime(Color.red.frame(width: 200, height: 200)
                .gesture(MagnifyGesture(inputKinds: kinds).onChanged { _ in log.events.append("pinch") }))
            let point = CGPoint(x: 100, y: 100)
            for (phase, scale, time) in [(ContinuousGesturePhase.began, 1.0, 0.0), (.changed, 1.5, 0.05), (.changed, 2.0, 0.1), (.ended, 2.0, 0.15)] {
                if let directTouch {
                    r.pinch(phase, scale: scale, rotation: 0, at: point, time: time, directTouch: directTouch)
                } else {
                    r.pinch(phase, scale: scale, rotation: 0, at: point, time: time)
                }
            }
            return log.events.count
        }
        #expect(pinches(.indirectTouch, directTouch: true) == 0)
        #expect(pinches(.indirectTouch, directTouch: false) > 0)
        #expect(pinches(.directTouch, directTouch: true) > 0)
        #expect(pinches(.directTouch, directTouch: false) == 0)
        #expect(pinches(.indirectTouch, directTouch: nil) > 0)
    }

    @Test func aDragLimitedToPencilsTakesOnlyThePen() {
        let log = Log()
        let r = runtime(Color.red.frame(width: 200, height: 200)
            .gesture(DragGesture(minimumDistance: 5, inputKinds: .pencil).onEnded { _ in log.events.append("drag") }))
        for (type, time) in [(PointerType.mouse, 0.0), (.pen, 1.0)] {
            r.pointerDown(at: CGPoint(x: 50, y: 50), type: type, time: time)
            r.pointerMoved(to: CGPoint(x: 80, y: 50), time: time + 0.05)
            r.pointerMoved(to: CGPoint(x: 120, y: 50), time: time + 0.1)
            r.pointerUp(at: CGPoint(x: 120, y: 50), time: time + 0.15)
            r.layout(in: size)
        }
        #expect(log.events == ["drag"])
        // Every kind, the default, keeps the older gesture.
        #expect(TapGesture(count: 2, inputKinds: .all).count == 2)
        #expect(LongPressGesture(minimumDuration: 1, inputKinds: [.pointer, .directTouch]).inputKinds == [.pointer, .directTouch])
        #expect(MagnifyGesture(inputKinds: .indirectTouch).inputKinds == .indirectTouch)
        #expect(RotateGesture(inputKinds: .pointer).minimumAngleDelta == .degrees(1))
        #expect(SpatialTapGesture(count: 1, coordinateSpace: .local, inputKinds: .pencil).inputKinds == .pencil)
        _ = Color.red.onLongPressGesture(inputKinds: .pointer) {}
    }

    @Test func anAlignedIgnoresSafeAreaPlacesTheViewInTheGrownFrame() {
        func origin(_ alignment: Alignment?) -> CGPoint? {
            let r = Runtime()
            r.safeAreaInsets = EdgeInsets(top: 30, leading: 0, bottom: 10, trailing: 0)
            r.mount(Color.red.frame(width: 50, height: 20)._probe("chip").ignoresSafeArea(.all, edges: .all, alignment: alignment))
            r.layout(in: CGSize(width: 200, height: 100))
            return r.probeFrames["chip"]?.origin
        }
        #expect(origin(.top) == CGPoint(x: 75, y: 0))
        #expect(origin(.bottom) == CGPoint(x: 75, y: 80))
        #expect(origin(.bottomTrailing) == CGPoint(x: 150, y: 80))
        // Without an alignment the view stays centred in the safe frame (30 to 90).
        #expect(origin(nil) == CGPoint(x: 75, y: 50))
    }

    @Test func aLaunchTitleAndSubtitleReplaceAndAddToTheLaunchView() {
        let view = DocumentLaunchView(Text("Notes"), for: [.plainText], backgroundStyle: .blue) {
            DefaultDocumentGroupLaunchActions()
        } onDocumentOpen: { _ in EmptyView() }
            .documentLaunchTitle(Text("Journal"))
            .documentLaunchSubtitle(Text("Your daily pages"))
        let r = Runtime()
        r.textEngine = MonospaceTextEngine()
        r.mount(view)
        r.layout(in: CGSize(width: 320, height: 480))
        let labels = r.semanticsTree().map(\.label)
        #expect(labels.contains("Journal") && labels.contains("Your daily pages") && !labels.contains("Notes"))
    }

    @Test func aPageReportsNoHinge() {
        let log = Log()
        let r = runtime(VStack {
            Text("on").onHingeChange { old, new in log.events.append("\(old.hinge == nil) \(new.hinge == nil)") }
            Text("off").onHingeChange(isEnabled: false) { _, _ in log.events.append("off") }
        })
        r.layout(in: size)
        #expect(log.events == ["true true"])
        #expect(DeviceHinge.Status.closed != .fullyOpen && PresentationPlacement.leading != .trailing)
        _ = Text("sheet").presentationPlacement(.center)
    }

    @Test func alignmentsMergeExplicitValuesByTheirRules() {
        #expect(HorizontalAlignment.leading.combineExplicit([10, nil, 20]) == 15)
        #expect(VerticalAlignment.center.combineExplicit([CGFloat?]([4, 8, 12])) == 8)
        #expect(VerticalAlignment.firstTextBaseline.combineExplicit([12, 9, nil]) == 9)
        #expect(VerticalAlignment.lastTextBaseline.combineExplicit([12, 9]) == 12)
        #expect(HorizontalAlignment.center.combineExplicit([CGFloat?]([nil])) == nil)
    }

    @Test func cornerInsetsGrowEdgeInsetsByTheDeeperCorner() {
        let corners = RectangleCornerInsets(topLeading: CGSize(width: 4, height: 6), topTrailing: CGSize(width: 2, height: 10),
                                            bottomLeading: CGSize(width: 8, height: 1), bottomTrailing: .zero)
        let grown = EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1).inset(by: corners)
        #expect(grown == EdgeInsets(top: 11, leading: 9, bottom: 2, trailing: 3))
        #expect(EdgeInsets().inset(by: corners, edges: .top) == EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
    }

    @Test func anOptionalAnchorSourceMakesAnOptionalAnchor() {
        let present = Anchor<CGRect?>.Source(Anchor<CGRect>.Source.bounds)
        let absent = Anchor<CGRect?>.Source(nil as Anchor<CGRect>.Source?)
        let frame = CGRect(x: 10, y: 20, width: 30, height: 40)
        let toRoot = CGAffineTransform(translationX: frame.minX, y: frame.minY)
        #expect(present.make(frame.size, toRoot).rootValue == frame)
        #expect(present.make(frame.size, toRoot).value(in: toRoot) == CGRect(x: 0, y: 0, width: 30, height: 40))
        #expect(absent.make(frame.size, toRoot).rootValue == nil)
    }
}
#endif
