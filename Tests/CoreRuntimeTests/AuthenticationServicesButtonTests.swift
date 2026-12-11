// AuthenticationServices' UIKit Sign in with Apple button (Sources/AuthenticationServices/
// AppleIDButton.swift): Apple's titles and colours, the corner radius the app sets, and the
// target an app adds to start its Apple ID request.
import Testing
import UIKit
import AuthenticationServices

@Suite @MainActor struct AuthenticationServicesButtonTests {
    @Test func typesAndStylesKeepApplesRawValues() {
        #expect(ASAuthorizationAppleIDButton.ButtonType.default == .signIn)
        #expect(ASAuthorizationAppleIDButton.ButtonType(rawValue: 1) == .continue)
        #expect(ASAuthorizationAppleIDButton.ButtonType(rawValue: 2) == .signUp)
        #expect(ASAuthorizationAppleIDButton.ButtonType(rawValue: 3) == nil)
        #expect(ASAuthorizationAppleIDButton.Style(rawValue: 0) == .white)
        #expect(ASAuthorizationAppleIDButton.Style(rawValue: 1) == .whiteOutline)
        #expect(ASAuthorizationAppleIDButton.Style(rawValue: 2) == .black)
    }

    @Test func theButtonDrawsItsTitleInItsStyle() {
        let black = ASAuthorizationAppleIDButton(type: .continue, style: .black)
        #expect(black.accessibilityLabel == "Continue with Apple")
        #expect(black.backgroundColor == .black)
        #expect(black.layer.borderWidth == 0)
        #expect(black.cornerRadius == 6)

        let outlined = ASAuthorizationAppleIDButton(authorizationButtonType: .signUp, authorizationButtonStyle: .whiteOutline)
        #expect(outlined.accessibilityLabel == "Sign up with Apple")
        #expect(outlined.backgroundColor == .white)
        #expect(outlined.layer.borderWidth == 1)

        outlined.cornerRadius = 22
        #expect(outlined.layer.cornerRadius == 22)
        #expect(outlined.intrinsicContentSize == CGSize(width: 200, height: 44))
        #expect(outlined.sizeThatFits(CGSize(width: 50, height: 10)) == CGSize(width: 140, height: 30))
    }

    @Test func aTargetHearsThePress() {
        let button = ASAuthorizationAppleIDButton(type: .default, style: .white)
        var presses = 0
        button.addAction(UIAction { _ in presses += 1 }, for: .touchUpInside)
        button.sendActions(for: .touchUpInside)
        #expect(presses == 1)
        #expect(button.accessibilityLabel == "Sign in with Apple")
    }
}
