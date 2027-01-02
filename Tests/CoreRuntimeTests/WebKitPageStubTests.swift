// A web view's navigation state is a stub only in a page (Sources/WebKit): the frame doesn't
// report it, so reading the title, whether the view can go back or forward, and the back-forward
// list, and going back or forward, warn once in the console and answer as before.
#if !os(WASI)
import Foundation
import Testing
import SwiftUI
import WebKit
import WebFoundation

@Suite @MainActor struct WebKitPageStubTests {
    @Test func aUIKitWebViewsNavigationStateWarns() throws {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100), configuration: WKWebViewConfiguration())
        #expect(webView.title == nil)
        #expect(_WebStub.hasWarned("WKWebView.title"))
        webView.loadHTMLString("<p>Hi</p>", baseURL: URL(string: "https://example.com/a"))
        #expect(webView.title == "example.com")
        #expect(!webView.canGoBack)
        #expect(_WebStub.hasWarned("WKWebView.canGoBack"))
        #expect(!webView.canGoForward)
        #expect(_WebStub.hasWarned("WKWebView.canGoForward"))
        #expect(webView.goBack() == nil)
        #expect(_WebStub.hasWarned("WKWebView.goBack()"))
        #expect(webView.goForward() == nil)
        #expect(_WebStub.hasWarned("WKWebView.goForward()"))
        let list = webView.backForwardList
        #expect(list.currentItem == nil && list.backItem == nil && list.forwardItem == nil)
        #expect(list.backList.isEmpty && list.forwardList.isEmpty)
        for member in ["currentItem", "backItem", "forwardItem", "backList", "forwardList"] {
            #expect(_WebStub.hasWarned("WKBackForwardList.\(member)"))
        }
    }

    @Test func aWebPagesNavigationStateWarns() {
        let page = WebPage()
        page.load(URL(string: "https://example.com/b")!)
        #expect(page.title == "example.com")
        #expect(_WebStub.hasWarned("WebPage.title"))
        #expect(page.backForwardList.backList.isEmpty && page.backForwardList.forwardList.isEmpty)
        #expect(_WebStub.hasWarned("WebPage.backForwardList"))
        page.goBack()
        #expect(_WebStub.hasWarned("WebPage.goBack()"))
        page.goForward()
        #expect(_WebStub.hasWarned("WebPage.goForward()"))
        #expect(page.url?.absoluteString == "https://example.com/b")
    }
}
#endif
