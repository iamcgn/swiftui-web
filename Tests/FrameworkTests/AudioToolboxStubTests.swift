// Playing one of Apple's built-in system sounds is a stub only in a browser and the desktop app
// (Sources/AudioToolbox/AudioToolbox.swift), which have none of Apple's sound files: it plays
// silently and completes, as before, and each play function warns once in the console. A sound
// the app registered from its own file plays without a warning.
import Testing
import AudioToolbox
import WebFoundation

/// Counts the completions that ran.
private final class Completions: @unchecked Sendable {
    private let lock = NSLock()
    private var runs = 0
    func ran() { lock.withLock { runs += 1 } }
    var count: Int { lock.withLock { runs } }
}

@Suite(.serialized) struct AudioToolboxStubTests {
    #if os(WASI)
    /// IceCubes' own tap sound, registered from its file, is no stub. (Registering a file is
    /// wasm's; tests run one at a time there, so no other test's warning can reach this one.)
    @Test func theAppsOwnSoundDoesNotWarn() throws {
        let url = try #require(URL(string: "file:///sounds/stub-tap.wav"))
        var own: SystemSoundID = 0
        #expect(AudioServicesCreateSystemSoundID(url as CFURL, &own) == 0)
        #expect(own > kSystemSoundID_Vibrate)
        let done = Completions()
        AudioServicesPlaySystemSound(own)
        AudioServicesPlayAlertSound(own)
        AudioServicesPlaySystemSoundWithCompletion(own) { done.ran() }
        AudioServicesPlayAlertSoundWithCompletion(own) { done.ran() }
        #expect(done.count == 2)
        #expect(AudioServicesDisposeSystemSoundID(own) == 0)
    }
    #endif

    @Test func theBuiltInSoundsWarn() {
        let done = Completions()
        AudioServicesPlaySystemSound(SystemSoundID(1104))
        #expect(_WebStub.hasWarned("AudioServicesPlaySystemSound(_:)"))
        AudioServicesPlayAlertSound(SystemSoundID(1005))
        #expect(_WebStub.hasWarned("AudioServicesPlayAlertSound(_:)"))
        AudioServicesPlaySystemSoundWithCompletion(1104) { done.ran() }
        #expect(_WebStub.hasWarned("AudioServicesPlaySystemSoundWithCompletion(_:_:)"))
        AudioServicesPlayAlertSoundWithCompletion(1005) { done.ran() }
        #expect(_WebStub.hasWarned("AudioServicesPlayAlertSoundWithCompletion(_:_:)"))
        #expect(done.count == 2)
        #expect(_WebStub.hasWarned("AudioServicesPlaySystemSound(_:)"))
    }
}
