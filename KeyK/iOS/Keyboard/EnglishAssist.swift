import Foundation

enum EnglishAssist {
    static let minRaw = 4
    static let minFreq = 150
    static let margin = 80
    static let maxExact = 60
    static let maxRaw = 24
    static let completionLimit = 6
    static let typoMinLen = 5
    static let typoLongLen = 8
    static let typoMinFreq = 80
    static let typoLimit = 2

    enum Kind: Equatable { case completion, correction }

    struct Result: Equatable {
        let words: [String]
        let kind: Kind
    }

    static func eligible(raw: String) -> Bool {
        let n = raw.utf8.count
        guard n >= minRaw, n <= maxRaw else { return false }
        return raw.utf8.allSatisfy { ($0 | 0x20) >= 97 && ($0 | 0x20) <= 122 }
    }

    static func suggest(raw: String, composed: String, pool: [VNSuggest.Match], typedFreq: Int?,
                        lex: @autoclosure () -> SwipeEnglish.Lexicon = SwipeEnglish.lexicon) -> Result? {
        guard eligible(raw: raw) else { return nil }
        if !pool.isEmpty, composed.utf8.contains(where: { $0 >= 0x80 }) { return nil }
        let n = composed.count
        var exact = typedFreq ?? -1, best = typedFreq ?? -1
        for m in pool {
            best = max(best, m.freq)
            if m.word.count == n { exact = max(exact, m.freq) }
        }
        if exact >= maxExact { return nil }
        if !pool.isEmpty, best > 255 - margin { return nil }
        let lexicon = lex()
        guard lexicon.count > 0 else { return nil }
        let low = raw.lowercased()
        let comps = SwipeEnglish.completions(low, limit: completionLimit, in: lexicon)
        if let top = comps.first {
            guard pool.isEmpty || (top.freq >= minFreq && top.freq - best >= margin) else { return nil }
            return Result(words: comps.map(\.word), kind: .completion)
        }
        guard pool.isEmpty, low.utf8.count >= typoMinLen,
              SwipeEnglish.index(of: low, in: lexicon) == nil else { return nil }
        let fixes = corrections(low, in: lexicon)
        return fixes.isEmpty ? nil : Result(words: fixes, kind: .correction)
    }

    static func corrections(_ low: String, in lex: SwipeEnglish.Lexicon, limit: Int = typoLimit) -> [String] {
        let r = Array(low.utf8)
        let n = r.count
        guard n >= typoMinLen, let first = r.first else { return [] }
        let maxD = n >= typoLongLen ? 2 : 1
        func lower(_ b: UInt8) -> Int { [b].withUnsafeBufferPointer { lex.lowerBound($0) } }
        let start = lower(first)
        let end = first >= 122 ? lex.count : lower(first + 1)
        var hits: [(d: Int, whole: Bool, f: Int, i: Int)] = []
        let rows = UnsafeMutablePointer<Int>.allocate(capacity: 3 * (n + 1))
        defer { rows.deallocate() }
        r.withUnsafeBufferPointer { rb in
            var i = start
            while i < end {
                defer { i += 1 }
                let f = Int(lex.freq[i])
                guard f >= typoMinFreq else { continue }
                let m = lex.wordLength(i)
                guard m >= n - maxD else { continue }
                let d = lex.withWordBytes(i) { distance($0, rb, maxD: maxD, rows: rows) }
                if let full = d.full, full > 0 {
                    hits.append((full, true, f, i))
                } else if m > n, let p = d.prefix, p > 0 {
                    hits.append((p, false, f, i))
                }
            }
        }
        hits.sort {
            if $0.whole != $1.whole { return $0.whole }
            if $0.d != $1.d { return $0.d < $1.d }
            return $0.f != $1.f ? $0.f > $1.f : $0.i < $1.i
        }
        return hits.prefix(limit).map { lex.word($0.i) }
    }

    static func distance(_ w: UnsafeBufferPointer<UInt8>, _ r: UnsafeBufferPointer<UInt8>, maxD: Int,
                         rows: UnsafeMutablePointer<Int>) -> (full: Int?, prefix: Int?) {
        let n = r.count, m = w.count, inf = maxD + 1, stride = n + 1
        let last = min(m, n + maxD)
        guard m >= n - maxD else { return (nil, nil) }
        for j in 0...n { rows[j] = j <= maxD ? j : inf }
        var full: Int?, prefix: Int?
        var base0 = 0, base1 = stride, base2 = 2 * stride   // hàng i-1, i, i-2
        var prevChar: UInt8 = 0
        var row = 1
        while row <= last {
            let c = w[row - 1]
            let lo = max(1, row - maxD), hi = min(n, row + maxD)
            rows[base1] = row <= maxD ? row : inf
            if lo > 1 { rows[base1 + lo - 1] = inf }
            var rowMin = rows[base1]
            if lo <= hi {
                for j in lo...hi {
                    let cost = c == r[j - 1] ? 0 : 1
                    var v = min(rows[base0 + j] + 1, rows[base1 + j - 1] + 1, rows[base0 + j - 1] + cost)
                    if row > 1, j > 1, c == r[j - 2], prevChar == r[j - 1] { v = min(v, rows[base2 + j - 2] + 1) }
                    if v > inf { v = inf }
                    rows[base1 + j] = v
                    if v < rowMin { rowMin = v }
                }
            }
            if hi < n { rows[base1 + hi + 1] = inf }
            if row >= n - maxD, hi == n, rows[base1 + n] <= maxD {
                prefix = min(prefix ?? inf, rows[base1 + n])
            }
            if row == m, hi == n, rows[base1 + n] <= maxD { full = rows[base1 + n] }
            if rowMin > maxD { break }
            (base2, base0, base1) = (base0, base1, base2)
            prevChar = c
            row += 1
        }
        return (full, prefix)
    }

    static func filtered(_ r: Result?, after prev: String?, prev2: String?, enabled: Bool) -> Result? {
        guard let r else { return nil }
        let w = SensitiveWords.filter(r.words, after: prev, prev2: prev2, enabled: enabled)
        return w.isEmpty ? nil : Result(words: w, kind: r.kind)
    }

    static func merge(vietnamese: [String], english: Result?) -> [String] {
        guard let e = english, !e.words.isEmpty else { return vietnamese }
        let ordered: [String]
        switch e.kind {
        case .completion: ordered = Array(e.words.prefix(2)) + vietnamese + e.words.dropFirst(2)
        case .correction: ordered = vietnamese + e.words
        }
        var seen = Set<String>(), out: [String] = []
        for w in ordered where seen.insert(w.lowercased()).inserted { out.append(w) }
        return out
    }
}
