import Foundation

enum SuggestionFill {
    static func pad(_ base: [String], with candidates: [String],
                    need: Int, excluding: String = "") -> [String] {
        if base.count >= need { return Array(base.prefix(need)) }
        var out = base
        var seen = Set(base.map { $0.lowercased() })
        if !excluding.isEmpty { seen.insert(excluding.lowercased()) }
        for c in candidates {
            if out.count >= need { break }
            if seen.insert(c.lowercased()).inserted { out.append(c) }
        }
        return out
    }
}

enum SuggestRank {
    struct Params {
        var bigramWeight = SuggestRank.bigramWeight
        var bigramCap = SuggestRank.bigramCap
        var bigramDamp = SuggestRank.bigramDamp
        var nextFreqWeight = SuggestRank.nextFreqWeight
        var useTrigram = true
        var learnedTriMin = SuggestRank.learnedTriMin
        var triOnlyRow = SuggestRank.triOnlyRow
    }

    static let bigramWeight = 3.0
    static let bigramCap = 12.0
    static let bigramDamp = 0.33
    static let nextFreqWeight = 10.0
    static let learnedTriMin = 2
    static let triOnlyRow = 6

    static func rankInline(_ pool: [VNSuggest.Match], pmi: [Float]?, typedLen: Int,
                           count: (String) -> Int, ctx: Set<String>, _ p: Params = Params()) -> [String] {
        let damp = pool.contains { ctx.contains($0.word) } ? p.bigramDamp : 1
        var scored: [(Int, Double)] = []
        scored.reserveCapacity(pool.count)
        for (i, m) in pool.enumerated() {
            var b = 0.0
            if let pmi, i < pmi.count, pmi[i] > 0 { b = min(p.bigramCap, p.bigramWeight * Double(pmi[i])) * damp }
            let s = log(Double(m.freq) + 1) + 2.5 * log(Double(count(m.word)) + 1)
                + (ctx.contains(m.word) ? 4 : 0) + (m.word.count == typedLen ? 1.5 : 0) + b
            scored.append((i, s))
        }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map { pool[$0.0].word }
    }

    static func inlinePmi(_ pool: [VNSuggest.Match], prev: String?, prev2: String? = nil,
                          lm: SyllableLM? = SyllableLM.shared, _ p: Params = Params()) -> [Float]? {
        guard let prev, let lm, !pool.isEmpty, let id = VNSuggest.lexiconId(of: prev) else { return nil }
        let id2 = p.useTrigram ? prev2.flatMap { VNSuggest.lexiconId(of: $0) } ?? -1 : -1
        guard let ctx = lm.context(prev2: id2, prev1: id), ctx.bigramSize > 0 else { return nil }
        return ctx.explicitAll(pool.map(\.id))
    }

    static func bigramNext(_ prev: String, limit: Int, lm: SyllableLM? = SyllableLM.shared,
                           _ p: Params = Params()) -> [String] {
        contextNext(prev, prev2: nil, limit: limit, lm: lm, p)
    }

    static func contextNext(_ prev: String, prev2: String?, limit: Int, lm: SyllableLM? = SyllableLM.shared,
                            _ p: Params = Params()) -> [String] {
        topNext(prev, prev2: prev2, limit: limit, lm: lm, p)?.words ?? []
    }

    static func nextFill(_ prev: String, prev2: String?, personal: [String], triCount: (String) -> Int,
                         filter: ([String]) -> [String] = { $0 }, need: Int = 3, chain: [String] = [],
                         lm: SyllableLM? = SyllableLM.shared, _ p: Params = Params()) -> [String] {
        let limit = max(6, need + 3)
        let tri = prev2 != nil && p.useTrigram ? topNext(prev, prev2: prev2, limit: limit, lm: lm, p) : nil
        if let tri, tri.trigram {
            let learned = Array(personal.filter { triCount($0) >= p.learnedTriMin }.prefix(min(2, need)))
            return SuggestionFill.pad(learned, with: chain + filter(tri.words) + personal, need: need)
        }
        let base = chain.isEmpty ? Array(personal.prefix(need)) : SuggestionFill.pad(chain, with: personal, need: need)
        if base.count >= need { return base }
        return SuggestionFill.pad(base, with: filter(tri?.words ?? bigramNext(prev, limit: limit, lm: lm, p)), need: need)
    }

    static func padsWithTopWords(_ prev: String?, english: Bool,
                                 isEnglish: (String) -> Bool,
                                 isVietSyllable: (String) -> Bool = { VNSuggest.lexiconId(of: $0) != nil }) -> Bool {
        guard let prev else { return true }
        if english { return false }
        let low = prev.lowercased()
        return isVietSyllable(low) || !isEnglish(low)
    }

    static func englishNextFill(_ base: [String], table: [String], need: Int, typed: String = "",
                                filter: ([String]) -> [String] = { $0 },
                                display: (String) -> String = { $0 }) -> [String] {
        if base.count >= need || table.isEmpty { return Array(base.prefix(need)) }
        return SuggestionFill.pad(base, with: filter(table).map(display), need: need, excluding: typed)
    }

