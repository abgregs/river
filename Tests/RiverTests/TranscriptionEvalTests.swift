import Foundation
import Testing
@testable import River

/// The on-device replay (planning 0022, 0039 D), **not** a CI test. It runs only when
/// `RIVER_EVAL_CORPUS` names a local corpus directory, so the normal suite skips it: no model
/// download, no corpus access. It loads one real model and puts every clip through
/// `DictationStream`, the module the app runs, twice: streamed, fed at the pace it was spoken,
/// and in one piece. It writes a scorecard: word errors, the text's shape against the reference
/// as written, the cuts and the overlaps that did not align, release-to-text, and what the model
/// typed for a silence clip. Run it after any engine or model upgrade.
///
/// The corpus lives OUTSIDE the repo (voice recordings are personal data; the repo is public,
/// anti-pattern #4). A `manifest.json` pairs each clip with its reference and tags. The format
/// and how the clips are recorded are in `docs/conventions/test-harnesses.md`. One run per
/// model; the fixed corpus makes runs comparable. It loads a real model and takes as long as
/// the corpus does to speak, so run it on its own, never beside a build.
///
/// Usage (the corpus must live outside ~/Desktop, ~/Documents and ~/Downloads, which TCC blocks):
///
///   RIVER_EVAL_CORPUS="$HOME/river-eval-corpus" swift test --filter TranscriptionEval
///   open -e eval-openai_whisper-small.en.txt
///
///   Optional: RIVER_EVAL_MODEL=<catalogue name>     (default: `Constants.defaultModel`)
///             RIVER_EVAL_OUT=/tmp/scorecard.txt     (default: ./eval-<model>.txt)
///             RIVER_EVAL_TRIM_THRESHOLD, RIVER_EVAL_TRIM_LEAD, RIVER_EVAL_TRIM_TAIL
///                                                   (the silence trim's gate and margins, to tune it)
@Suite("TranscriptionEval")
struct TranscriptionEvalTests {
    @MainActor
    @Test(
        "replay the corpus through one model, streamed and in one piece",
        .enabled(if: ProcessInfo.processInfo.environment["RIVER_EVAL_CORPUS"] != nil)
    )
    func replayCorpus() async throws {
        let env = ProcessInfo.processInfo.environment
        let corpusPath = try #require(env["RIVER_EVAL_CORPUS"], "set RIVER_EVAL_CORPUS to a corpus directory")
        let model = env["RIVER_EVAL_MODEL"] ?? Constants.defaultModel
        let corpus = try EvalCorpus.load(directory: corpusPath)
        let trim = ReplayTrim(environment: env)

        let manager = TranscriptionManager(modelName: model)
        let loadStart = ContinuousClock.now
        try await manager.loadModel()
        let loadSeconds = seconds(since: loadStart)
        // The first decode after a load is slower; keep it out of the first clip's times.
        _ = try? await manager.transcribe(audioSamples: [Float](repeating: 0, count: 16_000))
        let decode: DictationStream.Decode = { try await manager.transcribe(audioSamples: $0) }

        var rows: [ReplayRow] = []
        for clip in corpus.clips {
            let samples = try corpus.samples(for: clip)
            rows.append(try await replayStreamed(clip, samples, trim: trim.trim, decode: decode))
            rows.append(try await replayInOnePiece(clip, samples, trim: trim.trim, decode: decode))
        }

        let card = Scorecard.render(
            model: model,
            corpusPath: corpusPath,
            loadSeconds: loadSeconds,
            modelBytes: EvalCorpus.modelSizeOnDisk(modelName: model),
            trim: trim.summary,
            rows: rows
        )
        let outPath = env["RIVER_EVAL_OUT"] ?? "eval-\(model).txt"
        // Print before writing so the card survives on the console even if the write fails; a
        // failed write still fails the run.
        let printedPath = outPath.hasPrefix("/") ? outPath : "\(FileManager.default.currentDirectoryPath)/\(outPath)"
        print("\n\(card)\n→ also written to \(printedPath)\n")
        try card.write(toFile: outPath, atomically: true, encoding: .utf8)

        // A silence clip that typed text is reported, not failed: what a model does with a key
        // click is the model's behavior (planning 0039 D). A long clip that lost its words is
        // River's or the engine's split going wrong, which this replay exists to catch.
        for row in rows where !row.clip.isSilence && row.audioSeconds >= 30 {
            let score = row.score
            let typedWords = score.referenceWordCount - score.deletions + score.insertions
            #expect(
                Double(typedWords) >= 0.8 * Double(score.referenceWordCount),
                "\(row.clip.file) (\(row.mode.rawValue)) typed \(typedWords) of \(score.referenceWordCount) words; see the scorecard"
            )
        }
    }

    // The clip fed in 100 ms pieces at the pace it was spoken, as the capture feeds a dictation,
    // so the decodes run between pieces as they do in the app and a stall in the live text shows.
    @MainActor
    private func replayStreamed(
        _ clip: EvalCorpus.Clip, _ samples: [Float], trim: @escaping DictationStream.Trim, decode: @escaping DictationStream.Decode
    ) async throws -> ReplayRow {
        let stream = DictationStream(decode: decode, streaming: true, trim: trim)
        let start = ContinuousClock.now
        var lastChange = 0.0
        var longestWait = 0.0
        stream.onTextChange = { _ in
            let now = seconds(since: start)
            longestWait = max(longestWait, now - lastChange)
            lastChange = now
        }
        let piece = 1_600
        var fed = 0
        while fed < samples.count {
            let next = min(samples.count, fed + piece)
            stream.append(Array(samples[fed..<next]))
            fed = next
            let wait = Double(fed) / 16_000 - seconds(since: start)
            if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1e9)) }
        }
        let released = ContinuousClock.now
        let outcome = await stream.finish()
        if let error = outcome.error { throw error }
        return ReplayRow(
            clip: clip, mode: .streamed, audioSeconds: Double(samples.count) / 16_000, output: outcome.text,
            emptyReason: outcome.emptyReason, cuts: stream.cutCount, unalignedOverlaps: stream.unalignedOverlapCount,
            releaseSeconds: seconds(since: released), longestWaitForText: longestWait
        )
    }

    // The app's one-piece path: a dictation with no pause long enough to cut, one that waited
    // for the model, or a kept recording. The engine splits a clip longer than its window.
    @MainActor
    private func replayInOnePiece(
        _ clip: EvalCorpus.Clip, _ samples: [Float], trim: @escaping DictationStream.Trim, decode: @escaping DictationStream.Decode
    ) async throws -> ReplayRow {
        let released = ContinuousClock.now
        let outcome = await DictationStream.transcribe(samples, trim: trim, decode: decode)
        if let error = outcome.error { throw error }
        return ReplayRow(
            clip: clip, mode: .onePiece, audioSeconds: Double(samples.count) / 16_000, output: outcome.text,
            emptyReason: outcome.emptyReason, cuts: 0, unalignedOverlaps: 0,
            releaseSeconds: seconds(since: released), longestWaitForText: nil
        )
    }
}

