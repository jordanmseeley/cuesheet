import Foundation

/// Runs a recorded transcript log through a fresh tracker and measures how well it followed.
/// Used by the spike scorer, the fixture tests, and later by CI.
public struct ReplayResult: Sendable {
    /// For each script key, the wall time (ms) the tracker first moved past it, or nil.
    public var reachedAt: [Double?]
    public var finalPosition: Int
    public var keyCount: Int
    public var jumps: Int
    /// Episodes where speech kept arriving but the position did not move for `stallMs`.
    public var stalls: [Stall]
    public var events: [(t: Double, event: TrackerEvent)]

    public struct Stall: Sendable, Equatable {
        public var position: Int
        public var start: Double
        public var end: Double
    }

    public var coverage: Double { keyCount == 0 ? 1 : Double(reachedAt.compactMap { $0 }.count) / Double(keyCount) }
}

public enum Replay {
    public static func run(script: Script, updates: [TranscriptUpdate],
                           config: Tracker.Config = .init(), stallMs: Double = 2500) -> ReplayResult {
        let tracker = Tracker(script: script, config: config)
        var reached = [Double?](repeating: nil, count: script.keys.count)
        var events: [(Double, TrackerEvent)] = []
        var jumps = 0
        var stalls: [ReplayResult.Stall] = []
        var lastMove = updates.first?.t ?? 0
        var stallOpen = false

        for u in updates {
            for e in tracker.ingest(u) {
                events.append((u.t, e))
                if case let .advanced(from, to, kind) = e {
                    for k in from..<to where reached[k] == nil { reached[k] = u.t }
                    if kind == .jump { jumps += 1 }
                    if stallOpen { stalls[stalls.count - 1].end = u.t; stallOpen = false }
                    lastMove = u.t
                }
            }
            let heardSomething = !u.committed.isEmpty || !u.volatile.isEmpty
            if heardSomething, !tracker.isFinished, u.t - lastMove > stallMs {
                if stallOpen {
                    stalls[stalls.count - 1].end = u.t
                } else {
                    stalls.append(.init(position: tracker.position, start: lastMove, end: u.t))
                    stallOpen = true
                }
            }
        }
        return ReplayResult(reachedAt: reached, finalPosition: tracker.position,
                            keyCount: script.keys.count, jumps: jumps, stalls: stalls, events: events)
    }

    /// Per-key latency of `a` relative to `b` (positive = `a` is slower), over keys both reached.
    public static func latencyDeltas(_ a: ReplayResult, vs b: ReplayResult) -> [Double] {
        zip(a.reachedAt, b.reachedAt).compactMap { x, y in
            guard let x, let y else { return nil }
            return x - y
        }
    }

    public static func percentile(_ values: [Double], _ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let idx = Int((Double(sorted.count - 1) * p).rounded())
        return sorted[idx]
    }
}

/// A recorded take: the script plus one engine's transcript updates. Fixtures are these,
/// checked into Tests/PrompterCoreTests/Fixtures with expectations.
public struct TakeLog: Codable, Sendable {
    public var engine: String
    public var updates: [TranscriptUpdate]

    public init(engine: String, updates: [TranscriptUpdate]) {
        self.engine = engine
        self.updates = updates
    }

    /// Reads JSON Lines: a header line `{"engine": …}` followed by one update per line.
    public static func readJSONL(_ data: Data) throws -> TakeLog {
        let decoder = JSONDecoder()
        var engine = "unknown"
        var updates: [TranscriptUpdate] = []
        for line in data.split(separator: UInt8(ascii: "\n")) where !line.isEmpty {
            let d = Data(line)
            if let u = try? decoder.decode(TranscriptUpdate.self, from: d) {
                updates.append(u)
            } else if let h = try? decoder.decode([String: String].self, from: d), let e = h["engine"] {
                engine = e
            }
        }
        return TakeLog(engine: engine, updates: updates.sorted { $0.t < $1.t })
    }
}
