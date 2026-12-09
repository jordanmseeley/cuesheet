import Foundation

/// Turns display text (from the script or from a transcript) into match keys.
///
/// Both sides go through the same function, so "2026" in the script and "2026" from the
/// recognizer produce identical keys. Unicode-aware: any letter or digit in any script
/// survives, which avoids the original's "Japanese produces zero keys" bug by design.
public enum Keys {
    /// Keys for one whitespace-delimited token. May return zero, one or many keys.
    public static func keys(for token: String) -> [String] {
        var s = token.lowercased()
        // Typographic apostrophes → ASCII, then drop them ("don't" → "dont" on both sides).
        s = s.replacingOccurrences(of: "\u{2019}", with: "'")
        s = s.replacingOccurrences(of: "'", with: "")

        // Symbols that are spoken as words.
        s = s.replacingOccurrences(of: "&", with: " and ")
        s = s.replacingOccurrences(of: "+", with: " plus ")
        s = s.replacingOccurrences(of: "@", with: " at ")

        // Split on hyphens, slashes, en/em dashes.
        let parts = s.split(whereSeparator: { "-/\u{2013}\u{2014}".contains($0) || $0.isWhitespace })
        return parts.flatMap { keysForPart(String($0)) }
    }

    /// Keys for a whole phrase (splits on whitespace).
    public static func keys(forPhrase phrase: String) -> [String] {
        phrase.split(whereSeparator: \.isWhitespace).flatMap { keys(for: String($0)) }
    }

    private static func keysForPart(_ part: String) -> [String] {
        // Currency and percent wrap a number: "$5m" → five million dollars, "40%" → forty percent.
        var p = part
        var suffixWords: [String] = []
        let currencies: [Character: String] = ["$": "dollars", "£": "pounds", "€": "euros"]
        if let first = p.first, let word = currencies[first] {
            p.removeFirst()
            suffixWords.append(word)
        }
        p = String(p.drop(while: { !isKeyChar($0) }))
        while let last = p.last, !isKeyChar(last) {
            if last == "%" { suffixWords.insert("percent", at: 0) }
            p.removeLast()
        }

        if let words = NumberWords.spell(p) {
            return words + suffixWords
        }
        // Not a number: keep letters and digits only.
        let cleaned = String(p.filter(isKeyChar))
        if cleaned.isEmpty { return suffixWords }
        return [cleaned] + suffixWords
    }

    static func isKeyChar(_ c: Character) -> Bool {
        c.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
    }

    /// Short function words that carry little evidence of position.
    public static let stopWords: Set<String> = [
        "a", "an", "the", "and", "or", "but", "of", "to", "in", "on", "at", "for", "with",
        "is", "it", "its", "be", "are", "was", "were", "i", "you", "we", "they", "he", "she",
        "this", "that", "so", "as", "by", "if", "do", "my", "our", "your", "me", "us", "not",
        "have", "has", "had", "just", "then", "than", "there", "here", "what", "um", "uh",
    ]
}
