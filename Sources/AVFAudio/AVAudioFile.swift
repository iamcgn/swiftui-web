// `AVAudioFile` on the web: linear PCM in a WAV (RIFF/WAVE) or Core Audio (CAF) file, read and
// written by this module, so it behaves the same in a page, on Linux and on a Mac. A file is
// read whole when it opens; frames come out as the processing format's float samples, one array
// per channel. Writing keeps the frames in memory and saves the file as it grows (each write
// while it is small, then every megabyte) and when it closes. Compressed files (AAC, Apple
// Lossless, MP3) are not decoded or encoded here: opening one to read fails as Apple's does for
// a file it cannot parse, and settings that ask for a compressed format are written as 16-bit
// linear PCM, which a browser plays back the same.
import WebFoundation

/// More keys of the settings that describe a file's format.
public let AVLinearPCMIsFloatKey = "AVLinearPCMIsFloatKey"
public let AVLinearPCMIsBigEndianKey = "AVLinearPCMIsBigEndianKey"
public let AVLinearPCMIsNonInterleaved = "AVLinearPCMIsNonInterleaved"

/// The errors Core Audio's file API reports, as `NSOSStatusErrorDomain` codes.
public let kAudioFileUnspecifiedError: Int32 = 0x7768_743F            // 'wht?'
public let kAudioFileUnsupportedFileTypeError: Int32 = 0x7479_703F    // 'typ?'
public let kAudioFileUnsupportedDataFormatError: Int32 = 0x666D_743F  // 'fmt?'
public let kAudioFileInvalidFileError: Int32 = 0x6474_613F            // 'dta?'
public let kAudioFileNotOpenError: Int32 = -38
public let kAudioFileFileNotFoundError: Int32 = -43

extension AVAudioFormat {
    /// A format from a settings dictionary: its sample rate and channel count, as float samples.
    public convenience init?(settings: [String: Any]) {
        let file = _AudioFileFormat(settings: settings)
        guard file.sampleRate > 0, file.channels > 0 else { return nil }
        self.init(standardFormatWithSampleRate: file.sampleRate, channels: file.channels)
    }

    /// The format as settings: linear PCM, 32-bit float, with its rate and channels.
    public var settings: [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: Int(channelCount),
         AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
         AVLinearPCMIsNonInterleaved: !isInterleaved]
    }
}

/// An audio file: frames read from it or written to it in the processing format.
open class AVAudioFile {
    /// The file's location.
    public let url: URL
    /// The format of the samples in the file.
    public let fileFormat: AVAudioFormat
    /// The format frames are read and written in: float samples, one array per channel.
    public let processingFormat: AVAudioFormat
    /// The number of frames in the file.
    open var length: AVAudioFramePosition { AVAudioFramePosition(samples.first?.count ?? 0) }
    /// Where the next read or write starts.
    open var framePosition: AVAudioFramePosition = 0
    /// Whether the file is open (until `close()`).
    public private(set) var isOpen = true

    private var samples: [[Float]]
    private let layout: _AudioFileFormat
    private let writing: Bool
    private var savedFrames = 0

