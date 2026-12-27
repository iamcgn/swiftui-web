// Gauge nodes (Docs/elements/Gauge.md): the capacity bars, the accessory track with its knob,
// and the accessory rings, painted with the greys, the tint and the marker the goldens show.

/// A gauge bar, as wide as proposed. Capacity: a 16 pt bar with 1.5 pt corners, the track black
/// 18/255 and the fraction filled in the tint (green by default). Accessory capacity: an 8 pt
/// capsule, black 15/255 under black 85/255. Accessory linear: an 8 pt capsule track in the
/// primary black with a knob (a 4 pt-radius dot in an 8 pt-radius white halo) at the fraction.
@MainActor
package final class GaugeBarNode: LeafNode<_GaugeBar> {
    override package func update(view: _GaugeBar, environment: EnvironmentValues, force: Bool) {
        let previous = self.view.fraction
        super.update(view: view, environment: environment, force: force)
        _animateGaugeValue(self, from: previous, to: view.fraction)
    }

    /// The fraction to paint: the tween's value while animating (`withAnimation`).
    package var presentedFraction: Double { _presentedGaugeValue(self, view.fraction) }

    private var height: CGFloat {
        switch view.kind {
        case .capacity: return PlatformMetrics.gaugeBarHeight
        case .accessoryCapacity: return PlatformMetrics.gaugeAccessoryCapacityBarHeight
        case .accessoryLinear: return PlatformMetrics.gaugeAccessoryBarHeight
        }
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.progressBarIdealWidth
        return CGSize(width: width, height: height)
    }

    override package var layoutSpacing: ViewSpacing { .plainControl }

    /// The control ink: black in the light appearance, white in the dark (dark/chrome: the
    /// track white at 26/255, the ring the primary white).
    private func black(_ alpha: Double) -> RGBA { environment._ink(alpha) }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let fraction = CGFloat(min(max(presentedFraction, 0), 1))
        switch view.kind {
        case .capacity:
            let radius = PlatformMetrics.gaugeBarCornerRadius
            let dark = environment.colorScheme == .dark
            list.append(.fillRRect(bounds, cornerRadius: radius, (dark ? nil : PlatformMetrics.gaugeTrackColor) ?? black(dark ? PlatformMetrics.gaugeTrackAlphaDark : PlatformMetrics.gaugeTrackAlpha)))
            let width = bounds.width * fraction
            guard width > 0 else { return }
            let tint = (environment._tint ?? (PlatformMetrics.gaugeFillsWithAccent ? Color.accentColor : Color.green)).resolve(in: environment)
            list.append(.fillRRect(CGRect(x: bounds.minX, y: bounds.minY, width: max(width, 2 * radius), height: bounds.height), cornerRadius: radius, tint))
        case .accessoryCapacity:
            let radius = bounds.height / 2
            // iOS draws the progress bar's colours: the accent (or the tint) on its track.
            let accent = PlatformMetrics.gaugeFillsWithAccent
            // macOS draws the progress bar's opaque grey in both appearances (dark/disabled-more:
            // (170, 170, 170) on a white track at 20/255; the ink at 85/255 only looked right in light).
            let macFill = environment._isDark ? PlatformMetrics.progressFillDark : PlatformMetrics.progressFillLight ?? black(PlatformMetrics.progressFillAlpha)
            list.append(.fillRRect(bounds, cornerRadius: radius, ProgressBarNode.trackColor(environment)))
            let width = bounds.width * fraction
            guard width > 0 else { return }
            list.append(.fillRRect(CGRect(x: bounds.minX, y: bounds.minY, width: max(width, bounds.height), height: bounds.height), cornerRadius: radius,
                                   accent ? (environment._tint ?? Color.accentColor).resolve(in: environment) : macFill))
        case .accessoryLinear:
            let radius = bounds.height / 2
            // The ring round the knob is a hole in the bar, not white paint: what is behind
            // shows through it (ios/dark/gauge-accessory: black there; the goldens' alpha is 0).
            let knob = PlatformMetrics.gaugeKnobRadius, halo = PlatformMetrics.gaugeKnobHaloRadius
            let x = bounds.minX + knob + (bounds.width - 2 * knob) * fraction
            var around = Path(bounds.insetBy(dx: -halo, dy: -halo))
            around.addEllipse(in: CGRect(x: x - halo, y: bounds.midY - halo, width: 2 * halo, height: 2 * halo))
            list.append(.save)
            list.append(.clipPath(around, eoFill: true))
            list.append(.fillRRect(bounds, cornerRadius: radius, black(PlatformMetrics.gaugePrimaryAlpha)))
            list.append(.restore)
            list.append(.fillRRect(CGRect(x: x - knob, y: bounds.midY - knob, width: 2 * knob, height: 2 * knob), cornerRadius: knob,
                                   black(PlatformMetrics.gaugePrimaryAlpha)))
        }
    }
}

