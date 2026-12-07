// Writing an asset out as a new movie file: `AVAssetExportSession`, which apps use to shrink a
// picked video before uploading it (IceCubes' status editor exports at a 1280x720 or 1920x1080
// preset to an `.mp4`). A page cannot re-encode a movie, so an export writes the asset's own
// bytes to the output URL, unchanged, whatever the preset: the upload is the original video,
// which servers that take the app's exports take too. An asset whose bytes are not a file this
// app can read (a web URL, or the bytes a resource loader answers with) fails to export with
// `operationNotSupportedForAsset`, and an output file that already exists fails with
// `fileAlreadyExists`, as Apple's export does.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

public let AVAssetExportPresetLowQuality = "AVAssetExportPresetLowQuality"
public let AVAssetExportPresetMediumQuality = "AVAssetExportPresetMediumQuality"
public let AVAssetExportPresetHighestQuality = "AVAssetExportPresetHighestQuality"
public let AVAssetExportPresetHEVCHighestQuality = "AVAssetExportPresetHEVCHighestQuality"
public let AVAssetExportPreset640x480 = "AVAssetExportPreset640x480"
public let AVAssetExportPreset960x540 = "AVAssetExportPreset960x540"
public let AVAssetExportPreset1280x720 = "AVAssetExportPreset1280x720"
public let AVAssetExportPreset1920x1080 = "AVAssetExportPreset1920x1080"
public let AVAssetExportPreset3840x2160 = "AVAssetExportPreset3840x2160"
public let AVAssetExportPresetHEVC1920x1080 = "AVAssetExportPresetHEVC1920x1080"
public let AVAssetExportPresetHEVC3840x2160 = "AVAssetExportPresetHEVC3840x2160"
public let AVAssetExportPresetAppleM4A = "AVAssetExportPresetAppleM4A"
public let AVAssetExportPresetPassthrough = "AVAssetExportPresetPassthrough"

/// Writes an asset to a file.
open class AVAssetExportSession: NSObject, @unchecked Sendable {
    /// Where an export is.
    public enum Status: Int, Sendable {
        case unknown = 0, waiting, exporting, completed, failed, cancelled
    }

    /// Every preset a session can be made with.
    public static func allExportPresets() -> [String] {
        [AVAssetExportPresetLowQuality, AVAssetExportPresetMediumQuality, AVAssetExportPresetHighestQuality,
         AVAssetExportPresetHEVCHighestQuality, AVAssetExportPreset640x480, AVAssetExportPreset960x540,
         AVAssetExportPreset1280x720, AVAssetExportPreset1920x1080, AVAssetExportPreset3840x2160,
         AVAssetExportPresetHEVC1920x1080, AVAssetExportPresetHEVC3840x2160, AVAssetExportPresetAppleM4A,
         AVAssetExportPresetPassthrough]
    }

    /// The presets an asset can be exported with (every one: the bytes are written as they are).
    public static func exportPresets(compatibleWith asset: AVAsset) -> [String] { allExportPresets() }

    public let asset: AVAsset
    public let presetName: String
    /// Where the movie is written.
    open var outputURL: URL?
    /// The file's format (kept: the movie's own bytes are written).
    open var outputFileType: AVFileType?
    /// Whether the movie is arranged for streaming (kept, as the bytes are the asset's own).
    open var shouldOptimizeForNetworkUse = false
    /// The formats an export can write: the asset's own, which a page does not convert.
    open var supportedFileTypes: [AVFileType] { [.mp4, .mov, .m4v, .m4a] }

    open private(set) var status: Status = .unknown
    /// Why the export failed, once it has.
    open private(set) var error: (any Error)?
    /// How much of the export is done, from 0 to 1.
    open private(set) var progress: Float = 0

    public init?(asset: AVAsset, presetName: String) {
        guard Self.allExportPresets().contains(presetName) else { return nil }
        self.asset = asset
        self.presetName = presetName
        super.init()
    }

    /// Writes the movie to `outputURL`, then calls `handler` (once `status` is `.completed`,
    /// `.failed` or `.cancelled`).
    open func exportAsynchronously(completionHandler handler: @escaping @Sendable () -> Void) {
        Task {
            await export()
            handler()
        }
    }

    /// Writes the movie to `outputURL`; `status` and `error` say how it went.
    open func export() async {
        guard status != .cancelled else { return }
        status = .exporting
        do {
            guard let outputURL else { throw AVError(.unknown) }
            try write(to: outputURL)
            progress = 1
            status = .completed
        } catch {
            self.error = error
            status = .failed
        }
    }

    /// Writes the movie to `url` as `fileType`, throwing why it could not.
    open func export(to url: URL, as fileType: AVFileType) async throws {
        outputURL = url
        outputFileType = fileType
        await export()
        if status == .cancelled { throw CancellationError() }
        if let error { throw error }
    }

    /// Stops an export that has not finished; it ends as cancelled.
    open func cancelExport() {
        guard status != .completed, status != .failed else { return }
        status = .cancelled
    }

    private func write(to url: URL) throws {
        guard url.isFileURL else { throw AVError(.operationNotSupportedForAsset) }
        if FileManager.default.fileExists(atPath: url.path) { throw AVError(.fileAlreadyExists) }
        guard asset.url.isFileURL, let data = try? Data(contentsOf: asset.url) else {
            throw AVError(.operationNotSupportedForAsset)
        }
        try data.write(to: url)
    }
}
