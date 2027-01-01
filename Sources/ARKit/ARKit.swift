// ARKit on the web (SwiftUIExperiments' eye drawing and adaptive text): a page has no TrueDepth
// camera and no motion-tracked camera pose, so every configuration reports itself unsupported
// with no video formats, as a device without the hardware does. Running one anyway fails the
// session with `ARError.unsupportedConfiguration` through its delegate, as ARKit does, and no
// frame or anchor is ever delivered. The anchor, face and camera types are real values an app
// can build and read, so code that only branches on support compiles and runs. Tracking is a
// stub only in a browser and the desktop app, which have no TrueDepth or motion-tracked camera:
// the support checks and `run` each warn once in the console (`_WebStub`) and answer as above.
#if os(WASI)
@_exported import WebFoundation
#else
@_exported import Foundation
import WebFoundation
#endif
@_exported import SceneKit
@_exported import UIKit

// MARK: Errors

/// An error ARKit reports to a session's observers.
public struct ARError: Error, Hashable, Sendable, CustomNSError, LocalizedError {
    /// The kinds of failure.
    public enum Code: Int, Sendable {
        case unsupportedConfiguration = 100
        case sensorUnavailable = 101
        case sensorFailed = 102
        case cameraUnauthorized = 103
        case microphoneUnauthorized = 104
        case locationUnauthorized = 105
        case worldTrackingFailed = 200
        case geoTrackingNotAvailableAtLocation = 201
        case geoTrackingFailed = 202
        case invalidReferenceImage = 300
        case invalidReferenceObject = 301
        case invalidWorldMap = 302
        case invalidConfiguration = 303
        case insufficientFeatures = 400
        case objectMergeFailed = 401
        case fileIOFailed = 500
        case requestFailed = 501
    }

    public static let errorDomain = "com.apple.arkit.error"
    public let code: Code

    public init(_ code: Code) { self.code = code }

    public static var unsupportedConfiguration: Code { .unsupportedConfiguration }
    public static var sensorUnavailable: Code { .sensorUnavailable }
    public static var sensorFailed: Code { .sensorFailed }
    public static var cameraUnauthorized: Code { .cameraUnauthorized }
    public static var worldTrackingFailed: Code { .worldTrackingFailed }
    public static var invalidConfiguration: Code { .invalidConfiguration }

    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }

    public var errorDescription: String? {
        switch code {
        case .unsupportedConfiguration: "The provided configuration is not supported on this device."
        case .sensorUnavailable, .sensorFailed: "A sensor required to run the session is not available."
        case .cameraUnauthorized: "Camera access is not authorized."
        case .microphoneUnauthorized: "Microphone access is not authorized."
        case .locationUnauthorized: "Location access is not authorized."
        case .worldTrackingFailed, .geoTrackingFailed, .geoTrackingNotAvailableAtLocation: "World tracking has encountered a fatal error."
        default: "The operation couldn’t be completed. (com.apple.arkit.error error \(code.rawValue).)"
        }
    }
}

// MARK: Configurations

/// A camera format a configuration can capture in (none is offered here).
open class ARVideoFormat: NSObject, @unchecked Sendable {
    public let imageResolution: CGSize
    public let framesPerSecond: Int

    public init(imageResolution: CGSize, framesPerSecond: Int) {
        self.imageResolution = imageResolution
        self.framesPerSecond = framesPerSecond
    }
}

/// The base of every session configuration. Each one is unsupported here: a page has neither
/// the cameras nor the motion tracking ARKit runs on.
open class ARConfiguration: NSObject, @unchecked Sendable {
    /// How a session maps real-world motion into its coordinate system.
    public enum WorldAlignment: Int, Sendable {
        case gravity
        case gravityAndHeading
        case camera
    }

