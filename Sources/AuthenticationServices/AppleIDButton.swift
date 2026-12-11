// `ASAuthorizationAppleIDButton`, UIKit's Sign in with Apple button: a control that draws Apple's
// title in black, white or outlined white, with a corner radius the app may change. Like the
// SwiftUI button, it only starts things: the app adds a target that makes an Apple ID request.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKit

/// The Sign in with Apple button for UIKit layouts.
open class ASAuthorizationAppleIDButton: UIControl {
    /// The button's title.
    public enum ButtonType: Int, Sendable {
        /// "Sign in with Apple".
        case signIn = 0
        /// "Continue with Apple".
        case `continue` = 1
        /// "Sign up with Apple".
        case signUp = 2

        /// The title Apple picks when the app doesn't: "Sign in with Apple".
        public static var `default`: ButtonType { .signIn }

        var title: String {
            switch self {
            case .signIn: "Sign in with Apple"
            case .continue: "Continue with Apple"
            case .signUp: "Sign up with Apple"
            }
        }
    }

    /// The button's colours.
    public enum Style: Int, Sendable {
        /// Black on white, for dark backgrounds.
        case white = 0
        /// Black on white with a black outline, for light backgrounds.
        case whiteOutline = 1
        /// White on black.
        case black = 2
    }

    /// The radius of the button's corners (6 points unless the app sets another).
    open var cornerRadius: CGFloat = 6 {
        didSet { layer.cornerRadius = cornerRadius }
    }

    let _buttonType: ButtonType
    let _style: Style
    let _titleLabel = UILabel()

    /// A button with Apple's title for `type`, drawn in `style`.
    public init(authorizationButtonType type: ButtonType, authorizationButtonStyle style: Style) {
        _buttonType = type
        _style = style
        super.init(frame: CGRect(x: 0, y: 0, width: 200, height: 44))
        let dark = style == .black
        backgroundColor = dark ? .black : .white
        layer.cornerRadius = cornerRadius
        layer.borderWidth = style == .whiteOutline ? 1 : 0
        _titleLabel.text = type.title
        _titleLabel.textAlignment = .center
        _titleLabel.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        _titleLabel.textColor = dark ? .white : .black
        addSubview(_titleLabel)
        isAccessibilityElement = true
        accessibilityLabel = type.title
        accessibilityTraits = .button
        setNeedsLayout()
    }

    /// The Swift spelling of `init(authorizationButtonType:authorizationButtonStyle:)`.
    public convenience init(type: ButtonType, style: Style) {
        self.init(authorizationButtonType: type, authorizationButtonStyle: style)
    }

    public required init?(coder: NSCoder) { return nil }

    override open func layoutSubviews() {
        super.layoutSubviews()
        _titleLabel.frame = bounds
    }

    /// Apple's smallest legible size: 140 by 30 points; the button grows from there.
    override open var intrinsicContentSize: CGSize { CGSize(width: 200, height: 44) }

    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: max(140, min(size.width, 375)), height: max(30, min(size.height, 64)))
    }

    override open var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }
}
