import Foundation

/// Spells numerals as spoken English words.
///
/// Recognizers sometimes emit digits and sometimes words, and people say "twenty twenty-six"
/// for a year. Keys.keys runs this on both script and transcript, so digits match digits
/// either way; the spellings below are chosen to match how the number is usually *said*.
public enum NumberWords {
    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven",
                               "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen",
                               "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy",
                               "eighty", "ninety"]
    private static let scales: [(Int, String)] = [
        (1_000_000_000, "billion"), (1_000_000, "million"), (1_000, "thousand"),
    ]
    private static let magnitudeSuffix: [Character: String] = ["k": "thousand", "m": "million", "b": "billion"]

    /// Returns spoken words for a numeric token ("2026", "3.5", "1,200", "5m", "1st"), or nil.
    public static func spell(_ raw: String) -> [String]? {
        var s = raw.replacingOccurrences(of: ",", with: "")
        guard let first = s.first, first.isASCII, first.isNumber else { return nil }

        // Ordinals: 1st, 2nd, 3rd, 4th…
        for suffix in ["st", "nd", "rd", "th"] where s.hasSuffix(suffix) {
            let digits = String(s.dropLast(2))
            if let n = Int(digits), n < 1_000_000 { return ordinal(n) }
        }

        // Magnitude suffix: 5m, 2.5k, 3b.
        var tail: [String] = []
        if let last = s.last, let word = magnitudeSuffix[last] {
            s.removeLast()
            tail = [word]
        }

        // Decimals: "3.5" → three point five
        let pieces = s.split(separator: ".", omittingEmptySubsequences: false)
        if pieces.count == 2, let whole = Int(pieces[0]), pieces[1].allSatisfy(\.isNumber), !pieces[1].isEmpty {
            let fraction = pieces[1].compactMap { Int(String($0)) }.map { ones[$0] }
            return cardinal(whole) + ["point"] + fraction + tail
        }
        guard pieces.count == 1, s.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(s) else { return nil }

        // Years are said in pairs: 1999 → nineteen ninety nine, 2026 → twenty twenty six.
        // "1,250" is a quantity, not a year, so only bare four-digit tokens qualify.
        if tail.isEmpty, !raw.contains(","), s.count == 4, (1100...2099).contains(n), !(2000...2009).contains(n), n % 100 != 0 || n < 2000 {
            let hi = n / 100, lo = n % 100
            if lo == 0 { return cardinal(hi) + ["hundred"] }
            if lo < 10 { return cardinal(hi) + ["oh"] + cardinal(lo) }
            return cardinal(hi) + cardinal(lo)
        }
        return cardinal(n) + tail
    }

    public static func cardinal(_ n: Int) -> [String] {
        if n < 0 { return ["minus"] + cardinal(-n) }
        if n < 20 { return [ones[n]] }
        if n < 100 { return n % 10 == 0 ? [tens[n / 10]] : [tens[n / 10], ones[n % 10]] }
        if n < 1000 {
            let rest = n % 100
            return [ones[n / 100], "hundred"] + (rest == 0 ? [] : cardinal(rest))
        }
        for (value, name) in scales where n >= value {
            let rest = n % value
            return cardinal(n / value) + [name] + (rest == 0 ? [] : cardinal(rest))
        }
        return [String(n)]
    }

    private static let ordinalOnes: [String: String] = [
        "one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth",
        "nine": "ninth", "twelve": "twelfth",
    ]

    static func ordinal(_ n: Int) -> [String] {
        var words = cardinal(n)
        let last = words.removeLast()
        if let irregular = ordinalOnes[last] { return words + [irregular] }
        if last.hasSuffix("y") { return words + [String(last.dropLast()) + "ieth"] }
        return words + [last + "th"]
    }
}
