// Input views (Docs/elements/UIKit/UITextField.md, "Input views"): `UIInputView`, a view with
// the keyboard's look for a text field's accessory (KeyboardToolbar's toolbar above Runestone's
// editor in GistHub), `UIInputViewAudioFeedback`, and the responder's `inputView` and
// `inputAccessoryView`. While a responder with an accessory is first responder its window
// shows the accessory along the bottom, above the on-screen keyboard when the host reports
// one (`UIKitScene.keyboardFrame`) and above the home indicator when it does not, as UIKit
// shows it with a hardware keyboard. A custom `inputView` (or an input view controller's view)
// shows in place of the keyboard: the host's element asks the browser for no keyboard of its
// own (inputmode "none"), the view docks along the bottom of the window, reaching under the
// home indicator (modelled, not measured), with the accessory on top of it, and the keyboard
// notifications report its frame as the keyboard's. A hardware keyboard still types into the
// field, as on iOS. `UIDevice.playInputClick()` is a stub only: Apple's click is a recording a
// page does not have, so it plays silently (and warns once) when a shown input view or
// accessory enables input clicks.
import WebFoundation   // NSCoder, for init?(coder:)

/// A view whose background matches the keyboard's, for an input view or accessory.
@preconcurrency @MainActor
open class UIInputView: UIView {
    public enum Style: Int, Sendable {
        /// No background of its own.
        case `default` = 0
        /// The keyboard's background: light gray, or dark gray in the dark appearance.
        case keyboard = 1
    }

    open var inputViewStyle: Style { style }
    private let style: Style
    /// Whether the view sizes itself with Auto Layout instead of its frame's height.
    open var allowsSelfSizing = false

    public init(frame: CGRect, inputViewStyle: Style) {
        style = inputViewStyle
        super.init(frame: frame)
        if inputViewStyle == .keyboard { backgroundColor = Self.keyboardBackground }
    }

    public override init(frame: CGRect) {
        style = .default
        super.init(frame: frame)
    }

    public required init?(coder: NSCoder) {
        style = .default
        super.init(coder: coder)
    }

    /// The keyboard's background (iOS 17's: 209/212/217 light, 43/43/43 dark).
    static let keyboardBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 43 / 255, green: 43 / 255, blue: 43 / 255, alpha: 1)
            : UIColor(red: 209 / 255, green: 212 / 255, blue: 217 / 255, alpha: 1)
    }
}

/// A view controller for a custom keyboard or an input view: its `inputView`, its own view
/// unless one is set, is the view a responder shows in place of the keyboard. Switching input
/// modes does nothing (a page has one keyboard), and no keyboard has full access.
@preconcurrency @MainActor
open class UIInputViewController: UIViewController {
    private var customInputView: UIView?
    /// The input view the controller manages: its view (a `UIInputView`), unless one is set.
    open override var inputView: UIView? {
        get { customInputView ?? view }
        set { customInputView = newValue }
    }
    /// The controller's view is an input view with the keyboard's background.
    open override func loadView() {
        view = UIInputView(frame: .zero, inputViewStyle: .keyboard)
    }
    /// Whether the keyboard should show a key to switch to the next keyboard.
    open var needsInputModeSwitchKey: Bool { false }
    /// Whether the user gave the keyboard full access.
    open var hasFullAccess: Bool { false }
    /// The keyboard's language, as a BCP 47 tag; nil when unset.
    open var primaryLanguage: String?
    /// Switches to the next keyboard.
    open func advanceToNextInputMode() {}
    /// Dismisses the keyboard: the responder showing this controller's view stops editing.
    open func dismissKeyboard() {
        let scene = UIKitScene.shared
        guard let responder = scene.firstResponder, responder.inputViewController === self
                || responder.inputAccessoryViewController === self else { return }
        _ = responder.resignFirstResponder()
    }
}

/// An input view that plays the keyboard's click when `UIDevice.current.playInputClick()` is
/// called while it shows (on the web the click is silent: a stub only).
@preconcurrency @MainActor
public protocol UIInputViewAudioFeedback: AnyObject {
    var enableInputClicksWhenVisible: Bool { get }
}

