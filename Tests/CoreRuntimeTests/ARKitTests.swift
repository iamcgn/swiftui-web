// SwiftUIExperiments' eye drawing and adaptive text: a page can't track faces or the world, so
// every configuration is unsupported with no formats, and running one fails the session through
// its delegate; anchors made by an app keep their values.
import Testing
import ARKit

@Suite @MainActor struct ARKitTests {
    /// Records what a session tells its delegate.
    final class Recorder: NSObject, ARSessionDelegate, @unchecked Sendable {
        var errors: [any Error] = []
        var anchors = 0
        func session(_ session: ARSession, didFailWithError error: any Error) { errors.append(error) }
        func session(_ session: ARSession, didAdd anchors: [ARAnchor]) { self.anchors += anchors.count }
    }

    @Test func everyConfigurationIsUnsupported() {
        #expect(!ARFaceTrackingConfiguration.isSupported)
        #expect(!ARWorldTrackingConfiguration.isSupported)
        #expect(!ARBodyTrackingConfiguration.isSupported)
        #expect(ARFaceTrackingConfiguration.supportedVideoFormats.isEmpty)
        #expect(ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces == 0)
        #expect(!ARWorldTrackingConfiguration.supportsUserFaceTracking)
        #expect(!ARConfiguration.supportsFrameSemantics(.sceneDepth))
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal, .vertical]
        #expect(configuration.planeDetection.contains(.vertical))
        #expect(configuration.videoFormat.framesPerSecond == 60)
    }

    #if !os(WASI)
    @Test func runningFailsTheSessionThroughItsDelegate() async throws {
        let session = ARSession()
        let recorder = Recorder()
        session.delegate = recorder
        session.run(ARFaceTrackingConfiguration(), options: [.resetTracking, .removeExistingAnchors])
        // Reported after `run` returns, as ARKit does.
        #expect(recorder.errors.isEmpty)
        for _ in 0..<50 where recorder.errors.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        let error = try #require(recorder.errors.first as? ARError)
        #expect(error.code == .unsupportedConfiguration)
        #expect(error.errorCode == 100)
        #expect(ARError.errorDomain == "com.apple.arkit.error")
        // Foundation on Linux doesn't route `localizedDescription` through LocalizedError, so this
        // reads the description the error gives.
        #expect(error.errorDescription == "The provided configuration is not supported on this device.")
        #expect(recorder.anchors == 0)
        #expect(session.currentFrame == nil && session.configuration == nil)
        session.pause()
    }
    #endif

    @Test func aFaceAnchorKeepsItsValues() {
        var transform = matrix_identity_float4x4
        transform.columns.3 = simd_float4(0, 0, -0.4, 1)
        let face = ARFaceAnchor(transform: transform, blendShapes: [.eyeBlinkLeft: NSNumber(value: 0.75)], lookAtPoint: simd_float3(0.1, -0.2, 1))
        #expect(face.blendShapes[.eyeBlinkLeft]?.floatValue == 0.75)
        #expect(face.blendShapes[.eyeBlinkRight] == nil)
        #expect(-face.transform.columns.3.z == 0.4)
        #expect(face.lookAtPoint.x == 0.1)
        let anchors: [ARAnchor] = [ARAnchor(name: "pin", transform: transform), face]
        #expect(anchors.compactMap { $0 as? ARFaceAnchor }.count == 1)
        #expect(anchors[0].name == "pin" && anchors[0].sessionIdentifier == nil)
        let copy = ARFaceAnchor(anchor: face)
        #expect(copy.identifier == face.identifier && copy.blendShapes[.eyeBlinkLeft]?.floatValue == 0.75)
        #expect(ARCamera(trackingState: .limited(.initializing)).trackingState == .limited(.initializing))
    }
}
