// The person's photo library is a stub only in a page (Sources/Photos): asking for access,
// fetching assets, albums and folders, and saving a new photo warn once in the console, and answer
// as before (granted, the session's own assets, a download for the save).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import Photos
import WebFoundation

#if !os(WASI)
/// A 1 × 1 PNG.
private let stubPixel = Data([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
    0x00, 0x00, 0x00, 0x01, 0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00, 0x00, 0x03, 0x01, 0x01, 0x00, 0xC9, 0xFE, 0x92, 0xEF, 0x00, 0x00, 0x00,
    0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
])

// In the photo library suite, which is serialized: these tests share its library and save handler.
extension PhotoLibraryTests {
    @Test func accessWarnsThatTheLibraryIsTheSessions() async {
        nonisolated(unsafe) var status: PHAuthorizationStatus?
        PHPhotoLibrary.requestAuthorization { answer in status = answer }
        #expect(status == .authorized)
        #expect(_WebStub.hasWarned("PHPhotoLibrary.requestAuthorization(_:)"))
        nonisolated(unsafe) var leveled: PHAuthorizationStatus?
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { answer in leveled = answer }
        #expect(leveled == .authorized)
        #expect(await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized)
        #expect(_WebStub.hasWarned("PHPhotoLibrary.requestAuthorization(for:handler:)"))
    }

    @Test func savingAndFetchingWarn() throws {
        var saved: [HostFile] = []
        _PhotoLibraryStore.saveHandler = { saved.append($0) }
        defer { _PhotoLibraryStore.saveHandler = nil }
        let photo = stubPixel
        nonisolated(unsafe) var identifier: String?
        try PHPhotoLibrary.shared().performChangesAndWait {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: photo, options: nil)
            identifier = request.placeholderForCreatedAsset?.localIdentifier
        }
        #expect(saved.count == 1 && saved[0].data == photo)
        #expect(_WebStub.hasWarned("PHPhotoLibrary.performChanges(_:completionHandler:)"))
        let id = try #require(identifier)
        #expect(PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).count == 1)
        #expect(_WebStub.hasWarned("PHAsset.fetchAssets(withLocalIdentifiers:options:)"))
        #expect(PHAsset.fetchAssets(with: nil).count >= 1)
        #expect(_WebStub.hasWarned("PHAsset.fetchAssets(with:)"))
        #expect(PHAsset.fetchAssets(with: .image, options: nil).count >= 1)
        #expect(_WebStub.hasWarned("PHAsset.fetchAssets(with:options:)"))
    }

    @Test func albumAndFolderFetchesWarn() {
        _ = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumUserLibrary, options: nil)
        #expect(_WebStub.hasWarned("PHAssetCollection.fetchAssetCollections(with:subtype:options:)"))
        _ = PHCollection.fetchTopLevelUserCollections(with: nil)
        #expect(_WebStub.hasWarned("PHCollection.fetchTopLevelUserCollections(with:)"))
        #expect(PHCollectionList.fetchCollectionLists(with: .folder, subtype: .regularFolder, options: nil).count == 0)
        #expect(_WebStub.hasWarned("PHCollectionList.fetchCollectionLists(with:subtype:options:)"))
    }
}
#endif
