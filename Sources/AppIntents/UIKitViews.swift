// AppIntents' UIKit views: the Siri tip and the button that opens the app's shortcuts in the
// Shortcuts app. As with `SiriTipView` and `ShortcutsLink`, neither Siri nor Shortcuts is on the
// web, so both stay hidden and take no room; they keep what the app sets so its layout code runs.
// Both are stubs only in a browser and the desktop app, which have neither Siri nor Shortcuts:
// each warns once in the console (`_WebStub`) when the app sets its intent or its action.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import UIKit

/// A tip suggesting the phrase that runs an intent, for UIKit layouts. Hidden on the web.
open class SiriTipUIView: UIView {
    /// The tip's look.
    open var style: SiriTipViewStyle
    /// Whether the tip shows a close button.
    open var allowsDismissal = true
    /// Whether the tip is showing. Siri can't be asked on the web, so it stays hidden whatever
    /// this says.
    open var isPresented = true
    /// The intent's type name, once the app sets one.
    public private(set) var intentIdentifier: String?

    public init(style: SiriTipViewStyle = .automatic) {
        self.style = style
        super.init(frame: .zero)
        isHidden = true
    }

    public required init?(coder: NSCoder) { return nil }

    /// The intent whose phrase the tip suggests.
    open func setIntent<Intent: AppIntent>(intent: Intent) {
        intentIdentifier = Intent.persistentIdentifier
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri to suggest the phrase to.
        _WebStub.used("SiriTipUIView.setIntent(intent:)", "the tip stays hidden and takes no room")
    }

    override open func didMoveToWindow() {
        super.didMoveToWindow()
        isHidden = true
    }

    override open var intrinsicContentSize: CGSize { .zero }
    override open func sizeThatFits(_ size: CGSize) -> CGSize { .zero }
}

/// The button that opens the app's shortcuts in the Shortcuts app, for UIKit layouts. There is
/// no Shortcuts app on the web, so it stays hidden; its targets are kept and never called.
open class ShortcutsUIButton: UIView {
    /// The button's look.
    open var style: ShortcutsLinkStyle
    private lazy var control = UIControl(frame: .zero)

    public init(style: ShortcutsLinkStyle = .automatic) {
        self.style = style
        super.init(frame: .zero)
        isHidden = true
    }

    public required init?(coder: NSCoder) { return nil }

    #if canImport(ObjectiveC)
    /// Adds an action for the button's events, as on a control.
    open func addTarget(_ target: Any?, action: Selector, for controlEvents: UIControl.Event) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Shortcuts app to open.
        _WebStub.used("ShortcutsUIButton.addTarget(_:action:for:)", "the button stays hidden and its action is never called")
        control.addTarget(target, action: action, for: controlEvents)
    }
    #endif

    /// The closure form of target-action, as `UIControl` takes it where there are no selectors.
    open func addTarget(_ target: AnyObject? = nil, action: @escaping (UIControl) -> Void, for controlEvents: UIControl.Event) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Shortcuts app to open.
        _WebStub.used("ShortcutsUIButton.addTarget(_:action:for:)", "the button stays hidden and its action is never called")
        control.addTarget(target, action: action, for: controlEvents)
    }

    override open var intrinsicContentSize: CGSize { .zero }
    override open func sizeThatFits(_ size: CGSize) -> CGSize { .zero }
}
