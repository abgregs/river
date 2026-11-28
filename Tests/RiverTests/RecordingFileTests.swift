#if !RIVER_RELEASE
import Foundation
import Testing
@testable import River

@Suite("RecordingFile")
struct RecordingFileTests {
    @Test("a saved recording loads back as the samples the app decoded")
    func savedRecordingLoadsBackUnchanged() throws {
        // The replay corpus is only worth replaying if a clip is the audio River decoded, to
        // the sample: a lossy file would measure the file, not the app (planning 0039 D).
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("recording-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let samples = (0..<16_000).map { Float(sin(Double($0) * 0.05)) * 0.3 }

        let url = try RecordingFile.save(samples, in: folder, at: Date(timeIntervalSince1970: 0))

        #expect(url.lastPathComponent.hasPrefix("recording-"))
        #expect(url.pathExtension == "wav")
        #expect(try RecordingFile.load(from: url) == samples)
    }
}
#endif
