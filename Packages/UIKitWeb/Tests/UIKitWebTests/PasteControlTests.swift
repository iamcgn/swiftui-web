// UIPasteControl (Controls/UIPasteControl.swift): enabled while the general pasteboard holds an
// item its target's paste configuration accepts, it hands the target those items on a tap; text
// fields and text views accept text. Pasting from the system clipboard is a stub only in a page.
import Testing
import UIKit
@testable import UIKitWebCore
#if canImport(AppKit)
import WebGraphicsNative
#endif
import WebFoundation
#if !os(WASI)
import Foundation
#endif

@Suite(.serialized) @MainActor struct PasteControlTests {
    /// A responder that accepts text and counts what it is handed.
    final class Sink: UIResponder {
        var pasted: [Int] = []
        var refuses = false
        override init() {
            super.init()
            pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.text"])
        }
        override func paste(itemProviders: [NSItemProvider]) { pasted.append(itemProviders.count) }
        override func canPaste(_ itemProviders: [NSItemProvider]) -> Bool { !refuses }
    }

    @Test func aConfigurationAcceptsItsTypesAndBroaderOnes() {
        let configuration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.text"])
        #expect(configuration.accepts("public.utf8-plain-text"))
        #expect(!configuration.accepts("public.png"))
        configuration.addAcceptableTypeIdentifiers(["public.image", "public.text"])
        #expect(configuration.acceptableTypeIdentifiers == ["public.text", "public.image"])
        #expect(configuration.accepts("public.png"))
        #expect(UIPasteConfiguration(acceptableTypeIdentifiers: ["public.data"]).accepts("public.url"))
        #expect(UIResponder().pasteConfiguration == nil)
        #expect(UITextField().pasteConfiguration?.acceptableTypeIdentifiers == ["public.text"])
        #expect(UITextView().pasteConfiguration?.acceptableTypeIdentifiers == ["public.text"])
        let field = UITextField()
        field.pasteConfiguration = nil
        #expect(field.pasteConfiguration == nil)
    }

    @Test func theControlIsEnabledOnlyForWhatItsTargetAccepts() {
        UIPasteboard.general.items = []
        let control = UIPasteControl(configuration: UIPasteControl.Configuration())
        #expect(control.configuration.displayMode == .iconAndLabel)
        #expect(!control.isEnabled)
        let sink = Sink()
        control.target = sink
        #expect(!control.isEnabled)
        // Text reaches the pasteboard: the control comes on, and a tap hands the target the item.
        UIPasteboard.general.string = "hello"
        #expect(control.isEnabled)
        control.sendActions(for: .touchUpInside)
        #expect(sink.pasted == [1])
        #expect(_WebStub.hasWarned("UIPasteControl"))
        // A target that can't paste them, or accepts only images, leaves it off.
        sink.refuses = true
        control.target = sink
        #expect(!control.isEnabled)
        sink.refuses = false
        sink.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: ["public.image"])
        control.target = sink
        #expect(!control.isEnabled)
        control.sendActions(for: .touchUpInside)
        #expect(sink.pasted == [1])
        UIPasteboard.general.items = []
    }

    @Test func aTextFieldAndATextViewTakeTheText() {
        #if canImport(AppKit)
        UIKitScene.shared.textEngine = CoreTextEngine()
        #else
        UIKitScene.shared.textEngine = SyntheticTextEngine()
        #endif
        UIPasteboard.general.string = " world"
        let field = UITextField()
        field.text = "hello"
        let control = UIPasteControl(frame: .zero)
        control.target = field
        #expect(control.isEnabled)
        control.sendActions(for: .touchUpInside)
        #expect(field.text == "hello world")

        let view = UITextView()
        view.text = "hello"
        view.selectedRange = NSRange(location: 5, length: 0)
        control.target = view
        control.sendActions(for: .touchUpInside)
        #expect(view.text == "hello world")
        UIPasteboard.general.items = []
    }

    @Test func theDisplayModesChangeItsSize() {
        // The label is measured by the text engine.
        #if canImport(AppKit)
        UIKitScene.shared.textEngine = CoreTextEngine()
        #else
        UIKitScene.shared.textEngine = SyntheticTextEngine()
        #endif
        func control(_ mode: UIPasteControl.DisplayMode) -> UIPasteControl {
            let configuration = UIPasteControl.Configuration()
            configuration.displayMode = mode
            configuration.cornerStyle = .capsule
            return UIPasteControl(configuration: configuration)
        }
        let both = control(.iconAndLabel).intrinsicContentSize
        let icon = control(.iconOnly).intrinsicContentSize
        let label = control(.labelOnly).intrinsicContentSize
        #expect(both.width > icon.width, "\(both) \(icon)")
        #expect(both.width > label.width, "\(both) \(label)")
        #expect(both.height > 0 && icon.height > 0)
        #expect(control(.iconOnly).frame.size == icon)
    }
}

@Suite @MainActor struct PasteboardOptionsTests {
    @Test func itemsGoWhenTheyExpire() {
        let board = UIPasteboard.withUniqueName()
        board.setItems([["public.utf8-plain-text": "soon gone"]], options: [.expirationDate: Date(timeIntervalSinceNow: -1)])
        #expect(board.numberOfItems == 0 && board.string == nil)
        board.setItems([["public.utf8-plain-text": "kept"]], options: [.expirationDate: Date(timeIntervalSinceNow: 3600), .localOnly: true])
        #expect(board.string == "kept")
    }

    @Test func theAutomaticTypeFilesAValueUnderItsOwnType() {
        let board = UIPasteboard.withUniqueName()
        board.setItems([[UIPasteboard.typeAutomatic: "hello"]])
        #expect(board.pasteboardTypes() == ["public.utf8-plain-text"])
        #expect(board.string == "hello")
        board.addItems([[UIPasteboard.typeAutomatic: URL(string: "https://swift.org")!]])
        #expect(board.pasteboardTypes(forItemSet: IndexSet(integer: 1)) == [["public.url"]])
    }
}
