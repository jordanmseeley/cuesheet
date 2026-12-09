import Testing
@testable import PrompterCore

/// Simulates an engine: words arrive one at a time as volatile text and are committed at
/// the end of each sentence. 250 ms per word.
func speak(_ text: String, start: Double = 0, msPerWord: Double = 250) -> [TranscriptUpdate] {
    var updates: [TranscriptUpdate] = []
    var t = start
    for sentence in text.split(separator: "|") {
        var spoken: [Substring] = []
        for word in sentence.split(separator: " ") {
            spoken.append(word)
            t += msPerWord
            updates.append(.init(t: t, volatile: spoken.joined(separator: " ")))
        }
        t += 50
        updates.append(.init(t: t, committed: spoken.joined(separator: " "), volatile: ""))
    }
    return updates
}

let sample = """
Welcome to the quarterly update. Revenue grew faster than we planned this quarter.
Our biggest customer renewed early and expanded into three new regions.
[NEXT SLIDE]
Next, hiring. We added twelve engineers and opened an office in Portland.
Finally, the roadmap. Voice tracking ships first, then slide control in the spring.
"""

@Suite struct TrackerTests {
    @Test func followsVerbatimReading() {
        let script = Script(sample)
        let spoken = script.keys.joined(separator: " ")
        let r = Replay.run(script: script, updates: speak(spoken))
        #expect(r.finalPosition == script.keys.count)
        #expect(r.coverage == 1)
        #expect(r.jumps == 0)
        #expect(r.stalls.isEmpty)
    }

    @Test func toleratesFillersAndStumbles() {
        let script = Script(sample)
        let spoken = "welcome to the um quarterly update | revenue grew grew faster than we planned this quarter | our biggest customer renewed early and expanded into three new regions"
        let r = Replay.run(script: script, updates: speak(spoken))
        #expect(script.wordIndex(forKey: r.finalPosition) >= script.words.firstIndex { $0.cue == .nextSlide }!)
    }

    @Test func toleratesASkippedWord() {
        let script = Script("Our biggest customer renewed early and expanded into three new regions")
        let r = Replay.run(script: script, updates: speak("our biggest customer renewed and expanded into three new regions"))
        #expect(r.finalPosition == script.keys.count)
    }

    @Test func recoversWhenSpeakerSkipsASentence() {
        let script = Script(sample)
        // Reads the first sentence, then jumps to the hiring section.
        let spoken = "welcome to the quarterly update | next hiring we added twelve engineers and opened an office in portland"
        let r = Replay.run(script: script, updates: speak(spoken))
        #expect(r.jumps == 1)
        #expect(r.finalPosition == script.keys.firstIndex(of: "portland")! + 1)
    }

    @Test func doesNotJumpOnACommonPhrase() {
        // "and the" appears later, but two stop words are not evidence of a jump.
        let script = Script("Start with the plan and the team. Later we revisit the plan and the budget.")
        let r = Replay.run(script: script, updates: speak("start with and the"))
        #expect(r.jumps == 0)
        #expect(r.finalPosition <= script.keys.firstIndex(of: "team")!)
    }

    @Test func repeatingAPhraseDoesNotMoveBackward() {
        let script = Script(sample)
        let spoken = "welcome to the quarterly update revenue grew faster | revenue grew faster than we planned"
        let r = Replay.run(script: script, updates: speak(spoken))
        #expect(r.finalPosition == script.keys.firstIndex(of: "planned")! + 1)
    }

    @Test func spokenYearMatchesDigits() {
        let script = Script("We launch in 2026 with 3.5 times the reach")
        let r = Replay.run(script: script, updates: speak("we launch in twenty twenty six with three point five times the reach"))
        #expect(r.finalPosition == script.keys.count)
    }

    @Test func recognizerDigitsMatchScriptDigits() {
        let script = Script("We launch in 2026 with 3.5 times the reach")
        let r = Replay.run(script: script, updates: speak("we launch in 2026 with 3.5 times the reach"))
        #expect(r.finalPosition == script.keys.count)
    }

    @Test func manualMoveIgnoresStaleAudio() {
        let script = Script("one two three four five six seven eight nine ten")
        let tracker = Tracker(script: script)
        _ = tracker.ingest(.init(t: 0, volatile: "one two three"))
        #expect(tracker.position == 3)
        tracker.move(to: 0)
        // The same volatile text arrives again; it must not re-advance.
        _ = tracker.ingest(.init(t: 100, volatile: "one two three"))
        #expect(tracker.position == 0)
    }

    @Test func stallIsReported() {
        let script = Script("alpha bravo charlie delta echo")
        var updates = speak("alpha bravo")
        for i in 1...20 { updates.append(.init(t: 500 + Double(i) * 250, volatile: "zzz qqq \(i)")) }
        let r = Replay.run(script: script, updates: updates)
        #expect(r.stalls.count == 1)
    }
}
