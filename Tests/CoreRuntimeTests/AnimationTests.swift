// Animation (Phase 2): curves and springs, frame tweens under withAnimation and
// animation(_:value:), opacity and colour tweens, insertion and removal transitions.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebGraphics

#if !os(WASI)
@Suite @MainActor struct AnimationTests {
    @Observable final class Model: @unchecked Sendable {
        var expanded = false
        var show = true
        var faded = false
        var red = true
        var inset: CGFloat = 0
    }

    static let red = "#FF383C", blue = "#0088FF"

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }
    private func relayout(_ r: Runtime) { r.layout(in: CGSize(width: 320, height: 200)) }

    @Test func curves() {
        #expect(Animation.linear(duration: 1).value(at: 0.5) == 0.5)
        let ease = Animation.easeInOut(duration: 1)
        #expect(abs(ease.value(at: 0.5) - 0.5) < 1e-6)
        #expect(ease.value(at: 0.25) < 0.25 && ease.value(at: 0.75) > 0.75)
        #expect(ease.value(at: 2) == 1 && ease.isFinished(at: 1))
        let spring = Animation.spring(response: 0.5, dampingFraction: 1)
        #expect(spring.value(at: 0) == 0)
        #expect(abs(spring.value(at: spring.duration) - 1) < 0.002)
        let bouncy = Animation.bouncy
        #expect((1...40).map { bouncy.value(at: Double($0) * bouncy.duration / 40) }.max()! > 1)   // overshoots
        let delayed = Animation.linear(duration: 1).delay(0.5).speed(2)
        #expect(delayed.value(at: 0.5) == 0 && abs(delayed.value(at: 0.75) - 0.5) < 1e-9 && delayed.isFinished(at: 1))
        let repeated = Animation.linear(duration: 1).repeatCount(2, autoreverses: true)
        #expect(abs(repeated.value(at: 1.5) - 0.5) < 1e-9 && repeated.value(at: 3) == 0)
        #expect(!Animation.linear.repeatForever().isFinished(at: 100))
    }

    struct Growing: View {
        let model: Model
        var body: some View {
            VStack(spacing: 8) {
                Color.red.frame(width: model.expanded ? 200 : 100, height: 40)._probe("box")
                Text("Below")
            }
        }
    }

    @Test func framesTweenUnderWithAnimation() {
        let model = Model()
        let r = runtime(Growing(model: model))
        withAnimation(.linear(duration: 1)) { model.expanded = true }
        relayout(r)
        // Probes report the target; painting starts from the old frame and interpolates.
        #expect(r.probeFrames["box"] == CGRect(x: 60, y: 76, width: 200, height: 40))
        #expect(r.isAnimating)
        #expect(commands(r).contains("fillRect(110, 76, 100, 40) \(Self.red)"))
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("fillRect(85, 76, 150, 40) \(Self.red)"))
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("fillRect(60, 76, 200, 40) \(Self.red)"))
        #expect(!r.isAnimating)
        // Without a transaction the change snaps.
        model.expanded = false
        relayout(r)
        #expect(!r.isAnimating && commands(r).contains("fillRect(110, 76, 100, 40) \(Self.red)"))
    }

    /// Nonisolated code animates, as combine-schedulers' animated schedulers do.
    nonisolated static func animateFromNonisolatedCode(_ change: () -> Void) {
        withAnimation(.linear(duration: 1), change)
    }

    @Test func withAnimationIsCallableFromNonisolatedCode() {
        let model = Model()
        let r = runtime(Growing(model: model))
        Self.animateFromNonisolatedCode { model.expanded = true }
        relayout(r)
        #expect(r.isAnimating)
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("fillRect(85, 76, 150, 40) \(Self.red)"))
    }

    struct Scoped: View {
        let model: Model
        var body: some View {
            HStack(spacing: 0) {
                Color.red.frame(width: 40, height: 40)._probe("plain")
                Color.blue.frame(width: 40, height: 40).padding(.leading, model.inset).animation(.linear(duration: 1), value: model.inset)._probe("moved")
            }
        }
    }

    @Test func implicitAnimationScopesItsSubtree() {
        let model = Model()
        let r = runtime(Scoped(model: model))
        model.inset = 100
        relayout(r)
        #expect(r.isAnimating)
        // The row re-centres and the red box (outside the scope) snaps to 70 with it; the blue
        // box's own frame tweens from 0 to 100 inside its padding, so it starts at 70 + 40.
        let painted = commands(r)
        #expect(painted.contains("fillRect(70, 80, 40, 40) \(Self.red)"))
        #expect(painted.contains("fillRect(110, 80, 40, 40) \(Self.blue)"))
        r.advanceAnimations(elapsed: 1)
        #expect(commands(r).contains("fillRect(210, 80, 40, 40) \(Self.blue)"))
    }

    struct ValueTransaction: View {
        let model: Model
        var body: some View {
            HStack(spacing: 0) {
                Color.red.frame(width: 40, height: 40)
                (model.red ? Color.red : Color.blue).frame(width: 40, height: 40).padding(.leading, model.inset)
                    .transaction(value: model.inset) { $0.animation = .linear(duration: 1) }
            }
        }
    }

    @Test func aValueTransactionAnimatesOnlyItsValuesChanges() {
        let model = Model()
        let r = runtime(ValueTransaction(model: model))
        // A change that leaves the value alone keeps its own (absent) animation.
        model.red = false
        relayout(r)
        #expect(!r.isAnimating)
        // Changing the value animates the padding below the modifier.
        model.inset = 100
        relayout(r)
        #expect(r.isAnimating)
        #expect(commands(r).contains("fillRect(110, 80, 40, 40) \(Self.blue)"))
        r.advanceAnimations(elapsed: 1)
        #expect(commands(r).contains("fillRect(210, 80, 40, 40) \(Self.blue)"))
    }

    struct BodyTransaction: View {
        let model: Model
        var body: some View {
            HStack(spacing: 0) {
                Color.red.frame(width: 40, height: 40)
                (model.red ? Color.red : Color.blue).frame(width: 40, height: 40)
                    .transaction { $0.animation = .linear(duration: 1) } body: { content in
                        content.padding(.leading, model.inset)
                    }
            }
        }
    }

    @Test func aBodyTransactionAnimatesTheModifiersItApplies() {
        let model = Model()
        model.red = false
        let r = runtime(BodyTransaction(model: model))
        model.inset = 100
        relayout(r)
        #expect(r.isAnimating)
        #expect(commands(r).contains("fillRect(110, 80, 40, 40) \(Self.blue)"))
        r.advanceAnimations(elapsed: 1)
        #expect(commands(r).contains("fillRect(210, 80, 40, 40) \(Self.blue)"))
    }

    struct MarkKey: TransactionKey { static let defaultValue = "none" }
    final class Seen { var entries: [String] = [] }

    struct ReadTransaction: View {
        let model: Model
        let seen: Seen
        var body: some View {
            Color.red.frame(width: 40, height: 40).padding(.leading, model.inset)
                .transaction { t in
                    seen.entries.append("\(t[MarkKey.self]) \(t.disablesAnimations) \(t.isContinuous) \(t.scrollTargetAnchor == .top)")
                }
        }
    }

    /// A `transaction` closure gets the whole transaction of the change: the custom keys and the
    /// flags set with `withTransaction`, not a fresh one holding the animation alone.
    @Test func aTransactionClosureSeesTheChangesKeysAndFlags() {
        let model = Model()
        let seen = Seen()
        let r = runtime(ReadTransaction(model: model, seen: seen))
        var transaction = Transaction()
        transaction[MarkKey.self] = "mark"
        transaction.disablesAnimations = true
        transaction.isContinuous = true
        transaction.scrollTargetAnchor = .top
        withTransaction(transaction) { model.inset = 10 }
        relayout(r)
        #expect(seen.entries.last == "mark true true true")
        #expect(!r.isAnimating)
        withTransaction(\.isContinuous, true) { model.inset = 20 }
        relayout(r)
        #expect(seen.entries.last == "none false true false")
        model.inset = 30
        relayout(r)
        #expect(seen.entries.last == "none false false false")
    }

    struct Fading: View {
        let model: Model
        var body: some View {
            (model.red ? Color.red : Color.blue).frame(width: 40, height: 40).opacity(model.faded ? 0.2 : 1)
        }
    }

    @Test func opacityAndColourTween() {
        let model = Model()
        let r = runtime(Fading(model: model))
        withAnimation(.linear(duration: 1)) { model.faded = true; model.red = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        let painted = commands(r)
        #expect(painted.contains("beginGroup(opacity: 0.6)"))
        #expect(painted.contains { $0.hasPrefix("fillRect(140, 80, 40, 40) #80609E") })   // halfway from red to blue
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("beginGroup(opacity: 0.2)") && !r.isAnimating)
    }

    struct Morphing: View {
        let model: Model
        var body: some View {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: model.faded ? 20 : 0).fill(model.red ? Color.red : Color.blue).frame(width: 40, height: 40)
                Circle().trim(from: 0, to: model.faded ? 1 : 0.5).stroke(Color.blue, lineWidth: model.faded ? 6 : 2).frame(width: 40, height: 40)
            }
        }
    }

    /// The fill and stroke commands of the two shapes with their paths' bounds.
    private func shapes(_ r: Runtime) -> (fill: (CGRect, RGBA, Int)?, stroke: (CGRect, CGFloat)?) {
        var fill: (CGRect, RGBA, Int)?, stroke: (CGRect, CGFloat)?
        for command in r.render(scale: 2).commands {
            switch command {
            case .fillPath(let path, let color, _): fill = (path.boundingRect, color, path.elements.count)
            case .fillRect(let rect, let color): fill = (rect, color, 0)
            case .fillRRect(let rect, _, let color): fill = (rect, color, 0)
            case .strokePath(let path, let style, _): stroke = (path.boundingRect, style.lineWidth)
            default: break
            }
        }
        return (fill, stroke)
    }

    /// Shape views tween what their shape animates, a stroke's style and a plain colour, as
    /// SwiftUI's do: a progress ring's trim, a filled rounded rectangle's radius and colour.
    @Test func shapeViewsTweenTheirShapeStrokeAndColour() {
        let model = Model()
        let r = runtime(Morphing(model: model))
        let before = shapes(r)
        #expect(before.stroke?.1 == 2)
        withAnimation(.linear(duration: 1)) { model.faded = true; model.red = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        let middle = shapes(r)
        // Halfway: a 4 pt line around three quarters of the circle, a colour between red and blue.
        #expect(middle.stroke?.1 == 4)
        #expect(middle.stroke.map { $0.0.width > before.stroke!.0.width - 0.01 } == true)
        #expect(middle.fill.map { abs($0.1.red - 0.5) < 0.01 && abs($0.1.blue - 0.62) < 0.01 } == true)
        r.advanceAnimations(elapsed: 0.5)
        let after = shapes(r)
        #expect(after.stroke?.1 == 6 && !r.isAnimating)
        #expect(after.fill.map { $0.1.red == 0 && $0.1.blue == 1 } == true)
        // Without an animation the change jumps.
        model.faded = false
        relayout(r)
        #expect(shapes(r).stroke?.1 == 2 && !r.isAnimating)
    }

    struct Shading: View {
        let model: Model
        var body: some View {
            Rectangle().fill(LinearGradient(colors: model.red ? [.red, .blue] : [.blue, .red], startPoint: .leading, endPoint: model.faded ? .bottomTrailing : .trailing))
                .frame(width: 40, height: 40)
        }
    }

    /// A shape view's gradient tweens to another of its kind with as many stops: the stops'
    /// colours and the gradient's points (modelled on SwiftUI's, not measured).
    @Test func shapeViewsTweenBetweenGradients() {
        func gradient(_ r: Runtime) -> DisplayGradient? {
            for command in r.render(scale: 2).commands { if case .fillGradient(_, let gradient, _) = command { return gradient } }
            return nil
        }
        let model = Model()
        let r = runtime(Shading(model: model))
        let before = gradient(r)
        withAnimation(.linear(duration: 1)) { model.red = false; model.faded = true }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        let middle = gradient(r)
        #expect(r.isAnimating && middle != before)
        let red = before!.stops.first!.color, blue = before!.stops.last!.color
        #expect(middle?.stops.first.map { abs($0.color.red - (blue.red + red.red) / 2) < 0.01 && abs($0.color.blue - (blue.blue + red.blue) / 2) < 0.01 } == true)
        r.advanceAnimations(elapsed: 0.5)
        let after = gradient(r)
        #expect(!r.isAnimating && after != middle)
        #expect(after?.stops.first?.color == blue && after?.stops.last?.color == red)
        // A gradient with another count of stops has nothing to tween from: it jumps.
        struct Counts: View {
            let model: Model
            var body: some View {
                Rectangle().fill(LinearGradient(colors: model.red ? [.red, .blue, .green] : [.blue, .red], startPoint: .leading, endPoint: .trailing)).frame(width: 40, height: 40)
            }
        }
        let other = Model()
        let jumping = runtime(Counts(model: other))
        withAnimation(.linear(duration: 1)) { other.red = false }
        relayout(jumping)
        #expect(!jumping.isAnimating)
        #expect(gradient(jumping) != nil && gradient(jumping) == gradient(runtime(Counts(model: other))))
    }

    struct Sliding: View {
        let model: Model
        var body: some View {
            VStack(spacing: 0) {
                Color.blue.frame(width: 40, height: 16)
                if model.show { Color.red.frame(width: 40, height: 40).transition(.move(edge: .leading))._probe("box") }
            }
        }
    }

    struct Vanishing: View {
        let model: Model
        var body: some View { VStack { if model.show { Text("Gone") } } }
    }

    @Test func transitionsInsertAndRemoveWithGhosts() {
        let model = Model()
        let r = runtime(Sliding(model: model))
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        // Removed from layout at once (no probe), still painted as a ghost sliding out: the stack
        // shrinks from 56 to 16 tall (tweening through 36 at 82), the ghost keeps its place 16
        // below the stack's top and is half its width to the left.
        #expect(r.probeFrames["box"] == nil)
        r.advanceAnimations(elapsed: 0.5)
        var painted = commands(r)
        #expect(painted.contains("fillRect(120, 98, 40, 40) \(Self.red)"))
        r.advanceAnimations(elapsed: 0.5)
        #expect(!commands(r).contains { $0.contains(Self.red) } && !r.isAnimating)
        // Insertion slides in from the removed side while the stack grows back.
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        painted = commands(r)
        #expect(painted.contains("fillRect(100, 108, 40, 40) \(Self.red)"))
        r.advanceAnimations(elapsed: 1)
        #expect(commands(r).contains("fillRect(140, 88, 40, 40) \(Self.red)") && !r.isAnimating)
        // A plain removal under an animation fades out.
        let fading = Model()
        let f = runtime(Vanishing(model: fading))
        withAnimation(.linear(duration: 1)) { fading.show = false }
        relayout(f)
        f.advanceAnimations(elapsed: 0.25)
        #expect(commands(f).contains("beginGroup(opacity: 0.75)"))
    }

    struct ClearButton: View {
        let model: Model
        let symbol: Bool
        var body: some View {
            VStack {
                if model.show {
                    HStack {
                        if symbol { Image(systemName: "xmark") }
                        Text("Clear")
                    }
                    .transition(.symbolEffect)
                }
            }
        }
    }

    struct InsertedSymbol: View {
        let model: Model
        let transition: AnyTransition
        var body: some View {
            VStack {
                if model.show { Image(systemName: "star").transition(transition) }
            }
        }
    }

    // The typed transition keeps its effect and options: draw on reveals the symbol from its
    // leading edge at full opacity, appear scales and fades it, and a slower speed lags the
    // animation (a quarter speed is a sixteenth drawn halfway through).
    @Test func symbolEffectTransitionsKeepTheirEffectAndSpeed() {
        func halfway(_ transition: AnyTransition) -> [String] {
            let model = Model()
            model.show = false
            let r = Runtime()
            r.mount(InsertedSymbol(model: model, transition: transition))
            relayout(r)
            withAnimation(.linear(duration: 1)) { model.show = true }
            relayout(r)
            r.advanceAnimations(elapsed: 0.5)
            return commands(r)
        }
        func clips(_ painted: [String]) -> Int { painted.filter { $0.hasPrefix("clipRect(") }.count }
        func clipWidth(_ painted: [String]) -> Double? {
            guard let clip = painted.last(where: { $0.hasPrefix("clipRect(") }) else { return nil }
            let numbers = clip.dropFirst("clipRect(".count).dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return numbers.count == 4 ? numbers[2] : nil
        }
        let appear = halfway(AnyTransition(SymbolEffectTransition(effect: .appear)))
        #expect(appear.contains("beginGroup(opacity: 0.5)") && appear.contains { $0.hasPrefix("concat(0.5, 0, 0, 0.5") }, "\(appear)")
        let drawOn = halfway(AnyTransition(SymbolEffectTransition(effect: .drawOn)))
        #expect(!drawOn.contains { $0.hasPrefix("beginGroup(") || $0.hasPrefix("concat(") }, "\(drawOn)")
        #expect(clips(drawOn) == clips(appear) + 1, "\(appear)\n\(drawOn)")
        let slow = halfway(.symbolEffect(.drawOn, options: .speed(0.25)))
        let half = clipWidth(drawOn), sixteenth = clipWidth(slow)
        #expect(half != nil && sixteenth != nil, "\(drawOn)\n\(slow)")
        if let half, let sixteenth { #expect(abs(sixteenth * 8 - half) < 0.05, "\(half) \(sixteenth)") }
        let fast = halfway(.symbolEffect(.appear, options: .speed(2)))
        // Twice as fast: about 71 % of the way in at the halfway point.
        #expect(fast.contains { $0.hasPrefix("beginGroup(opacity: 0.70") }, "\(fast)")
    }

    // `symbolEffect` scales and fades the symbol images in the view, each about its own centre;
    // the text beside the symbol (and a view with no symbol) stays as it is until it leaves.
    @Test func symbolEffectTransitionsMoveOnlyTheSymbols() {
        func measured<V: View>(_ view: V) -> Runtime {
            let runtime = Runtime()
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 320, height: 200))
            return runtime
        }
        let model = Model()
        let r = measured(ClearButton(model: model, symbol: true))
        #expect(!commands(r).contains { $0.hasPrefix("beginGroup(") })
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        var painted = commands(r)
        #expect(painted.filter { $0.hasPrefix("beginGroup(") } == ["beginGroup(opacity: 0.5)"], "\(painted)")
        #expect(painted.filter { $0.hasPrefix("concat(") }.count == 1 && painted.contains { $0.hasPrefix("concat(0.5, 0, 0, 0.5") }, "\(painted)")
        // The group and the scale close before the text draws.
        let text = painted.firstIndex { $0.hasPrefix("drawText(\"Clear") } ?? -1
        let close = painted.lastIndex { $0 == "endGroup" } ?? .max
        #expect(close < text, "\(painted)")
        r.advanceAnimations(elapsed: 0.5)
        #expect(!commands(r).contains { $0.hasPrefix("drawText(\"Clear") } && !r.isAnimating)
        // Inserted, the symbol grows in from nothing.
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        painted = commands(r)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Clear") } && !painted.contains { $0.hasPrefix("beginGroup(") && $0 != "beginGroup(opacity: 0.0)" })
        r.advanceAnimations(elapsed: 0.25)
        #expect(commands(r).contains("beginGroup(opacity: 0.25)"))
        // With no symbol inside there is nothing to show, and the view leaves at once.
        let plain = Model()
        let p = measured(ClearButton(model: plain, symbol: false))
        withAnimation(.linear(duration: 1)) { plain.show = false }
        relayout(p)
        painted = commands(p)
        #expect(!painted.contains { $0.hasPrefix("drawText(\"Clear") }, "\(painted)")
    }

    struct Leaving: View {
        let model: Model
        let transition: AnyTransition
        let left: @MainActor () -> Void
        var body: some View {
            HStack(spacing: 0) {
                if model.show {
                    Color.red.frame(width: 40, height: 20).transition(transition).onDisappear { left() }
                }
                Color.blue.frame(width: 40, height: 20)
            }
        }
    }
    struct Still: ViewModifier { func body(content: Content) -> some View { content } }
    @MainActor final class Count { var left = 0 }

    /// A view leaves at once, `onDisappear` with it, when its transition changes nothing at the
    /// removed end, and its neighbour still moves over (measured on macOS 27.0.1 and iOS 27.2).
    /// An app's own transition keeps the view to the end (CustomTransitionTests apply it).
    @Test func aViewWithNothingToShowLeavesAtOnce() {
        func leaves(_ transition: AnyTransition) -> (atOnce: Bool, painted: Bool, moving: Bool, atEnd: Int) {
            let model = Model(), count = Count()
            let r = runtime(Leaving(model: model, transition: transition, left: { count.left += 1 }))
            withAnimation(.linear(duration: 1)) { model.show = false }
            relayout(r)
            let atOnce = count.left == 1
            r.advanceAnimations(elapsed: 0.5)
            let painted = commands(r).contains { $0.contains(Self.red) }, moving = r.isAnimating
            r.advanceAnimations(elapsed: 0.6)
            relayout(r)
            return (atOnce, painted, moving, count.left)
        }
        let nothing: [AnyTransition] = [.identity, .asymmetric(insertion: .opacity, removal: .identity), AnyTransition.identity.combined(with: .identity),
                                        AnyTransition.identity.animation(.linear(duration: 2)), .offset(.zero), .scale(1)]
        for (index, transition) in nothing.enumerated() {
            #expect(leaves(transition) == (true, false, true, 1), "\(index)")
        }
        for (index, transition) in [AnyTransition.opacity, .asymmetric(insertion: .identity, removal: .opacity), AnyTransition.identity.combined(with: .opacity),
                                    .modifier(active: Still(), identity: Still())].enumerated() {
            #expect(leaves(transition) == (false, true, true, 1), "\(index)")
        }
    }

    struct LeavingPair: View {
        let model: Model
        var body: some View {
            HStack(spacing: 0) {
                if model.show {
                    Color.red.frame(width: 40, height: 20).transition(.identity)
                    Color.green.frame(width: 40, height: 20).transition(.opacity)
                }
                Color.blue.frame(width: 40, height: 20)
            }
        }
    }

    /// Of two views that leave together, the one with nothing to show is gone while the other fades.
    @Test func ofTwoLeavingTogetherOnlyTheFadingOneStays() {
        let model = Model()
        let r = runtime(LeavingPair(model: model))
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.25)
        let painted = commands(r)
        #expect(!painted.contains { $0.contains(Self.red) } && painted.contains("beginGroup(opacity: 0.75)"), "\(painted)")
    }

    struct Reidentified: View {
        let model: Model
        var body: some View { VStack { (model.red ? Color.red : Color.blue).frame(width: 40, height: 40).id(model.red) } }
    }

    struct Retyped: View {
        let model: Model
        var body: some View {
            VStack {
                model.red ? AnyView(Color.red.frame(width: 40, height: 40)) : AnyView(Rectangle().fill(Color.blue).frame(width: 40, height: 40))
            }
        }
    }

    /// Whether, after `model.red` turns false with or without an animation, the old (red) view is
    /// painted beside the new (blue) one halfway, and whether it is gone at the end.
    private func replaced<V: View>(_ make: (Model) -> V, animated: Bool) -> (oldHalfway: Bool, newHalfway: Bool, fading: Bool, oldAtEnd: Bool) {
        let model = Model()
        let r = runtime(make(model))
        if animated { withAnimation(.linear(duration: 1)) { model.red = false } } else { model.red = false }
        relayout(r)
        if animated { r.advanceAnimations(elapsed: 0.5) }
        let painted = commands(r)
        let fading = painted.contains { $0.hasPrefix("beginGroup(opacity: 0.5") }
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        return (painted.contains { $0.contains(Self.red) }, painted.contains { $0.contains(Self.blue) }, fading,
                commands(r).contains { $0.contains(Self.red) })
    }

    /// A new `id` is a new view: under an animation the old one fades out while the new one
    /// fades in, as the branches of an `if` do; without one the old one is gone at once.
    @Test func anIDChangeTransitionsTheOldViewOutAndTheNewIn() {
        let animated = replaced({ Reidentified(model: $0) }, animated: true)
        #expect(animated == (true, true, true, false))
        let immediate = replaced({ Reidentified(model: $0) }, animated: false)
        #expect(immediate == (false, true, false, false))
    }

    /// An `AnyView` whose wrapped type changes holds a new view, transitioned the same way.
    @Test func anAnyViewTypeChangeTransitionsTheOldViewOutAndTheNewIn() {
        let animated = replaced({ Retyped(model: $0) }, animated: true)
        #expect(animated == (true, true, true, false))
        let immediate = replaced({ Retyped(model: $0) }, animated: false)
        #expect(immediate == (false, true, false, false))
    }
}
#endif
