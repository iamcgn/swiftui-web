// CoreHaptics on the web: the engine, patterns, events and players an app builds, over the one
// motor a browser can drive. `navigator.vibrate` turns a phone's motor on and off (Chrome on
// Android; Safari has none, and a desktop has no motor), so where the page has a touch screen and
// that call, `capabilitiesForHardware().supportsHaptics` is true and a pattern plays as on and off
// steps: each transient event a tap as strong as its intensity, each continuous event on for its
// duration. Elsewhere it is false, as on an iPad or a Mac, and apps take the path they already have
// for those devices; one that plays anyway gets no error and no feedback.
// Apple's frameworks re-export Foundation: a file importing only this module names TimeInterval.
@_exported import WebFoundation
import AVFAudioHost

/// A pattern as the browser's vibration call takes it: milliseconds on, off, on and so on, from
/// the pattern's start. A transient event is a tap of 10 ms at no intensity up to 30 ms at full,
/// a continuous event is on for its duration (events with no intensity are skipped), overlapping
/// events join, and audio events have no part.
func _vibrationSteps(_ pattern: CHHapticPattern) -> [Int] {
    var spans: [(start: Double, end: Double)] = []
    for event in pattern.events where event.type == .hapticTransient || event.type == .hapticContinuous {
        let intensity = Double(event.eventParameters.first { $0.parameterID == .hapticIntensity }?.value ?? 1)
        guard intensity > 0 else { continue }
        let start = event.relativeTime * 1000
        let length: Double = event.type == .hapticTransient ? 10 + 20 * Swift.min(intensity, 1) : Swift.max(event.duration * 1000, 1)
        spans.append((start, start + length))
    }
    spans.sort { $0.start < $1.start }
    var steps: [Int] = []
    var cursor = 0.0
    var current: (start: Double, end: Double)?
    func flush(_ span: (start: Double, end: Double)) {
        let gap = Int((span.start - cursor).rounded())
        let on = Swift.max(Int((span.end - span.start).rounded()), 1)
        steps.append(gap)
        steps.append(on)
        cursor = span.start + Double(on)
    }
    for span in spans {
        if let open = current, span.start <= open.end {
            current = (open.start, Swift.max(open.end, span.end))
        } else {
            if let open = current { flush(open) }
            current = span
        }
    }
    if let open = current { flush(open) }
    // The call starts with an on step: a leading gap of 0 is dropped, any other becomes an
    // off step after a zero-length on.
    if let first = steps.first {
        if first == 0 { steps.removeFirst() } else { steps.insert(0, at: 0) }
    }
    return steps
}

/// Plays `pattern` on the device's motor, if it has one and nothing is muted.
func _vibrate(_ pattern: CHHapticPattern, engine: CHHapticEngine?, muted: Bool) {
    guard !muted, engine?.isMutedForHaptics != true, engine?.playsAudioOnly != true, _AVAudioHost.canVibrate?() == true else { return }
    let steps = _vibrationSteps(pattern)
    if !steps.isEmpty { _AVAudioHost.vibrate?(steps) }
}

/// A value that indicates the playback should start immediately.
public let CHHapticTimeImmediate: TimeInterval = 0

/// The domain of CoreHaptics' errors.
public let CoreHapticsErrorDomain = "com.apple.CoreHaptics"

/// An error CoreHaptics throws.
public struct CHHapticError: CustomNSError, Hashable, Sendable {
    /// The codes of CoreHaptics' errors.
    public enum Code: Int, Hashable, Sendable {
        case engineNotRunning = -4805
        case operationNotPermitted = -4806
        case engineStartTimeout = -4808
        case notSupported = -4809
        case serverInitFailed = -4810
        case serverInterrupted = -4811
        case invalidPatternPlayer = -4812
        case invalidPatternData = -4813
        case invalidPatternDictionary = -4814
        case invalidAudioSession = -4815
        case invalidEngineParameter = -4816
        case invalidParameterType = -4820
        case invalidEventType = -4821
        case invalidEventTime = -4822
        case invalidEventDuration = -4823
        case invalidAudioResource = -4824
        case resourceNotAvailable = -4825
        case badEventEntry = -4830
        case badParameterEntry = -4831
        case invalidTime = -4840
        case fileNotFound = -4851
        case insufficientPower = -4897
        case unknownError = -4898
        case memoryError = -4899
    }

