#if canImport(Speech)
import AVFoundation
import Foundation

struct TakeMeta: Codable {
    /// Wall time (ms since 1970) of the first audio frame in audio.caf.
    var audioStartMs: Double
    var locale: String
    var sampleRate: Double
}

func parseOptions(_ args: [String]) -> (positional: [String], options: [String: String]) {
    var positional: [String] = [], options: [String: String] = [:]
    var it = args.makeIterator()
    while let a = it.next() {
        if a.hasPrefix("--") { options[String(a.dropFirst(2))] = it.next() ?? "" } else { positional.append(a) }
    }
    return (positional, options)
}

/// `live <take-dir>`: records the mic to audio.caf and runs SpeechAnalyzer on it as you speak.
enum Live {
    static func run(_ args: [String]) async throws {
        let (pos, opts) = parseOptions(args)
        guard let dirPath = pos.first else { throw SpikeError.usage("live <take-dir> [--locale en-US] [--module sa-transcriber-fast]") }
        let dir = URL(fileURLWithPath: dirPath)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let locale = Locale(identifier: opts["locale"] ?? "en-US")
        let moduleNames = (opts["module"] ?? AnalyzerEngine.Module.transcriberFast.rawValue).split(separator: ",")
        let modules = try moduleNames.map { name -> AnalyzerEngine.Module in
            guard let m = AnalyzerEngine.Module(rawValue: String(name)) else {
                throw SpikeError.failed("unknown module \(name); use \(AnalyzerEngine.Module.allCases.map(\.rawValue).joined(separator: ", "))")
            }
            return m
        }

        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw SpikeError.failed("microphone access denied. Allow your terminal in System Settings › Privacy & Security › Microphone.")
        }

        var engines: [AnalyzerEngine] = []
        for m in modules {
            engines.append(try await AnalyzerEngine.make(m, locale: locale, logURL: dir.appendingPathComponent("\(m.rawValue).jsonl"), clock: nowMs))
        }

        let audio = AVAudioEngine()
        let inputFormat = audio.inputNode.outputFormat(forBus: 0)
        let file = try AVAudioFile(forWriting: dir.appendingPathComponent("audio.caf"), settings: inputFormat.settings)
        var startMs: Double?
        audio.inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { buffer, _ in
            if startMs == nil {
                // Wall time of this buffer's first frame.
                startMs = nowMs() - Double(buffer.frameLength) / inputFormat.sampleRate * 1000
            }
            try? file.write(from: buffer)
            for e in engines { e.append(buffer) }
        }
        try audio.start()
        print("● Recording to \(dir.path). Start Chrome now, read your script, then press Return here to stop.")

        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async { _ = readLine(); c.resume() }
        }

        audio.inputNode.removeTap(onBus: 0)
        audio.stop()
        for e in engines { try await e.finish() }
        let meta = TakeMeta(audioStartMs: startMs ?? nowMs(), locale: locale.identifier, sampleRate: inputFormat.sampleRate)
        try JSONEncoder().encode(meta).write(to: dir.appendingPathComponent("meta.json"))
        print("Saved. Download Chrome's log into \(dir.path)/, then run: cuesheet-spike score \(dir.path)")
    }
}

/// `replay <take-dir>`: re-runs a module over audio.caf in real time, on the take's original clock,
/// so a different module can be compared against the Chrome log from the same take.
enum ReplayFile {
    static func run(_ args: [String]) async throws {
        let (pos, opts) = parseOptions(args)
        guard let dirPath = pos.first else { throw SpikeError.usage("replay <take-dir> [--module sa-transcriber]") }
        let dir = URL(fileURLWithPath: dirPath)
        let meta = try JSONDecoder().decode(TakeMeta.self, from: Data(contentsOf: dir.appendingPathComponent("meta.json")))
        let name = opts["module"] ?? AnalyzerEngine.Module.transcriber.rawValue
        guard let module = AnalyzerEngine.Module(rawValue: name) else { throw SpikeError.failed("unknown module \(name)") }
        let outName = opts["name"] ?? module.rawValue

        let file = try AVAudioFile(forReading: dir.appendingPathComponent("audio.caf"))
        let format = file.processingFormat
        let replayStart = nowMs()
        let engine = try await AnalyzerEngine.make(module, locale: Locale(identifier: meta.locale),
                                                   logURL: dir.appendingPathComponent("\(outName).jsonl"),
                                                   clock: { meta.audioStartMs + (nowMs() - replayStart) })
        let chunk = AVAudioFrameCount(format.sampleRate / 10)  // 100 ms
        var framesSent: Double = 0
        print("Replaying \(Int(Double(file.length) / format.sampleRate)) s of audio in real time…")
        while file.framePosition < file.length {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { break }
            try file.read(into: buffer, frameCount: chunk)
            engine.append(buffer)
            framesSent += Double(buffer.frameLength)
            // Pace to real time against the clock, so drift doesn't accumulate.
            let due = replayStart + framesSent / format.sampleRate * 1000
            let wait = due - nowMs()
            if wait > 0 { try await Task.sleep(for: .milliseconds(Int(wait))) }
        }
        try await engine.finish()
        print("Wrote \(outName).jsonl")
    }
}
#endif