    /// Extra per-frame outputs a configuration can ask for.
    public struct FrameSemantics: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let personSegmentation = FrameSemantics(rawValue: 1 << 0)
        public static let personSegmentationWithDepth = FrameSemantics(rawValue: 1 << 1 | 1 << 0)
        public static let bodyDetection = FrameSemantics(rawValue: 1 << 2)
        public static let sceneDepth = FrameSemantics(rawValue: 1 << 3)
        public static let smoothedSceneDepth = FrameSemantics(rawValue: 1 << 4)
    }

    /// Whether the device can run this configuration: never, in a browser.
    open class var isSupported: Bool {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARConfiguration.isSupported", "it is false for every configuration")
        return false
    }
    /// The capture formats the device offers for this configuration: none.
    open class var supportedVideoFormats: [ARVideoFormat] {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARConfiguration.supportedVideoFormats", "it is empty")
        return []
    }
    /// Whether the device supports the frame semantics: none.
    open class func supportsFrameSemantics(_ frameSemantics: FrameSemantics) -> Bool {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARConfiguration.supportsFrameSemantics(_:)", "it is false for every frame semantics")
        return false
    }

    /// The format to capture in (a 1920 x 1440 format at 60 frames per second, as an iPhone's
    /// default, since the device lists none to pick from).
    open var videoFormat = ARVideoFormat(imageResolution: CGSize(width: 1920, height: 1440), framesPerSecond: 60)
    open var worldAlignment: WorldAlignment = .gravity
    open var isLightEstimationEnabled = true
    open var providesAudioData = false
    open var frameSemantics: FrameSemantics = []
    open var isAutoFocusEnabled = true

    public override init() { super.init() }
}

/// Tracks the device's position and orientation against the world, finding planes and images.
open class ARWorldTrackingConfiguration: ARConfiguration, @unchecked Sendable {
    /// The kinds of surface to detect.
    public struct PlaneDetection: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let horizontal = PlaneDetection(rawValue: 1 << 0)
        public static let vertical = PlaneDetection(rawValue: 1 << 1)
    }

    /// How the session makes environment textures for reflections.
    public enum EnvironmentTexturing: Int, Sendable {
        case none
        case manual
        case automatic
    }

    open class var supportsUserFaceTracking: Bool {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARWorldTrackingConfiguration.supportsUserFaceTracking", "it is false")
        return false
    }
    open var planeDetection: PlaneDetection = []
    open var environmentTexturing: EnvironmentTexturing = .none
    open var userFaceTrackingEnabled = false
    open var isCollaborationEnabled = false
    open var maximumNumberOfTrackedImages = 0
}

/// Tracks faces with the front TrueDepth camera.
open class ARFaceTrackingConfiguration: ARConfiguration, @unchecked Sendable {
    /// How many faces the device can track at once: none.
    open class var supportedNumberOfTrackedFaces: Int {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARFaceTrackingConfiguration.supportedNumberOfTrackedFaces", "it is 0")
        return 0
    }
    /// Whether face tracking can also track the world with the back camera: no.
    open class var supportsWorldTracking: Bool {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARFaceTrackingConfiguration.supportsWorldTracking", "it is false")
        return false
    }
    open var maximumNumberOfTrackedFaces = 1
    open var isWorldTrackingEnabled = false
}

/// Tracks only the device's orientation.
open class AROrientationTrackingConfiguration: ARConfiguration, @unchecked Sendable {}

/// Tracks a person's body.
open class ARBodyTrackingConfiguration: ARConfiguration, @unchecked Sendable {
    open var automaticSkeletonScaleEstimationEnabled = false
}

/// Tracks known images in the camera feed.
open class ARImageTrackingConfiguration: ARConfiguration, @unchecked Sendable {
    open var maximumNumberOfTrackedImages = 1
}

/// Tracks only the device's position.
open class ARPositionalTrackingConfiguration: ARConfiguration, @unchecked Sendable {}

// MARK: Anchors

/// A position and orientation in the world that a session tracks.
open class ARAnchor: NSObject, @unchecked Sendable {
    public let identifier: UUID
    public let name: String?
    public let transform: simd_float4x4
    /// The session that added the anchor (nil for one the app made).
    open var sessionIdentifier: UUID? { nil }

