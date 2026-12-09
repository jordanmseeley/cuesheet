import Foundation

/// One update from a speech engine, in a shape every engine can produce.
///
/// - `committed`: text that became final since the previous update (append-only).
/// - `volatile`: the engine's current unfinalized guess; replaces the previous one.
public struct TranscriptUpdate: Codable, Sendable, Equatable {
    /// Wall-clock time in milliseconds since 1970. Engines on the same Mac share this clock,
    /// which is how the spike compares them.
    public var t: Double
    public var committed: String
    public var volatile: String

    public init(t: Double, committed: String = "", volatile: String = "") {
        self.t = t
        self.committed = committed
        self.volatile = volatile
    }
}

public enum TrackerEvent: Sendable, Equatable {
    public enum AdvanceKind: Sendable, Equatable { case step, jump, manual }
    /// Position moved forward. Positions count keys read: `to` is the next key expected.
    case advanced(from: Int, to: Int, kind: AdvanceKind)
    /// A big jump was seen once and is waiting for the next word to confirm it.
    case jumpPending(target: Int)
    /// A new heard word did not move the position; `count` is consecutive misses.
    case lost(count: Int)
}

/// Forward-only position tracker: transcript updates in, position and events out.
///
/// All state lives on the instance (no globals), so tests and fixture replays are
/// independent and order doesn't matter.
public final class Tracker {
    public struct Config: Sendable {
        /// How many keys past the current position a small step may skip.
        public var nearWindow = 5
        /// How many recent heard words an alignment looks back over.
        public var lookback = 6
        public var stopWeight = 0.3
        /// Big jumps: minimum matched words, of which content words, and margin over staying put.
        public var jumpMinRun = 4
        public var jumpMinContent = 3
        public var jumpMargin = 1.5
        /// After this many consecutive misses the tracker counts as lost and relaxes jump rules.
        public var lostAfter = 3
        public init() {}
    }

    public let script: Script
    public var config: Config
    public private(set) var position = 0
    public private(set) var lost = 0

    private var committed: [String] = []
    private var volatile: [String] = []
    /// Heard-stream index of the newest word already used (or judged) for an advance.
    private var lastJudged = -1
    private var pending: (target: Int, heardIndex: Int)?

    public init(script: Script, config: Config = Config()) {
        self.script = script
        self.config = config
    }

    public var isFinished: Bool { position >= script.keys.count }

    /// Manual move (click, arrow keys). Everything heard so far is treated as stale.
    @discardableResult
    public func move(to key: Int) -> TrackerEvent {
        let from = position
        position = max(0, min(key, script.keys.count))
        lastJudged = committed.count + volatile.count - 1
        pending = nil
        lost = 0
        return .advanced(from: from, to: position, kind: .manual)
    }

    public func ingest(_ update: TranscriptUpdate) -> [TrackerEvent] {
        committed += Keys.keys(forPhrase: update.committed)
        volatile = Keys.keys(forPhrase: update.volatile)
        trimHistory()
        let heard = committed + volatile
        // A final result can come back shorter than the volatile guess it replaces.
        lastJudged = min(lastJudged, heard.count - 1)

        var events: [TrackerEvent] = []
        // Judge each heard word that is new since last time, oldest first, so a burst of
        // words (a late final, or a fast reader) still moves the position word by word.
        while lastJudged < heard.count - 1, !isFinished {
            let h = lastJudged + 1
            let isPartial = h == heard.count - 1 && h >= committed.count
            // Too short to judge while still being spoken; wait for more audio.
            if isPartial, heard[h].count < 3 { break }
            events += judge(heard: heard, at: h, partial: isPartial)
            lastJudged = h
        }
        return events
    }

    // MARK: - Matching

