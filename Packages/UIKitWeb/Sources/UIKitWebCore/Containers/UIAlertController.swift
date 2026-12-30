// UIAlertController and modal presentation (Docs/elements/UIKit/Presentation.md): alerts and
// action sheets as the iOS 27 centred glass card, presented view controllers as a page sheet
// card over a dimmed screen. Geometry from UIKit on the iPhone SE simulator.
import WebFoundation   // NSCoder, for init?(coder:)

/// An action that can be taken when the user taps a button in an alert.
@preconcurrency @MainActor
public final class UIAlertAction {
    public enum Style: Int, Sendable { case `default` = 0, cancel, destructive }
    public let title: String?
    public let style: Style
    public var isEnabled = true
    /// What assistive technologies read for the action's button (its title when nil).
    public var accessibilityLabel: String?
    public var accessibilityIdentifier: String?
    let handler: ((UIAlertAction) -> Void)?

    public init(title: String?, style: Style, handler: ((UIAlertAction) -> Void)? = nil) {
        self.title = title
        self.style = style
        self.handler = handler
    }
}

/// How serious an alert is (iOS 16).
public enum UIAlertControllerSeverity: Int, Sendable {
    case `default` = 0
    case critical = 1
}

/// An object that displays an alert message.
@preconcurrency @MainActor
open class UIAlertController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum Style: Int, Sendable { case actionSheet = 0, alert }

    public let preferredStyle: Style
    open var message: String?
    public private(set) var actions: [UIAlertAction] = []
    open var preferredAction: UIAlertAction?
    public private(set) var textFields: [UITextField]?
    /// How serious the alert is (iOS 16). Critical alerts look the same here: the iPhone card
    /// shows both alike; the Mac Catalyst warning badge is not drawn.
    open var severity: UIAlertControllerSeverity = .default

    /// The card on iOS 27: 320 wide, centred, 34 pt corners (uikit/alert/basic; 27.5 in from the
    /// sides of a 375 pt window).
    static let cardWidth: CGFloat = 320
    static let cornerRadius: CGFloat = 34
    static let actionHeight: CGFloat = 48
    static let actionGap: CGFloat = 8
    static let actionInset: CGFloat = 16
    /// An action sheet anchored to a source (its popover presentation controller's source view
    /// or bar button item) is a 240 pt popover above it, laid out as the card is but with a
    /// header 1.5 shorter, and without the cancel action (uikit/alert/anchored).
    static let anchoredWidth: CGFloat = 240

    /// Whether the action sheet floats over its source as a popover.
    package var isAnchored: Bool {
        guard preferredStyle == .actionSheet, let popover = popoverPresentationController else { return false }
        return popover.sourceView != nil || popover.barButtonItem != nil
    }

    public init(title: String?, message: String?, preferredStyle: Style) {
        self.preferredStyle = preferredStyle
        self.message = message
        super.init(nibName: nil, bundle: nil)
        self.title = title
        modalPresentationStyle = .custom
    }

    open func addAction(_ action: UIAlertAction) {
        actions.append(action)
        viewIfLoaded?.setNeedsLayout()
    }

    /// A text field in the card: 17 pt over a grey pill (uikit/alert/textfield); the handler
    /// configures it before it is added.
    open func addTextField(configurationHandler: ((UITextField) -> Void)? = nil) {
        let field = UITextField()
        field.borderStyle = .none
        field.font = .systemFont(ofSize: 17)
        configurationHandler?(field)
        textFields = (textFields ?? []) + [field]
        viewIfLoaded?.setNeedsLayout()
    }

    static let fieldRowHeight: CGFloat = 48
    /// The pill is 12 below the header and 20 above the actions, 16 of which are the actions' own.
    static let fieldsTopGap: CGFloat = 12
    static let fieldsBottomGap: CGFloat = 4

    /// The text fields' block under the header: 48 per field in one pill, 12 above and 4 below.
    var fieldsHeight: CGFloat {
        let count = textFields?.count ?? 0
        return count == 0 ? 0 : Self.fieldsTopGap + Self.fieldRowHeight * CGFloat(count) + Self.fieldsBottomGap
    }

    open override func loadView() {
        let view = AlertCardView(controller: self)
        self.view = view
    }

    /// The card's size for a width: the header (title and message lines) over the actions.
    func cardSize(width: CGFloat) -> CGSize {
        let card = view as? AlertCardView
        let header = card?.headerHeight ?? 0
        let shown = orderedActions.count
        let actionsHeight: CGFloat
        if actionsAreSideBySide {
            actionsHeight = Self.actionHeight + 2 * Self.actionInset
        } else {
            actionsHeight = shown == 0 ? 0 : Self.actionInset * 2 + Self.actionHeight * CGFloat(shown) + Self.actionGap * CGFloat(shown - 1)
        }
        return CGSize(width: width, height: header + fieldsHeight + actionsHeight)
    }

    /// Two actions share one row, an action sheet's too (iOS 27); three or more stack, and so do
    /// an anchored sheet's.
    var actionsAreSideBySide: Bool { !isAnchored && actions.count == 2 }

    /// The actions in the order shown: the cancel action last (and, side by side, first on the
    /// left); an anchored sheet shows no cancel action (a tap outside dismisses it).
    package var orderedActions: [UIAlertAction] {
        let cancel = actions.filter { $0.style == .cancel }
        let others = actions.filter { $0.style != .cancel }
        if isAnchored { return others }
        return actionsAreSideBySide ? cancel + others : others + cancel
    }

    func perform(_ action: UIAlertAction) {
        dismiss(animated: true) { action.handler?(action) }
    }
}

