import Foundation

/// A parsed script: display words (with line structure and cues) plus the flat list of keys
/// the speaker is expected to say.
public struct Script: Sendable, Equatable {
    public enum CueKind: Sendable, Equatable {
        case note       // [smile], [pause] — shown, never listened for
        case nextSlide  // [NEXT SLIDE] — an action cue (slide control arrives in v1.1)
    }

    public struct Word: Sendable, Equatable {
        public var text: String
        /// Index of the display line. Blank lines keep their own index, so spacing survives.
        public var line: Int
        public var cue: CueKind?
        /// Range into `keys` that this word owns (empty for cues and pure punctuation).
        public var keyRange: Range<Int>
    }

    public enum Warning: Sendable, Equatable {
        /// A `[` with no closing `]`; the text after it is treated as spoken, not as a cue.
        case unclosedBracket(line: Int)
    }

    public var words: [Word] = []
    public var keys: [String] = []
    /// For each key, the index of the word that owns it.
    public var keyToWord: [Int] = []
    public var lineCount = 0
    public var warnings: [Warning] = []

    public init(_ text: String) {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        lineCount = lines.count
        var inCue = false
        var cueText = ""
        var cueStartWord = 0
        var openedOnLine = 0

        for (lineIndex, line) in lines.enumerated() {
            for raw in line.split(whereSeparator: \.isWhitespace).map(String.init) {
                var token = raw
                if !inCue, token.hasPrefix("[") {
                    inCue = true
                    cueText = ""
                    cueStartWord = words.count
                    openedOnLine = lineIndex
                }
                if inCue {
                    cueText += (cueText.isEmpty ? "" : " ") + token
                    words.append(Word(text: token, line: lineIndex, cue: .note, keyRange: keys.count..<keys.count))
                    if token.contains("]") {
                        inCue = false
                        let kind = Self.cueKind(cueText)
                        for i in cueStartWord..<words.count { words[i].cue = kind }
                    }
                    continue
                }
                token = raw
                let start = keys.count
                let k = Keys.keys(for: token)
                keys += k
                keyToWord += Array(repeating: words.count, count: k.count)
                words.append(Word(text: token, line: lineIndex, cue: nil, keyRange: start..<keys.count))
            }
        }

        // Unclosed bracket: warn, and re-parse the swallowed words as spoken text so the
        // tracker can still follow the rest of the script.
        if inCue {
            warnings.append(.unclosedBracket(line: openedOnLine))
            let swallowed = words[cueStartWord...]
            words.removeSubrange(cueStartWord...)
            for w in swallowed {
                let start = keys.count
                let k = Keys.keys(for: w.text)
                keys += k
                keyToWord += Array(repeating: words.count, count: k.count)
                words.append(Word(text: w.text, line: w.line, cue: nil, keyRange: start..<keys.count))
            }
        }
    }

    static func cueKind(_ text: String) -> CueKind {
        let inner = text.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).uppercased()
        return inner == "NEXT SLIDE" || inner == "NEXT" ? .nextSlide : .note
    }

    /// Display-word index for a key position (`keys.count` maps to `words.count`).
    public func wordIndex(forKey k: Int) -> Int {
        k >= keyToWord.count ? words.count : keyToWord[k]
    }
}
