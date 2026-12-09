import Foundation
import PrompterCore

/// `cuesheet-spike score <take-dir>...` — replays each engine's log for each take and
/// checks the spike gate against the baseline engine (Chrome cloud by default).
enum Score {
    struct Gate {
        static let maxMedianLatencyMs = 150.0
    }

    static func run(_ args: [String]) throws {
        var baseline = "chrome-cloud"
        var dirs: [String] = []
        var it = args.makeIterator()
        while let a = it.next() {
            if a == "--baseline", let b = it.next() { baseline = b } else { dirs.append(a) }
        }
        guard !dirs.isEmpty else { throw SpikeError.usage("score <take-dir>... [--baseline chrome-cloud]") }

        var deltasByEngine: [String: [Double]] = [:]
        var stallsByEngine: [String: Int] = [:]
        var coverageByEngine: [String: [Double]] = [:]

        for dir in dirs {
            let url = URL(fileURLWithPath: dir)
            let script = Script(try String(contentsOf: url.appendingPathComponent("script.md"), encoding: .utf8))
            let logs = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path }
            var results: [String: ReplayResult] = [:]
            for log in logs {
                let take = try TakeLog.readJSONL(Data(contentsOf: log))
                let engine = log.deletingPathExtension().lastPathComponent
                results[engine] = Replay.run(script: script, updates: take.updates)
            }

            print("\n## \(url.lastPathComponent)  (\(script.keys.count) words)")
            print(pad("engine", 26) + pad("coverage", 10) + pad("stalls", 8) + pad("jumps", 7) + "latency vs \(baseline) (median / p90)")
            for (engine, r) in results.sorted(by: { $0.key < $1.key }) {
                var latency = "—"
                if engine != baseline, let base = results[baseline] {
                    let d = Replay.latencyDeltas(r, vs: base)
                    deltasByEngine[engine, default: []] += d
                    if let m = Replay.percentile(d, 0.5), let p = Replay.percentile(d, 0.9) {
                        latency = "\(ms(m)) / \(ms(p))  over \(d.count) words"
                    }
                }
                stallsByEngine[engine, default: 0] += r.stalls.count
                coverageByEngine[engine, default: []].append(r.coverage)
                print(pad(engine, 26) + pad(String(format: "%.0f%%", r.coverage * 100), 10)
                      + pad("\(r.stalls.count)", 8) + pad("\(r.jumps)", 7) + latency)
                for s in r.stalls {
                    let w = script.wordIndex(forKey: s.position)
                    let word = w < script.words.count ? script.words[w].text : "<end>"
                    print("    stall at \"\(word)\" for \(ms(s.end - s.start))")
                }
            }
        }

        guard dirs.count > 1 || !deltasByEngine.isEmpty else { return }
        print("\n## Gate (all takes): within \(Int(Gate.maxMedianLatencyMs)) ms median of \(baseline), stalls ≤ \(baseline)")
        let baseStalls = stallsByEngine[baseline] ?? 0
        for (engine, deltas) in deltasByEngine.sorted(by: { $0.key < $1.key }) {
            let median = Replay.percentile(deltas, 0.5) ?? .infinity
            let stalls = stallsByEngine[engine] ?? 0
            let pass = median <= Gate.maxMedianLatencyMs && stalls <= baseStalls
            print("\(pass ? "PASS" : "FAIL")  \(engine): median \(ms(median)), stalls \(stalls) vs \(baseStalls)")
        }
    }

    static func ms(_ v: Double) -> String { v.isFinite ? String(format: "%+.0f ms", v).replacingOccurrences(of: "+-", with: "-") : "n/a" }
    static func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s + " " : s + String(repeating: " ", count: n - s.count) }
}

enum SpikeError: Error, CustomStringConvertible {
    case usage(String)
    case failed(String)
    var description: String {
        switch self {
        case .usage(let u): return "usage: cuesheet-spike \(u)"
        case .failed(let m): return m
        }
    }
}
