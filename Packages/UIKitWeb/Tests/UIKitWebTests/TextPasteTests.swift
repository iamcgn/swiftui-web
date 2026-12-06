// Text view input members IceCubes' composer and CriticalMaps' chat input use (Controls/TextPaste.swift,
// Controls/UITextView.swift): a paste delegate that takes image items itself and lets text through,
// replace-on-insert, secure entry and text-style fonts that follow the content size category.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TextPasteTests {
    private func scene() -> UIKitScene {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        scene.preferredContentSizeCategory = .large
        scene.clipboardWriter = nil
        scene.pasteboardSource = nil
        scene.pasteboardSink = nil
        UIPasteboard.general.items = []
        return scene
    }

    /// IceCubes' delegate: image items are taken (no text), others paste as they would.
    @MainActor final class ImageTaker: NSObject, UITextPasteDelegate {
        var taken = 0
        func textPasteConfigurationSupporting(_: UITextPasteConfigurationSupporting, transform item: UITextPasteItem) {
            if item.itemProvider.hasItemConformingToTypeIdentifier("public.png") {
                taken += 1
                item.setNoResult()
            } else {
                item.setDefaultResult()
            }
        }
    }

    /// A delegate that numbers the items and answers later.
    @MainActor final class LateAnswerer: UITextPasteDelegate {
        var pending: [UITextPasteItem] = []
        func textPasteConfigurationSupporting(_: any UITextPasteConfigurationSupporting, transform item: any UITextPasteItem) {
            pending.append(item)
        }
        func answer() {
            for (index, item) in pending.enumerated() { item.setStringResult("<\(index)>") }
            pending = []
        }
    }

    @Test func aPasteDelegateTakesImagesAndLetsTextThrough() {
        _ = scene()
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.text = "Hi "
        view.selectedRange = NSRange(location: 3, length: 0)
        let taker = ImageTaker()
        view.pasteDelegate = taker
        #expect(view.pasteDelegate === taker)
        UIPasteboard.general.items = [["public.png": Data([1, 2, 3])], ["public.utf8-plain-text": "there"]]
        view.paste(nil)
        #expect(taker.taken == 1)
        #expect(view.text == "Hi there")
        #expect(view.selectedRange == NSRange(location: 8, length: 0))
        // Only an image: nothing is pasted.
        UIPasteboard.general.items = [["public.png": Data([1])]]
        view.paste(nil)
        #expect(view.text == "Hi there" && taker.taken == 2)
    }

    @Test func aPasteLandsWhenEveryItemHasAnswered() {
        _ = scene()
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.text = "Say: "
        view.selectedRange = NSRange(location: 5, length: 0)
        let answerer = LateAnswerer()
        view.pasteDelegate = answerer
        UIPasteboard.general.strings = ["one", " two"]
        view.paste(nil)
        #expect(view.text == "Say: ")
        answerer.answer()
        #expect(view.text == "Say: <0><1>")
    }

    @Test func clearsOnInsertionReplacesTheText() {
        let scene = scene()
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = root
        window.makeKeyAndVisible()
        let view = UITextView(frame: CGRect(x: 16, y: 16, width: 288, height: 100))
        view.text = "Draft"
        root.view.addSubview(view)
        scene.layout(in: CGSize(width: 320, height: 400))
        view.clearsOnInsertion = true
        view.insertText("New")
        #expect(view.text == "New" && !view.clearsOnInsertion)
        view.insertText("er")
        #expect(view.text == "Newer")
        // From the host's element: what it added replaces the old text.
        view.clearsOnInsertion = true
        guard let node = scene.semanticsTree().first(where: { $0.textInput != nil }) else { Issue.record("no text input"); return }
        scene.textField(node.identifier, didChange: "Newer!")
        #expect(view.text == "!" && !view.clearsOnInsertion)
        // A new selection turns it off.
        view.clearsOnInsertion = true
        view.selectedRange = NSRange(location: 0, length: 0)
        #expect(!view.clearsOnInsertion)
        #expect(UITextView.inserted(from: "abc", to: "abXc") == "X")
        #expect(UITextView.inserted(from: "abc", to: "aXc") == nil)
    }

    @Test func secureEntryKeepsTheTextFromThePasteboard() {
        let scene = scene()
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = root
        window.makeKeyAndVisible()
        let view = UITextView(frame: CGRect(x: 16, y: 16, width: 288, height: 100))
        view.text = "secret"
        root.view.addSubview(view)
        view.isSecureTextEntry = true
        view.selectedRange = NSRange(location: 0, length: 6)
        view.copy(nil)
        view.cut(nil)
        #expect(UIPasteboard.general.string == nil && view.text == "secret")
        scene.layout(in: CGSize(width: 320, height: 400))
        let input = scene.semanticsTree().first(where: { $0.textInput != nil })?.textInput
        #expect(input?.autocorrect == false && input?.text == "secret")
        view.isSecureTextEntry = false
        view.copy(nil)
        #expect(UIPasteboard.general.string == "secret")
    }

    @Test func textStyleFontsFollowTheContentSizeCategory() {
        let scene = scene()
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        let fixed = UITextView(frame: CGRect(x: 0, y: 120, width: 200, height: 100))
        fixed.font = .preferredFont(forTextStyle: .body)
        root.view.addSubview(view)
        root.view.addSubview(fixed)
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(view.font?.pointSize == 17)
        scene.preferredContentSizeCategory = .extraExtraExtraLarge
        #expect(view.font?.pointSize == 23 && view.font?.textStyle == .body && fixed.font?.pointSize == 17)
        scene.preferredContentSizeCategory = .large
        #expect(view.font?.pointSize == 17)
    }
}
