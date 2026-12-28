// ProgressView nodes (Docs/elements/ProgressView.md): the linear bar and the ring/spinner,
// painted with the inactive-window greys the goldens show.

/// The linear bar: a 20 pt row as wide as proposed; an 8 pt pill track with the completed
/// fraction filled from the leading edge (an indeterminate bar shows a short pill at the start).
@MainActor
package final class ProgressBarNode: LeafNode<_ProgressBar>, _FrameSubscriber {
    /// The animation clock when the bar became indeterminate: its segment's phase counts from it.
    private var indeterminateStart: Double?

    override package init(_ context: _NodeContext<_ProgressBar>) {
        super.init(context)
        syncAnimation(previous: nil)
    }

    override package func update(view: _ProgressBar, environment: EnvironmentValues, force: Bool) {
        let previous = self.view.fraction
        super.update(view: view, environment: environment, force: force)
        syncAnimation(previous: previous)
    }

    /// Indeterminate: the segment travels while the bar shows (a frame subscription). A changed
    /// fraction animates under `withAnimation` (the `effect` tween).
    private func syncAnimation(previous: Double?) {
        if view.fraction == nil {
            if indeterminateStart == nil { indeterminateStart = runtime.animationClock }
            runtime.subscribeFrames(self)
        } else {
            indeterminateStart = nil
            runtime.unsubscribeFrames(self)
            if let previous, let fraction = view.fraction, previous != fraction, let animation = runtime.effectiveUpdateAnimation(for: self) {
                let from = presentation?.effect?.value(at: runtime.animationClock).first ?? previous
                let presentation = self.presentation ?? NodePresentation()
                presentation.effect = Tween(from: [from], to: [fraction], animation: animation, start: runtime.animationClock)
                self.presentation = presentation
                runtime.register(animating: self)
            }
        }
    }

    /// The fraction to paint: the tween's value while animating.
    package var presentedFraction: Double? {
        guard let fraction = view.fraction else { return nil }
        return presentation?.effect?.value(at: runtime.animationClock).first ?? fraction
    }

    // A spinner's tick changes its paint, not its size: a repaint, never a layout that forgets
    // the memoised sizes (Ember's "loading more" footer made every scrolled frame a full layout).
    package func frameDidAdvance() { runtime.requestRepaint() }

    override package func unmount() {
        runtime.unsubscribeFrames(self)
        super.unmount()
    }

    /// The fill colour: iOS's accent (or tint); macOS's grey, or the tint in an active window.
    private var fillColor: RGBA {
        if PlatformMetrics.progressFillsWithAccent || runtime.windowIsActive == true {
            return (environment._tint ?? Color.accentColor).resolve(in: environment)
        }
        return environment._isDark ? PlatformMetrics.progressFillDark : PlatformMetrics.progressFillLight ?? environment._ink(PlatformMetrics.progressFillAlpha)
    }

    /// The bar's track: the platform's colour (iOS: its darker one in the dark appearance),
    /// else the ink at `progressTrackAlpha`.
    package static func trackColor(_ environment: EnvironmentValues) -> RGBA {
        (environment._isDark ? PlatformMetrics.progressTrackColorDark : nil) ?? PlatformMetrics.progressTrackColor
            ?? environment._ink(PlatformMetrics.progressTrackAlpha)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.progressBarIdealWidth
        return CGSize(width: width, height: (isSmall ? PlatformMetrics.progressRowHeightSmall : nil) ?? PlatformMetrics.progressRowHeight)
    }

    /// macOS (progress/sizes): at the mini and small control sizes the bar is a 6 pt pill in a 12 pt row.
    private var isSmall: Bool { environment.controlSize == .mini || environment.controlSize == .small }

    override package var layoutSpacing: ViewSpacing { PlatformMetrics.controlsUsePlainSpacing ? ViewSpacing.plain : .plainControl }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let height = (isSmall ? PlatformMetrics.progressBarHeightSmall : nil) ?? PlatformMetrics.progressBarHeight
        let track = CGRect(x: bounds.minX, y: bounds.midY - height / 2, width: bounds.width, height: height)
        list.append(.fillRRect(track, cornerRadius: height / 2, Self.trackColor(environment)))
        // macOS 27: a half-point line just inside the track's edge (progress/basic, dark/controls).
        let edge = environment._isDark ? PlatformMetrics.progressTrackEdgeAlphaDark : PlatformMetrics.progressTrackEdgeAlpha
        if edge > 0, track.width > 1, track.height > 1 {
            let line = track.insetBy(dx: 0.25, dy: 0.25)
            list.append(.strokePath(Path(roundedRect: line, cornerRadius: line.height / 2), style: StrokeStyle(lineWidth: 0.5), environment._ink(edge)))
        }
        let fill = fillColor
        // Right to left: the bar fills from the trailing (right) end (sw-rtl, measured on
        // `layout/rtl-controls`).
        let rightToLeft = environment.layoutDirection == .rightToLeft
        if let fraction = presentedFraction {
            let fillWidth = (track.width * CGFloat(fraction)).rounded()
            guard fillWidth > 0 else { return }
            let width = max(fillWidth, height)
            list.append(.fillRRect(CGRect(x: rightToLeft ? track.maxX - width : track.minX, y: track.minY, width: width, height: height), cornerRadius: height / 2, fill))
        } else {
            // The segment starts at the leading edge (the goldens' first frame) and crosses the
            // track once a period, wrapping (approximate: the real motion is unmeasured).
            // iOS draws no segment (its metric is 0).
            guard PlatformMetrics.progressIndeterminateSegment > 0, track.width > 0 else { return }
            let segment = max(PlatformMetrics.progressIndeterminateSegment, height)
            let elapsed = runtime.animationClock - (indeterminateStart ?? runtime.animationClock)
            let phase = PlatformMetrics.progressIndeterminatePeriod > 0
                ? (elapsed / PlatformMetrics.progressIndeterminatePeriod).truncatingRemainder(dividingBy: 1) : 0
            let x = rightToLeft ? track.maxX - segment - (track.width - segment) * CGFloat(phase) : track.minX + (track.width - segment) * CGFloat(phase)
            list.append(.fillRRect(CGRect(x: x, y: track.minY, width: segment, height: height), cornerRadius: height / 2, fill))
        }
    }
}

