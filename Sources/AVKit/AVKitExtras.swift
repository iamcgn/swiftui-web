// The rest of AVKit's edges: playback speeds, the frame analysis and dynamic range a player
// view controller takes, AirPlay's route picker, the audio input picker, route selection
// before playback, the camera button's capture events and interstitial ranges. The web has no
// AirPlay routes, no input picker and no camera button, so pickers stay closed, capture events
// never arrive and route selection plays locally.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import AVFoundation

// MARK: - Playback speeds

/// A speed a player view controller offers in its speed menu.
public final class AVPlaybackSpeed: NSObject, @unchecked Sendable {
    public let rate: Float
    public let localizedName: String

    public init(rate: Float, localizedName: String) {
        self.rate = rate
        self.localizedName = localizedName
    }

    /// The rate written as a multiple, such as "1.5×".
    public var localizedNumericName: String { Self.numericName(rate) }

    static func numericName(_ rate: Float) -> String {
        (rate == rate.rounded() ? String(Int(rate)) : String(rate)) + "×"
    }

    /// The speeds a player offers unless the app sets its own.
    public static let systemDefaultSpeeds: [AVPlaybackSpeed] = ([0.5, 1, 1.25, 1.5, 2] as [Float]).map {
        AVPlaybackSpeed(rate: $0, localizedName: numericName($0))
    }
}

// MARK: - Frame analysis and dynamic range

/// What a paused frame is analysed for (Live Text, Visual Look Up). Nothing analyses frames on
/// the web; the choice is kept.
public struct AVVideoFrameAnalysisType: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let `default` = AVVideoFrameAnalysisType(rawValue: 1 << 0)
    public static let text = AVVideoFrameAnalysisType(rawValue: 1 << 1)
    public static let subject = AVVideoFrameAnalysisType(rawValue: 1 << 2)
    public static let visualSearch = AVVideoFrameAnalysisType(rawValue: 1 << 3)
    public static let machineReadableCode = AVVideoFrameAnalysisType(rawValue: 1 << 4)
}

/// How much of the display's brightness range a player may use.
public enum AVDisplayDynamicRange: Int, Hashable, Sendable {
    case automatic = 0
    case standard = 1
    case constrainedHigh = 2
    case high = 3
}

// MARK: - Interstitials

/// A stretch of an item that is an interstitial, such as an ad, which the player marks on its
/// timeline.
public final class AVInterstitialTimeRange: NSObject, @unchecked Sendable {
    public let timeRange: CMTimeRange
    public init(timeRange: CMTimeRange) { self.timeRange = timeRange }
}

// MARK: - AirPlay route picker

/// Methods a route picker calls on its delegate; each has a do-nothing default.
@MainActor
public protocol AVRoutePickerViewDelegate: AnyObject {
    func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView)
    func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView)
}

extension AVRoutePickerViewDelegate {
    public func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {}
    public func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {}
}

/// The AirPlay button that lists the routes media can play to. The web has no AirPlay routes,
/// so the button draws nothing and lists none.
@MainActor
open class AVRoutePickerView: UIView {
    open weak var delegate: AVRoutePickerViewDelegate?
    /// The button's color while media plays to another route.
    open var activeTintColor: UIColor! = .systemBlue
    /// Whether video routes are listed first.
    open var prioritizesVideoDevices = false
}

// MARK: - Audio input picker

/// The system's list of microphones, shown from a view. The web picks its input in the
/// browser's own permission prompt, so the list never opens.
@MainActor
public final class AVInputPickerInteraction: NSObject, UIInteraction {
    /// Methods an input picker calls on its delegate; each has a do-nothing default.
    @MainActor
    public protocol Delegate: AnyObject {
        func inputPickerInteractionWillBeginPresenting(_ inputPickerInteraction: AVInputPickerInteraction)
        func inputPickerInteractionDidEndPresenting(_ inputPickerInteraction: AVInputPickerInteraction)
        func inputPickerInteractionWillBeginDismissing(_ inputPickerInteraction: AVInputPickerInteraction)
        func inputPickerInteractionDidEndDismissing(_ inputPickerInteraction: AVInputPickerInteraction)
    }

    public weak var delegate: (any Delegate)?
    public var audioSession: AVAudioSession?
    public private(set) weak var view: UIView?
    /// Whether the list is showing: never on the web.
    public private(set) var isPresented = false

    public init(audioSession: AVAudioSession? = nil) {
        self.audioSession = audioSession
        super.init()
    }

    public func didMove(to view: UIView?) { self.view = view }

