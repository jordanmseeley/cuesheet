/// Fuzzy comparison of one heard key against one script key.
public enum Similarity {
    /// - Parameter partial: the heard word may still be mid-utterance (last volatile word),
    ///   so a prefix of the script word counts.
    public static func matches(heard: String, script: String, partial: Bool = false) -> Bool {
        if heard == script { return true }
        if partial, heard.count >= 3, script.hasPrefix(heard) { return true }
        let longest = max(heard.count, script.count)
        let allowed = longest >= 8 ? 2 : (longest >= 5 ? 1 : 0)
        guard allowed > 0, abs(heard.count - script.count) <= allowed else { return false }
        return levenshtein(Array(heard), Array(script), limit: allowed) <= allowed
    }

    /// Edit distance counting a swap of two adjacent letters as one edit ("recieve"),
    /// with an early exit once every cell in a row exceeds `limit`.
    static func levenshtein(_ a: [Character], _ b: [Character], limit: Int) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev2 = Array(repeating: 0, count: b.count + 1)
        var prev = Array(0...b.count)
        var cur = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            var rowMin = cur[0]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    cur[j] = min(cur[j], prev2[j - 2] + 1)
                }
                rowMin = min(rowMin, cur[j])
            }
            if rowMin > limit { return limit + 1 }
            (prev2, prev, cur) = (prev, cur, prev2)
        }
        return prev[b.count]
    }
}