    public init(transform: simd_float4x4) {
        identifier = UUID()
        name = nil
        self.transform = transform
    }

    public init(name: String, transform: simd_float4x4) {
        identifier = UUID()
        self.name = name
        self.transform = transform
    }

    public required init(anchor: ARAnchor) {
        identifier = anchor.identifier
        name = anchor.name
        transform = anchor.transform
    }
}

/// A tracked face: its pose, where the eyes look, and how far each facial expression is made.
open class ARFaceAnchor: ARAnchor, @unchecked Sendable {
    /// A facial feature whose movement a face anchor measures.
    public struct BlendShapeLocation: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let browDownLeft = BlendShapeLocation(rawValue: "browDownLeft")
        public static let browDownRight = BlendShapeLocation(rawValue: "browDownRight")
        public static let browInnerUp = BlendShapeLocation(rawValue: "browInnerUp")
        public static let browOuterUpLeft = BlendShapeLocation(rawValue: "browOuterUpLeft")
        public static let browOuterUpRight = BlendShapeLocation(rawValue: "browOuterUpRight")
        public static let cheekPuff = BlendShapeLocation(rawValue: "cheekPuff")
        public static let cheekSquintLeft = BlendShapeLocation(rawValue: "cheekSquintLeft")
        public static let cheekSquintRight = BlendShapeLocation(rawValue: "cheekSquintRight")
        public static let eyeBlinkLeft = BlendShapeLocation(rawValue: "eyeBlinkLeft")
        public static let eyeBlinkRight = BlendShapeLocation(rawValue: "eyeBlinkRight")
        public static let eyeLookDownLeft = BlendShapeLocation(rawValue: "eyeLookDownLeft")
        public static let eyeLookDownRight = BlendShapeLocation(rawValue: "eyeLookDownRight")
        public static let eyeLookInLeft = BlendShapeLocation(rawValue: "eyeLookInLeft")
        public static let eyeLookInRight = BlendShapeLocation(rawValue: "eyeLookInRight")
        public static let eyeLookOutLeft = BlendShapeLocation(rawValue: "eyeLookOutLeft")
        public static let eyeLookOutRight = BlendShapeLocation(rawValue: "eyeLookOutRight")
        public static let eyeLookUpLeft = BlendShapeLocation(rawValue: "eyeLookUpLeft")
        public static let eyeLookUpRight = BlendShapeLocation(rawValue: "eyeLookUpRight")
        public static let eyeSquintLeft = BlendShapeLocation(rawValue: "eyeSquintLeft")
        public static let eyeSquintRight = BlendShapeLocation(rawValue: "eyeSquintRight")
        public static let eyeWideLeft = BlendShapeLocation(rawValue: "eyeWideLeft")
        public static let eyeWideRight = BlendShapeLocation(rawValue: "eyeWideRight")
        public static let jawForward = BlendShapeLocation(rawValue: "jawForward")
        public static let jawLeft = BlendShapeLocation(rawValue: "jawLeft")
        public static let jawOpen = BlendShapeLocation(rawValue: "jawOpen")
        public static let jawRight = BlendShapeLocation(rawValue: "jawRight")
        public static let mouthClose = BlendShapeLocation(rawValue: "mouthClose")
        public static let mouthDimpleLeft = BlendShapeLocation(rawValue: "mouthDimpleLeft")
        public static let mouthDimpleRight = BlendShapeLocation(rawValue: "mouthDimpleRight")
        public static let mouthFrownLeft = BlendShapeLocation(rawValue: "mouthFrownLeft")
        public static let mouthFrownRight = BlendShapeLocation(rawValue: "mouthFrownRight")
        public static let mouthFunnel = BlendShapeLocation(rawValue: "mouthFunnel")
        public static let mouthLeft = BlendShapeLocation(rawValue: "mouthLeft")
        public static let mouthLowerDownLeft = BlendShapeLocation(rawValue: "mouthLowerDownLeft")
        public static let mouthLowerDownRight = BlendShapeLocation(rawValue: "mouthLowerDownRight")
        public static let mouthPressLeft = BlendShapeLocation(rawValue: "mouthPressLeft")
        public static let mouthPressRight = BlendShapeLocation(rawValue: "mouthPressRight")
        public static let mouthPucker = BlendShapeLocation(rawValue: "mouthPucker")
        public static let mouthRight = BlendShapeLocation(rawValue: "mouthRight")
        public static let mouthRollLower = BlendShapeLocation(rawValue: "mouthRollLower")
        public static let mouthRollUpper = BlendShapeLocation(rawValue: "mouthRollUpper")
        public static let mouthShrugLower = BlendShapeLocation(rawValue: "mouthShrugLower")
        public static let mouthShrugUpper = BlendShapeLocation(rawValue: "mouthShrugUpper")
        public static let mouthSmileLeft = BlendShapeLocation(rawValue: "mouthSmileLeft")
        public static let mouthSmileRight = BlendShapeLocation(rawValue: "mouthSmileRight")
        public static let mouthStretchLeft = BlendShapeLocation(rawValue: "mouthStretchLeft")
        public static let mouthStretchRight = BlendShapeLocation(rawValue: "mouthStretchRight")
        public static let mouthUpperUpLeft = BlendShapeLocation(rawValue: "mouthUpperUpLeft")
        public static let mouthUpperUpRight = BlendShapeLocation(rawValue: "mouthUpperUpRight")
        public static let noseSneerLeft = BlendShapeLocation(rawValue: "noseSneerLeft")
        public static let noseSneerRight = BlendShapeLocation(rawValue: "noseSneerRight")
        public static let tongueOut = BlendShapeLocation(rawValue: "tongueOut")
    }

    /// Each feature's movement, from 0 (neutral) to 1 (fully made).
    public let blendShapes: [BlendShapeLocation: NSNumber]
    /// The point the eyes converge on, in the face's coordinate space.
    public let lookAtPoint: simd_float3
    public let leftEyeTransform: simd_float4x4
    public let rightEyeTransform: simd_float4x4
    /// Whether the face is tracked in the current frame.
    public let isTracked: Bool

    /// A face at `transform` (made by an app or a test: no session finds one here).
    public init(transform: simd_float4x4, blendShapes: [BlendShapeLocation: NSNumber] = [:], lookAtPoint: simd_float3 = simd_float3(0, 0, 1),
                leftEyeTransform: simd_float4x4 = matrix_identity_float4x4, rightEyeTransform: simd_float4x4 = matrix_identity_float4x4,
                isTracked: Bool = true) {
        self.blendShapes = blendShapes
        self.lookAtPoint = lookAtPoint
        self.leftEyeTransform = leftEyeTransform
        self.rightEyeTransform = rightEyeTransform
        self.isTracked = isTracked
        super.init(transform: transform)
    }

    public required init(anchor: ARAnchor) {
        let face = anchor as? ARFaceAnchor
        blendShapes = face?.blendShapes ?? [:]
        lookAtPoint = face?.lookAtPoint ?? simd_float3(0, 0, 1)
        leftEyeTransform = face?.leftEyeTransform ?? matrix_identity_float4x4
        rightEyeTransform = face?.rightEyeTransform ?? matrix_identity_float4x4
        isTracked = face?.isTracked ?? false
        super.init(anchor: anchor)
    }
}