/// The alert card on iOS 27: a glass panel with 34 pt corners. A title over a message is 17 pt
/// semibold and leading, 30 in and 23.5 down, with the message 7 below it in the secondary
/// label's colour (15 pt, 23 pt lines); a title alone is 17 pt regular and centred. The action
/// buttons are 48 tall capsules 16 in, 8 apart, in one grey; only the preferred action takes
/// the tint. Frames read from UIKit's own views.
@preconcurrency @MainActor
final class AlertCardView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    unowned let controller: UIAlertController
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private var buttons: [AlertActionButton] = []

    init(controller: UIAlertController) {
        self.controller = controller
        super.init(frame: .zero)
        titleLabel.numberOfLines = 0
        messageLabel.font = .systemFont(ofSize: 15)
        messageLabel.numberOfLines = 0
        addSubview(titleLabel)
        addSubview(messageLabel)
    }

    static let textInset: CGFloat = 30
    static let titleTop: CGFloat = 23.5
    static let titleLine: CGFloat = 24.5
    static let messageGap: CGFloat = 7
    static let messageLine: CGFloat = 23
    /// The secondary label's colour in the light; on the dark glass fainter (110 on 32, fitted).
    static let messageInk = UIColor(_light: UIColor.secondaryLabel.light, _dark: RGBA(r: 255, g: 255, b: 255, a: 0.35))

    private var hasTitle: Bool { !(controller.title ?? "").isEmpty }
    private var hasMessage: Bool { !(controller.message ?? "").isEmpty }

    /// Gives the labels their text and looks: which look a title takes depends on the message.
    private func updateLabels() {
        titleLabel.text = controller.title
        messageLabel.text = controller.message
        titleLabel.font = .systemFont(ofSize: 17, weight: hasMessage ? .semibold : .regular)
        titleLabel.textAlignment = hasMessage ? .natural : .center
        titleLabel.textColor = .label
        // A message without a title is centred as a lone title is (not measured).
        messageLabel.textAlignment = hasTitle ? .natural : .center
        messageLabel.textColor = Self.messageInk
    }

    private func titleHeight(width: CGFloat) -> CGFloat { lines(titleLabel, width: width) * Self.titleLine }
    private func messageHeight(width: CGFloat) -> CGFloat { lines(messageLabel, width: width) * Self.messageLine - 2 }

    /// The header over the fields and the actions: 50 for a title alone (48.5 anchored), 79 with
    /// a one-line message, 23 more per further line.
    var headerHeight: CGFloat {
        let width = (controller.isAnchored ? UIAlertController.anchoredWidth : bounds.width > 0 ? bounds.width : UIAlertController.cardWidth) - 2 * Self.textInset
        updateLabels()
        guard hasTitle || hasMessage else { return 0 }
        var height = Self.titleTop
        if hasTitle { height += titleHeight(width: width) }
        if hasMessage { height += (hasTitle ? Self.messageGap : 0) + messageHeight(width: width) }
        return height + (hasMessage ? 3 : 2) - (controller.isAnchored ? 1.5 : 0)
    }

    /// The pill the text fields share (in the card): 15 in, a 48 pt row per field, with a line
    /// between two rows (uikit/alert/textfields).
    var fieldPill: CGRect? {
        guard let count = controller.textFields?.count, count > 0 else { return nil }
        return CGRect(x: 15, y: headerHeight + UIAlertController.fieldsTopGap, width: bounds.width - 30, height: UIAlertController.fieldRowHeight * CGFloat(count))
    }

    private func lines(_ label: UILabel, width: CGFloat) -> CGFloat {
        let fitted = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return max(1, (fitted.height / (label.font.lineHeight + label.font.leading)).rounded())
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateLabels()
        let width = bounds.width - 2 * Self.textInset
        var y = Self.titleTop
        titleLabel.isHidden = !hasTitle
        messageLabel.isHidden = !hasMessage
        if hasTitle {
            titleLabel.frame = CGRect(x: Self.textInset, y: y, width: width, height: titleHeight(width: width))
            y = titleLabel.frame.maxY + Self.messageGap
        }
        if hasMessage { messageLabel.frame = CGRect(x: Self.textInset, y: y, width: width, height: messageHeight(width: width)) }
        // The text fields in their rows: 15 in, 7 down, 35 tall.
        if let pill = fieldPill {
            for (index, field) in (controller.textFields ?? []).enumerated() {
                if field.superview !== self { addSubview(field) }
                field.frame = CGRect(x: pill.minX + 15, y: pill.minY + UIAlertController.fieldRowHeight * CGFloat(index) + 7, width: pill.width - 30, height: 35)
            }
        }
        // The action buttons under the header and the fields.
        let ordered = controller.orderedActions
        if buttons.count != ordered.count || zip(buttons, ordered).contains(where: { $0.action !== $1 || $0.isPreferred != ($1 === controller.preferredAction) }) {
            for button in buttons { button.removeFromSuperview() }
            buttons = ordered.map { action in
                let button = AlertActionButton(action: action, isPreferred: action === controller.preferredAction)
                button.addAction(UIAction { [weak self] _ in self?.controller.perform(action) }, for: .primaryActionTriggered)
                addSubview(button)
                return button
            }
        }
        let sideInset = UIAlertController.actionInset
        let top = headerHeight + controller.fieldsHeight + sideInset
        let inner = bounds.width - 2 * sideInset
        if controller.actionsAreSideBySide {
            let each = (inner - UIAlertController.actionGap) / 2
            for (index, button) in buttons.enumerated() {
                button.frame = CGRect(x: sideInset + (each + UIAlertController.actionGap) * CGFloat(index), y: top, width: each, height: UIAlertController.actionHeight)
            }
        } else {
            for (index, button) in buttons.enumerated() {
                button.frame = CGRect(x: sideInset, y: top + (UIAlertController.actionHeight + UIAlertController.actionGap) * CGFloat(index),
                                      width: inner, height: UIAlertController.actionHeight)
            }
        }
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        // The glass: (237, 237, 237) over the 20 % dim on white and 32 over black. Anchored, the
        // card floats over the undimmed screen and takes the popover's ground.
        let fill: RGBA = controller.isAnchored ? PresentedGround.popover.rgba(for: style)
            : style == .dark ? RGBA(r: 36, g: 36, b: 36, a: 0.9) : RGBA(r: 255, g: 255, b: 255, a: 0.65)
        list.append(.fillPath(Path(roundedRect: rect, cornerRadius: UIAlertController.cornerRadius, style: .continuous), fill))
        if style == .light {
            // The hairline just outside the card, as round the other floating panels.
            let outside = Path(roundedRect: rect.insetBy(dx: -0.25, dy: -0.25), cornerRadius: UIAlertController.cornerRadius + 0.25, style: .continuous)
            list.append(.strokePath(outside, style: StrokeStyle(lineWidth: 0.5), PresentedGround.edge))
        }
        if let pill = fieldPill {
            list.append(.fillPath(Path(roundedRect: context.absoluteRect(pill), cornerRadius: UIAlertController.fieldRowHeight / 2, style: .continuous), Self.controlFill(for: style)))
            // Between two rows, a one point line from the text to 15 short of the pill's end.
            for row in 1..<max(1, controller.textFields?.count ?? 0) {
                let y = pill.minY + UIAlertController.fieldRowHeight * CGFloat(row) - 1
                let line = context.absoluteRect(CGRect(x: pill.minX + 15, y: y, width: pill.width - 30, height: 1))
                list.append(.fillRect(line, style == .dark ? RGBA(r: 255, g: 255, b: 255, a: 0.31) : RGBA(r: 0, g: 0, b: 0, a: 0.31)))
            }
        }
    }

    /// The grey of the buttons and the fields' pill, fitted: 206 on the card's 237, 223 on an
    /// anchored card's 254, 60 on the dark card's 32.
    static func controlFill(for style: UIUserInterfaceStyle) -> RGBA {
        style == .dark ? RGBA(r: 255, g: 255, b: 255, a: 0.126) : RGBA(r: 0, g: 0, b: 0, a: 0.125)
    }
}