    private func judge(heard: [String], at h: Int, partial: Bool) -> [TrackerEvent] {
        let relaxed = lost >= config.lostAfter
        let near = bestNear(heard: heard, h: h, partial: partial)

        // Confirm a pending jump: the next heard word lands just after the pending target.
        if let p = pending, h > p.heardIndex {
            for e in p.target...min(p.target + 3, script.keys.count - 1)
            where Similarity.matches(heard: heard[h], script: script.keys[e], partial: partial) {
                return advance(to: e + 1, kind: .jump)
            }
            pending = nil
        }

        if let near {
            return advance(to: near.end + 1, kind: .step)
        }

        if let jump = bestJump(heard: heard, h: h, partial: partial, relaxed: relaxed) {
            pending = (jump, h)
            return [.jumpPending(target: jump + 1)]
        }

        lost += 1
        return [.lost(count: lost)]
    }

    private struct Alignment { var end: Int; var score: Double; var matched: Int; var content: Int }

    private func bestNear(heard: [String], h: Int, partial: Bool) -> Alignment? {
        let window = lost >= config.lostAfter ? config.nearWindow + 3 : config.nearWindow
        let last = min(position + window, script.keys.count - 1)
        guard position <= last else { return nil }
        for e in position...last {
            guard let a = align(heard: heard, h: h, end: e, partial: partial) else { continue }
            let skipped = e - position
            let required = skipped == 0 ? config.stopWeight : 1.0 + 0.25 * Double(skipped)
            // Nearest acceptable candidate wins: the speaker is most likely right where we are.
            if a.score >= required { return a }
        }
        return nil
    }

    private func bestJump(heard: [String], h: Int, partial: Bool, relaxed: Bool) -> Int? {
        let start = position + config.nearWindow + 1
        guard start < script.keys.count else { return nil }
        let minRun = relaxed ? config.jumpMinRun - 1 : config.jumpMinRun
        let minContent = relaxed ? config.jumpMinContent - 1 : config.jumpMinContent
        let stay = align(heard: heard, h: h, end: max(position - 1, 0), partial: partial)?.score ?? 0
        var best: Alignment?
        for e in start..<script.keys.count {
            guard let a = align(heard: heard, h: h, end: e, partial: partial),
                  a.matched >= minRun, a.content >= minContent,
                  a.score > stay + config.jumpMargin else { continue }
            if best == nil || a.score > best!.score { best = a }
        }
        return best?.end
    }

    /// Aligns heard words ending at `h` backward against script keys ending at `end`.
    /// The last heard word must match `end`; after that one miss is allowed (a filler word,
    /// a skipped script word or a misrecognition).
    private func align(heard: [String], h: Int, end: Int, partial: Bool) -> Alignment? {
        let keys = script.keys
        guard Similarity.matches(heard: heard[h], script: keys[end], partial: partial) else { return nil }
        var a = Alignment(end: end, score: weight(keys[end]), matched: 1, content: isContent(keys[end]) ? 1 : 0)
        var i = end - 1, j = h - 1, misses = 0
        let floor = max(0, h - config.lookback + 1)
        while i >= 0, j >= floor {
            if Similarity.matches(heard: heard[j], script: keys[i]) {
                a.score += weight(keys[i]); a.matched += 1
                if isContent(keys[i]) { a.content += 1 }
                i -= 1; j -= 1
                continue
            }
            guard misses == 0 else { break }
            misses += 1
            if j - 1 >= floor, Similarity.matches(heard: heard[j - 1], script: keys[i]) {
                j -= 1                  // extra heard word ("um", a repeat)
            } else if i - 1 >= 0, Similarity.matches(heard: heard[j], script: keys[i - 1]) {
                i -= 1                  // speaker skipped a script word
            } else {
                i -= 1; j -= 1          // misrecognized word
            }
        }
        return a
    }

    private func advance(to newPosition: Int, kind: TrackerEvent.AdvanceKind) -> [TrackerEvent] {
        let from = position
        position = min(newPosition, script.keys.count)
        pending = nil
        lost = 0
        return [.advanced(from: from, to: position, kind: kind)]
    }

    private func isContent(_ key: String) -> Bool { !Keys.stopWords.contains(key) }
    private func weight(_ key: String) -> Double { isContent(key) ? 1.0 : config.stopWeight }

    private func trimHistory() {
        let keep = 64
        guard committed.count > keep * 2 else { return }
        let drop = committed.count - keep
        committed.removeFirst(drop)
        lastJudged -= drop
        if let p = pending { pending = (p.target, p.heardIndex - drop) }
    }
}