    public let code: Code
    public init(_ code: Code, userInfo: [String: Any] = [:]) { self.code = code }

    public static var errorDomain: String { CoreHapticsErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }

    public static var engineNotRunning: Code { .engineNotRunning }
    public static var operationNotPermitted: Code { .operationNotPermitted }
    public static var engineStartTimeout: Code { .engineStartTimeout }
    public static var notSupported: Code { .notSupported }
    public static var serverInitFailed: Code { .serverInitFailed }
    public static var serverInterrupted: Code { .serverInterrupted }
    public static var invalidPatternPlayer: Code { .invalidPatternPlayer }
    public static var invalidPatternData: Code { .invalidPatternData }
    public static var invalidPatternDictionary: Code { .invalidPatternDictionary }
    public static var invalidAudioSession: Code { .invalidAudioSession }
    public static var invalidEngineParameter: Code { .invalidEngineParameter }
    public static var invalidParameterType: Code { .invalidParameterType }
    public static var invalidEventType: Code { .invalidEventType }
    public static var invalidEventTime: Code { .invalidEventTime }
    public static var invalidEventDuration: Code { .invalidEventDuration }
    public static var invalidAudioResource: Code { .invalidAudioResource }
    public static var resourceNotAvailable: Code { .resourceNotAvailable }
    public static var badEventEntry: Code { .badEventEntry }
    public static var badParameterEntry: Code { .badParameterEntry }
    public static var invalidTime: Code { .invalidTime }
    public static var fileNotFound: Code { .fileNotFound }
    public static var insufficientPower: Code { .insufficientPower }
    public static var unknownError: Code { .unknownError }
    public static var memoryError: Code { .memoryError }
}

/// Lets `catch CHHapticError.engineNotRunning` match the error.
public func ~= (code: CHHapticError.Code, error: any Error) -> Bool {
    (error as? CHHapticError)?.code == code
}

/// The range and default of a haptic parameter.
public protocol CHHapticParameterAttributes {
    var minValue: Float { get }
    var maxValue: Float { get }
    var defaultValue: Float { get }
}

struct _WebParameterAttributes: CHHapticParameterAttributes {
    let minValue: Float
    let maxValue: Float
    let defaultValue: Float
}

/// The haptic and audio capabilities of the device.
public protocol CHHapticDeviceCapability {
    /// Whether the device supports haptic event playback.
    var supportsHaptics: Bool { get }
    /// Whether the device supports audio event playback.
    var supportsAudio: Bool { get }
    /// The range and default of an event parameter for an event type.
    func attributes(forEventParameter inParameter: CHHapticEvent.ParameterID, eventType type: CHHapticEvent.EventType) throws -> any CHHapticParameterAttributes
    /// The range and default of a dynamic parameter.
    func attributes(forDynamicParameter inParameter: CHHapticDynamicParameter.ID) throws -> any CHHapticParameterAttributes
}

/// The documented ranges of CoreHaptics' parameters, which a page reports though it plays none.
struct _WebHapticCapability: CHHapticDeviceCapability {
    /// True where the page has a touch screen and the browser's vibration call.
    var supportsHaptics: Bool { _AVAudioHost.canVibrate?() ?? false }
    var supportsAudio: Bool { false }

    func attributes(forEventParameter inParameter: CHHapticEvent.ParameterID, eventType type: CHHapticEvent.EventType) throws -> any CHHapticParameterAttributes {
        switch inParameter {
        case .hapticIntensity, .audioVolume: return _WebParameterAttributes(minValue: 0, maxValue: 1, defaultValue: 1)
        case .hapticSharpness, .audioBrightness: return _WebParameterAttributes(minValue: 0, maxValue: 1, defaultValue: 0.5)
        case .attackTime, .decayTime, .releaseTime: return _WebParameterAttributes(minValue: 0, maxValue: 1, defaultValue: 0)
        case .sustained: return _WebParameterAttributes(minValue: 0, maxValue: 1, defaultValue: 1)
        case .audioPan, .audioPitch: return _WebParameterAttributes(minValue: -1, maxValue: 1, defaultValue: 0)
        default: throw CHHapticError(.invalidParameterType)
        }
    }

