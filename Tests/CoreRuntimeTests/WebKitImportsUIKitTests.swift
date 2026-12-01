// A file with only `import WebKit` names UIKit's views, as on iOS, where WebKit imports UIKit,
// and a script message handler runs on the main actor (Infomaniak's rich HTML editor: a
// WKWebView subclass overriding `inputAccessoryView`, and a handler calling its @MainActor
// delegate synchronously).
#if !os(WASI)
import WebKit
import Testing

@MainActor private final class EditorWebView: WKWebView {
    private var accessory: UIView?
    override var inputAccessoryView: UIView? {
        get { accessory }
        set { accessory = newValue }
    }
}

@MainActor private protocol EditorEvents: AnyObject {
    func editorDidLoad()
}

@MainActor private final class EditorModel: EditorEvents {
    var loads = 0
    func editorDidLoad() { loads += 1 }
}

private final class MessageRelay: NSObject, WKScriptMessageHandler {
    weak var delegate: (any EditorEvents)?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        editorDidLoad()
    }
    // On the main actor with the class, as the conformance puts it there: the delegate's
    // @MainActor method is called synchronously.
    func editorDidLoad() {
        delegate?.editorDidLoad()
    }
}

@MainActor
struct WebKitImportsUIKitTests {
    @Test func aWebViewSubclassKeepsTheAccessoryViewItIsGiven() {
        let webView = EditorWebView(frame: .zero, configuration: WKWebViewConfiguration())
        let accessory = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        webView.inputAccessoryView = accessory
        #expect(webView.inputAccessoryView === accessory)
    }

    @Test func aScriptMessageHandlerIsOnTheMainActor() {
        let model = EditorModel()
        let relay = MessageRelay()
        relay.delegate = model
        let controller = WKUserContentController()
        controller.add(relay, name: "editorDidLoad")
        relay.editorDidLoad()
        #expect(model.loads == 1)
    }
}
#endif