/// The accessory ring: a 58 pt square with a 6 pt ring at radius 26. Open: an arc of 270°
/// centred on the bottom (242° with bounds labels), round caps, in the primary black, with the
/// marker (a 2.5 pt dot in a 4.5 pt white halo) at the fraction along it. Capacity: a black
/// 30 % track ring under the primary arc from the top, clockwise, round-capped.
@MainActor
package final class GaugeRingNode: LeafNode<_GaugeRing> {
    override package func update(view: _GaugeRing, environment: EnvironmentValues, force: Bool) {
        let previous = self.view.fraction
        super.update(view: view, environment: environment, force: force)
        _animateGaugeValue(self, from: previous, to: view.fraction)
    }

    package var presentedFraction: Double { _presentedGaugeValue(self, view.fraction) }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: PlatformMetrics.gaugeRingDiameter, height: PlatformMetrics.gaugeRingDiameter)
    }

    /// Screen angles (clockwise, 0 at the right): the open arc starts at the bottom left.
    package var arc: (start: Double, sweep: Double) {
        let trim = view.trimmed ? PlatformMetrics.gaugeRingTrimDegrees : 0
        return (135 + trim, 270 - 2 * trim)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = PlatformMetrics.gaugeRingRadius
        let stroke = StrokeStyle(lineWidth: PlatformMetrics.gaugeRingStroke, lineCap: .round)
        let primary = environment._ink(PlatformMetrics.gaugePrimaryAlpha)
        let fraction = min(max(presentedFraction, 0), 1)
        if view.capacity {
            var track = Path()
            track.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            list.append(.strokePath(track, style: StrokeStyle(lineWidth: PlatformMetrics.gaugeRingStroke), environment._ink(PlatformMetrics.gaugeRingTrackAlpha)))
            guard fraction > 0 else { return }
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
            list.append(.strokePath(arc, style: stroke, primary))
        } else {
            let (start, sweep) = arc
            var path = Path()
            path.addArc(center: center, radius: radius, startAngle: .degrees(start), endAngle: .degrees(start + sweep), clockwise: false)
            let angle = (start + sweep * fraction) * .pi / 180
            let marker = CGPoint(x: center.x + radius * CGFloat(_cos(angle)), y: center.y + radius * CGFloat(_sin(angle)))
            let halo = PlatformMetrics.gaugeMarkerHaloRadius, dot = PlatformMetrics.gaugeMarkerRadius
            // The marker's surround is a hole in the arc, as the linear gauge's is.
            let reach = radius + PlatformMetrics.gaugeRingStroke + halo
            var around = Path(CGRect(x: center.x - reach, y: center.y - reach, width: 2 * reach, height: 2 * reach))
            around.addEllipse(in: CGRect(x: marker.x - halo, y: marker.y - halo, width: 2 * halo, height: 2 * halo))
            list.append(.save)
            list.append(.clipPath(around, eoFill: true))
            list.append(.strokePath(path, style: stroke, primary))
            list.append(.restore)
            list.append(.fillRRect(CGRect(x: marker.x - dot, y: marker.y - dot, width: 2 * dot, height: 2 * dot), cornerRadius: dot, primary))
        }
    }
}

/// A gauge's value change under `withAnimation`: the painted fraction tweens through the node's
/// `effect` presentation slot (ProgressView's bar and ring do the same).
@MainActor
func _animateGaugeValue(_ node: ViewNode, from previous: Double, to fraction: Double) {
    guard previous != fraction, let animation = node.runtime.effectiveUpdateAnimation(for: node) else { return }
    let from = node.presentation?.effect?.value(at: node.runtime.animationClock).first ?? previous
    let presentation = node.presentation ?? NodePresentation()
    presentation.effect = Tween(from: [from], to: [fraction], animation: animation, start: node.runtime.animationClock)
    node.presentation = presentation
    node.runtime.register(animating: node)
}

@MainActor
func _presentedGaugeValue(_ node: ViewNode, _ fraction: Double) -> Double {
    node.presentation?.effect?.value(at: node.runtime.animationClock).first ?? fraction
}