    struct Top {
        var ids: [Int], scores: [Double]
        let trigram: Bool
        var words: [String] { ids.map { VNSuggest.display($0) } }
    }

    static func topNext(_ prev: String, prev2: String?, limit: Int, lm: SyllableLM? = SyllableLM.shared,
                        _ p: Params = Params()) -> Top? {
        guard let lm, limit > 0, let pid = VNSuggest.lexiconId(of: prev) else { return nil }
        let ctx = p.useTrigram ? prev2.flatMap { VNSuggest.lexiconId(of: $0) }
            .flatMap { lm.context(prev2: $0, prev1: pid) } : nil
        let tri = ctx?.hasTrigram == true
        var ids = [Int](repeating: 0, count: limit), sc = [Double](repeating: 0, count: limit), n = 0
        let fw = p.nextFreqWeight / 255
        func push(_ id: Int, _ pmi: Float) {
            let s = Double(pmi) + fw * Double(VNSuggest.freq(id: id))
            if n == limit && s <= sc[n - 1] { return }
            var j: Int
            if n < limit { j = n; n += 1 } else { j = n - 1 }
            while j > 0 && sc[j - 1] < s { sc[j] = sc[j - 1]; ids[j] = ids[j - 1]; j -= 1 }
            sc[j] = s; ids[j] = id
        }
        if let ctx, tri {
            if ctx.forEachTrigram(push) < p.triOnlyRow {
                n = 0
                ctx.forEachNext(push)
            }
        } else {
            let row = lm.bigram(pid)
            guard row.size > 0 else { return nil }
            row.forEach(push)
        }
        guard n > 0 else { return nil }
        return Top(ids: Array(ids.prefix(n)), scores: Array(sc.prefix(n)), trigram: tri)
    }
}

enum TypingHeuristics {
    static func doubleSpaceMakesPeriod(context: String, lastWasSpace: Bool) -> Bool {
        guard lastWasSpace, context.hasSuffix(" "),
              let prev = context.dropLast().last else { return false }
        return !prev.isWhitespace
            && prev != "." && prev != "!" && prev != "?" && prev != ","
    }
}

enum AutoSpace {
    static let triggers: Set<Character> = [".", ",", "?", "!", ";", ":"]
    static let closers: Set<Character> = [")", "]", "}", "\"", "'", "”", "’", "»", "›"]

    enum Reaction: Equatable {
        case keep
        case remove
        case carry
    }

    static func reaction(toText s: String) -> Reaction {
        guard s.count == 1, let c = s.first else { return .keep }
        if closers.contains(c) { return .carry }
        if triggers.contains(c) || c == "/" { return .remove }
        return .keep
    }

    static func shouldAdd(punct: String, before: String, after: String?) -> Bool {
        guard punct.count == 1, let p = punct.first, triggers.contains(p),
              before.last == p else { return false }
        if let a = after?.first, a.isWhitespace || triggers.contains(a) || closers.contains(a) { return false }
        let token = before.dropLast().split(omittingEmptySubsequences: false,
                                            whereSeparator: { $0.isWhitespace }).last ?? ""
        guard let prev = token.last else { return false }          // dấu câu đứng riêng (" :)")
        if prev.isNumber, p == "." || p == "," || p == ":" { return false }   // 3.5 · 1,000 · 10:30
        if token.contains("@") || token.contains("/") { return false }        // email, URL, đường dẫn
        return !looksLikeDomain(token)
    }

    static let suggestionSnappers: Set<Character> = [".", ",", "?", "!", ")", "\"", "”", "’", "»"]

    static func snapsSuggestionSpace(_ s: String, before: String?, inserted: String) -> Bool {
        guard s.count == 1, let c = s.first, suggestionSnappers.contains(c),
              inserted.count > 1, inserted.last == " ",
              let b = before, b.unicodeScalars.reversed().starts(with: inserted.unicodeScalars.reversed())
        else { return false }
        if c == "\"" {
            let line = b.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" }).last ?? ""
            return line.filter { $0 == "\"" }.count % 2 == 1
        }
        return true
    }

    static func looksLikeDomain(_ token: Substring) -> Bool {
        if token.lowercased().hasPrefix("www") { return true }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let last = parts.last, last.count >= 2 else { return false }
        return parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }
    }
}

#if canImport(UIKit)
enum CorrectionHint {
    static func apply(_ set: inout KeyboardView.SuggestionSet, typed: String, fix: String, need: Int) {
        var seen = Set([fix.lowercased(), typed.lowercased()])
        var words = [fix]
        for w in [set.word, set.word2].compactMap({ $0 }) + set.moreWords where seen.insert(w.lowercased()).inserted {
            words.append(w)
        }
        words = Array(words.prefix(max(need, 1)))
        set.literal = typed
        set.word = fix
        set.word2 = words.count > 1 ? words[1] : nil
        set.moreWords = Array(words.dropFirst(2))
        set.emojis = []
        set.correction = true
    }
}
#endif
