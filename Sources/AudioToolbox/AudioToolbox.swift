// AudioToolbox on the web: system sounds. A page has no system sound set and no vibration motor,
// so playing a system sound (an alert, a tick, the vibrate ID) is silent; a completion runs as
// soon as the sound would have finished. Apps call these for feedback beside what they show, so
// nothing an app draws depends on them.
// Playing one of Apple's built-in system sounds (IDs 1000 up to the vibrate ID) is a stub only
// in a browser and the desktop app, which have none of Apple's sound files: each play function
// warns once in the console (`_WebStub`) the first time it gets one. Sounds an app registers
// from its own files, and the vibrate ID, don't warn.
// Apple's frameworks re-export Foundation: a file importing only this module names Date.
@_exported import WebFoundation   // also _WebStub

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

/// Plays a system sound (silent here).
public func AudioServicesPlaySystemSound(_ inSystemSoundID: SystemSoundID) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlaySystemSound(_:)", "Apple's built-in system sounds play silently")
    }
}

/// Plays a system sound as an alert (silent here).
public func AudioServicesPlayAlertSound(_ inSystemSoundID: SystemSoundID) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlayAlertSound(_:)", "Apple's built-in system sounds play silently")
    }
}

/// Plays a system sound and calls `inCompletionBlock` when it has played.
public func AudioServicesPlaySystemSoundWithCompletion(_ inSystemSoundID: SystemSoundID, _ inCompletionBlock: (@Sendable () -> Void)?) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlaySystemSoundWithCompletion(_:_:)", "Apple's built-in system sounds play silently and the completion runs at once")
    }
    inCompletionBlock?()
}

/// Plays a system sound as an alert and calls `inCompletionBlock` when it has played.
public func AudioServicesPlayAlertSoundWithCompletion(_ inSystemSoundID: SystemSoundID, _ inCompletionBlock: (@Sendable () -> Void)?) {
    if _isBuiltInSystemSound(inSystemSoundID) {
        // Stub only (SwiftUI Web): a browser and the desktop app have none of Apple's built-in system sounds to play.
        _WebStub.used("AudioServicesPlayAlertSoundWithCompletion(_:_:)", "Apple's built-in system sounds play silently and the completion runs at once")
    }
    inCompletionBlock?()
}

#if os(WASI)
/// Registers a sound file as a system sound and writes its identifier (IceCubes registers its
/// tap and refresh sounds at launch). Each file gets its own identifier, above the built-in
/// ones (the vibrate ID is the last of those); playing it is silent, as for every system sound here.
@discardableResult
public func AudioServicesCreateSystemSoundID(_ inFileURL: CFURL, _ outSystemSoundID: UnsafeMutablePointer<SystemSoundID>) -> OSStatus {
    _registeredSystemSounds += 1
    outSystemSoundID.pointee = 4095 + _registeredSystemSounds
    return 0
}

/// Releases a sound registered with `AudioServicesCreateSystemSoundID`.
@discardableResult
public func AudioServicesDisposeSystemSoundID(_ inSystemSoundID: SystemSoundID) -> OSStatus { 0 }

nonisolated(unsafe) private var _registeredSystemSounds: SystemSoundID = 0
#endif
