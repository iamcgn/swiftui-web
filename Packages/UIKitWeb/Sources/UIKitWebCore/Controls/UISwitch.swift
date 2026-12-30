// UISwitch (Docs/elements/UIKit/UISwitch.md): the iOS 27 switch, 63 × 28 with a 37 × 24 white
// knob 2 pt in, green (or the tint) when on, the tertiary label colour when off; a fixture whose
// golden is from iOS 26 gets that system's 68 × 30 switch (decision 0028).
import WebFoundation   // NSCoder, for init?(coder:)

/// A control that offers a binary choice, such as on/off.
@preconcurrency @MainActor
open class UISwitch: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum Style: Int, Sendable { case automatic = 0, checkbox, sliding }

    open var isOn = false { didSet { if isOn != oldValue { setNeedsDisplay() } } }
    open var onTintColor: UIColor? { didSet { setNeedsDisplay() } }
    open var thumbTintColor: UIColor? { didSet { setNeedsDisplay() } }
    open var preferredStyle: Style = .automatic
    open var style: Style { .sliding }
    open var title: String?

    /// The switch's fixed geometry on one iOS baseline.
    struct Metrics {
        var size: CGSize
        var knob: CGSize
        var knobInset: CGFloat
        /// iOS 27.2 (uikit/controls/basic, ios/representable/controls): a 63 × 28 track, a
        /// 37 × 24 knob 2 pt in.
        static let iOS27 = Metrics(size: CGSize(width: 63, height: 28), knob: CGSize(width: 37, height: 24), knobInset: 2)
        /// iOS 26.0: a 68 × 30 track, a 38 × 25 knob 2.5 pt in.
        static let iOS26 = Metrics(size: CGSize(width: 68, height: 30), knob: CGSize(width: 38, height: 25), knobInset: 2.5)
        var isIOS26: Bool { size.width == 68 }
    }

    /// The baseline the switch was made on: the scene's when it was created.
    let metrics: Metrics

    public override init(frame: CGRect) {
        metrics = UIKitScene.shared._usesIOS26Metrics ? .iOS26 : .iOS27
        super.init(frame: CGRect(origin: frame.origin, size: metrics.size))
        isAccessibilityElement = true
        // A switch hugs its content on both axes (uikit/controls/intrinsic, ios/representable/controls).
        setContentHuggingPriority(.defaultHigh, for: .horizontal)
        setContentHuggingPriority(.defaultHigh, for: .vertical)
    }

    open func setOn(_ on: Bool, animated: Bool) { isOn = on }

    /// The switch is 63 × 28 whatever frame it is given (`sizeToFit`, the fitting size and the
    /// frame under constraints alike: uikit/controls/basic, uikit/controls/intrinsic,
    /// uikit/autolayout/hugging): a 61 × 28 alignment rect, the intrinsic size, under a 2 pt
    /// inset on the right (SwiftUI aligns a representable switch on it: ios/representable/controls).
    /// On iOS 26 it was 68 × 30 around a 66 × 30 alignment rect.
    override open func sizeThatFits(_ size: CGSize) -> CGSize { metrics.size }
    override open var intrinsicContentSize: CGSize { CGSize(width: metrics.size.width - 2, height: metrics.size.height) }
    override open var alignmentRectInsets: UIEdgeInsets { UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 2) }

    override open var frame: CGRect {
        get { super.frame }
        set { super.frame = CGRect(origin: newValue.origin, size: metrics.size) }
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let wasTracking = isTracking
        super.touchesEnded(touches, with: event)
        if wasTracking, isEnabled, let touch = touches.first, point(inside: touch.location(in: self), with: event) {
            isOn.toggle()
            sendActions(for: .valueChanged)
        }
    }

    /// The switch drawn to the bounds: a capsule track and a white pill knob in the baseline's
    /// proportions (the track scales the knob with its height), green (or the tint) when on, at
    /// half strength when disabled. Off, the iOS 27 track is the tertiary label colour (measured
    /// in light mode: 60, 60, 67 at 30 %), the iOS 26 one the secondary system fill; the iOS 26
    /// knob casts a soft shadow, the iOS 27 one none.
    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let track = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        // Disabled, iOS 27 fades the switch as one picture: no track shows through the knob.
        let fades = !isEnabled && !metrics.isIOS26
        if fades { list.append(.beginGroup(opacity: 0.5)) }
        defer { if fades { list.append(.endGroup) } }
        let dim = isEnabled || fades ? 1.0 : 0.5
        let offFill: RGBA = metrics.isIOS26
            ? (style == .dark ? RGBA(r: 120, g: 120, b: 128, a: 0.32) : RGBA(r: 120, g: 120, b: 128, a: 0.16))
            : (style == .dark ? RGBA(r: 235, g: 235, b: 245, a: 0.3) : RGBA(r: 60, g: 60, b: 67, a: 0.3))
        let fill = (isOn ? (onTintColor ?? .systemGreen).rgba(for: style) : offFill).multiplyingAlpha(by: dim)
        list.append(.fillRRect(track, cornerRadius: track.height / 2, fill))
        let scale = track.height / metrics.size.height
        let inset = metrics.knobInset * scale
        let knobHeight = track.height - 2 * inset
        let knobWidth = min(track.width - 2 * inset, knobHeight * metrics.knob.width / metrics.knob.height)
        let knob = CGRect(x: isOn ? track.maxX - inset - knobWidth : track.minX + inset, y: track.minY + inset, width: knobWidth, height: knobHeight)
        let knobFill = (thumbTintColor ?? .white).rgba(for: style)
        if metrics.isIOS26 {
            list.append(.beginShadow(RGBA(red: 0, green: 0, blue: 0, alpha: 0.15 * dim), radius: 4, offset: CGSize(width: 0, height: 3)))
            list.append(.fillRRect(knob, cornerRadius: knobHeight / 2, knobFill))
            list.append(.endGroup)
        } else {
            list.append(.fillRRect(knob, cornerRadius: knobHeight / 2, knobFill))
        }
    }

    override func decorateSemantics(_ node: inout SemanticsNode) {
        node.role = .switch
        node.isOn = isOn
    }

    override open func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        isOn.toggle()
        sendActions(for: .valueChanged)
        return true
    }
}
