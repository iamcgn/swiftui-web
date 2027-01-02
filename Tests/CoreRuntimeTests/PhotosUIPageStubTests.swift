// Browsing the person's photo library is a stub only in a page (Sources/PhotosUI): each picker
// opens the host's file chooser, warns once in the console, and hands back what was chosen, as
// before; an inline or compact look warns too.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Photos
import PhotosUI
import WebFoundation

#if !os(WASI)
@Observable
private final class StubPickerModel {
    var presented = false
    var item: PhotosPickerItem?
}

private struct StubPicker: View {
    let model: StubPickerModel
    var body: some View {
        Color.clear.frame(width: 10, height: 10)
            .photosPicker(isPresented: Binding(get: { model.presented }, set: { model.presented = $0 }),
                          selection: Binding(get: { model.item }, set: { model.item = $0 }), matching: .images)
    }
}

/// A 1 × 1 PNG.
private let stubPickerPixel = Data([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
    0x00, 0x00, 0x00, 0x01, 0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00, 0x00, 0x03, 0x01, 0x01, 0x00, 0xC9, 0xFE, 0x92, 0xEF, 0x00, 0x00, 0x00,
    0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
])

@Suite @MainActor struct PhotosUIPageStubTests {
    @Test func thePhotosPickerWarnsAndStillPicks() {
        let model = StubPickerModel()
        let runtime = Runtime()
        var requests = 0
        runtime.fileOpenHandler = { _, completion in
            requests += 1
            completion([HostFile(data: stubPickerPixel, name: "dot.png", mimeType: "image/png")])
        }
        runtime.mount(StubPicker(model: model))
        for _ in 0..<3 { runtime.layout(in: CGSize(width: 100, height: 100)) }
        model.presented = true
        for _ in 0..<3 { runtime.layout(in: CGSize(width: 100, height: 100)) }
        #expect(requests == 1 && model.item != nil && !model.presented)
        #expect(_WebStub.hasWarned("View.photosPicker(isPresented:selection:matching:preferredItemEncoding:)"))
    }

    @Test func anInlineStyleWarns() {
        _ = Color.clear.photosPickerStyle(.inline)
        #expect(_WebStub.hasWarned("View.photosPickerStyle(_:)"))
    }

    @Test func theUIKitPickerWarnsAndStillPicks() {
        final class Delegate: PHPickerViewControllerDelegate {
            var results: [[PHPickerResult]] = []
            func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) { self.results.append(results) }
        }
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.mode = .compact
        let picker = PHPickerViewController(configuration: configuration)
        let delegate = Delegate()
        picker.delegate = delegate
        let scene = UIKitScene.shared
        let previous = scene.fileOpenHandler
        defer { scene.fileOpenHandler = previous }
        scene.fileOpenHandler = { _, completion in completion([HostFile(data: stubPickerPixel, name: "dot.png", mimeType: "image/png")]) }
        picker.viewDidAppear(false)
        #expect(delegate.results.count == 1 && delegate.results[0].count == 1)
        #expect(_WebStub.hasWarned("PHPickerViewController(configuration:)"))
        #expect(_WebStub.hasWarned("PHPickerConfiguration.mode"))
    }
}
#endif