extension UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { false }
}

extension UIResponder {
    /// The view this responder shows in place of the keyboard: its input view controller's
    /// view, or else its `inputView` (UIKit's order).
    var shownInputView: UIView? { inputViewController?.inputView ?? inputView }
    /// The view shown above the keyboard: the accessory controller's view, or else the accessory.
    var shownInputAccessory: UIView? { inputAccessoryViewController?.inputView ?? inputAccessoryView }
}

extension UIKitScene {
    /// The height an input view without one of its own takes: the iPhone keyboard's letters in
    /// portrait (modelled).
    static let defaultInputViewHeight: CGFloat = 216

    /// The window the first responder's input views show in.
    private var inputViewWindow: UIWindow? {
        (firstResponder as? UIView)?.window ?? windows.first(where: { $0.isKeyWindow }) ?? windows.last
    }

    /// A docked view's height: its frame's, else its intrinsic height, else what Auto Layout fits.
    private func dockedHeight(of view: UIView, in window: UIWindow, fallback: CGFloat) -> CGFloat {
        var height = view.frame.height
        if let input = view as? UIInputView, input.allowsSelfSizing { height = 0 }
        if height <= 0 { height = max(view.intrinsicContentSize.height, 0) }
        if height <= 0 { height = view.systemLayoutSizeFitting(CGSize(width: window.bounds.width, height: 0)).height }
        return height > 0 ? height : fallback
    }

    /// Shows the first responder's custom input view along the bottom of its window in place of
    /// the keyboard, and takes down the one shown before; the keyboard notifications follow.
    func updateInputView() {
        let input = firstResponder?.shownInputView
        if let docked = dockedInputView, docked !== input {
            if docked.superview is UIWindow { docked.removeFromSuperview() }
            dockedInputView = nil
        }
        var frame: CGRect?
        if let input, let window = inputViewWindow {
            // The view's own height is read when it first docks (or every time, when it sizes
            // itself), and the home indicator's strip is added below it.
            if dockedInputView !== input || (input as? UIInputView)?.allowsSelfSizing == true {
                dockedInputHeight = dockedHeight(of: input, in: window, fallback: Self.defaultInputViewHeight)
            }
            let height = dockedInputHeight + window.safeAreaInsets.bottom
            let docked = CGRect(x: 0, y: window.bounds.maxY - height, width: window.bounds.width, height: height)
            input.frame = docked
            if input.superview !== window { window.addSubview(input) } else { window.bringSubviewToFront(input) }
            dockedInputView = input
            frame = docked.offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        }
        if frame != inputViewFrame {
            let previous = keyboardFrame
            inputViewFrame = frame
            postKeyboardChange(from: previous, to: keyboardFrame)
            setNeedsFrame()
        }
    }

    /// Shows the first responder's input view in place of the keyboard and its accessory along
    /// the bottom of its window, and takes down the ones shown before.
    func updateInputAccessory() {
        updateInputView()
        let accessory = firstResponder?.shownInputAccessory
        if let docked = dockedInputAccessory, docked !== accessory {
            if docked.superview is UIWindow { docked.removeFromSuperview() }
            dockedInputAccessory = nil
        }
        guard let accessory, let window = inputViewWindow else { return }
        let height = dockedHeight(of: accessory, in: window, fallback: 0)
        let bottom = keyboardFrame.map { min($0.minY - window.frame.minY, window.bounds.maxY) } ?? window.bounds.maxY - window.safeAreaInsets.bottom
        accessory.frame = CGRect(x: 0, y: bottom - height, width: window.bounds.width, height: height)
        if accessory.superview !== window { window.addSubview(accessory) } else { window.bringSubviewToFront(accessory) }
        dockedInputAccessory = accessory
    }

    /// Whether a shown input view or accessory enables the keyboard's click.
    var inputClicksEnabled: Bool {
        [dockedInputView, dockedInputAccessory].contains { view in
            guard let view, view.window != nil else { return false }
            return (view as? any UIInputViewAudioFeedback)?.enableInputClicksWhenVisible ?? false
        }
    }
}
