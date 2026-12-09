import Foundation

let usage = """
cuesheet-spike — measure on-device speech against Chrome's cloud Web Speech.

  live <take-dir> [--locale en-US]        Record the mic and run SpeechAnalyzer live.
                                          Writes audio.caf, speechanalyzer.jsonl, meta.json.
                                          Press Return to stop.
  replay <take-dir> [--name NAME]         Re-run SpeechAnalyzer on <take-dir>/audio.caf in real time,
                                          on the original take's clock. Writes NAME.jsonl.
  score <take-dir>... [--baseline ENGINE] Replay every *.jsonl through the tracker and check the gate.

See spike/README.md for the recording protocol.
"""

let args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first else {
    print(usage)
    exit(1)
}

do {
    switch command {
    case "score":
        try Score.run(Array(args.dropFirst()))
    case "live", "replay":
        #if canImport(Speech)
        if command == "live" { try await Live.run(Array(args.dropFirst())) }
        else { try await ReplayFile.run(Array(args.dropFirst())) }
        #else
        throw SpikeError.failed("\(command) needs macOS 26 with the Speech framework")
        #endif
    default:
        print(usage)
        exit(1)
    }
} catch {
    FileHandle.standardError.write("error: \(error)\n".data(using: .utf8)!)
    exit(1)
}
