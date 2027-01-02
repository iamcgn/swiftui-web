// AudioToolbox on the web: system sounds. A sound an app registers from its own file plays
// through the browser's audio, as AVAudioPlayer's do, and its completion runs when it ends. The
// built-in sounds are Apple's recordings, which a page does not have, so they play silently and
// their completions run at once. The vibrate ID, and an alert sound, vibrate where the browser
// can (navigator.vibrate: Chrome on Android; Safari has no vibration).
// Playing one of Apple's built-in system sounds (IDs 1000 up to the vibrate ID) is a stub only
// in a browser and the desktop app, which have none of Apple's sound files: each play function
// warns once in the console (`_WebStub`) the first time it gets one. Sounds an app registers
// from its own files, and the vibrate ID, don't warn.
// Apple's frameworks re-export Foundation: a file importing only this module names Date.
@_exported import WebFoundation   // also _WebStub
import AVFAudioHost

/// The identifier of a system sound.
public typealias SystemSoundID = UInt32

/// The system sound that vibrates the device.
public let kSystemSoundID_Vibrate: SystemSoundID = 4095

/// Whether the identifier is one of Apple's built-in system sounds (1000 up to, not including,
/// the vibrate ID), which no browser or desktop app has the files of. A sound the app registered
/// is above the vibrate ID.
func _isBuiltInSystemSound(_ inSystemSoundID: SystemSoundID) -> Bool {
    inSystemSoundID >= 1000 && inSystemSoundID < 4095
}

/// How long the vibrate sound runs on an iPhone, in milliseconds.
let _vibrationMilliseconds = 400

/// The sounds registered from files, by identifier, and the ones playing (kept until they end).
nonisolated(unsafe) var _registeredSystemSounds: [SystemSoundID: URL] = [:]
nonisolated(unsafe) var _lastSystemSoundID: SystemSoundID = kSystemSoundID_Vibrate
nonisolated(unsafe) var _playingSystemSounds: [ObjectIdentifier: any _AVAudioPlayback] = [:]

/// Plays `id`: a registered file through the host, the vibrate ID (and an alert) as a
/// vibration, anything else silently; `completion` runs when the sound ends.
/// The host's player and vibration are parameters so that a test can hand in its own.
func _playSystemSound(_ id: SystemSoundID, alert: Bool, _ completion: (@Sendable () -> Void)?,
                      makePlayer: ((URL) -> (any _AVAudioPlayback)?)? = _AVAudioHost.makePlayer,
                      vibrate: (([Int]) -> Void)? = _AVAudioHost.vibrate) {
    if id == kSystemSoundID_Vibrate || alert { vibrate?([_vibrationMilliseconds]) }
    guard let url = _registeredSystemSounds[id], let playback = makePlayer?(url) else {
        completion?()
        return
    }
    let key = ObjectIdentifier(playback)
    _playingSystemSounds[key] = playback
    playback.onFinished = {
        _playingSystemSounds[key] = nil
        completion?()
    }
    playback.play()
}

/// Plays a system sound: a sound registered from a file, or silence for the built-in ones.
public func AudioServicesPlaySystemSound(_ inSystemSoundID: SystemSoundID) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlaySystemSound(_:)", "Apple's built-in system sounds play silently")
    }
    _playSystemSound(inSystemSoundID, alert: false, nil)
}

/// Plays a system sound as an alert: the sound, and a vibration where the browser has one.
public func AudioServicesPlayAlertSound(_ inSystemSoundID: SystemSoundID) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlayAlertSound(_:)", "Apple's built-in system sounds play silently")
    }
    _playSystemSound(inSystemSoundID, alert: true, nil)
}

/// Plays a system sound and calls `inCompletionBlock` when it has played.
public func AudioServicesPlaySystemSoundWithCompletion(_ inSystemSoundID: SystemSoundID, _ inCompletionBlock: (@Sendable () -> Void)?) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlaySystemSoundWithCompletion(_:_:)", "Apple's built-in system sounds play silently and the completion runs at once")
    }
    _playSystemSound(inSystemSoundID, alert: false, inCompletionBlock)
}

/// Plays a system sound as an alert and calls `inCompletionBlock` when it has played.
public func AudioServicesPlayAlertSoundWithCompletion(_ inSystemSoundID: SystemSoundID, _ inCompletionBlock: (@Sendable () -> Void)?) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlayAlertSoundWithCompletion(_:_:)", "Apple's built-in system sounds play silently and the completion runs at once")
    }
    _playSystemSound(inSystemSoundID, alert: true, inCompletionBlock)
}

/// Registers `url` as a system sound and gives its identifier (IceCubes registers its tap and
/// refresh sounds at launch). Each file gets its own identifier, above the built-in ones (the
/// vibrate ID is the last of those).
func _registerSystemSound(_ url: URL) -> SystemSoundID {
    _lastSystemSoundID += 1
    _registeredSystemSounds[_lastSystemSoundID] = url
    return _lastSystemSoundID
}

#if os(WASI)
/// Registers a sound file as a system sound and writes its identifier.
@discardableResult
public func AudioServicesCreateSystemSoundID(_ inFileURL: CFURL, _ outSystemSoundID: UnsafeMutablePointer<SystemSoundID>) -> OSStatus {
    outSystemSoundID.pointee = _registerSystemSound(inFileURL)
    return 0
}

/// Releases a sound registered with `AudioServicesCreateSystemSoundID`: its identifier plays
/// silence from then on.
@discardableResult
public func AudioServicesDisposeSystemSoundID(_ inSystemSoundID: SystemSoundID) -> OSStatus {
    _registeredSystemSounds[inSystemSoundID] = nil
    return 0
}
#endif
