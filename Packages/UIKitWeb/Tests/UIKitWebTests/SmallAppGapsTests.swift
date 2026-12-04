// UIKit and Foundation surface three smaller apps reach for: a window subclass whose own
// initializer calls `super.init(windowScene:)` (Dime's toast window), a paragraph style's spacing
// and indents (GistHub's Markdown view), and a string kept as `NSSecureCoding` (Clendar's quick
// action user info).
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class ToastWindow: UIWindow {
    let message: String
    init(message: String, scene: UIWindowScene) {
        self.message = message
        super.init(windowScene: scene)
    }
    required init?(coder: NSCoder) { nil }
}

@Suite @MainActor struct SmallAppGapsTests {
    @Test func aWindowSubclassInitializesThroughItsScene() {
        let scene = UIWindowScene(session: UISceneSession())
        let window = ToastWindow(message: "Saved", scene: scene)
        #expect(window.message == "Saved")
        #expect(window.windowScene === scene)
        #expect(window.frame == scene.screen.bounds)
        #expect(window.isOpaque)
        // The plain window still takes its scene the same way.
        #expect(UIWindow(windowScene: scene).windowScene === scene)
    }

    @Test func aParagraphStyleKeepsItsSpacingAndIndents() {
        let style = NSMutableParagraphStyle()
        #expect(style.paragraphSpacing == 0)
        style.paragraphSpacing = 12
        style.paragraphSpacingBefore = 4
        style.firstLineHeadIndent = 20
        style.headIndent = 10
        style.tailIndent = -10
        style.lineHeightMultiple = 1.2
        style.minimumLineHeight = 18
        style.maximumLineHeight = 30
        style.hyphenationFactor = 0.5
        let copy = style.mutableCopy() as! NSMutableParagraphStyle
        #expect(copy.paragraphSpacing == 12)
        #expect(copy.paragraphSpacingBefore == 4)
        #expect(copy.firstLineHeadIndent == 20)
        #expect(copy.headIndent == 10)
        #expect(copy.tailIndent == -10)
        #expect(copy.lineHeightMultiple == 1.2)
        #expect(copy.minimumLineHeight == 18)
        #expect(copy.maximumLineHeight == 30)
        #expect(copy.hyphenationFactor == 0.5)
    }

    @Test func aStringIsSecureCoding() {
        let identifier = "com.example.add-event"
        let info: [String: any NSSecureCoding] = ["id": identifier as NSSecureCoding]
        // A String on wasm, an NSString where strings bridge: either describes itself.
        #expect("\(info["id"]!)" == identifier)
        #expect(type(of: info["id"]!).supportsSecureCoding)
    }
}
