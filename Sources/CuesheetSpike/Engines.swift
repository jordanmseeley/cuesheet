#if canImport(Speech)
import AVFoundation
import CoreMedia
import Foundation
import PrompterCore
import Speech

/// One SpeechAnalyzer pipeline: audio buffers in, `TranscriptUpdate` JSON lines out.
final class AnalyzerEngine {
    enum Module: String, CaseIterable {
        case transcriber = "sa-transcriber"            // SpeechTranscriber, volatile results
        case transcriberFast = "sa-transcriber-fast"   // + .fastResults (responsiveness over accuracy)
        case dictation = "sa-dictation"                // DictationTranscriber, progressive preset
    }

    let module: Module
    let format: AVAudioFormat
    private let analyzer: SpeechAnalyzer
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let inputStream: AsyncStream<AnalyzerInput>
    private var resultsTask: Task<Void, Error>?
    private let log: LogWriter
    private var converter: AVAudioConverter?
    /// Maps engine output to wall time. Live: actual wall clock. Replay: the original take's clock.
    private let clock: () -> Double

    private var volatileStart = CMTime.zero

    static func make(_ module: Module, locale: Locale, logURL: URL, clock: @escaping () -> Double) async throws -> AnalyzerEngine {
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw SpikeError.failed("locale \(locale.identifier) is not supported by SpeechTranscriber")
        }
        let speechModule: any SpeechModule
        switch module {
        case .transcriber:
            speechModule = SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                             reportingOptions: [.volatileResults], attributeOptions: [.audioTimeRange])
        case .transcriberFast:
            speechModule = SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                             reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
        case .dictation:
            speechModule = DictationTranscriber(locale: supported, preset: .progressiveLongDictation)
        }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [speechModule]) {
            FileHandle.standardError.write("Making sure the on-device speech model for \(supported.identifier) is installed…\n".data(using: .utf8)!)
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [speechModule]) else {
            throw SpikeError.failed("no audio format available for \(module.rawValue)")
        }
        return try await AnalyzerEngine(module: module, speechModule: speechModule, format: format, logURL: logURL, clock: clock)
    }

    private init(module: Module, speechModule: any SpeechModule, format: AVAudioFormat, logURL: URL, clock: @escaping () -> Double) async throws {
        self.module = module
        self.format = format
        self.clock = clock
        self.log = try LogWriter(url: logURL, engine: module.rawValue)
        (inputStream, input) = AsyncStream<AnalyzerInput>.makeStream()
        analyzer = SpeechAnalyzer(modules: [speechModule])
        try await analyzer.prepareToAnalyze(in: format)

        let log = self.log
        resultsTask = Task { [weak self] in
            if let t = speechModule as? SpeechTranscriber {
                for try await r in t.results { self?.handle(text: r.text, range: r.range, isFinal: r.isFinal) }
            } else if let d = speechModule as? DictationTranscriber {
                for try await r in d.results { self?.handle(text: r.text, range: r.range, isFinal: r.isFinal) }
            }
            log.close()
        }
        try await analyzer.start(inputSequence: inputStream)
    }

    private func handle(text: AttributedString, range: CMTimeRange, isFinal: Bool) {
        let s = String(text.characters).trimmingCharacters(in: .whitespaces)
        let t = clock()
        if isFinal {
            // The final replaces the volatile text it overlaps. Keep the volatile text only if
            // it lies wholly after the finalized range (a later phrase already in flight).
            let volatileIsLater = CMTimeCompare(volatileStart, range.end) >= 0
            if !volatileIsLater { lastVolatile = "" }
            log.write(TranscriptUpdate(t: t, committed: s, volatile: lastVolatile))
        } else {
            volatileStart = range.start
            lastVolatile = s
            log.write(TranscriptUpdate(t: t, committed: "", volatile: s))
        }
    }
    private var lastVolatile = ""

    /// Feeds a buffer in any format; converts to the analyzer's format.
    func append(_ buffer: AVAudioPCMBuffer) {
        if buffer.format == format {
            input.yield(AnalyzerInput(buffer: buffer))
            return
        }
        if converter == nil || converter!.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        guard let converter else { return }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if supplied { status.pointee = .noDataNow; return nil }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        if error == nil, out.frameLength > 0 { input.yield(AnalyzerInput(buffer: out)) }
    }

    func finish() async throws {
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        _ = try await resultsTask?.value
    }
}

/// Writes a JSONL log: a header line then one TranscriptUpdate per line. Thread-safe.
final class LogWriter: @unchecked Sendable {
    private let handle: FileHandle
    private let lock = NSLock()
    private let encoder = JSONEncoder()

    init(url: URL, engine: String) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)
        handle.write(try JSONEncoder().encode(["engine": engine]) + Data("\n".utf8))
    }

    func write(_ u: TranscriptUpdate) {
        lock.lock(); defer { lock.unlock() }
        if let d = try? encoder.encode(u) { handle.write(d + Data("\n".utf8)) }
    }

    func close() {
        lock.lock(); defer { lock.unlock() }
        try? handle.close()
    }
}

func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }
#endif
