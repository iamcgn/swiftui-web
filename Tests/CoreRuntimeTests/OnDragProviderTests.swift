// onDrag carries every item its provider registered: a destination for URLs gets the URL, one
// for bytes the bytes, onDrop the provider itself, and the provider is only asked for when a
// drag starts.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
private final class DragLog {
    var asked = 0
    var urls: [URL] = []
    var texts: [String] = []
    var providers: [NSItemProvider] = []
}

private struct ProviderBoard: View {
    let log: DragLog
    let provider: NSItemProvider
    var body: some View {
        // The source is at x 60-100, the URL destination at 140-220 and the PNG one at 260-340
        // (y 60-140 in a 400 x 200 window).
        HStack(spacing: 40) {
            Color.red.frame(width: 40, height: 40)
                .onDrag {
                    log.asked += 1
                    return provider
                }
            Color.blue.frame(width: 80, height: 80)
                .dropDestination(for: URL.self) { urls, _ in
                    log.urls += urls
                    return true
                }
            Color.green.frame(width: 80, height: 80)
                .onDrop(of: [.png], isTargeted: nil) { providers in
                    log.providers += providers
                    return true
                }
        }
    }
}

private struct TextBoard: View {
    let log: DragLog
    var body: some View {
        HStack(spacing: 40) {
            Color.red.frame(width: 40, height: 40)
                .itemProvider { NSItemProvider(object: "Ada" as NSString) }
            Color.blue.frame(width: 80, height: 80)
                .dropDestination(for: String.self) { texts, _ in
                    log.texts += texts
                    return true
                }
            Color.green.frame(width: 80, height: 80)
        }
    }
}

@Suite @MainActor struct OnDragProviderTests {
    private func mount(_ view: some View) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 200))
        return runtime
    }

    private func drag(_ runtime: Runtime, to x: CGFloat) {
        runtime.pointerDown(at: CGPoint(x: 70, y: 100))
        runtime.pointerMoved(to: CGPoint(x: 80, y: 100))
        runtime.pointerMoved(to: CGPoint(x: x, y: 100))
        runtime.layout(in: CGSize(width: 400, height: 200))
        runtime.pointerUp(at: CGPoint(x: x, y: 100))
    }

    private func webAndImageProvider() -> NSItemProvider {
        #if canImport(Darwin)
        return NSItemProvider(object: "a" as NSString)
        #else
        let provider = NSItemProvider(item: URL(string: "https://example.com/a")!, typeIdentifier: UTType.url.identifier)
        provider.registerItem(Data([1, 2, 3]), typeIdentifier: UTType.png.identifier)
        return provider
        #endif
    }

    @Test func theProviderIsAskedForWhenADragStarts() {
        let log = DragLog()
        let r = mount(ProviderBoard(log: log, provider: webAndImageProvider()))
        r.layout(in: CGSize(width: 400, height: 200))
        #expect(log.asked == 0)
        drag(r, to: 300)
        #expect(log.asked == 1)
    }

    #if !canImport(Darwin)
    @Test func aURLDestinationGetsTheProvidersURL() {
        let log = DragLog()
        let r = mount(ProviderBoard(log: log, provider: webAndImageProvider()))
        drag(r, to: 180)
        #expect(log.urls == [URL(string: "https://example.com/a")!])
    }

    @Test func onDropGetsTheSameProviderWithItsBytes() {
        let log = DragLog()
        let provider = webAndImageProvider()
        let r = mount(ProviderBoard(log: log, provider: provider))
        drag(r, to: 300)
        #expect(log.providers.count == 1)
        #expect(log.providers.first === provider)
        var bytes: Data?
        log.providers.first?.loadDataRepresentation(for: .png) { data, _ in bytes = data }
        #expect(bytes == Data([1, 2, 3]))
    }

    @Test func itemProviderTextReachesAStringDestination() {
        let log = DragLog()
        let r = mount(TextBoard(log: log))
        drag(r, to: 180)
        #expect(log.texts == ["Ada"])
    }

    @Test func aDragOutOfThePageCarriesEveryItem() {
        let item = _TransferItem(provider: webAndImageProvider())
        let items = item.externalItems()
        #expect(items.contains { $0.type == "image/png" && $0.data == Data([1, 2, 3]) })
        #expect(items.contains { $0.data == Data("https://example.com/a".utf8) })
        #expect(item.load(as: Data.self) != nil)
        #expect(item.offeredTypes.contains(.png) && item.offeredTypes.contains(.url))
    }
    #endif
}
#endif