/// One action button: a 48 pt grey capsule with a 17 pt medium title, red for a destructive
/// action; the preferred action is filled with the tint under a white semibold title.
@preconcurrency @MainActor
final class AlertActionButton: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    let action: UIAlertAction
    let isPreferred: Bool
    /// The system red, lighter on the dark glass (uikit/dark/alert).
    static let destructiveInk = UIColor(_light: UIColor.systemRed.light, _dark: RGBA(r: 255, g: 104, b: 107))
    private let label = UILabel()

    init(action: UIAlertAction, isPreferred: Bool) {
        self.action = action
        self.isPreferred = isPreferred
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = action.accessibilityLabel ?? action.title
        accessibilityIdentifier = action.accessibilityIdentifier
        isEnabled = action.isEnabled
        label.text = action.title
        label.font = .systemFont(ofSize: 17, weight: isPreferred ? .semibold : .medium)
        label.textAlignment = .center
        addSubview(label)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.textColor = isPreferred ? .white : (action.style == .destructive ? Self.destructiveInk : .label)
        let width = label.intrinsicContentSize.width
        label.frame = CGRect(x: ((bounds.width - width) / 2 * 2).rounded() / 2, y: 12, width: width, height: 24.5)
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        let fill = isPreferred ? tintColor.rgba(for: style) : AlertCardView.controlFill(for: style)
        list.append(.fillRRect(rect, cornerRadius: rect.height / 2, fill))
    }
}

