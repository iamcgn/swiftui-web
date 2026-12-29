// Right-to-left layout (sw-rtl, Docs/elements/Layout.md): the containers are held to goldens in
// GoldenFrameTests (layout/rtl-*); here the controls (measured on a macOS 26.6 golden whose
// control sizes the clone does not model), hit testing through mirrored frames, the scroll
// view's input direction, text alignment and the shape and image behaviours.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct RTLTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)

    private static var entries: [String: RecordedTextEngine.Entry] {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("One", 25.0), ("Three", 36.0), ("A", 9.0), ("B", 9.0)] {
            entries[RecordedTextEngine.key(font: system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
            entries[RecordedTextEngine.key(font: body, width: nil, string: word)] = .init(width: width, height: 18.5, firstBaseline: 14, lastBaseline: 14)
        }
        return entries
    }

    private func runtime<V: View>(_ view: V, size: CGSize = CGSize(width: 300, height: 100)) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: Self.entries)
        runtime.mount(view.environment(\.layoutDirection, .rightToLeft))
        runtime.layout(in: size)
        return runtime
    }

    private func commands(_ runtime: Runtime) -> [String] { runtime.render(scale: 2).commands.map(\.description) }

    private func ltrRuntime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: Self.entries)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 100))
        return runtime
    }

    /// The numbers inside a command's first parentheses ("fillRRect(119, 38, 54, 24) …" → 119, 38, 54, 24).
    private func numbers(_ command: String) -> [Double] {
        let inner = command.split(separator: "(", maxSplits: 1)[1].split(separator: ")", maxSplits: 1)[0]
        return inner.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
    }
    private func x(_ command: String) -> Double { numbers(command)[0] }
    private func width(_ command: String) -> Double { numbers(command)[2] }

    @Test func progressAndSliderFillFromTheTrailingEnd() {
        // The bar's 30 % sits at the right end of the 200 pt track.
        let bar = runtime(ProgressView(value: 0.3).frame(width: 200))
        #expect(commands(bar).last == "fillRRect(190, 46, 60, 8) r=4 #AAAAAA")
        // The slider's knob mirrors its left-to-right position within the control, the filled
        // part runs from the knob to the right end.
        let slider = runtime(Slider(value: .constant(0.3)).frame(width: 200)._probe("slider"))
        let frame = slider.probeFrames["slider"]!
        let ltr = commands(ltrRuntime(Slider(value: .constant(0.3)).frame(width: 200)))
        let rtl = commands(slider)
        // The knob is the last fill (inside its shadow group).
        let ltrKnob = ltr.last { $0.hasPrefix("fillRRect") }!, rtlKnob = rtl.last { $0.hasPrefix("fillRRect") }!
        let ltrKnobCenter = x(ltrKnob) + width(ltrKnob) / 2
        let rtlKnobCenter = x(rtlKnob) + width(rtlKnob) / 2
        #expect(abs(rtlKnobCenter - (frame.minX + frame.maxX - ltrKnobCenter)) < 1e-9, "\(ltrKnob) vs \(rtlKnob)")
        #expect(abs(x(rtl[1]) - rtlKnobCenter) < 1e-9 && abs(x(rtl[1]) + width(rtl[1]) - frame.maxX) < 1e-9, "fill \(rtl[1])")
        // The value grows leftward: a press near the right end is near the minimum.
        var value = 0.3
        let interactive = runtime(Slider(value: Binding(get: { value }, set: { value = $0 })).frame(width: 200)._probe("slider"))
        let track = interactive.probeFrames["slider"]!
        interactive.pointerDown(at: CGPoint(x: track.maxX - 12, y: track.midY))
        interactive.pointerUp(at: CGPoint(x: track.maxX - 12, y: track.midY))
        #expect(value < 0.05, "\(value)")
        interactive.pointerDown(at: CGPoint(x: track.minX + 12, y: track.midY))
        interactive.pointerUp(at: CGPoint(x: track.minX + 12, y: track.midY))
        #expect(value > 0.95, "\(value)")
    }

    @Test func toggleMirrorsLabelAndKnob() {
        let r = runtime(Toggle("One", isOn: .constant(true)).toggleStyle(.switch)._probe("toggle"))
        let frame = r.probeFrames["toggle"]!
        let rtl = commands(r)
        let ltr = commands(ltrRuntime(Toggle("One", isOn: .constant(true)).toggleStyle(.switch)))
        // The switch is left of the label: the text is drawn at the right end of the toggle.
        let text = rtl.first { $0.hasPrefix("drawText") }!
        let textX = Double(text.split(separator: " at ")[1].split(separator: ",")[0])!
        #expect(textX > frame.midX, "\(text) in \(frame)")
        // On: the knob (the last rounded fill) sits at the left end of its track, the mirror of
        // the left-to-right knob within the control.
        let ltrKnob = ltr.last { $0.hasPrefix("fillRRect") }!, rtlKnob = rtl.last { $0.hasPrefix("fillRRect") }!
        let ltrCenter = x(ltrKnob) + width(ltrKnob) / 2, rtlCenter = x(rtlKnob) + width(rtlKnob) / 2
        #expect(abs(rtlCenter - (frame.minX + frame.maxX - ltrCenter)) < 1e-9, "\(ltrKnob) vs \(rtlKnob)")
    }

    /// macOS 27.0.1 under the system's right-to-left setting (layout/rtl-fields): a one-line
    /// field's text ends as far from the right edge as it starts from the left left to right.
    @Test func aMacFieldsTextEndsAtTheRight() {
        func textX(_ runtime: Runtime) -> Double {
            let text = commands(runtime).first { $0.hasPrefix("drawText") }!
            return Double(text.split(separator: " at ")[1].split(separator: ",")[0])!
        }
        let field = TextField("One", text: .constant("Three")).frame(width: 200)._probe("f")
        let ltr = ltrRuntime(field), rtl = runtime(field)
        let ltrFrame = ltr.probeFrames["f"]!, rtlFrame = rtl.probeFrames["f"]!
        // "Three" is 36 wide: it ends as far from the right as it starts from the left.
        #expect(abs((textX(rtl) + 36 - rtlFrame.minX) - (rtlFrame.width - (textX(ltr) - ltrFrame.minX))) < 0.01, "\(commands(ltr)) \(commands(rtl))")
    }

    /// macOS 27.0.1, layout/rtl-controls and layout/rtl-radio: the pop-up button and the segments
    /// sit left of the label, the chevrons at the button's left, a radio button right of its
    /// title. The segments run from the right, as under the system's right-to-left setting
    /// (layout/rtl-fields; the environment-forced layout/rtl-controls keeps them left to right).
    @Test func pickersMirrorTheirControls() {
        let menu = runtime(Picker("One", selection: .constant(1)) { Text("A").tag(1); Text("B").tag(2) }._probe("picker"))
        let frame = menu.probeFrames["picker"]!
        let menuCommands = commands(menu)
        let button = menuCommands.first { $0.hasPrefix("fillRRect") }!
        let labelX = Double(menuCommands[0].split(separator: " at ")[1].split(separator: ",")[0])!
        #expect(x(button) + width(button) < labelX && labelX < frame.maxX, "\(menuCommands)")
        let chevrons = menu.render(scale: 2).commands.compactMap { command -> CGRect? in
            if case .strokePath(let path, _, _) = command { return path.boundingRect }
            return nil
        }
        #expect(chevrons.count == 1 && chevrons[0].minX == x(button) + 11 && chevrons[0].width == 5.75, "\(chevrons)")

        var selection = 1
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let segmented = runtime(Picker("One", selection: binding) { Text("A").tag(1); Text("B").tag(2) }.pickerStyle(.segmented)._probe("picker"))
        let fills = commands(segmented).filter { $0.hasPrefix("fillRRect") }
        // The track, then the selected first segment at the track's right end.
        guard fills.count >= 2 else { Issue.record("\(commands(segmented))"); return }
        #expect(x(fills[1]) + width(fills[1]) == x(fills[0]) + width(fills[0]), "\(commands(segmented))")
        // A press in the left half selects the second option.
        let track = CGRect(x: x(fills[0]), y: numbers(fills[0])[1], width: width(fills[0]), height: numbers(fills[0])[3])
        segmented.pointerDown(at: CGPoint(x: track.minX + 6, y: track.midY)); segmented.pointerUp(at: CGPoint(x: track.minX + 6, y: track.midY))
        #expect(selection == 2)

        let radio = runtime(Picker("One", selection: .constant(1)) { Text("A").tag(1); Text("B").tag(2) }.pickerStyle(.radioGroup).labelsHidden()._probe("picker"))
        let radioCommands = commands(radio)
        let group = radio.probeFrames["picker"]!
        let circles = radio.render(scale: 2).commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }
        guard let circle = circles.first, let title = radioCommands.first(where: { $0.hasPrefix("drawText") }) else {
            Issue.record("\(radioCommands)"); return
        }
        let titleX = Double(title.split(separator: " at ")[1].split(separator: ",")[0])!
        #expect(circle.minX > titleX && abs(circle.maxX - group.maxX) < 1e-9, "\(circles) \(radioCommands) in \(group)")
    }

    /// layout/rtl-stroked: a shape made by `stroke(style:)` mirrors as its base does.
    @Test func strokedShapesMirror() {
        struct Wedge: Shape {
            func path(in rect: CGRect) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: rect.minX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)); path.addLine(to: CGPoint(x: rect.minX + 10, y: rect.maxY))
                return path
            }
        }
        func points(_ runtime: Runtime) -> [CGFloat] {
            for command in runtime.render(scale: 2).commands {
                if case .strokePath(let path, _, _) = command { return [path.boundingRect.minX, path.currentPoint!.x] }
            }
            return []
        }
        let view = Wedge().stroke(lineWidth: 2).fill(.red).frame(width: 40, height: 20)._probe("wedge")
        let rtl = runtime(view), ltr = ltrRuntime(view)
        let frame = rtl.probeFrames["wedge"]!
        // The last point is 10 in from the left edge, and from the right one when mirrored.
        #expect(points(ltr) == [ltr.probeFrames["wedge"]!.minX, ltr.probeFrames["wedge"]!.minX + 10])
        #expect(points(rtl) == [frame.minX, frame.maxX - 10])
    }

    /// iOS 27.2, ios/dark/rtl-controls: the stepper's plus is on the left and increments there;
    /// the switch's capsule starts at its frame's left edge as it does left to right.
    @Test func iOSStepperAndSwitchRightToLeft() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        environment.layoutDirection = .rightToLeft
        var value = 3
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(VStack {
            Stepper(value: Binding(get: { value }, set: { value = $0 })) { EmptyView() }.labelsHidden()._probe("stepper")
            Toggle(isOn: .constant(true)) { EmptyView() }.labelsHidden()._probe("toggle")
        })
        runtime.layout(in: CGSize(width: 320, height: 300))
        let stepper = runtime.probeFrames["stepper"]!, toggle = runtime.probeFrames["toggle"]!
        let all = runtime.render(scale: 2).commands
        let capsule = all.map(\.description).filter { $0.hasPrefix("fillRRect") }.first { abs(numbers($0)[1] - toggle.minY) < 1 }!
        #expect(x(capsule) == toggle.minX && width(capsule) == 63, "\(capsule) in \(toggle)")
        runtime.pointerDown(at: CGPoint(x: stepper.minX + 20, y: stepper.midY)); runtime.pointerUp(at: CGPoint(x: stepper.minX + 20, y: stepper.midY))
        #expect(value == 4)
        runtime.pointerDown(at: CGPoint(x: stepper.maxX - 20, y: stepper.midY)); runtime.pointerUp(at: CGPoint(x: stepper.maxX - 20, y: stepper.midY))
        #expect(value == 3)
    }

    @Test func pressesLandOnMirroredFrames() {
        var pressed: [String] = []
        let r = runtime(HStack(spacing: 10) {
            Button("A") { pressed.append("A") }.buttonStyle(.plain)._probe("a")
            Button("B") { pressed.append("B") }.buttonStyle(.plain)._probe("b")
        })
        let a = r.probeFrames["a"]!, b = r.probeFrames["b"]!
        #expect(a.minX > b.maxX)   // A is on the right
        r.pointerDown(at: CGPoint(x: a.midX, y: a.midY)); r.pointerUp(at: CGPoint(x: a.midX, y: a.midY))
        r.pointerDown(at: CGPoint(x: b.midX, y: b.midY)); r.pointerUp(at: CGPoint(x: b.midX, y: b.midY))
        #expect(pressed == ["A", "B"])
    }

    @Test func horizontalScrollStartsAtTheTrailingEndAndSwipesNaturally() {
        let r = runtime(ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(0..<6) { index in Color.red.frame(width: 50, height: 40)._probe("s\(index)") }
            }
        }.frame(width: 180, height: 60)._probe("scroll"), size: CGSize(width: 200, height: 80))
        let scroll = r.probeFrames["scroll"]!
        // The first element is at the right end, the last cut off to the left.
        #expect(r.probeFrames["s0"]!.maxX == scroll.maxX && r.probeFrames["s5"]!.minX == scroll.maxX - 300)
        // A leftward wheel (the way a reader of right-to-left text moves on) reveals the left end.
        r.scrollWheel(by: CGSize(width: -60, height: 0), at: CGPoint(x: scroll.midX, y: scroll.midY))
        r.layout(in: CGSize(width: 200, height: 80))
        #expect(r.probeFrames["s0"]!.maxX == scroll.maxX + 60)
        // Scrolling back past the start clamps at the trailing end.
        r.scrollWheel(by: CGSize(width: 200, height: 0), at: CGPoint(x: scroll.midX, y: scroll.midY))
        r.layout(in: CGSize(width: 200, height: 80))
        #expect(r.probeFrames["s0"]!.maxX == scroll.maxX)
    }

    @Test func textAlignmentFollowsTheDirection() {
        var environment = EnvironmentValues()
        #expect(environment._resolvedTextAlignment == 0)
        environment.layoutDirection = .rightToLeft
        #expect(environment._resolvedTextAlignment == 1)
        environment.multilineTextAlignment = .trailing
        #expect(environment._resolvedTextAlignment == 0)
        environment.multilineTextAlignment = .center
        #expect(environment._resolvedTextAlignment == 0.5)
    }

    @Test func alignmentCanFollowEachParagraphsWritingDirection() {
        let text = "Hello\n\u{05E9}\u{05DC}\u{05D5}\u{05DD} world\n123"
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.startIndex..<$0.endIndex }
        var environment = EnvironmentValues()
        // The layout-based default aligns every paragraph to the layout's leading side.
        #expect(lines.map(environment._lineAlignment(in: text)) == [0, 0, 0])
        // Paragraph-based alignment needs the content's writing direction to differ.
        environment.multilineTextAlignment = .leading
        environment._textAlignmentStrategy = .writingDirectionBased
        #expect(lines.map(environment._lineAlignment(in: text)) == [0, 0, 0])
        environment._writingDirectionStrategy = .contentBased
        // The Hebrew paragraph sits at the right; the digits-only one has no strong letter and
        // keeps the layout's side.
        #expect(lines.map(environment._lineAlignment(in: text)) == [0, 1, 0])
        environment.layoutDirection = .rightToLeft
        #expect(lines.map(environment._lineAlignment(in: text)) == [0, 1, 1])
        environment.multilineTextAlignment = .trailing
        #expect(lines.map(environment._lineAlignment(in: text)) == [1, 0, 0])
        environment.multilineTextAlignment = .center
        #expect(lines.map(environment._lineAlignment(in: text)) == [0.5, 0.5, 0.5])
        // The modifiers set the strategies.
        #expect(Text.AlignmentStrategy.default == .layoutBased && Text.WritingDirectionStrategy.default == .layoutBased)
        let seen = StrategySeen()
        _ = ltrRuntime(StrategyProbe(seen: seen)
            .multilineTextAlignment(strategy: .writingDirectionBased).writingDirection(strategy: .contentBased))
        #expect(seen.alignment == .writingDirectionBased && seen.direction == .contentBased)
    }

    @MainActor final class StrategySeen { var alignment: Text.AlignmentStrategy?; var direction: Text.WritingDirectionStrategy? }
    struct StrategyProbe: View {
        let seen: StrategySeen
        @Environment(\._textAlignmentStrategy) private var alignment
        @Environment(\._writingDirectionStrategy) private var direction
        var body: some View {
            seen.alignment = alignment
            seen.direction = direction
            return Color.clear
        }
    }

    /// Geometry effects apply in mirrored coordinates (measured, `layout/rtl-effects`): the view is
    /// 40 × 20 at 130…170 × 40…60.
    @Test func geometryEffectsMirror() {
        func transform<V: View>(_ view: V) -> CGAffineTransform {
            for case .concat(let transform) in runtime(view).render(scale: 2).commands { return transform }
            return .identity
        }
        func box() -> some View { Color.red.frame(width: 40, height: 20) }
        func near(_ p: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(p.x - x) < 1e-6 && abs(p.y - y) < 1e-6 }
        let corner = CGPoint(x: 130, y: 40)
        // An offset and a translation move the other way.
        #expect(near(corner.applying(transform(box().offset(x: 12, y: 4))), 118, 44))
        #expect(near(corner.applying(transform(box().transformEffect(CGAffineTransform(translationX: 12, y: 0)))), 118, 40))
        #expect(near(corner.applying(transform(box().visualEffect { content, _ in content.offset(x: 12) })), 118, 40))
        // A quarter turn about the leading anchor: about the right edge's middle (170, 50), and
        // anticlockwise, so the top left corner goes below the anchor.
        #expect(near(corner.applying(transform(box().rotationEffect(.degrees(90), anchor: .leading))), 160, 90))
        // A unit point counts from the right edge too: the left edge moves, the right one stays.
        let scale = transform(box().scaleEffect(x: 2, y: 1, anchor: UnitPoint(x: 0, y: 0.5)))
        #expect(near(corner.applying(scale), 90, 40) && near(CGPoint(x: 170, y: 40).applying(scale), 170, 40))
        // A custom effect and a projection, about the top right corner.
        struct Turn: GeometryEffect {
            func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(rotationAngle: .pi / 2)) }
        }
        #expect(near(corner.applying(transform(box().modifier(Turn()))), 170, 80))
        #expect(near(corner.applying(transform(box().projectionEffect(ProjectionTransform(CGAffineTransform(translationX: 12, y: 0))))), 118, 40))
        #expect(near(corner.applying(transform(box().rotation3DEffect(.degrees(90), axis: (x: 0, y: 0, z: 1), anchor: .leading))), 160, 90))
        // A left-to-right island inside keeps its effects as written.
        #expect(near(corner.applying(transform(box().offset(x: 12).environment(\.layoutDirection, .leftToRight))), 142, 40))
    }

    @Test func pressesFollowMirroredEffects() {
        var pressed = 0
        let r = runtime(Button("A") { pressed += 1 }.buttonStyle(.plain)._probe("a").offset(x: 60))
        let frame = r.probeFrames["a"]!
        // Drawn 60 to the left of its frame.
        r.pointerDown(at: CGPoint(x: frame.midX + 60, y: frame.midY)); r.pointerUp(at: CGPoint(x: frame.midX + 60, y: frame.midY))
        #expect(pressed == 0)
        r.pointerDown(at: CGPoint(x: frame.midX - 60, y: frame.midY)); r.pointerUp(at: CGPoint(x: frame.midX - 60, y: frame.midY))
        #expect(pressed == 1)
        var turned = 0
        let t = runtime(HStack { Button("A") { turned += 1 }.buttonStyle(.plain).frame(width: 40, height: 20)._probe("a").rotationEffect(.degrees(90), anchor: .leading) })
        let anchor = CGPoint(x: t.probeFrames["a"]!.maxX, y: t.probeFrames["a"]!.midY)
        // The button hangs below the right edge's middle.
        t.pointerDown(at: CGPoint(x: anchor.x, y: anchor.y + 20)); t.pointerUp(at: CGPoint(x: anchor.x, y: anchor.y + 20))
        #expect(turned == 1)
    }

    @Test func shapesAndImagesFlipByTheirBehaviour() {
        #expect(LayoutDirectionBehavior.mirrors == .mirrors(in: .rightToLeft))
        #expect(LayoutDirectionBehavior.mirrors.flips(in: .rightToLeft) && !LayoutDirectionBehavior.mirrors.flips(in: .leftToRight))
        #expect(!LayoutDirectionBehavior.fixed.flips(in: .rightToLeft) && LayoutDirectionBehavior.mirrors(in: .leftToRight).flips(in: .leftToRight))
        // SwiftUI's own values (macOS 27): the shapes that are their own mirror image are fixed,
        // and what is made of one keeps that; the rest mirror, an erased shape included.
        #expect(Rectangle().layoutDirectionBehavior == .fixed && RoundedRectangle(cornerRadius: 4).layoutDirectionBehavior == .fixed)
        #expect(Circle().layoutDirectionBehavior == .fixed && Ellipse().layoutDirectionBehavior == .fixed && Capsule().layoutDirectionBehavior == .fixed)
        #expect(Circle().trim(from: 0, to: 0.25).layoutDirectionBehavior == .fixed && Rectangle().offset(x: 10).layoutDirectionBehavior == .fixed)
        #expect(Rectangle().rotation(.degrees(20)).layoutDirectionBehavior == .fixed && Circle().inset(by: 2).layoutDirectionBehavior == .fixed)
        #expect(Circle().stroke(lineWidth: 2).layoutDirectionBehavior == .fixed && Circle().size(width: 10, height: 10).layoutDirectionBehavior == .fixed)
        #expect(UnevenRoundedRectangle(topLeadingRadius: 4).layoutDirectionBehavior == .mirrors && Path(CGRect(x: 0, y: 0, width: 1, height: 1)).layoutDirectionBehavior == .mirrors)
        #expect(AnyShape(Circle()).layoutDirectionBehavior == .mirrors && Circle().union(Rectangle()).layoutDirectionBehavior == .mirrors)
        // A triangle pointing right fills a path whose rightmost point becomes the leftmost.
        struct Arrow: Shape {
            func path(in rect: CGRect) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
                return path
            }
        }
        struct FixedArrow: Shape {
            func path(in rect: CGRect) -> Path { Arrow().path(in: rect) }
            var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
        }
        let mirrored = runtime(Arrow().fill(.red).frame(width: 40, height: 30)).render(scale: 2).commands
        let fixed = runtime(FixedArrow().fill(.red).frame(width: 40, height: 30)).render(scale: 2).commands
        var mirroredPoints: [CGFloat] = [], fixedPoints: [CGFloat] = []
        for case .fillPath(let path, _, _) in mirrored { for case .line(let p) in path.elements { mirroredPoints.append(p.x) } }
        for case .fillPath(let path, _, _) in fixed { for case .line(let p) in path.elements { fixedPoints.append(p.x) } }
        // The frame spans 130…170; the first line goes to the tip: at 130 mirrored, 170 fixed.
        #expect(mirroredPoints.first == 130 && fixedPoints.first == 170, "\(mirroredPoints) \(fixedPoints)")
        // An image is not flipped unless asked to.
        let plain = commands(runtime(Image(systemName: "arrow.right")))
        let flipped = commands(runtime(Image(systemName: "arrow.right").flipsForRightToLeftLayoutDirection(true)))
        #expect(!plain.contains { $0.hasPrefix("concat") } && flipped.contains { $0.hasPrefix("concat") && $0.contains("-1") })
    }

    @Test func leftToRightIslandAndEnvironmentReads() {
        // A nested left-to-right environment lays its own children out as written.
        let r = runtime(HStack(spacing: 0) {
            Color.red.frame(width: 30, height: 20)._probe("a")
            HStack(spacing: 0) {
                Color.blue.frame(width: 30, height: 20)._probe("b")
                Color.green.frame(width: 30, height: 20)._probe("c")
            }
            .environment(\.layoutDirection, .leftToRight)
        })
        let a = r.probeFrames["a"]!, b = r.probeFrames["b"]!, c = r.probeFrames["c"]!
        #expect(a.minX > b.minX && b.maxX == c.minX)
    }

    /// `layoutDirectionBehavior(_:)` mirrors a view in the direction it names and leaves a
    /// `.fixed` view as written.
    @Test func viewLayoutDirectionBehavior() {
        let mirrors = commands(runtime(Image(systemName: "arrow.right").layoutDirectionBehavior(.mirrors)))
        let fixed = commands(runtime(Image(systemName: "arrow.right").layoutDirectionBehavior(.fixed)))
        let otherWay = commands(runtime(Image(systemName: "arrow.right").layoutDirectionBehavior(.mirrors(in: .leftToRight))))
        #expect(mirrors.contains { $0.hasPrefix("concat") && $0.contains("-1") })
        #expect(!fixed.contains { $0.hasPrefix("concat") } && !otherWay.contains { $0.hasPrefix("concat") })
    }
}
#endif
