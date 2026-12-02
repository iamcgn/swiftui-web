// OscarWeather's UIKit (objc --ios sweep): it encodes images off the main actor, and watches for
// protected data to become available before reading its stored files.
import Testing
import UIKit
@testable import UIKitWebCore
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// OscarWeather's encoder: a nonisolated function, as Apple's `jpegData` and `pngData` allow.
func encodeForCache(_ image: UIImage) -> Data? {
    image.jpegData(compressionQuality: 0.9)
}

@Suite @MainActor struct OscarWeatherUIKitTests {
    @Test func imagesEncodeFromAnyContext() async throws {
        let png = try #require(Data(base64Encoded: ImageTests.checkerPNG))
        let image = try #require(UIImage(data: png))
        #expect(encodeForCache(image) == png)
        let fromTask = await Task.detached { encodeForCache(image) }.value
        #expect(fromTask == png)
        // A recorded drawing goes to the host's rasteriser on the main actor, from any context.
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        var sizes: [CGSize] = []
        UIKitScene.shared.imageRasterizer = { _, size, _ in sizes.append(size); return png }
        defer { UIKitScene.shared.imageRasterizer = nil }
        #expect(encodeForCache(drawn) == png && drawn.pngData() == png && sizes == [CGSize(width: 4, height: 4), CGSize(width: 4, height: 4)])
    }

    @Test func protectedDataIsAlwaysAvailable() {
        #expect(UIApplication.shared.isProtectedDataAvailable)
        #expect(UIApplication.protectedDataDidBecomeAvailableNotification.rawValue == "UIApplicationProtectedDataDidBecomeAvailable")
        #expect(UIApplication.protectedDataWillBecomeUnavailableNotification != UIApplication.protectedDataDidBecomeAvailableNotification)
    }
}