    /// Shows the list. There is none on the web, so nothing opens.
    public func present() {}
    /// Hides the list.
    public func dismiss() {}
}

extension AVInputPickerInteraction.Delegate {
    public func inputPickerInteractionWillBeginPresenting(_ inputPickerInteraction: AVInputPickerInteraction) {}
    public func inputPickerInteractionDidEndPresenting(_ inputPickerInteraction: AVInputPickerInteraction) {}
    public func inputPickerInteractionWillBeginDismissing(_ inputPickerInteraction: AVInputPickerInteraction) {}
    public func inputPickerInteractionDidEndDismissing(_ inputPickerInteraction: AVInputPickerInteraction) {}
}

// MARK: - Route selection before playback

extension AVAudioSession {
    /// Where playback was routed after the system asked.
    public enum RouteSelection: Int, Hashable, Sendable {
        case none = 0
        case local = 1
        case external = 2
    }

    /// Asks where to play before playback starts (a long-form audio app's AirPlay prompt). The
    /// web has one route, so playback starts there.
    public func prepareRouteSelectionForPlayback(completionHandler: @escaping @Sendable (Bool, RouteSelection) -> Void) {
        completionHandler(true, .local)
    }

    /// The async form: whether to start playback, and where.
    public func prepareRouteSelectionForPlayback() async -> (Bool, RouteSelection) {
        (true, .local)
    }
}

// MARK: - Camera capture events

/// Where a press of a capture button (the camera button or a volume button) is.
public enum AVCaptureEventPhase: Int, Hashable, Sendable {
    case began = 0
    case ended = 1
    case cancelled = 2
}

/// A sound a capture event can play.
public final class AVCaptureEventSound: NSObject, @unchecked Sendable {
    let name: String
    private init(name: String) { self.name = name }

    public static let cameraShutter = AVCaptureEventSound(name: "cameraShutter")
    public static let beginVideoRecording = AVCaptureEventSound(name: "beginVideoRecording")
    public static let endVideoRecording = AVCaptureEventSound(name: "endVideoRecording")
}

/// A press of a capture button. The web has none, so no event is ever made by the system.
public final class AVCaptureEvent: NSObject, @unchecked Sendable {
    public let phase: AVCaptureEventPhase
    /// Whether the system plays its sound for the event: never on the web.
    public var shouldPlaySound: Bool { false }

    init(phase: AVCaptureEventPhase) { self.phase = phase }

    /// Plays a sound for the event. The web plays none.
    @discardableResult
    public func play(_ sound: AVCaptureEventSound) -> Bool { false }
}

/// Hands a view's capture button presses to the app. The web has no capture buttons, so the
/// handlers are kept and never called.
@MainActor
public final class AVCaptureEventInteraction: NSObject, UIInteraction {
    public var isEnabled = true
    public var defaultCaptureSoundDisabled = false
    public private(set) weak var view: UIView?
    private let primary: (AVCaptureEvent) -> Void
    private let secondary: (AVCaptureEvent) -> Void

    public init(handler: @escaping (AVCaptureEvent) -> Void) {
        primary = handler
        secondary = handler
        super.init()
    }

    public init(primary: @escaping (AVCaptureEvent) -> Void, secondary: @escaping (AVCaptureEvent) -> Void) {
        self.primary = primary
        self.secondary = secondary
        super.init()
    }

    public func didMove(to view: UIView?) { self.view = view }
}

extension View {
    /// Runs `action` for each press of a capture button while the view shows. The web has no
    /// capture buttons, so it never runs.
    nonisolated public func onCameraCaptureEvent(isEnabled: Bool = true, action: @escaping (AVCaptureEvent) -> Void) -> some View {
        self
    }

    nonisolated public func onCameraCaptureEvent(isEnabled: Bool = true, defaultSoundDisabled: Bool,
                                                 action: @escaping (AVCaptureEvent) -> Void) -> some View {
        self
    }

    nonisolated public func onCameraCaptureEvent(isEnabled: Bool = true, primaryAction: @escaping (AVCaptureEvent) -> Void,
                                                 secondaryAction: @escaping (AVCaptureEvent) -> Void) -> some View {
        self
    }

    nonisolated public func onCameraCaptureEvent(isEnabled: Bool = true, defaultSoundDisabled: Bool,
                                                 primaryAction: @escaping (AVCaptureEvent) -> Void,
                                                 secondaryAction: @escaping (AVCaptureEvent) -> Void) -> some View {
        self
    }
}