private func seconds(since start: ContinuousClock.Instant) -> Double {
    let elapsed = ContinuousClock.now - start
    return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
}

/// The silence trim the replay hands the stream: the app's, unless the environment tunes it.
private struct ReplayTrim {
    let trim: DictationStream.Trim
    /// The overrides in force, for the scorecard; nil when the trim is the app's.
    let summary: String?

    init(environment env: [String: String]) {
        let threshold = env["RIVER_EVAL_TRIM_THRESHOLD"].flatMap(Float.init)
        let lead = env["RIVER_EVAL_TRIM_LEAD"].flatMap(Double.init)
        let tail = env["RIVER_EVAL_TRIM_TAIL"].flatMap(Double.init)
        guard threshold != nil || lead != nil || tail != nil else {
            trim = { DictationStream.trimSilence($0) }
            summary = nil
            return
        }
        let gate = threshold ?? Constants.silenceTrimEnergyThreshold
        let leadSeconds = lead ?? Constants.silenceTrimLeadSeconds
        let tailSeconds = tail ?? Constants.silenceTrimTailSeconds
        trim = { DictationStream.trimSilence($0, energyThreshold: gate, leadSeconds: leadSeconds, tailSeconds: tailSeconds) }
        summary = "gate \(gate), lead \(leadSeconds) s, tail \(tailSeconds) s (not the app's)"
    }
}

// MARK: - Corpus loading

/// A parsed corpus manifest. Kept in the test target (harness-only, no model in
/// the loop) but written to fail with actionable messages when the env var points
/// at a missing or malformed corpus (planning 0022, AC5).
private struct EvalCorpus {
    struct Clip: Decodable {
        let file: String
        let reference: String
        let tags: [String]