    func attributes(forDynamicParameter inParameter: CHHapticDynamicParameter.ID) throws -> any CHHapticParameterAttributes {
        switch inParameter {
        case .hapticIntensityControl, .hapticSharpnessControl, .audioVolumeControl, .audioBrightnessControl:
            return _WebParameterAttributes(minValue: 0, maxValue: 1, defaultValue: 0)
        case .hapticAttackTimeControl, .hapticDecayTimeControl, .hapticReleaseTimeControl,
             .audioAttackTimeControl, .audioDecayTimeControl, .audioReleaseTimeControl:
            return _WebParameterAttributes(minValue: -1, maxValue: 1, defaultValue: 0)
        case .audioPanControl, .audioPitchControl: return _WebParameterAttributes(minValue: -1, maxValue: 1, defaultValue: 0)
        default: throw CHHapticError(.invalidParameterType)
        }
    }
}

/// A haptic engine: plays haptic and audio patterns.
open class CHHapticEngine: @unchecked Sendable {
    /// The reasons the engine stopped.
    public enum StoppedReason: Int, Sendable {
        case audioSessionInterrupt = 1, applicationSuspended, idleTimeout, notifyWhenFinished, engineDestroyed, gameControllerDisconnect
        case systemError = -1
    }

    /// The engine's response after finishing.
    public enum FinishedAction: Int, Sendable { case stopEngine = 1, leaveEngineRunning }

    public typealias StoppedHandler = (StoppedReason) -> Void
    public typealias ResetHandler = () -> Void
    public typealias CompletionHandler = (Error?) -> Void
    public typealias FinishedHandler = (Error?) -> FinishedAction

    /// The device's haptic capabilities: a motor where the browser can vibrate one.
    open class func capabilitiesForHardware() -> any CHHapticDeviceCapability { _WebHapticCapability() }

    /// Called when the engine stops for an external reason.
    open var stoppedHandler: StoppedHandler = { _ in }
    /// Called after the engine resets following a server failure.
    open var resetHandler: ResetHandler = {}
    open var playsHapticsOnly = false
    open var playsAudioOnly = false
    open var isMutedForAudio = false
    open var isMutedForHaptics = false
    open var isAutoShutdownEnabled = false
    /// The engine's notion of now.
    open var currentTime: TimeInterval { Date().timeIntervalSinceReferenceDate }
    var running = false

    public init() throws {}
    public convenience init(audioSession: AnyObject?) throws { try self.init() }

    open func start() throws { running = true }
    open func start(completionHandler: CompletionHandler? = nil) { running = true; completionHandler?(nil) }
    open func stop(completionHandler: CompletionHandler? = nil) { running = false; completionHandler?(nil) }
    /// Stops the engine.
    open func stop() async throws { running = false }
    open func notifyWhenPlayersFinished(finishedHandler: @escaping FinishedHandler) { _ = finishedHandler(nil) }

    open func makePlayer(with pattern: CHHapticPattern) throws -> any CHHapticPatternPlayer { _MotorPlayer(pattern, engine: self) }
    open func makeAdvancedPlayer(with pattern: CHHapticPattern) throws -> any CHHapticAdvancedPatternPlayer { _MotorPlayer(pattern, engine: self) }

    /// Plays the pattern in an AHAP file.
    open func playPattern(from url: URL) throws {
        let pattern = try CHHapticPattern(contentsOf: url)
        _vibrate(pattern, engine: self, muted: false)
    }
    open func playPattern(from data: Data) throws {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CHHapticError(.invalidPatternData) }
        let dictionary = Dictionary(uniqueKeysWithValues: object.map { (CHHapticPattern.Key(rawValue: $0.key), $0.value) })
        let pattern = try CHHapticPattern(dictionary: dictionary)
        _vibrate(pattern, engine: self, muted: false)
    }
    open func registerAudioResource(_ resourceURL: URL, options: [AnyHashable: Any] = [:]) throws -> CHHapticAudioResourceID { 0 }
    open func unregisterAudioResource(_ resourceID: CHHapticAudioResourceID) throws {}
}

public typealias CHHapticAudioResourceID = UInt