/// The ring: a square of the diameter; a 5 pt track ring with the completed fraction stroked
/// clockwise from the top with round caps. Without a fraction, the spinner: eight rounded spokes
/// fading around the circle (its animation phase is fixed).
@MainActor
package final class ProgressRingNode: LeafNode<_ProgressRing>, _FrameSubscriber {
    /// The animation clock when the spinner started: the dark spoke steps clockwise from it.
    private var spinStart: Double?

    override package init(_ context: _NodeContext<_ProgressRing>) {
        super.init(context)
        syncAnimation(previous: nil)
    }

    override package func update(view: _ProgressRing, environment: EnvironmentValues, force: Bool) {
        let previous = self.view.fraction
        super.update(view: view, environment: environment, force: force)
        syncAnimation(previous: previous)
    }

    private func syncAnimation(previous: Double?) {
        if view.fraction == nil {
            if spinStart == nil { spinStart = runtime.animationClock }
            runtime.subscribeFrames(self)
        } else {
            spinStart = nil
            runtime.unsubscribeFrames(self)
            if let previous, let fraction = view.fraction, previous != fraction, let animation = runtime.effectiveUpdateAnimation(for: self) {
                let from = presentation?.effect?.value(at: runtime.animationClock).first ?? previous
                let presentation = self.presentation ?? NodePresentation()
                presentation.effect = Tween(from: [from], to: [fraction], animation: animation, start: runtime.animationClock)
                self.presentation = presentation
                runtime.register(animating: self)
            }
        }
    }

    package var presentedFraction: Double? {
        guard let fraction = view.fraction else { return nil }
        return presentation?.effect?.value(at: runtime.animationClock).first ?? fraction
    }

    /// Which spoke is the darkest now: the first at the start, then clockwise one step every
    /// `spinnerPeriod / spokes` (ProgressViewTests, approximate).
    package var spinnerPhase: Int {
        guard let spinStart, PlatformMetrics.spinnerPeriod > 0 else { return 0 }
        let elapsed = runtime.animationClock - spinStart
        let steps = Int((elapsed / PlatformMetrics.spinnerPeriod * Double(PlatformMetrics.spinnerSpokes)).rounded(.down))
        return ((steps % PlatformMetrics.spinnerSpokes) + PlatformMetrics.spinnerSpokes) % PlatformMetrics.spinnerSpokes
    }

    // A spinner's tick changes its paint, not its size: a repaint, never a layout that forgets
    // the memoised sizes (Ember's "loading more" footer made every scrolled frame a full layout).
    package func frameDidAdvance() { runtime.requestRepaint() }

    override package func unmount() {
        runtime.unsubscribeFrames(self)
        super.unmount()
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: view.diameter, height: view.diameter)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let ink = environment; let black = { (alpha: Double) in ink._ink(alpha) }
        if let fraction = presentedFraction {
            // The stroke is 5 pt at every size (progress/sizes: the 16 pt ring's hole is 6 across).
            let stroke = min(PlatformMetrics.progressRingStroke, view.diameter / 2)
            let radius = view.diameter / 2 - stroke / 2
            var track = Path()
            track.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            list.append(.strokePath(track, style: StrokeStyle(lineWidth: stroke), black(PlatformMetrics.progressRingTrackAlpha)))
            guard fraction > 0 else { return }
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
            let fillColor = runtime.windowIsActive == true ? (environment._tint ?? Color.accentColor).resolve(in: environment)
                : (environment._isDark ? nil : PlatformMetrics.progressRingFillLight) ?? black(PlatformMetrics.progressRingFillAlpha)
            list.append(.strokePath(arc, style: StrokeStyle(lineWidth: stroke, lineCap: fraction < 1 ? .round : .butt), fillColor))
        } else {
            let scale = view.diameter / PlatformMetrics.progressRingDiameter(.regular)
            var inner = PlatformMetrics.spinnerInnerRadius * scale, outer = PlatformMetrics.spinnerOuterRadius * scale
            var width = PlatformMetrics.spinnerSpokeWidth * scale
            var center = center
            // iOS (ios/progress/forms): the small and the large spinner have spokes of their
            // own, the large one drawn in a 35 pt square at the top left of its 37 pt frame.
            let size = environment.controlSize
            let own = size == .mini || size == .small ? PlatformMetrics.spinnerSmallSpokes
                : size == .large || size == .extraLarge ? PlatformMetrics.spinnerLargeSpokes : nil
            if let own, view.diameter == PlatformMetrics.progressRingDiameter(size) {
                inner = own.inner; outer = own.outer; width = own.width
                center = CGPoint(x: bounds.minX + own.box / 2, y: bounds.minY + own.box / 2)
            }
            let style = StrokeStyle(lineWidth: width, lineCap: .round)
            // iOS: the spokes take a tint, at 5/3 of their alphas, and are a blue-grey in the
            // light appearance (ios/progress/forms), (235, 235, 245) in the dark one (ios/dark/progress).
            let tint = PlatformMetrics.spinnerTintAlphaScale.flatMap { scale in environment._tint.map { ($0.resolve(in: environment), scale) } }
            let plain = environment._isDark ? PlatformMetrics.spinnerColorDark : PlatformMetrics.spinnerColorLight
            let spokeColor = { (alpha: Double) -> RGBA in
                if let (color, scale) = tint { return RGBA(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha * min(1, alpha * scale)) }
                if let plain { return RGBA(red: plain.red, green: plain.green, blue: plain.blue, alpha: alpha) }
                return black(alpha)
            }
            let phase = spinnerPhase
            for index in 0..<PlatformMetrics.spinnerSpokes {
                // The darkest spoke points left at the start and steps clockwise; the others
                // fade clockwise behind it.
                // iOS 27.2 (ios/progress/basic): the fade runs the other way round and ends after
                // four spokes, the rest staying at the faintest; its capture has the darkest
                // spoke up and to the left.
                let turn = Double(PlatformMetrics.spinnerHeadOffset + phase) + PlatformMetrics.spinnerFadeDirection * Double(index)
                let angle = Double.pi + turn * 2 * .pi / Double(PlatformMetrics.spinnerSpokes)
                let steps = PlatformMetrics.spinnerTrail ?? PlatformMetrics.spinnerSpokes - 1
                let alpha = PlatformMetrics.spinnerMaxAlpha - (PlatformMetrics.spinnerMaxAlpha - PlatformMetrics.spinnerMinAlpha) * Double(min(index, steps)) / Double(steps)
                var spoke = Path()
                spoke.move(to: CGPoint(x: center.x + inner * CGFloat(_cos(angle)), y: center.y + inner * CGFloat(_sin(angle))))
                spoke.addLine(to: CGPoint(x: center.x + outer * CGFloat(_cos(angle)), y: center.y + outer * CGFloat(_sin(angle))))
                list.append(.strokePath(spoke, style: style, spokeColor(alpha)))
            }
        }
    }
}
