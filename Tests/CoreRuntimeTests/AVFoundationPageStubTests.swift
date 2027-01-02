// A movie's synchronous still image is a stub only in a page (Sources/AVFoundation/
// AVAssetImageGenerator.swift): copyCGImage(at:actualTime:) warns once in the console and throws
// as before; the asynchronous calls are the way here.
#if !os(WASI)
import AVFoundation
import Foundation
import Testing
import WebFoundation

@MainActor
@Suite struct AVFoundationPageStubTests {
    @Test func aSynchronousStillImageWarnsThatItIsAStub() throws {
        let movie = try #require(URL(string: "https://example.com/page-stub.mp4"))
        let generator = AVAssetImageGenerator(asset: AVAsset(url: movie))
        #expect(throws: AVError.self) { _ = try generator.copyCGImage(at: .zero, actualTime: nil) }
        #expect(_WebStub.hasWarned("AVAssetImageGenerator.copyCGImage(at:actualTime:)"))
    }
}
#endif
