// `AVAudioRecorder` on the web: it meters the microphone. `record()` opens the host's
// microphone (the browser's, through `_AVAudioHost`), and `updateMeters()` reads the level of
// the latest samples, which is what apps that draw a sound level use it for (Swift Charts
// Examples' sound bars). The samples are written to the URL as they come (AVAudioFile.swift):
// linear PCM at the settings' rate and channels, in a CAF file for a `.caf` URL and a WAV file
// otherwise, so a recording asked for as AAC is 16-bit PCM that the browser plays back the same.
import WebFoundation
import AVFAudioHost
#if os(WASI)
import WASILibc
#endif

/// The keys of a recorder's settings.
public let AVFormatIDKey = "AVFormatIDKey"
public let AVSampleRateKey = "AVSampleRateKey"
public let AVNumberOfChannelsKey = "AVNumberOfChannelsKey"
public let AVEncoderAudioQualityKey = "AVEncoderAudioQualityKey"
public let AVEncoderBitRateKey = "AVEncoderBitRateKey"
public let AVLinearPCMBitDepthKey = "AVLinearPCMBitDepthKey"

/// A Core Audio format identifier (a four-character code).
public typealias AudioFormatID = UInt32
public let kAudioFormatLinearPCM: AudioFormatID = 0x6C70_636D       // 'lpcm'
public let kAudioFormatAppleLossless: AudioFormatID = 0x616C_6163   // 'alac'
public let kAudioFormatMPEG4AAC: AudioFormatID = 0x6161_6320        // 'aac '

/// An encoder's quality.
public enum AVAudioQuality: Int, Sendable {
    case min = 0
    case low = 0x20
    case medium = 0x40
    case high = 0x60
    case max = 0x7F
}

/// What a recorder tells its delegate.
public protocol AVAudioRecorderDelegate: AnyObject {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool)
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?)
}

extension AVAudioRecorderDelegate {
    public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {}
    public func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {}
}

/// An object that records audio from the microphone into a file, and meters its level.
public class AVAudioRecorder {
    public let url: URL
    public let settings: [String: Any]
    public let format: AVAudioFormat
    public weak var delegate: AVAudioRecorderDelegate?
    /// Whether `updateMeters()` reads the level (Apple's needs it on; here it always may).
    public var isMeteringEnabled = false
    public private(set) var isRecording = false

    private var capture: (any _AVAudioCapture)?
    private var frames = 0
    private var latestRMS: Float = 0
    private var latestPeak: Float = 0
    private var averageDecibels: Float = -160
    private var peakDecibels: Float = -160
    /// The file being recorded, from `record()` until `stop()`, and the microphone's samples
    /// brought to its rate.
    private var file: AVAudioFile?
    private var resampler: _LinearResampler?
    /// The frames `record(forDuration:)` stops at.
    private var stopAt: Int?

    public init(url: URL, settings: [String: Any]) throws {
        self.url = url
        self.settings = settings
        let rate = (settings[AVSampleRateKey] as? Double) ?? Double((settings[AVSampleRateKey] as? Int) ?? 44100)
        let channels = UInt32((settings[AVNumberOfChannelsKey] as? Int) ?? 1)
        format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)
    }

    public init(url: URL, format: AVAudioFormat) throws {
        self.url = url
        self.format = format
        settings = [AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: Int(format.channelCount)]
    }

    /// The seconds recorded since `record()`.
    public var currentTime: TimeInterval { capture.map { Double(frames) / $0.sampleRate } ?? 0 }

    /// Creates the file to record into; false when it cannot be written.
    public func prepareToRecord() -> Bool {
        if file != nil { return true }
        file = try? AVAudioFile(forWriting: url, settings: settings)
        return file != nil
    }

    /// Opens the microphone and records into the file (after a pause, on where it left off);
    /// false when there is no host or it cannot open one.
    @discardableResult
    public func record() -> Bool {
        if isRecording { return true }
        guard let open = _AVAudioHost.openMicrophone, prepareToRecord() else { return false }
        nonisolated(unsafe) let recorder = self
        capture = open(1024, { samples, _ in recorder.take(samples) }, { _ in recorder.stop() })
        isRecording = capture != nil
        if let capture, let file { resampler = _LinearResampler(from: capture.sampleRate, to: file.processingFormat.sampleRate) }
        return isRecording
    }

    /// Records, and stops once `duration` seconds are recorded.
    @discardableResult
    public func record(forDuration duration: TimeInterval) -> Bool {
        guard record(), let capture else { return false }
        stopAt = frames + Int((duration * capture.sampleRate).rounded())
        return true
    }

    public func pause() {
        capture?.stop()
        capture = nil
        isRecording = false
    }

    /// Stops recording and closes the file.
    public func stop() {
        let was = isRecording
        pause()
        frames = 0
        stopAt = nil
        file?.close()
        file = nil
        if was { delegate?.audioRecorderDidFinishRecording(self, successfully: true) }
    }

    /// Deletes the recorded file; false while recording or when there is none.
    @discardableResult
    public func deleteRecording() -> Bool {
        guard !isRecording, (try? FileManager.default.removeItem(at: url)) != nil else { return false }
        file = nil
        return true
    }

    /// Reads the level of the latest samples into the meters.
    public func updateMeters() {
        averageDecibels = Self.decibels(latestRMS)
        peakDecibels = Self.decibels(latestPeak)
    }

    /// The level in decibels full scale, -160 (silence) to 0, as of the last `updateMeters()`.
    public func averagePower(forChannel channelNumber: Int) -> Float { averageDecibels }
    public func peakPower(forChannel channelNumber: Int) -> Float { peakDecibels }

    private func take(_ given: [Float]) {
        var samples = given
        if let stopAt, frames + samples.count > stopAt { samples = Array(samples.prefix(max(0, stopAt - frames))) }
        frames += samples.count
        if let file, var resampler {
            let converted = resampler.process(samples)
            self.resampler = resampler
            if !converted.isEmpty { try? file.write(from: AVAudioPCMBuffer(samples: converted, sampleRate: file.processingFormat.sampleRate)) }
        }
        if let stopAt, frames >= stopAt { stop(); return }
        guard !samples.isEmpty else { return }
        var sum: Float = 0, peak: Float = 0
        for s in samples {
            sum += s * s
            peak = Swift.max(peak, abs(s))
        }
        latestRMS = (sum / Float(samples.count)).squareRoot()
        latestPeak = peak
    }

    private static func decibels(_ amplitude: Float) -> Float {
        guard amplitude > 0 else { return -160 }
        return Swift.max(20 * Float(log10(Double(amplitude))), -160)
    }
}

/// Brings a stream of samples from one rate to another by linear interpolation, across the
/// chunks it is given.
struct _LinearResampler {
    /// Input samples per output sample.
    let step: Double
    /// Where the next output sample falls, in the next chunk's samples (from -1, the last one
    /// of the chunk before).
    private var position: Double = 0
    private var previous: Float = 0

    init(from input: Double, to output: Double) {
        step = input > 0 && output > 0 ? input / output : 1
    }

    mutating func process(_ input: [Float]) -> [Float] {
        guard step != 1 else { return input }
        guard !input.isEmpty else { return [] }
        var output: [Float] = []
        output.reserveCapacity(Int(Double(input.count) / step) + 1)
        while true {
            let index = Int(position.rounded(.down))
            guard index + 1 < input.count else { break }
            let a = index < 0 ? previous : input[index]
            let b = input[index + 1]
            output.append(a + (b - a) * Float(position - Double(index)))
            position += step
        }
        position -= Double(input.count)
        previous = input[input.count - 1]
        return output
    }
}
