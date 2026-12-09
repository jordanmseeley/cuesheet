import Testing
@testable import PrompterCore

@Suite struct KeysTests {
    @Test func lowercasesAndStripsPunctuation() {
        #expect(Keys.keys(for: "Hello,") == ["hello"])
        #expect(Keys.keys(for: "\"Quoted.\"") == ["quoted"])
        #expect(Keys.keys(for: "don't") == ["dont"])
        #expect(Keys.keys(for: "don’t") == ["dont"])
    }

    @Test func expandsSymbolsAndHyphens() {
        #expect(Keys.keys(for: "R&D") == ["r", "and", "d"])
        #expect(Keys.keys(for: "well-known") == ["well", "known"])
        #expect(Keys.keys(for: "40%") == ["forty", "percent"])
        #expect(Keys.keys(for: "C++") == ["c", "plus", "plus"])
    }

    @Test func keepsNonLatinLetters() {
        // The original stripped everything outside a-z and Latin Extended.
        #expect(Keys.keys(for: "Привет!") == ["привет"])
        #expect(Keys.keys(for: "café") == ["café"])
        #expect(Keys.keys(for: "日本") == ["日本"])
    }

    @Test func punctuationOnlyTokensHaveNoKeys() {
        #expect(Keys.keys(for: "—").isEmpty)
        #expect(Keys.keys(for: "...").isEmpty)
    }

    @Test func spellsNumbers() {
        #expect(Keys.keys(for: "7") == ["seven"])
        #expect(Keys.keys(for: "100") == ["one", "hundred"])
        #expect(Keys.keys(for: "1,250") == ["one", "thousand", "two", "hundred", "fifty"])
        #expect(Keys.keys(for: "3.5") == ["three", "point", "five"])
        #expect(Keys.keys(for: "$5M") == ["five", "million", "dollars"])
        #expect(Keys.keys(for: "21st") == ["twenty", "first"])
        #expect(Keys.keys(for: "3rd") == ["third"])
    }

    @Test func spellsYearsAsSpoken() {
        #expect(Keys.keys(for: "2026") == ["twenty", "twenty", "six"])
        #expect(Keys.keys(for: "1999.") == ["nineteen", "ninety", "nine"])
        #expect(Keys.keys(for: "2005") == ["two", "thousand", "five"])
        #expect(Keys.keys(for: "1905") == ["nineteen", "oh", "five"])
        #expect(Keys.keys(for: "1900") == ["nineteen", "hundred"])
    }
}

@Suite struct SimilarityTests {
    @Test func exactAndFuzzy() {
        #expect(Similarity.matches(heard: "teleprompter", script: "teleprompter"))
        #expect(Similarity.matches(heard: "teleprompters", script: "teleprompter"))
        #expect(Similarity.matches(heard: "recieve", script: "receive"))
        #expect(!Similarity.matches(heard: "cat", script: "cut"))   // short words must be exact
        #expect(Similarity.matches(heard: "house", script: "mouse"))   // 5+ letters: one edit allowed
    }

    @Test func prefixOnlyWhenPartial() {
        #expect(Similarity.matches(heard: "presen", script: "presentation", partial: true))
        #expect(!Similarity.matches(heard: "presen", script: "presentation", partial: false))
        #expect(!Similarity.matches(heard: "pr", script: "presentation", partial: true))
    }
}

@Suite struct ScriptTests {
    @Test func parsesCuesAndKeepsBlankLines() {
        let s = Script("Hello there.\n\n[NEXT SLIDE] Welcome [smile] back")
        #expect(s.lineCount == 3)
        #expect(s.keys == ["hello", "there", "welcome", "back"])
        #expect(s.words.map(\.cue) == [nil, nil, .nextSlide, .nextSlide, nil, .note, nil])
        #expect(s.words[2].line == 2)
        #expect(s.warnings.isEmpty)
    }

    @Test func unclosedBracketWarnsAndStaysSpoken() {
        let s = Script("Start here [oops this never closes\nand keeps going")
        #expect(s.warnings == [.unclosedBracket(line: 0)])
        #expect(s.keys == ["start", "here", "oops", "this", "never", "closes", "and", "keeps", "going"])
        #expect(s.words.allSatisfy { $0.cue == nil })
    }

    @Test func keyToWordMapping() {
        let s = Script("In 2026 we ship")
        #expect(s.keys == ["in", "twenty", "twenty", "six", "we", "ship"])
        #expect(s.wordIndex(forKey: 2) == 1)
        #expect(s.wordIndex(forKey: 4) == 2)
        #expect(s.wordIndex(forKey: 6) == 4)
    }
}