        /// Silence fixtures (planning 0023) have nothing to score: the replay reports what a
        /// model typed for them, and why nothing was typed when nothing was (planning 0039 D).
        var isSilence: Bool { tags.contains("silence-heavy") }
    }

    let directory: URL
    let clips: [Clip]

    private struct Manifest: Decodable { let clips: [Clip] }

    static func load(directory path: String) throws -> EvalCorpus {
        let dir = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else {
            throw EvalCorpusError.missingDirectory(dir.path)
        }
        let manifestURL = dir.appendingPathComponent("manifest.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw EvalCorpusError.missingManifest(manifestURL.path)
        }
        let data = try Data(contentsOf: manifestURL)
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: data)
        } catch {
            throw EvalCorpusError.malformedManifest(manifestURL.path, error.localizedDescription)
        }
        guard !manifest.clips.isEmpty else {
            throw EvalCorpusError.emptyManifest(manifestURL.path)
        }
        // Fail before loading a model if any referenced clip is missing — a stale
        // manifest should surface immediately, not mid-run.
        for clip in manifest.clips {
            let wav = dir.appendingPathComponent(clip.file)
            guard FileManager.default.fileExists(atPath: wav.path) else {
                throw EvalCorpusError.missingClip(clip.file, dir.path)
            }
        }
        return EvalCorpus(directory: dir, clips: manifest.clips)
    }

    /// The clip's samples. A recording River saved loads to the sample (`RecordingFile`); any
    /// other file goes through WhisperKit's loader, which converts it.
    @MainActor
    func samples(for clip: Clip) throws -> [Float] {
        let url = directory.appendingPathComponent(clip.file)
        #if !RIVER_RELEASE
        if let samples = try? RecordingFile.load(from: url) { return samples }
        #endif
        return try WhisperKitLoader.loadAudioSamples(fromPath: url.path)
    }

    /// Best-effort on-disk footprint of the model: the size of the download-cache
    /// subfolder whose name matches the model. Reported in the scorecard so the
    /// accuracy/latency numbers can be weighed against download cost.
    @MainActor
    static func modelSizeOnDisk(modelName: String) -> Int64 {
        let base = ModelStore.defaultDownloadBase()
        guard let modelDir = findModelDirectory(named: modelName, under: base) else { return 0 }
        return directorySize(at: modelDir)
    }

    private static func findModelDirectory(named modelName: String, under base: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(
            at: base,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent == modelName {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            if values?.isDirectory == true { return url }
        }
        return nil
    }

    private static func directorySize(at url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: []
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true, let size = values?.fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}

private enum EvalCorpusError: Error, LocalizedError {
    case missingDirectory(String)
    case missingManifest(String)
    case malformedManifest(String, String)
    case emptyManifest(String)
    case missingClip(String, String)

    var errorDescription: String? {
        switch self {
        case .missingDirectory(let path):
            return "RIVER_EVAL_CORPUS directory does not exist: \(path)"
        case .missingManifest(let path):
            return "corpus is missing its manifest.json (expected at \(path)); see docs/conventions/test-harnesses.md"
        case .malformedManifest(let path, let reason):
            return "manifest.json could not be parsed (\(path)): \(reason). Expected {\"clips\": [{\"file\", \"reference\", \"tags\"}]}"
        case .emptyManifest(let path):
            return "manifest.json lists no clips (\(path)); add at least one entry"
        case .missingClip(let file, let dir):
            return "manifest references a clip that is not in the corpus: \(file) (looked in \(dir))"
        }
    }
}

// MARK: - Scorecard

private struct ReplayRow {
    enum Mode: String {
        case streamed
        case onePiece = "one piece"
    }

    let clip: EvalCorpus.Clip
    let mode: Mode
    let audioSeconds: Double
    let output: String
    let emptyReason: DictationStream.EmptyReason?
    let cuts: Int
    let unalignedOverlaps: Int
    /// From the last sample to the text: the tail's decode when streamed, the whole decode in one piece.
    let releaseSeconds: Double
    /// The longest the shown text went without changing while the clip was fed; streamed only.
    let longestWaitForText: Double?

    var score: WordErrorRate.Score { WordErrorRate.score(reference: clip.reference, hypothesis: output) }
    var shape: TextShape.Score { TextShape.score(reference: clip.reference, hypothesis: output) }
}

private enum Scorecard {
    static func render(
        model: String,
        corpusPath: String,
        loadSeconds: Double,
        modelBytes: Int64,
        trim: String?,
        rows: [ReplayRow]
    ) -> String {
        var lines: [String] = []
        lines.append("River replay — \(model)")
        lines.append("generated:  \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("corpus:     \(corpusPath)  (\(rows.count / 2) clips, each streamed and in one piece)")
        lines.append("model load: \(seconds(loadSeconds))")
        lines.append("model size: \(megabytes(modelBytes))")
        if let trim { lines.append("trim:       \(trim)") }
        lines.append("")
        lines.append(row("CLIP", "MODE", "AUDIO", "WER", "S/D/I", "NUM", "CAP", "PUNCT", "CUTS", "UNALIGNED", "RELEASE", "TEXT WAIT"))
        lines.append(String(repeating: "-", count: 118))
        for r in rows {
            let wait = r.longestWaitForText.map(seconds) ?? "—"
            if r.clip.isSilence {
                lines.append(row(
                    r.clip.file, r.mode.rawValue, seconds(r.audioSeconds), "—", "—", "—", "—", "—",
                    String(r.cuts), String(r.unalignedOverlaps), seconds(r.releaseSeconds), wait
                ) + (r.output.isEmpty ? "nothing typed" : "TYPED TEXT"))
            } else {
                let s = r.score
                let shape = r.shape
                lines.append(row(
                    r.clip.file, r.mode.rawValue, seconds(r.audioSeconds), String(format: "%.3f", s.rate),
                    "\(s.substitutions)/\(s.deletions)/\(s.insertions)", count(shape.numbers), count(shape.capitals),
                    count(shape.punctuation), String(r.cuts), String(r.unalignedOverlaps), seconds(r.releaseSeconds), wait
                ) + (shape.isExact ? "as written" : ""))
            }
        }
        lines.append("")
        lines.append("TOTALS")
        for mode in [ReplayRow.Mode.streamed, .onePiece] {
            let scored = rows.filter { $0.mode == mode && !$0.clip.isSilence }
            let errors = scored.reduce(0) { $0 + $1.score.errors }
            let words = scored.reduce(0) { $0 + $1.score.referenceWordCount }
            let exact = scored.filter { $0.shape.isExact }.count
            let rate = words > 0 ? Double(errors) / Double(words) : 0
            lines.append("  \(mode.rawValue): WER \(String(format: "%.4f", rate)) (\(errors) errors in \(words) words), \(exact) of \(scored.count) clips as written")
        }
        let streamed = rows.filter { $0.mode == .streamed }
        lines.append("  cuts: \(streamed.reduce(0) { $0 + $1.cuts }), overlaps that did not align: \(streamed.reduce(0) { $0 + $1.unalignedOverlaps })")
        let silence = rows.filter { $0.clip.isSilence }
        lines.append("  silence clips that typed text: \(silence.filter { !$0.output.isEmpty }.count) of \(silence.count) replays")
        lines.append("")
        lines.append("TEXT")
        for r in rows {
            if r.mode == .streamed {
                lines.append("")
                lines.append("\(r.clip.file)")
                lines.append("  reference: \(r.clip.reference.isEmpty ? "(nothing)" : r.clip.reference)")
            }
            let typed = r.output.isEmpty ? "(nothing: \(r.emptyReason.map { String(describing: $0) } ?? "no reason given"))" : r.output
            lines.append("  \(r.mode.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)): \(typed)")
        }
        return lines.joined(separator: "\n")
    }

    private static func row(_ cols: String...) -> String {
        let widths = [22, 11, 9, 7, 10, 6, 6, 7, 6, 11, 9, 11]
        return zip(cols, widths).map { col, width in
            col.count >= width ? col + " " : col.padding(toLength: width, withPad: " ", startingAt: 0)
        }.joined()
    }

    private static func count(_ count: TextShape.Count) -> String {
        count.expected == 0 ? "—" : "\(count.matched)/\(count.expected)"
    }

    private static func seconds(_ value: Double) -> String {
        String(format: "%.2fs", value)
    }

    private static func megabytes(_ bytes: Int64) -> String {
        bytes == 0 ? "unknown" : String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }
}