/// The keys of an audio resource's options.
public typealias CHHapticAudioResourceKey = String
/// Whether the audio resource loops.
public let CHHapticAudioResourceKeyLoopEnabled: CHHapticAudioResourceKey = "LoopEnabled"
/// Whether the audio resource's volume follows its event's envelope.
public let CHHapticAudioResourceKeyUseVolumeEnvelope: CHHapticAudioResourceKey = "UseVolumeEnvelope"

/// A player of a haptic pattern.
public protocol CHHapticPatternPlayer: AnyObject {
    func start(atTime time: TimeInterval) throws
    func stop(atTime time: TimeInterval) throws
    func cancel() throws
    func sendParameters(_ parameters: [CHHapticDynamicParameter], atTime time: TimeInterval) throws
    func scheduleParameterCurve(_ parameterCurve: CHHapticParameterCurve, atTime time: TimeInterval) throws
    var isMuted: Bool { get set }
}

/// Called when an advanced player finishes or fails.
public typealias CHHapticAdvancedPatternPlayerCompletionHandler = (Error?) -> Void

/// A player with pause, seek, looping and rate control.
public protocol CHHapticAdvancedPatternPlayer: CHHapticPatternPlayer {
    func pause(atTime time: TimeInterval) throws
    func resume(atTime time: TimeInterval) throws
    func seek(toOffset offsetTime: TimeInterval) throws
    var loopEnabled: Bool { get set }
    var loopEnd: TimeInterval { get set }
    var playbackRate: Float { get set }
    var isMuted: Bool { get set }
    var completionHandler: CHHapticAdvancedPatternPlayerCompletionHandler? { get set }
}

/// A player that plays its pattern on the device's motor when it starts, and stops the motor
/// when it stops or is cancelled. Pausing stops it too; parameters sent while it plays are kept
/// by nothing, as the motor has one strength.
final class _MotorPlayer: CHHapticAdvancedPatternPlayer, @unchecked Sendable {
    let pattern: CHHapticPattern
    weak var engine: CHHapticEngine?
    var isMuted = false
    var loopEnabled = false
    var loopEnd: TimeInterval = 0
    var playbackRate: Float = 1
    var completionHandler: CHHapticAdvancedPatternPlayerCompletionHandler?
    /// The start or stop waiting for its time (the engine's clock), which a cancel drops.
    private var pending: Task<Void, Never>?

    init(_ pattern: CHHapticPattern, engine: CHHapticEngine?) {
        self.pattern = pattern
        self.engine = engine
    }

    /// Seconds until `time` on the engine's clock; 0 for now (`CHHapticTimeImmediate`) or the past.
    private func delay(until time: TimeInterval) -> TimeInterval {
        guard time > 0, let now = engine?.currentTime else { return 0 }
        return max(0, time - now)
    }

    /// Runs `body` now, or once `time` comes.
    private func at(_ time: TimeInterval, _ body: @escaping @Sendable () -> Void) {
        let wait = delay(until: time)
        guard wait > 0 else {
            body()
            return
        }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled else { return }
            body()
        }
    }

    func start(atTime time: TimeInterval) throws {
        at(time) { [self] in
            _vibrate(pattern, engine: engine, muted: isMuted)
            completionHandler?(nil)
        }
    }
    func stop(atTime time: TimeInterval) throws { at(time) { _AVAudioHost.vibrate?([0]) } }
    func cancel() throws {
        pending?.cancel()
        pending = nil
        _AVAudioHost.vibrate?([0])
    }
    func sendParameters(_ parameters: [CHHapticDynamicParameter], atTime time: TimeInterval) throws {}
    func scheduleParameterCurve(_ parameterCurve: CHHapticParameterCurve, atTime time: TimeInterval) throws {}
    func pause(atTime time: TimeInterval) throws { _AVAudioHost.vibrate?([0]) }
    func resume(atTime time: TimeInterval) throws {}
    func seek(toOffset offsetTime: TimeInterval) throws {}
}

