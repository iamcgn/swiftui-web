// Writing an asset out (AVFoundation's AVAssetExportSession), as IceCubes' status editor does
// before it uploads a video: the movie's own bytes go to the output file, whatever the preset; an
// output file that exists, or an asset that is not a file, fails the export with AVFoundation's
// error; an unknown preset makes no session.
#if !os(WASI)
import AVFoundation
import Foundation
import Testing

@Suite struct ExportSessionTests {
    /// A folder of its own, removed after the test.
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func theMoviesBytesAreWrittenToTheOutput() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("clip.mov")
        let bytes = Data((0..<256).map { UInt8($0) })
        try bytes.write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie, options: nil), presetName: AVAssetExportPreset1280x720))
        #expect(session.presetName == AVAssetExportPreset1280x720)
        #expect(session.status == .unknown)
        let output = dir.appendingPathComponent("out.mp4")
        session.shouldOptimizeForNetworkUse = true
        try await session.export(to: output, as: .mp4)
        #expect(session.status == .completed)
        #expect(session.progress == 1)
        #expect(session.outputFileType == .mp4)
        #expect(try Data(contentsOf: output) == bytes)

        // Again to the same file: it exists, so the export fails, and the file is left alone.
        let again = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPreset1920x1080))
        await #expect(throws: AVError.self) { try await again.export(to: output, as: .mp4) }
        #expect(again.status == .failed)
        #expect((again.error as? AVError)?.code == .fileAlreadyExists)
        #expect(try Data(contentsOf: output) == bytes)
    }

    @Test func theOlderCallsReportThroughStatus() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("clip.mp4")
        try Data([1, 2, 3]).write(to: movie)
        let session = try #require(AVAssetExportSession(asset: AVAsset(url: movie), presetName: AVAssetExportPresetPassthrough))
        session.outputURL = dir.appendingPathComponent("copy.mp4")
        session.outputFileType = .mp4
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        #expect(session.status == .completed)
        #expect(try Data(contentsOf: dir.appendingPathComponent("copy.mp4")) == Data([1, 2, 3]))

        // A cancelled session does not write.
        let cancelled = try #require(AVAssetExportSession(asset: AVAsset(url: movie), presetName: AVAssetExportPresetMediumQuality))
        cancelled.cancelExport()
        await #expect(throws: CancellationError.self) { try await cancelled.export(to: dir.appendingPathComponent("none.mp4"), as: .mp4) }
        #expect(cancelled.status == .cancelled)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("none.mp4").path))
    }

    @Test func aWebMovieOrAnUnknownPresetCannotExport() async throws {
        #expect(AVAssetExportSession(asset: AVAsset(url: URL(string: "https://example.com/a.mp4")!), presetName: "NoSuchPreset") == nil)
        let session = try #require(AVAssetExportSession(asset: AVAsset(url: URL(string: "https://example.com/a.mp4")!), presetName: AVAssetExportPresetHighestQuality))
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        await #expect(throws: AVError.self) { try await session.export(to: dir.appendingPathComponent("a.mp4"), as: .mp4) }
        #expect((session.error as? AVError)?.code == .operationNotSupportedForAsset)
        #expect(AVAssetExportSession.exportPresets(compatibleWith: AVAsset(url: URL(fileURLWithPath: "/x.mov"))).contains(AVAssetExportPreset1920x1080))
    }
}
#endif
