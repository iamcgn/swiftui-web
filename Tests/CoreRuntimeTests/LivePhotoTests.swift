// Live photos, content editing, the live photo view and the picker's updates: an app reads an
// asset's photo and last edit, renders its own, and the change request replaces the photo and
// saves it; a live photo shows its still; a picker takes updates and playback style filters.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Photos
import PhotosUI

#if !os(WASI)
/// A 2 × 3 red PNG.
private let still = Data([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x02,
    0x00, 0x00, 0x00, 0x03, 0x08, 0x02, 0x00, 0x00, 0x00, 0x36, 0x88, 0x49, 0xD6, 0x00, 0x00, 0x00, 0x10, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00, 0x44, 0x0C, 0x28, 0x14, 0x00, 0x44, 0xD0, 0x05, 0xFB, 0xA4, 0xCF, 0xDE,
    0x80, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
])

@MainActor
private final class PlaybackLog: PHLivePhotoViewDelegate {
    var events: [String] = []
    func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {
        events.append("will \(playbackStyle.rawValue)")
    }
    func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {
        events.append("did \(playbackStyle.rawValue)")
    }
}

@MainActor
private final class Editor: PHContentEditingController {
    var input: PHContentEditingInput?
    func canHandle(_ adjustmentData: PHAdjustmentData) -> Bool { adjustmentData.formatIdentifier == "com.example.editor" }
    func startContentEditing(with contentEditingInput: PHContentEditingInput, placeholderImage: UIImage) { input = contentEditingInput }
    func finishContentEditing(completionHandler: @escaping (PHContentEditingOutput?) -> Void) {
        completionHandler(input.map { PHContentEditingOutput(contentEditingInput: $0) })
    }
    var shouldShowCancelConfirmation: Bool { false }
    func cancelContentEditing() {}
}

// In the photo library suite, which is serialized: these tests share its save handler.
extension PhotoLibraryTests {
    private func savedAsset() throws -> PHAsset {
        let photo = still
        nonisolated(unsafe) var identifier: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: photo, options: nil)
            identifier = request.placeholderForCreatedAsset?.localIdentifier
        }
        let created = try #require(identifier)
        return try #require(PHAsset.fetchAssets(withLocalIdentifiers: [created], options: nil).firstObject)
    }

    @Test func anEditReplacesThePhotoAndKeepsItsAdjustment() async throws {
        var saved: [HostFile] = []
        _PhotoLibraryStore.saveHandler = { saved.append($0) }
        defer { _PhotoLibraryStore.saveHandler = nil }
        let asset = try savedAsset()
        #expect(asset.playbackStyle == .image)

        let editor = Editor()
        let options = PHContentEditingInputRequestOptions()
        options.canHandleAdjustmentData = { $0.formatIdentifier == "com.example.editor" }
        var input: PHContentEditingInput?
        asset.requestContentEditingInput(with: options) { result, _ in input = result }
        let first = try #require(input)
        #expect(first.adjustmentData == nil && first.mediaType == .image && first.uniformTypeIdentifier == "public.png")
        #expect(first.displaySizeImage?.size == CGSize(width: 2, height: 3) && first.fullSizeImageURL != nil)

        editor.startContentEditing(with: first, placeholderImage: UIImage())
        let output = try #require(await editor.finishContentEditing())
        output.adjustmentData = PHAdjustmentData(formatIdentifier: "com.example.editor", formatVersion: "1", data: Data("warm".utf8))
        try still.write(to: output.renderedContentURL)
        try PHPhotoLibrary.shared().performChangesAndWait {
            PHAssetChangeRequest(for: asset).contentEditingOutput = output
        }
        #expect(saved.count == 2 && saved[1].name == "Photo.png" && saved[1].mimeType == "image/png")

        let edited = try #require(PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil).firstObject)
        edited.requestContentEditingInput(with: options) { result, _ in input = result }
        #expect(input?.adjustmentData?.data == Data("warm".utf8))
        edited.requestContentEditingInput(with: nil) { result, _ in input = result }
        #expect(input?.adjustmentData == nil)
    }

    @Test func aLivePhotoShowsItsStill() throws {
        _PhotoLibraryStore.saveHandler = { _ in }
        defer { _PhotoLibraryStore.saveHandler = nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("live-photo-test.png")
        try still.write(to: file)
        let movie = FileManager.default.temporaryDirectory.appendingPathComponent("live-photo-test.mov")
        var photo: PHLivePhoto?
        var degraded: Bool?
        PHLivePhoto.request(withResourceFileURLs: [movie, file], placeholderImage: nil, targetSize: .zero, contentMode: .aspectFit) { result, info in
            photo = result
            degraded = info[PHLivePhotoInfoIsDegradedKey] as? Bool
        }
        #expect(photo?.size == CGSize(width: 2, height: 3) && degraded == false)

        var fromLibrary: PHLivePhoto?
        PHImageManager.default().requestLivePhoto(for: try savedAsset(), targetSize: PHImageManagerMaximumSize, contentMode: .aspectFit,
                                                  options: PHLivePhotoRequestOptions()) { result, _ in fromLibrary = result }
        #expect(fromLibrary?.size == CGSize(width: 2, height: 3))

        let view = PHLivePhotoView(frame: CGRect(x: 0, y: 0, width: 20, height: 30))
        let log = PlaybackLog()
        view.delegate = log
        view.startPlayback(with: .full)
        #expect(log.events.isEmpty)
        view.livePhoto = photo
        view.startPlayback(with: .hint)
        #expect(log.events == ["will 2", "did 2"])
        #expect(view.playbackGestureRecognizer is UILongPressGestureRecognizer)
        _ = PHLivePhotoView.livePhotoBadgeImage(options: [.overContent, .liveOff])
    }

    @Test func pickersTakeUpdatesAndPlaybackStyles() {
        #expect(PHPickerFilter._request(.playbackStyle(.livePhoto), allowsMultiple: false).imagesOnly)
        #expect(PHPickerFilter._request(.playbackStyle(.videoLooping), allowsMultiple: false).extensions == ["mp4", "mov", "m4v"])
        var configuration = PHPickerConfiguration()
        configuration.edgesWithoutContentMargins = .top
        let picker = PHPickerViewController(configuration: configuration)
        var update = PHPickerConfiguration.Update()
        update.selectionLimit = 3
        picker.updatePicker(using: update)
        #expect(picker.configuration.selectionLimit == 3 && picker.configuration.edgesWithoutContentMargins == .top)
        #expect(PHPickerMode.compact == PHPickerConfiguration.Mode.compact)
        var added: [String]?
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: picker) { added = $0 }
        #expect(added == [])
    }
}
#endif