/// What a presentation puts in the window: a dimming view over the presenter and the presented
/// controller's view as the card its style calls for.
@preconcurrency @MainActor
final class PresentationContainerView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    /// Weak: the presenter owns the presented controller, and a container whose controller has
    /// gone (a presenter released while presenting) leaves the window at the next layout.
    private(set) weak var controller: UIViewController?
    let dimming = UIView()

    init(controller: UIViewController, frame: CGRect) {
        self.controller = controller
        super.init(frame: frame)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dimming.frame = bounds
        dimming.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(dimming)
    }

    /// Whether what lies behind shows its tint dimmed: under an alert, a sheet or a popover, not
    /// under a menu or a full-screen presentation, nor a detent the app left undimmed.
    var dimsTint: Bool {
        guard let controller, !(controller is MenuPanelController) else { return false }
        if controller is UIAlertController { return true }
        if let sheet = controller.sheetPresentationController, let undimmed = sheet.largestUndimmedDetentIdentifier {
            let order = sheet.detents.map(\.identifier)
            if let limit = order.firstIndex(of: undimmed), let now = order.firstIndex(where: { $0 == sheet.currentDetent?.identifier }), now <= limit { return false }
        }
        switch controller.modalPresentationStyle {
        case .fullScreen, .overFullScreen, .currentContext, .overCurrentContext, .custom, .none: return false
        default: return true
        }
    }

    /// Tells what lies behind that its tint may have changed.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        (window ?? lastWindow)?.tintColorDidChange()
        lastWindow = window
    }
    private weak var lastWindow: UIWindow?

    /// A tap on the dimming outside a sheet dismisses it (alerts stay).
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first, let controller, let content = controller.viewIfLoaded else { return }
        let location = touch.location(in: self)
        let anchoredAlert = (controller as? UIAlertController)?.isAnchored == true
        if !content.frame.contains(location), !(controller is UIAlertController) || anchoredAlert, !controller.isModalInPresentation {
            // The presentation controller's delegate may veto the dismissal and hears of it.
            let adaptive = controller.presentationController?.adaptiveDelegate
            if let presentation = controller.presentationController, let adaptive, !adaptive.presentationControllerShouldDismiss(presentation) {
                adaptive.presentationControllerDidAttemptToDismiss(presentation)
                return
            }
            if let presentation = controller.presentationController { adaptive?.presentationControllerWillDismiss(presentation) }
            controller.dismiss(animated: true) { [weak controller] in
                guard let controller, let presentation = controller.presentationController else { return }
                presentation.adaptiveDelegate?.presentationControllerDidDismiss(presentation)
                if let popover = presentation as? UIPopoverPresentationController { (popover.delegate as? any UIPopoverPresentationControllerDelegate)?.popoverPresentationControllerDidDismissPopover(popover) }
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let controller else { removeFromSuperview(); return }
        guard let content = controller.viewIfLoaded else { return }
        let size = bounds.size
        if let alert = controller as? UIAlertController, alert.isAnchored {
            // An anchored action sheet: a 240 pt card above its source with the arrow below it
            // (uikit/alert/anchored).
            layoutPopover(content, size: size, panelSize: alert.cardSize(width: UIAlertController.anchoredWidth))
            return
        }
        if let alert = controller as? UIAlertController {
            // The alert card: 320 wide, centred to the half point.
            dimming.backgroundColor = Self.dim
            let width = min(UIAlertController.cardWidth, size.width)
            content.bounds.size.width = width
            let card = alert.cardSize(width: width)
            func centred(_ room: CGFloat) -> CGFloat { room.rounded() / 2 }
            content.frame = CGRect(x: centred(size.width - width), y: centred(size.height - card.height), width: width, height: card.height)
            content.layer.cornerRadius = UIAlertController.cornerRadius
            content.layer.cornerCurve = .continuous
            return
        }
        if let menu = controller as? MenuPanelController {
            dimming.backgroundColor = .clear
            menu.layoutPanel(in: self)
            return
        }
        switch controller.modalPresentationStyle {
        case .fullScreen, .overFullScreen, .currentContext, .overCurrentContext, .custom, .none:
            dimming.backgroundColor = .clear
            content.frame = bounds
        case .popover where controller.popoverPresentationController?.staysPopover == true:
            var panelSize = controller.preferredContentSize
            if panelSize.width <= 0 || panelSize.height <= 0 { panelSize = CGSize(width: 320, height: 480) }
            layoutPopover(content, size: size, panelSize: panelSize)
        default:
            dimming.backgroundColor = Self.dim
            let sheet = controller.sheetPresentationController
            let insets = safeAreaInsets
            let top = max(Self.sheetTop, insets.top)
            let detented = sheet?.currentDetent?.identifier == .medium || sheet?.currentDetent?.resolver != nil
            content.transform = .identity
            content.layer.cornerCurve = .continuous
            content.clipsToBounds = true
            if size.height < Self.fullScreenBelowHeight {
                // A short window (an iPhone on its side): the sheet covers it.
                content.frame = bounds
                content.layer.cornerRadius = 0
                content.layer.cornerRadii = nil
                content.presentedGround = nil
                layoutGrabber(over: content, visible: false)
                return
            }
            if detented {
                // The sheet floats 8 in from the sides and the bottom, scaled to that width
                // about its bottom edge. It is as tall as the detent plus the bottom safe area.
                let room = size.height - top - insets.bottom
                let detent = sheet?.currentDetent?.resolver.flatMap { $0(room) } ?? Self.mediumDetentHeight(room: room, window: size.height)
                let height = min(detent, room) + insets.bottom
                let scale = (size.width - 2 * Self.detentMargin) / size.width
                content.bounds = CGRect(origin: content.bounds.origin, size: CGSize(width: size.width, height: height))
                content.center = CGPoint(x: size.width / 2, y: size.height - Self.detentMargin - height * scale / 2)
                content.transform = CGAffineTransform(scaleX: scale, y: scale)
                content.layer.cornerRadius = sheet?.preferredCornerRadius ?? Self.detentTopRadius
                // The bottom corners follow the display's: rounder on a screen with a home indicator.
                let bottom = insets.bottom > 0 ? Self.detentBottomRadiusWithHomeIndicator : Self.detentBottomRadius
                content.layer.cornerRadii = sheet?.preferredCornerRadius == nil
                    ? RectangleCornerRadii(topLeading: Self.detentTopRadius, bottomLeading: bottom, bottomTrailing: bottom, topTrailing: Self.detentTopRadius) : nil
                content.layer.maskedCorners = .all
                content.presentedGround = .sheet
                Self.castShadow(from: content.layer, opacity: 0.115, radius: 14.5, down: 7)
            } else {
                // The page sheet: from the status bar (20 where there is none) to the bottom, 38 pt
                // top corners and square bottom ones, over the dim (uikit/sheet/page).
                content.frame = CGRect(x: 0, y: top, width: size.width, height: size.height - top)
                content.layer.cornerRadius = sheet?.preferredCornerRadius ?? 38
                content.layer.cornerRadii = nil
                content.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                content.presentedGround = .elevated
                content.layer.shadowOpacity = 0
            }
            layoutGrabber(over: content, visible: sheet?.prefersGrabberVisible == true)
        }
    }

    /// What an alert or a sheet lays over the screen: white reads 204 under it, 133 in the dark.
    static let dim = UIColor(_light: RGBA(red: 0, green: 0, blue: 0, alpha: 0.2), _dark: RGBA(red: 0, green: 0, blue: 0, alpha: 0.48))
    /// The page sheet's top where there is no status bar or notch.
    static let sheetTop: CGFloat = 20
    /// Below this window height a sheet covers the window: it does at 460 and floats at 480.
    static let fullScreenBelowHeight: CGFloat = 470
    static let detentMargin: CGFloat = 8
    // Unscaled corner radii, fitted: 37 on screen at the top of an iPhone 17 (width 402); at the
    // bottom 53 there, and 20 on an iPhone SE, whose display has square corners.
    static let detentTopRadius: CGFloat = 38.5
    static let detentBottomRadius: CGFloat = 20
    static let detentBottomRadiusWithHomeIndicator: CGFloat = 55

    /// The medium detent: 0.56 of the room between the sheet's top and the bottom safe area, and
    /// 0.63 in a short window. Fitted: 0.63 at window heights 480, 500, 560 and 568, 0.56 at
    /// 570, 667, 874 and 956, to the half point; the switch lies between 568 and 570.
    static func mediumDetentHeight(room: CGFloat, window: CGFloat) -> CGFloat {
        let scale = UIScreen.main.scale
        return ((window < 569 ? 0.63 : 0.56) * room * scale).rounded() / scale
    }

    /// The grabber: 60 × 4, 6 below the sheet's top, scaled with the sheet (uikit/sheet/medium).
    private var grabber: GrabberView?

    private func layoutGrabber(over content: UIView, visible: Bool) {
        guard visible else { grabber?.removeFromSuperview(); grabber = nil; return }
        let view = grabber ?? GrabberView(frame: .zero)
        if view.superview !== self { addSubview(view) }
        grabber = view
        let scale = content.transform.a
        view.frame = CGRect(x: content.frame.midX - 30 * scale, y: content.frame.minY + 6 * scale, width: 60 * scale, height: 4 * scale)
        bringSubviewToFront(view)
    }

    /// A popover (or an anchored action sheet): a card of `panelSize` centred on its source,
    /// 13 above it with a 24 × 13 arrow pointing at the source's centre (below it when there is
    /// no room above), 34 pt corners, no dim, a soft shadow (uikit/popover/basic). The arrow lies
    /// outside the presented view's frame.
    private func layoutPopover(_ content: UIView, size: CGSize, panelSize: CGSize) {
        dimming.backgroundColor = .clear
        guard let popover = controller?.popoverPresentationController else { content.frame = bounds; return }
        var panelSize = panelSize
        panelSize.width = min(panelSize.width, size.width - 2 * popover.popoverLayoutMargins.left)
        panelSize.height = min(panelSize.height, size.height - 2 * popover.popoverLayoutMargins.top)
        let source = popover.sourceFrame(in: self) ?? CGRect(x: size.width / 2, y: size.height / 2, width: 0, height: 0)
        let arrow = Self.popoverArrowSize
        let fitsAbove = source.minY - arrow.height - panelSize.height >= popover.popoverLayoutMargins.top
        let pointsDown = popover.permittedArrowDirections.contains(.down) && (fitsAbove || !popover.permittedArrowDirections.contains(.up))
        popover.arrowDirection = pointsDown ? .down : .up
        var x = (source.midX - panelSize.width / 2).rounded()
        x = min(max(x, popover.popoverLayoutMargins.left), size.width - popover.popoverLayoutMargins.right - panelSize.width)
        let cardY = pointsDown ? source.minY - arrow.height - panelSize.height : source.maxY + arrow.height
        let arrowFrame = CGRect(x: source.midX - arrow.width / 2, y: pointsDown ? cardY + panelSize.height : cardY - arrow.height, width: arrow.width, height: arrow.height)
        content.frame = CGRect(x: x, y: cardY, width: panelSize.width, height: panelSize.height)
        content.presentedGround = .popover
        if arrowView.superview !== self { addSubview(arrowView) }
        arrowView.pointsDown = pointsDown
        arrowView.frame = arrowFrame
        content.layer.cornerRadius = Self.popoverCornerRadius
        content.layer.cornerCurve = .continuous
        content.clipsToBounds = !(content is AlertCardView)
        Self.castShadow(from: content.layer, opacity: 0.09, radius: 9, down: 6)
    }

    /// A floating card's shadow, fitted: beside a popover on white the screen reads 244 at its
    /// edge and 251 8 pt out, 250 above and 239 below; around a sheet on the dimmed 204 it reads
    /// 193 at the sides, 196 above and 188 below.
    private static func castShadow(from layer: CALayer, opacity: Float, radius: CGFloat, down: CGFloat) {
        layer.shadowColor = RGBA(red: 0, green: 0, blue: 0, alpha: 1).cgColor
        layer.shadowOpacity = opacity
        layer.shadowRadius = radius
        layer.shadowOffset = CGSize(width: 0, height: down)
    }

    static let popoverArrowSize = CGSize(width: 24, height: 13)
    static let popoverCornerRadius: CGFloat = 34
    private lazy var arrowView = PopoverArrowView(frame: .zero)
}

/// The sheet's grabber.
@preconcurrency @MainActor
final class GrabberView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }
    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        // (197, 197, 201) on the light sheet; the dark one is not measured.
        list.append(.fillRRect(rect, cornerRadius: rect.height / 2, UIColor.tertiaryLabel.rgba(for: style)))
    }
}

/// A popover's arrow: the bare glass, whatever the panel's own background is.
@preconcurrency @MainActor
final class PopoverArrowView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    var pointsDown = true { didSet { setNeedsDisplay() } }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }
    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        var path = Path()
        if pointsDown {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        path.closeSubpath()
        list.append(.fillPath(path, PresentedGround.popover.rgba(for: style)))
    }
}
