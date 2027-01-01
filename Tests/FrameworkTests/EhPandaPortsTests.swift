// EhPanda's three pinned packages, whose EhPanda-Team forks are gone from GitHub (decision 0029):
// what the app's code does with each, as its State and views use them.
import Testing
import SwiftUI
import TTProgressHUD
import AlertKit
import DeprecatedAPI

/// EhPanda's presets, as its TTProgressHUD_Extension writes them.
extension TTProgressHUDConfig {
    static let loading = TTProgressHUDConfig(type: .loading, title: "Loading...")
    static func autoHide(type: TTProgressHUDType, title: String? = nil, caption: String? = nil) -> Self {
        .init(type: type, title: title, caption: caption, shouldAutoHide: true, allowsTapToHide: true, autoHideInterval: 1)
    }
    static func error(caption: String?) -> Self { autoHide(type: .error, title: "Error", caption: caption) }
}

/// A reducer State that keeps a configuration must stay Equatable.
private struct HUDState: Equatable {
    var hudConfig: TTProgressHUDConfig = .loading
    var messageHUDConfig = TTProgressHUDConfig()
}

@Suite struct EhPandaPortsTests {
    @Test func aHUDConfigurationIsAValueWithUpstreamsDefaults() {
        var state = HUDState()
        #expect(state.messageHUDConfig.type == .loading)
        #expect(state.messageHUDConfig.minSize == CGSize(width: 100, height: 100))
        #expect(!state.messageHUDConfig.shouldAutoHide)
        state.hudConfig = .error(caption: "Not found")
        #expect(state.hudConfig.type == .error && state.hudConfig.shouldAutoHide)
        #expect(state != HUDState())
        #expect(TTProgressHUDConfig(type: .success).successImage == "checkmark.circle")
    }

    @Test @MainActor func aCustomAlertManagerShowsAndDismisses() {
        let manager = CustomAlertManager()
        #expect(!manager.isPresented)
        manager.show()
        #expect(manager.isPresented)
        manager.dismiss()
        #expect(!manager.isPresented)
        let buttons: [CustomAlertButton] = [.cancel(content: { Text("Cancel") }), .regular(content: { Text("Send") }, action: {})]
        #expect(buttons.map(\.role) == [.cancel, .regular])
        _ = Text("Body").customAlert(manager: manager, content: { Text("Hello") }, buttons: buttons)
        // EhPanda's page-jump alert sizes the card and dims behind it with Doubles.
        let widthFactor: Double = 0.75, backgroundOpacity: Double = 0.5
        _ = Text("Body").customAlert(manager: manager, widthFactor: widthFactor, backgroundOpacity: backgroundOpacity,
                                     content: { Text("Jump") }, buttons: [.regular(content: { Text("OK") }, action: {})])
        _ = TTProgressHUD(.constant(true), config: .loading)
    }

    #if os(WASI)
    @Test func aDeprecatedHTTPStreamOpensIntoAnError() throws {
        let message = CFHTTPMessageCreateRequest(kCFAllocatorDefault, "GET" as CFString, URL(string: "https://example.invalid")! as CFURL,
                                                 kCFHTTPVersion1_1).takeRetainedValue()
        let stream = try #require(DeprecatedAPI.getCFReadStream(request: message))
        stream.open()
        #expect(stream.streamStatus == .error)
        // EhPanda's call: the Objective-C form, unretained, read back as an input stream.
        let unmanaged: InputStream? = DeprecatedAPI.getCFReadStream(kCFAllocatorDefault, message)
            .autorelease()
            .takeUnretainedValue() as InputStream?
        unmanaged?.open()
        #expect(unmanaged?.streamStatus == .error)
    }
    #endif
}
