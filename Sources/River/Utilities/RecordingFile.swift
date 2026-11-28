#if !RIVER_RELEASE
import AVFoundation

/// Writes a recording to disk for the replay corpus (planning 0039 D): the 16 kHz samples the
/// stream got, pre-roll and key clicks included, as a mono Float32 WAV, so a replay decodes the
/// audio the app decoded. Compiled out of release builds, which never save audio (planning 0033).
enum RecordingFile {
    enum FileError: Error {
        case noBuffer
        /// Not 16 kHz mono, so not a file `save` wrote.
        case notARecording
    }

    /// Writes `samples` to a new file in `folder`, made if missing, named for `date`.
    @discardableResult
    static func save(_ samples: [Float], in folder: URL, at date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = folder.appendingPathComponent("recording-\(formatter.string(from: date)).wav")
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { throw FileError.noBuffer }
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buffer)
        return url
    }

    /// The samples of a file `save` wrote, unchanged. The replay reads its clips with this:
    /// WhisperKit's loader came back 640 samples short on a one-second file.
    static func load(from url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard format.sampleRate == 16_000, format.channelCount == 1 else { throw FileError.notARecording }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000) else { throw FileError.noBuffer }
        var samples: [Float] = []
        samples.reserveCapacity(Int(file.length))
        // One read can return fewer frames than asked for, so read until the end.
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channel = buffer.floatChannelData?[0] else { break }
            samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
        return samples
    }
}
#endif