/// A haptic or audio event.
open class CHHapticEvent: @unchecked Sendable {
    /// The kinds of event.
    public struct EventType: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let hapticTransient = EventType(rawValue: "HapticTransient")
        public static let hapticContinuous = EventType(rawValue: "HapticContinuous")
        public static let audioContinuous = EventType(rawValue: "AudioContinuous")
        public static let audioCustom = EventType(rawValue: "AudioCustom")
    }

    /// The identifiers of an event's parameters.
    public struct ParameterID: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let hapticIntensity = ParameterID(rawValue: "HapticIntensity")
        public static let hapticSharpness = ParameterID(rawValue: "HapticSharpness")
        public static let attackTime = ParameterID(rawValue: "AttackTime")
        public static let decayTime = ParameterID(rawValue: "DecayTime")
        public static let releaseTime = ParameterID(rawValue: "ReleaseTime")
        public static let sustained = ParameterID(rawValue: "Sustained")
        public static let audioVolume = ParameterID(rawValue: "AudioVolume")
        public static let audioPitch = ParameterID(rawValue: "AudioPitch")
        public static let audioPan = ParameterID(rawValue: "AudioPan")
        public static let audioBrightness = ParameterID(rawValue: "AudioBrightness")
    }

    open var type: EventType
    open var eventParameters: [CHHapticEventParameter]
    open var relativeTime: TimeInterval
    open var duration: TimeInterval
    /// An AHAP custom audio event's waveform file and its flags, kept so the pattern's
    /// dictionary reads back as it was given.
    var _waveformPath: String?
    var _waveformLoopEnabled: Bool?
    var _waveformUseVolumeEnvelope: Bool?

    public init(eventType type: EventType, parameters eventParams: [CHHapticEventParameter], relativeTime time: TimeInterval) {
        self.type = type
        eventParameters = eventParams
        relativeTime = time
        duration = 0
    }

    public init(eventType type: EventType, parameters eventParams: [CHHapticEventParameter], relativeTime time: TimeInterval, duration: TimeInterval) {
        self.type = type
        eventParameters = eventParams
        relativeTime = time
        self.duration = duration
    }

    public init(audioResourceID resID: CHHapticAudioResourceID, parameters eventParams: [CHHapticEventParameter], relativeTime time: TimeInterval) {
        type = .audioCustom
        eventParameters = eventParams
        relativeTime = time
        duration = 0
    }

    public init(audioResourceID resID: CHHapticAudioResourceID, parameters eventParams: [CHHapticEventParameter], relativeTime time: TimeInterval, duration: TimeInterval) {
        type = .audioCustom
        eventParameters = eventParams
        relativeTime = time
        self.duration = duration
    }
}

/// A value that changes an event's character.
open class CHHapticEventParameter: @unchecked Sendable {
    open var parameterID: CHHapticEvent.ParameterID
    open var value: Float
    public init(parameterID: CHHapticEvent.ParameterID, value: Float) {
        self.parameterID = parameterID
        self.value = value
    }
}

/// A parameter that changes events while a pattern plays.
open class CHHapticDynamicParameter: @unchecked Sendable {
    /// The identifiers of the dynamic parameters.
    public struct ID: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let hapticIntensityControl = ID(rawValue: "HapticIntensityControl")
        public static let hapticSharpnessControl = ID(rawValue: "HapticSharpnessControl")
        public static let hapticAttackTimeControl = ID(rawValue: "HapticAttackTimeControl")
        public static let hapticDecayTimeControl = ID(rawValue: "HapticDecayTimeControl")
        public static let hapticReleaseTimeControl = ID(rawValue: "HapticReleaseTimeControl")
        public static let audioVolumeControl = ID(rawValue: "AudioVolumeControl")
        public static let audioPanControl = ID(rawValue: "AudioPanControl")
        public static let audioBrightnessControl = ID(rawValue: "AudioBrightnessControl")
        public static let audioPitchControl = ID(rawValue: "AudioPitchControl")
        public static let audioAttackTimeControl = ID(rawValue: "AudioAttackTimeControl")
        public static let audioDecayTimeControl = ID(rawValue: "AudioDecayTimeControl")
        public static let audioReleaseTimeControl = ID(rawValue: "AudioReleaseTimeControl")
    }

    open var parameterID: ID
    open var value: Float
    open var relativeTime: TimeInterval
    public init(parameterID: ID, value: Float, relativeTime time: TimeInterval) {
        self.parameterID = parameterID
        self.value = value
        relativeTime = time
    }
}

/// A curve that changes a dynamic parameter over time.
open class CHHapticParameterCurve: @unchecked Sendable {
    /// A point on the curve.
    open class ControlPoint: @unchecked Sendable {
        open var relativeTime: TimeInterval
        open var value: Float
        public init(relativeTime time: TimeInterval, value: Float) {
            relativeTime = time
            self.value = value
        }
    }