// MARK: Frames

/// The device's camera: its pose and how well it is tracked.
open class ARCamera: NSObject, @unchecked Sendable {
    /// Why tracking is limited.
    public enum TrackingStateReason: Sendable, Equatable {
        case initializing
        case relocalizing
        case excessiveMotion
        case insufficientFeatures
    }

    /// How well the camera's pose is known.
    public enum TrackingState: Sendable, Equatable {
        case notAvailable
        case limited(TrackingStateReason)
        case normal
    }

    public let transform: simd_float4x4
    public let trackingState: TrackingState
    public let imageResolution: CGSize

    public init(transform: simd_float4x4 = matrix_identity_float4x4, trackingState: TrackingState = .notAvailable, imageResolution: CGSize = .zero) {
        self.transform = transform
        self.trackingState = trackingState
        self.imageResolution = imageResolution
    }
}

/// One captured frame (none is captured here).
open class ARFrame: NSObject, @unchecked Sendable {
    public let timestamp: TimeInterval
    public let camera: ARCamera
    public let anchors: [ARAnchor]

    public init(timestamp: TimeInterval, camera: ARCamera, anchors: [ARAnchor]) {
        self.timestamp = timestamp
        self.camera = camera
        self.anchors = anchors
    }
}

// MARK: Session

/// Methods that hear about a session's state.
public protocol ARSessionObserver: AnyObject {
    func session(_ session: ARSession, didFailWithError error: any Error)
    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera)
    func sessionWasInterrupted(_ session: ARSession)
    func sessionInterruptionEnded(_ session: ARSession)
    func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool
}

