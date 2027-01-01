// ARKit's support checks and running a session are stubs only (Sources/ARKit/ARKit.swift): each
// warns once in the console and answers as before, as a device without the camera does.
import Testing
import ARKit
import WebFoundation

@Suite(.serialized) @MainActor struct ARKitStubTests {
    @Test func supportChecksAndRunningWarnThatTheyAreStubs() {
        #expect(!ARFaceTrackingConfiguration.isSupported)
        #expect(!ARWorldTrackingConfiguration.isSupported)
        #expect(_WebStub.hasWarned("ARConfiguration.isSupported"))
        #expect(ARFaceTrackingConfiguration.supportedVideoFormats.isEmpty)
        #expect(_WebStub.hasWarned("ARConfiguration.supportedVideoFormats"))
        #expect(!ARConfiguration.supportsFrameSemantics(.sceneDepth))
        #expect(_WebStub.hasWarned("ARConfiguration.supportsFrameSemantics(_:)"))
        #expect(!ARWorldTrackingConfiguration.supportsUserFaceTracking)
        #expect(_WebStub.hasWarned("ARWorldTrackingConfiguration.supportsUserFaceTracking"))
        #expect(ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces == 0)
        #expect(_WebStub.hasWarned("ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces"))
        #expect(!ARFaceTrackingConfiguration.supportsWorldTracking)
        #expect(_WebStub.hasWarned("ARFaceTrackingConfiguration.supportsWorldTracking"))

        // With no delegate, the failure `run` reports after it returns reaches no one.
        let session = ARSession()
        session.run(ARWorldTrackingConfiguration(), options: [.resetTracking])
        #expect(session.configuration == nil)
        #expect(session.currentFrame == nil)
        #expect(_WebStub.hasWarned("ARSession.run(_:options:)"))
        #expect(_WebStub.hasWarned("ARSession.run(_:options:)"))
    }
}