    open var parameterID: CHHapticDynamicParameter.ID
    open var relativeTime: TimeInterval
    open var controlPoints: [ControlPoint]
    public init(parameterID: CHHapticDynamicParameter.ID, controlPoints: [ControlPoint], relativeTime: TimeInterval) {
        self.parameterID = parameterID
        self.controlPoints = controlPoints
        self.relativeTime = relativeTime
    }
}

/// A set of events and parameters that make up a haptic pattern.
open class CHHapticPattern: @unchecked Sendable {
    /// The keys of a pattern dictionary (an AHAP file's structure).
    public struct Key: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(stringLiteral value: String) { rawValue = value }
        public static let version: Key = "Version"
        public static let pattern: Key = "Pattern"
        public static let event: Key = "Event"
        public static let eventType: Key = "EventType"
        public static let time: Key = "Time"
        public static let eventDuration: Key = "EventDuration"
        public static let eventParameters: Key = "EventParameters"
        public static let parameterID: Key = "ParameterID"
        public static let parameterValue: Key = "ParameterValue"
        public static let eventWaveformPath: Key = "EventWaveformPath"
        public static let eventWaveformLoopEnabled: Key = "EventWaveformLoopEnabled"
        public static let eventWaveformUseVolumeEnvelope: Key = "EventWaveformUseVolumeEnvelope"
        public static let parameter: Key = "Parameter"
        public static let parameterCurve: Key = "ParameterCurve"
        public static let parameterCurveControlPoints: Key = "ParameterCurveControlPoints"
    }

    open private(set) var events: [CHHapticEvent]
    open private(set) var parameters: [CHHapticDynamicParameter]
    open private(set) var parameterCurves: [CHHapticParameterCurve]
    /// The pattern's length: the end of its last event.
    open var duration: TimeInterval { events.map { $0.relativeTime + $0.duration }.max() ?? 0 }

    public init(events: [CHHapticEvent], parameters: [CHHapticDynamicParameter]) throws {
        self.events = events
        self.parameters = parameters
        parameterCurves = []
    }

    public init(events: [CHHapticEvent], parameterCurves: [CHHapticParameterCurve]) throws {
        self.events = events
        parameters = []
        self.parameterCurves = parameterCurves
    }

    /// A pattern from a dictionary in AHAP's structure: its events, parameters and parameter
    /// curves. Throws `invalidPatternDictionary` when it has no pattern array, and
    /// `badEventEntry` or `badParameterEntry` for an entry it can't read.
    public init(dictionary patternDict: [Key: Any]) throws {
        guard let entries = _AHAP.value(patternDict, .pattern) as? [Any] else {
            throw CHHapticError(.invalidPatternDictionary)
        }
        var events: [CHHapticEvent] = []
        var parameters: [CHHapticDynamicParameter] = []
        var curves: [CHHapticParameterCurve] = []
        for entry in entries {
            if let event = _AHAP.value(entry, .event) {
                guard let type = _AHAP.string(event, .eventType), let time = _AHAP.number(event, .time) else {
                    throw CHHapticError(.badEventEntry)
                }
                let eventParameters = try (_AHAP.value(event, .eventParameters) as? [Any] ?? []).map { item in
                    guard let id = _AHAP.string(item, .parameterID), let value = _AHAP.number(item, .parameterValue) else {
                        throw CHHapticError(.badParameterEntry)
                    }
                    return CHHapticEventParameter(parameterID: .init(rawValue: id), value: Float(value))
                }
                let made = CHHapticEvent(eventType: .init(rawValue: type), parameters: eventParameters,
                                         relativeTime: time, duration: _AHAP.number(event, .eventDuration) ?? 0)
                made._waveformPath = _AHAP.string(event, .eventWaveformPath)
                made._waveformLoopEnabled = _AHAP.value(event, .eventWaveformLoopEnabled) as? Bool
                made._waveformUseVolumeEnvelope = _AHAP.value(event, .eventWaveformUseVolumeEnvelope) as? Bool
                events.append(made)
            } else if let parameter = _AHAP.value(entry, .parameter) {
                guard let id = _AHAP.string(parameter, .parameterID), let time = _AHAP.number(parameter, .time),
                      let value = _AHAP.number(parameter, .parameterValue) else {
                    throw CHHapticError(.badParameterEntry)
                }
                parameters.append(CHHapticDynamicParameter(parameterID: .init(rawValue: id), value: Float(value), relativeTime: time))
            } else if let curve = _AHAP.value(entry, .parameterCurve) {
                guard let id = _AHAP.string(curve, .parameterID), let time = _AHAP.number(curve, .time) else {
                    throw CHHapticError(.badParameterEntry)
                }
                let points = try (_AHAP.value(curve, .parameterCurveControlPoints) as? [Any] ?? []).map { point in
                    guard let pointTime = _AHAP.number(point, .time), let value = _AHAP.number(point, .parameterValue) else {
                        throw CHHapticError(.badParameterEntry)
                    }
                    return CHHapticParameterCurve.ControlPoint(relativeTime: pointTime, value: Float(value))
                }
                curves.append(CHHapticParameterCurve(parameterID: .init(rawValue: id), controlPoints: points, relativeTime: time))
            } else {
                throw CHHapticError(.invalidPatternDictionary)
            }
        }
        self.events = events
        self.parameters = parameters
        parameterCurves = curves
    }

    /// A pattern from an AHAP file, a JSON file in AHAP's structure.
    public convenience init(contentsOf ahapURL: URL) throws {
        guard let data = try? Data(contentsOf: ahapURL) else { throw CHHapticError(.fileNotFound) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CHHapticError(.invalidPatternData)
        }
        try self.init(dictionary: Dictionary(uniqueKeysWithValues: json.map { (Key(rawValue: $0.key), $0.value) }))
    }

    /// The pattern as a dictionary in AHAP's structure, which `init(dictionary:)` reads back.
    open func exportDictionary() throws -> [Key: Any] {
        var entries: [Any] = []
        for event in events {
            var entry: [Key: Any] = [
                .eventType: event.type.rawValue,
                .time: event.relativeTime,
                .eventParameters: event.eventParameters.map { [Key.parameterID: $0.parameterID.rawValue, .parameterValue: Double($0.value)] as [Key: Any] },
            ]
            if event.duration > 0 { entry[.eventDuration] = event.duration }
            if let path = event._waveformPath { entry[.eventWaveformPath] = path }
            if let loop = event._waveformLoopEnabled { entry[.eventWaveformLoopEnabled] = loop }
            if let envelope = event._waveformUseVolumeEnvelope { entry[.eventWaveformUseVolumeEnvelope] = envelope }
            entries.append([Key.event: entry])
        }
        for parameter in parameters {
            entries.append([Key.parameter: [Key.parameterID: parameter.parameterID.rawValue, .time: parameter.relativeTime,
                                            .parameterValue: Double(parameter.value)] as [Key: Any]])
        }
        for curve in parameterCurves {
            entries.append([Key.parameterCurve: [
                Key.parameterID: curve.parameterID.rawValue, .time: curve.relativeTime,
                .parameterCurveControlPoints: curve.controlPoints.map { [Key.time: $0.relativeTime, .parameterValue: Double($0.value)] as [Key: Any] },
            ] as [Key: Any]])
        }
        return [.version: 1.0, .pattern: entries] as [Key: Any]
    }
}

/// Reads AHAP dictionaries, whose keys are pattern keys when an app builds them and strings
/// when they come from a JSON file.
enum _AHAP {
    static func value(_ dictionary: Any, _ key: CHHapticPattern.Key) -> Any? {
        if let dictionary = dictionary as? [CHHapticPattern.Key: Any] { return dictionary[key] }
        if let dictionary = dictionary as? [String: Any] { return dictionary[key.rawValue] }
        if let dictionary = dictionary as? [AnyHashable: Any] { return dictionary[key] ?? dictionary[key.rawValue] }
        return nil
    }

    static func string(_ dictionary: Any, _ key: CHHapticPattern.Key) -> String? {
        value(dictionary, key) as? String
    }

    static func number(_ dictionary: Any, _ key: CHHapticPattern.Key) -> Double? {
        switch value(dictionary, key) {
        case let value as Double: return value
        case let value as Float: return Double(value)
        case let value as Int: return Double(value)
        default: return nil
        }
    }
}