extension ARSessionObserver {
    public func session(_ session: ARSession, didFailWithError error: any Error) {}
    public func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {}
    public func sessionWasInterrupted(_ session: ARSession) {}
    public func sessionInterruptionEnded(_ session: ARSession) {}
    public func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { false }
}

/// Methods that receive a session's frames and anchors (never called here).
public protocol ARSessionDelegate: ARSessionObserver {
    func session(_ session: ARSession, didUpdate frame: ARFrame)
    func session(_ session: ARSession, didAdd anchors: [ARAnchor])
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor])
    func session(_ session: ARSession, didRemove anchors: [ARAnchor])
}

extension ARSessionDelegate {
    public func session(_ session: ARSession, didUpdate frame: ARFrame) {}
    public func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {}
    public func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {}
    public func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {}
}

/// Runs a configuration's tracking. Here every configuration is unsupported: `run` records it
/// and then tells the delegate the session failed with `ARError.unsupportedConfiguration`.
open class ARSession: NSObject, @unchecked Sendable {
    /// What to reset when running a new configuration.
    public struct RunOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let resetTracking = RunOptions(rawValue: 1 << 0)
        public static let removeExistingAnchors = RunOptions(rawValue: 1 << 1)
        public static let stopTrackedRaycasts = RunOptions(rawValue: 1 << 2)
        public static let resetSceneReconstruction = RunOptions(rawValue: 1 << 3)
    }

    public let identifier = UUID()
    open weak var delegate: (any ARSessionDelegate)?
    /// The queue delegate calls arrive on (nil: the main queue).
    open var delegateQueue: DispatchQueue?
    /// The configuration last run (nil before `run` and after a failure).
    open private(set) var configuration: ARConfiguration?
    /// The latest frame: none is ever captured.
    open var currentFrame: ARFrame? { nil }
    private var anchors: [ARAnchor] = []

    public override init() { super.init() }

    /// Runs `configuration`. A page can't, so the session fails with an unsupported
    /// configuration, reported to the delegate after this call returns.
    open func run(_ configuration: ARConfiguration, options: RunOptions = []) {
        // Stub only (SwiftUI Web): ARKit's tracking needs the device's TrueDepth or motion-tracked camera, which a page and the desktop app can't reach.
        _WebStub.used("ARSession.run(_:options:)", "the session fails with ARError.unsupportedConfiguration through its delegate, and no frame or anchor arrives")
        if options.contains(.removeExistingAnchors) { anchors.removeAll() }
        self.configuration = nil
        let queue = delegateQueue ?? .main
        queue.async { [self] in
            delegate?.session(self, didFailWithError: ARError(.unsupportedConfiguration))
        }
    }

    /// Pauses the session (nothing is running).
    open func pause() {}

    /// Adds an anchor for the session to track (it is kept, though nothing is tracked).
    open func add(anchor: ARAnchor) { anchors.append(anchor) }

    /// Removes an anchor the session holds.
    open func remove(anchor: ARAnchor) { anchors.removeAll { $0.identifier == anchor.identifier } }
}