    /// Opens a WAV or CAF file of linear PCM to read.
    public convenience init(forReading fileURL: URL) throws {
        try self.init(forReading: fileURL, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    /// Opens a file to read; frames come out as float samples whatever `format` asks for.
    public init(forReading fileURL: URL, commonFormat format: AVAudioCommonFormat, interleaved: Bool) throws {
        guard let data = try? Data(contentsOf: fileURL) else { throw Self.error(kAudioFileFileNotFoundError, "The file could not be opened.") }
        let decoded = try _AudioFileCoding.decode(data)
        url = fileURL
        layout = decoded.format
        samples = decoded.samples
        writing = false
        fileFormat = AVAudioFormat(commonFormat: decoded.format.commonFormat, sampleRate: decoded.format.sampleRate,
                                   channels: decoded.format.channels, interleaved: decoded.format.channels > 1)!
        processingFormat = AVAudioFormat(standardFormatWithSampleRate: decoded.format.sampleRate, channels: decoded.format.channels)
    }

    /// Creates a file to write, of the format the settings describe: WAV, or CAF for a `.caf` URL.
    public convenience init(forWriting fileURL: URL, settings: [String: Any]) throws {
        try self.init(forWriting: fileURL, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    public init(forWriting fileURL: URL, settings: [String: Any], commonFormat format: AVAudioCommonFormat, interleaved: Bool) throws {
        var layout = _AudioFileFormat(settings: settings)
        guard layout.sampleRate > 0, layout.channels > 0 else { throw Self.error(kAudioFileUnsupportedDataFormatError, "The settings describe no format.") }
        layout.container = fileURL.pathExtension.lowercased() == "caf" ? .caf : .wav
        url = fileURL
        self.layout = layout
        samples = Array(repeating: [], count: Int(layout.channels))
        writing = true
        fileFormat = AVAudioFormat(commonFormat: layout.commonFormat, sampleRate: layout.sampleRate, channels: layout.channels, interleaved: layout.channels > 1)!
        processingFormat = AVAudioFormat(standardFormatWithSampleRate: layout.sampleRate, channels: layout.channels)
        try save()
    }

    deinit { if writing && isOpen { try? save() } }

    /// Reads frames from `framePosition` until the buffer is full or the file ends.
    open func read(into buffer: AVAudioPCMBuffer) throws {
        try read(into: buffer, frameCount: buffer.frameCapacity)
    }

    /// Reads up to `frames` frames from `framePosition` into the buffer, which then holds them.
    open func read(into buffer: AVAudioPCMBuffer, frameCount frames: AVAudioFrameCount) throws {
        guard isOpen else { throw Self.error(kAudioFileNotOpenError, "The file is closed.") }
        let start = Int(max(0, min(framePosition, length)))
        let count = min(Int(min(frames, buffer.frameCapacity)), Int(length) - start)
        // At the end of the file the buffer comes back empty.
        guard count > 0 else {
            buffer.frameLength = 0
            return
        }
        for channel in 0..<min(Int(buffer.format.channelCount), samples.count) {
            samples[channel].withUnsafeBufferPointer { source in
                buffer.channels[channel].update(from: source.baseAddress! + start, count: count)
            }
        }
        buffer.frameLength = AVAudioFrameCount(count)
        framePosition = AVAudioFramePosition(start + count)
    }

    /// Writes the buffer's frames at `framePosition`, extending the file.
    open func write(from buffer: AVAudioPCMBuffer) throws {
        guard isOpen, writing else { throw Self.error(kAudioFileNotOpenError, "The file is not open for writing.") }
        guard let data = buffer.floatChannelData else { throw Self.error(kAudioFileUnsupportedDataFormatError, "The buffer holds no float samples.") }
        let count = Int(buffer.frameLength)
        let given = Int(buffer.format.channelCount)
        let start = Int(max(0, framePosition))
        for channel in 0..<samples.count {
            // A mono buffer written to a stereo file fills both channels.
            let source = UnsafeBufferPointer(start: data[min(channel, max(given - 1, 0))], count: count)
            if samples[channel].count < start { samples[channel].append(contentsOf: repeatElement(0, count: start - samples[channel].count)) }
            let overlap = min(count, samples[channel].count - start)
            if overlap > 0 { samples[channel].replaceSubrange(start..<(start + overlap), with: source[0..<overlap]) }
            samples[channel].append(contentsOf: source[overlap...])
        }
        framePosition = AVAudioFramePosition(start + count)
        let frames = samples.first?.count ?? 0
        if frames <= 2_000_000 || frames - savedFrames >= 250_000 { try save() }
    }

    /// Saves a written file and closes it; later reads and writes fail.
    open func close() {
        guard isOpen else { return }
        if writing { try? save() }
        isOpen = false
    }

    private func save() throws {
        do {
            try _AudioFileCoding.encode(samples, format: layout).write(to: url)
            savedFrames = samples.first?.count ?? 0
        } catch {
            throw Self.error(kAudioFileUnspecifiedError, "The file could not be written.")
        }
    }

    static func error(_ status: Int32, _ message: String) -> NSError {
        NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: message])
    }
}

/// A file's sample layout: its container, rate, channels and how each sample is stored.
package struct _AudioFileFormat: Equatable {
    package enum Container: Equatable { case wav, caf }
    package var container: Container = .wav
    package var sampleRate: Double
    package var channels: UInt32
    package var bits: Int
    package var isFloat: Bool
    package var isBigEndian = false

    package init(container: Container = .wav, sampleRate: Double, channels: UInt32, bits: Int, isFloat: Bool, isBigEndian: Bool = false) {
        self.container = container
        self.sampleRate = sampleRate
        self.channels = channels
        self.bits = bits
        self.isFloat = isFloat
        self.isBigEndian = isBigEndian
    }

    /// The layout settings ask for: linear PCM of the bit depth given (16 by default), float
    /// when asked; a compressed format is stored as 16-bit PCM.
    package init(settings: [String: Any]) {
        func number(_ key: String) -> Double? {
            switch settings[key] {
            case let value as Double: return value
            case let value as Int: return Double(value)
            case let value as Float: return Double(value)
            case let value as UInt32: return Double(value)
            case let value as NSNumber: return value.doubleValue
            default: return nil
            }
        }
        func flag(_ key: String) -> Bool {
            switch settings[key] {
            case let value as Bool: return value
            case let value as NSNumber: return value.boolValue
            default: return false
            }
        }
        let id = number(AVFormatIDKey).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
        let pcm = id == kAudioFormatLinearPCM
        let float = pcm && flag(AVLinearPCMIsFloatKey)
        var depth = pcm ? Int(number(AVLinearPCMBitDepthKey) ?? (float ? 32 : 16)) : 16
        if float { depth = depth == 64 ? 64 : 32 } else if ![8, 16, 24, 32].contains(depth) { depth = 16 }
        self.init(sampleRate: number(AVSampleRateKey) ?? 44_100, channels: UInt32(max(0, number(AVNumberOfChannelsKey) ?? 1)),
                  bits: depth, isFloat: float, isBigEndian: pcm && flag(AVLinearPCMIsBigEndianKey))
    }

    package var commonFormat: AVAudioCommonFormat {
        switch (isFloat, bits) {
        case (true, 64): return .pcmFormatFloat64
        case (true, _): return .pcmFormatFloat32
        case (false, 16): return .pcmFormatInt16
        case (false, 32): return .pcmFormatInt32
        default: return .otherFormat
        }
    }
}

/// Reading and writing WAV and CAF files of linear PCM.
package enum _AudioFileCoding {
    // MARK: Decoding

    package static func decode(_ data: Data) throws -> (format: _AudioFileFormat, samples: [[Float]]) {
        let bytes = [UInt8](data)
        if bytes.count >= 12, tag(bytes, 0) == "RIFF", tag(bytes, 8) == "WAVE" { return try decodeWAV(bytes) }
        if bytes.count >= 8, tag(bytes, 0) == "caff" { return try decodeCAF(bytes) }
        throw AVAudioFile.error(kAudioFileUnsupportedFileTypeError, "The file is not a WAV or CAF file of linear PCM.")
    }

    private static func decodeWAV(_ bytes: [UInt8]) throws -> (format: _AudioFileFormat, samples: [[Float]]) {
        var format: _AudioFileFormat?
        var offset = 12
        while offset + 8 <= bytes.count {
            let id = tag(bytes, offset)
            let size = Int(uint(bytes, offset + 4, 4, bigEndian: false))
            let body = offset + 8
            if id == "fmt ", size >= 16, body + 16 <= bytes.count {
                var code = Int(uint(bytes, body, 2, bigEndian: false))
                let channels = UInt32(uint(bytes, body + 2, 2, bigEndian: false))
                let rate = Double(uint(bytes, body + 4, 4, bigEndian: false))
                let bits = Int(uint(bytes, body + 14, 2, bigEndian: false))
                // WAVE_FORMAT_EXTENSIBLE: the sub-format's first two bytes are the code.
                if code == 0xFFFE, size >= 40, body + 26 <= bytes.count { code = Int(uint(bytes, body + 24, 2, bigEndian: false)) }
                guard code == 1 || code == 3, channels > 0, rate > 0, [8, 16, 24, 32, 64].contains(bits) else {
                    throw AVAudioFile.error(kAudioFileUnsupportedDataFormatError, "The WAV file is not linear PCM.")
                }
                format = _AudioFileFormat(container: .wav, sampleRate: rate, channels: channels, bits: bits, isFloat: code == 3)
            } else if id == "data", let format {
                let end = min(bytes.count, body + size)
                return (format, samples(bytes, from: body, to: end, format: format))
            }
            offset = body + size + (size & 1)
        }
        throw AVAudioFile.error(kAudioFileInvalidFileError, "The WAV file has no audio data.")
    }

    private static func decodeCAF(_ bytes: [UInt8]) throws -> (format: _AudioFileFormat, samples: [[Float]]) {
        var format: _AudioFileFormat?
        var offset = 8
        while offset + 12 <= bytes.count {
            let id = tag(bytes, offset)
            let declared = Int64(bitPattern: uint(bytes, offset + 4, 8, bigEndian: true))
            let body = offset + 12
            if id == "desc", body + 32 <= bytes.count {
                let rate = Double(bitPattern: uint(bytes, body, 8, bigEndian: true))
                let formatID = UInt32(uint(bytes, body + 8, 4, bigEndian: true))
                let flags = UInt32(uint(bytes, body + 12, 4, bigEndian: true))
                let channels = UInt32(uint(bytes, body + 24, 4, bigEndian: true))
                let bits = Int(uint(bytes, body + 28, 4, bigEndian: true))
                guard formatID == kAudioFormatLinearPCM, channels > 0, rate > 0, [8, 16, 24, 32, 64].contains(bits) else {
                    throw AVAudioFile.error(kAudioFileUnsupportedDataFormatError, "The CAF file is not linear PCM.")
                }
                format = _AudioFileFormat(container: .caf, sampleRate: rate, channels: channels, bits: bits,
                                          isFloat: flags & 1 != 0, isBigEndian: flags & 2 == 0)
            } else if id == "data", let format {
                // The edit count comes first; a size of -1 runs to the end of the file.
                let end = declared < 0 ? bytes.count : min(bytes.count, body + Int(declared))
                return (format, samples(bytes, from: body + 4, to: end, format: format))
            }
            guard declared >= 0 else { break }
            offset = body + Int(declared)
        }
        throw AVAudioFile.error(kAudioFileInvalidFileError, "The CAF file has no audio data.")
    }

    private static func samples(_ bytes: [UInt8], from start: Int, to end: Int, format: _AudioFileFormat) -> [[Float]] {
        let width = format.bits / 8
        let channels = Int(format.channels)
        let frames = max(0, end - start) / (width * channels)
        var result = Array(repeating: [Float](repeating: 0, count: frames), count: channels)
        for frame in 0..<frames {
            for channel in 0..<channels {
                let at = start + (frame * channels + channel) * width
                let raw = uint(bytes, at, width, bigEndian: format.isBigEndian)
                let value: Float
                switch (format.isFloat, format.bits) {
                case (true, 64): value = Float(Double(bitPattern: raw))
                case (true, _): value = Float(bitPattern: UInt32(truncatingIfNeeded: raw))
                case (false, 8):
                    // WAV's 8-bit samples are unsigned; CAF's are signed.
                    value = format.container == .wav ? (Float(raw) - 128) / 128 : Float(Int8(truncatingIfNeeded: raw)) / 128
                default:
                    let shift = 64 - format.bits
                    let signed = Int64(bitPattern: raw << UInt64(shift)) >> Int64(shift)
                    value = Float(Double(signed) / Double(Int64(1) << Int64(format.bits - 1)))
                }
                result[channel][frame] = value
            }
        }
        return result
    }

    // MARK: Encoding

    package static func encode(_ samples: [[Float]], format: _AudioFileFormat) -> Data {
        let channels = Int(format.channels)
        let frames = samples.first?.count ?? 0
        let width = format.bits / 8
        var audio = [UInt8]()
        audio.reserveCapacity(frames * channels * width)
        for frame in 0..<frames {
            for channel in 0..<channels {
                let sample = channel < samples.count && frame < samples[channel].count ? samples[channel][frame] : 0
                let raw: UInt64
                switch (format.isFloat, format.bits) {
                case (true, 64): raw = Double(sample).bitPattern
                case (true, _): raw = UInt64(sample.bitPattern)
                case (false, 8) where format.container == .wav:
                    raw = UInt64(UInt8(clamping: Int((max(-1, min(1, sample)) * 127).rounded()) + 128))
                default:
                    let limit = Double((Int64(1) << Int64(format.bits - 1)) - 1)
                    let value = Int64((Double(max(-1, min(1, sample))) * limit).rounded())
                    raw = UInt64(bitPattern: value) & (format.bits == 64 ? .max : (UInt64(1) << UInt64(format.bits)) - 1)
                }
                put(&audio, raw, width, bigEndian: format.isBigEndian)
            }
        }
        var file = [UInt8]()
        switch format.container {
        case .wav:
            let blockAlign = channels * width
            file += Array("RIFF".utf8); put(&file, UInt64(36 + audio.count), 4, bigEndian: false)
            file += Array("WAVEfmt ".utf8); put(&file, 16, 4, bigEndian: false)
            put(&file, format.isFloat ? 3 : 1, 2, bigEndian: false)
            put(&file, UInt64(channels), 2, bigEndian: false)
            put(&file, UInt64(format.sampleRate), 4, bigEndian: false)
            put(&file, UInt64(Int(format.sampleRate) * blockAlign), 4, bigEndian: false)
            put(&file, UInt64(blockAlign), 2, bigEndian: false)
            put(&file, UInt64(format.bits), 2, bigEndian: false)
            file += Array("data".utf8); put(&file, UInt64(audio.count), 4, bigEndian: false)
            file += audio
            if audio.count & 1 == 1 { file.append(0) }
        case .caf:
            file += Array("caff".utf8); put(&file, 1, 2, bigEndian: true); put(&file, 0, 2, bigEndian: true)
            file += Array("desc".utf8); put(&file, 32, 8, bigEndian: true)
            put(&file, format.sampleRate.bitPattern, 8, bigEndian: true)
            put(&file, UInt64(kAudioFormatLinearPCM), 4, bigEndian: true)
            put(&file, (format.isFloat ? 1 : 0) | (format.isBigEndian ? 0 : 2), 4, bigEndian: true)
            put(&file, UInt64(channels * width), 4, bigEndian: true)
            put(&file, 1, 4, bigEndian: true)
            put(&file, UInt64(channels), 4, bigEndian: true)
            put(&file, UInt64(format.bits), 4, bigEndian: true)
            file += Array("data".utf8); put(&file, UInt64(audio.count + 4), 8, bigEndian: true)
            put(&file, 0, 4, bigEndian: true)
            file += audio
        }
        return Data(file)
    }

    // MARK: Bytes

    private static func tag(_ bytes: [UInt8], _ at: Int) -> String {
        guard at + 4 <= bytes.count else { return "" }
        return String(decoding: bytes[at..<(at + 4)], as: UTF8.self)
    }

    private static func uint(_ bytes: [UInt8], _ at: Int, _ width: Int, bigEndian: Bool) -> UInt64 {
        var value: UInt64 = 0
        for i in 0..<width where at + i < bytes.count {
            let byte = UInt64(bytes[at + i])
            value |= bigEndian ? byte << UInt64(8 * (width - 1 - i)) : byte << UInt64(8 * i)
        }
        return value
    }

    private static func put(_ bytes: inout [UInt8], _ value: UInt64, _ width: Int, bigEndian: Bool) {
        for i in 0..<width {
            let shift = UInt64(8 * (bigEndian ? width - 1 - i : i))
            bytes.append(UInt8(truncatingIfNeeded: value >> shift))
        }
    }
}
