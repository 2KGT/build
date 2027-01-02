import Foundation

enum PhraseSuggest {
    static let minPmi = 4.0
    static let minLink = 10.5
    static let minTotal = 15.5
    static let triPmi = 5.0
    static let triLink = 12.0
    static let triMargin = 3.0
    static let triBonus = 1.0
    static let heads = 16
    static let nextPerHead = 3
    static let minTyped = 2
    static let exactMin = 2
    static let widePerHead = 6
    static let widePmi = 3.5
    static let fillPerHead = 12
    static let fillPmi = 3.5
    static let fillLink = 10.0
    static let fillForkLink = 12.5
    static let nextBackoff = -3.0
    static let nextMaxRow = 32
    static let nextMaxParts = 3

    struct Phrase: Equatable {
        let parts: [String]
        let score: Double
        var text: String { parts.joined(separator: " ") }
    }

    static func limit(forSlots slots: Int) -> Int {
        slots >= 5 ? 2 : (slots >= 2 ? 1 : 0)
    }

    static func wideLimit(forSlots slots: Int) -> Int {
        max(limit(forSlots: slots), slots - 1)
    }

    static func build(_ typed: String, pool: [VNSuggest.Match], prev: String?, limit: Int,
                      wide: Int? = nil, prev2: String? = nil,
                      allowed: (String, String?, String?) -> Bool = { _, _, _ in true },
                      lm: SyllableLM? = SyllableLM.shared) -> [Phrase] {
        guard limit > 0, let lm, typed.count >= minTyped else { return [] }
        let wide = wide ?? limit
        var hs: [Int] = []
        let typedId = VNSuggest.lexiconId(of: typed)
        if let id = typedId { hs.append(id) }
        for m in pool {
            if hs.count > heads { break }
            if m.id >= 0 && !hs.contains(m.id) { hs.append(m.id) }
        }
        let prevLow = prev?.lowercased()
        var out: [Phrase] = []
        var exact = false
        for h in hs {
            let n = emit(h, links(h, lm: lm), prevLow: prevLow, prev2: prev2, allowed: allowed, into: &out)
            if h == typedId && wide > limit && n >= exactMin &&
                (pool.isEmpty || VNSuggest.freq(id: h) >= pool[0].freq) {
                exact = true
                emit(h, links(h + wideKey, lm: lm), prevLow: prevLow, prev2: prev2, allowed: allowed, into: &out)
            }
        }
        let cap = exact ? max(wide, limit) : limit
        let tw = exact ? typedId.map { VNSuggest.display($0) } : nil
        let sorted = out.enumerated().sorted { a, b in
            a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
        }.map(\.element)
        var seen = Set<String>(), res: [Phrase] = []
        for p in sorted {
            if res.count >= cap { break }
            if res.count >= (p.parts[0] == tw ? wide : limit) { continue }
            if seen.insert(p.text).inserted { res.append(p) }
        }
        return res
    }

    static func fill(_ typed: String, pool: [VNSuggest.Match], prev: String?, limit: Int,
                     prev2: String? = nil,
                     allowed: (String, String?, String?) -> Bool = { _, _, _ in true },
                     lm: SyllableLM? = SyllableLM.shared) -> [Phrase] {
        guard limit > 0, let lm, typed.count >= minTyped, let h = VNSuggest.lexiconId(of: typed),
              pool.isEmpty || VNSuggest.freq(id: h) >= pool[0].freq else { return [] }
        var out: [Phrase] = []
        emit(h, links(h + fillKey, lm: lm), prevLow: prev?.lowercased(), prev2: prev2, allowed: allowed, into: &out)
        let sorted = out.enumerated().sorted { a, b in
            a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
        }.map(\.element)
        var seen = Set<String>(), res: [Phrase] = []
        for p in sorted where res.count < limit && seen.insert(p.text).inserted { res.append(p) }
        return res
    }

    static func appendFill(_ base: [String], fill: [String], need: Int) -> [String] {
        guard base.count < need, !fill.isEmpty else { return base }
        var seen = Set(base.map { $0.lowercased() }), out = base
        for f in fill where out.count < need && seen.insert(f.lowercased()).inserted { out.append(f) }
        return out
    }

    @discardableResult
    private static func emit(_ h: Int, _ ls: [Link], prevLow: String?, prev2: String?,
                             allowed: (String, String?, String?) -> Bool, into out: inout [Phrase]) -> Int {
        guard let hw = ls.first?.parts[0], allowed(hw, prevLow, prev2) else { return 0 }
        let headTerm = fw * Double(VNSuggest.freq(id: h))
        var n = 0
        for l in ls {
            if headTerm + l.score < minTotal { continue }
            if !allowed(l.parts[1], hw, prevLow) { continue }
            if l.parts.count == 3 && !allowed(l.parts[2], l.parts[1], hw) { continue }
            out.append(Phrase(parts: l.parts, score: headTerm + l.score)); n += 1
        }
        return n
    }

    private static let fw = SuggestRank.nextFreqWeight / 255

    private struct Link { let parts: [String]; let score: Double }

    private static let wideKey = 1 << 24
    private static let fillKey = 2 << 24

    private static let cacheLimit = 1024
    private static var cache: [Int: [Link]] = [:]
    private static weak var cacheLm: SyllableLM?
    private static let lock = NSLock()

    static func clearCache() { lock.lock(); cache.removeAll(); lock.unlock() }

    private static func links(_ h: Int, lm: SyllableLM) -> [Link] {
        lock.lock()
        if cacheLm !== lm { cache.removeAll(); cacheLm = lm }
        if let c = cache[h] { lock.unlock(); return c }
        lock.unlock()
        let ls = h >= fillKey ? computeLinks(h - fillKey, lm: lm, per: fillPerHead, minPmi: fillPmi, minLink: fillLink, fill: true)
            : h >= wideKey ? computeLinks(h - wideKey, lm: lm, per: widePerHead, minPmi: widePmi)
            : computeLinks(h, lm: lm, per: nextPerHead, minPmi: minPmi)
        lock.lock()
        if cacheLm === lm {
            if cache.count >= cacheLimit { cache.removeAll(keepingCapacity: true) }
            cache[h] = ls
        }
        lock.unlock()
        return ls
    }

    private static func computeLinks(_ h: Int, lm: SyllableLM, per: Int, minPmi: Double,
                                     minLink: Double = PhraseSuggest.minLink, fill: Bool = false) -> [Link] {
        let hw = VNSuggest.display(h)
        guard let top = SuggestRank.topNext(hw, prev2: nil, limit: per, lm: lm) else { return [] }
        var out: [Link] = []
        for i in top.ids.indices {
            let s = top.scores[i]
            let pmi = s - fw * Double(VNSuggest.freq(id: top.ids[i]))
            if s < minLink || pmi < minPmi { continue }
            let nw = VNSuggest.display(top.ids[i])
            let t = SuggestRank.topNext(nw, prev2: hw, limit: 2, lm: lm)
            let mw = third(hw, t)
            if fill, mw == nil, !(i < nextPerHead && pmi >= Self.minPmi && s >= Self.minLink), fork(t) { continue }
            let parts = mw.map { [hw, nw, $0] } ?? [hw, nw]
            if incompleteName(parts, lm: lm) { continue }
            out.append(Link(parts: parts, score: mw != nil ? s + triBonus : s))
        }
        return out
    }

    private static func third(_ hw: String, _ t: SuggestRank.Top?) -> String? {
        guard let t, t.trigram, let s = t.scores.first else { return nil }
        let margin = t.scores.count > 1 ? s - t.scores[1] : s
        if s - fw * Double(VNSuggest.freq(id: t.ids[0])) < triPmi || s < triLink || margin < triMargin { return nil }
        let mw = VNSuggest.display(t.ids[0])
        return mw == hw ? nil : mw
    }

    private static func fork(_ t: SuggestRank.Top?) -> Bool {
        guard let t, t.trigram, t.ids.count >= 2 else { return false }
        for j in 0..<2 where t.scores[j] < fillForkLink || t.scores[j] - fw * Double(VNSuggest.freq(id: t.ids[j])) < triPmi {
            return false
        }
        return true
    }

    private static func incompleteName(_ parts: [String], lm: SyllableLM) -> Bool {
        guard let last = parts.last, let cont = DisplayCase.chains[last],
              (1..<parts.count).contains(where: { DisplayCase.chainCapitalizes(parts[$0], after: parts[$0 - 1]) }),
              let t = SuggestRank.topNext(last, prev2: parts[parts.count - 2], limit: 1, lm: lm), let id = t.ids.first
        else { return false }
        return cont.contains(VNSuggest.display(id))
    }

    struct NextRule {
        var backoff = PhraseSuggest.nextBackoff
        var pmi = PhraseSuggest.triPmi
        var link = PhraseSuggest.triLink
        var margin = PhraseSuggest.triMargin
        var maxRow = PhraseSuggest.nextMaxRow
        var maxParts = PhraseSuggest.nextMaxParts
    }

    static func nextTailId(prev: Int, head: Int, lm: SyllableLM, rule r: NextRule = NextRule()) -> Int? {
        guard let ctx = lm.context(prev2: prev, prev1: head), ctx.hasTrigram,
              Double(ctx.backoff) <= r.backoff else { return nil }
        var best = -1, k = 0
        var pmi1: Float = 0
        var s1 = -Double.infinity, s2 = -Double.infinity
        let whole = ctx.scanTrigram { id, pmi in
            k += 1
            if k > r.maxRow { return false }
            let s = Double(pmi) + fw * Double(VNSuggest.freq(id: id))
            if s > s1 { s2 = s1; s1 = s; best = id; pmi1 = pmi } else if s > s2 { s2 = s }
            return true
        }
        guard whole, best >= 0, Double(pmi1) >= r.pmi, s1 >= r.link else { return nil }
        if k > 1 && s1 - s2 < r.margin { return nil }
        return best
    }

    static func nextParts(_ head: String, prev: String,
                          allowed: (String, String?, String?) -> Bool = { _, _, _ in true },
                          lm: SyllableLM? = SyllableLM.shared, rule r: NextRule = NextRule()) -> [String]? {
        guard let lm, let pid = VNSuggest.lexiconId(of: prev), let hid = VNSuggest.lexiconId(of: head),
              let x = nextTailId(prev: pid, head: hid, lm: lm, rule: r), x != hid, x != pid else { return nil }
        let hw = head.lowercased(), xw = VNSuggest.display(x)
        guard allowed(xw, hw, prev.lowercased()) else { return nil }
        var parts = [hw, xw]
        if r.maxParts > 2, let y = nextTailId(prev: hid, head: x, lm: lm, rule: r), y != hid, y != x {
            let yw = VNSuggest.display(y)
            guard allowed(yw, xw, hw) else { return nil }
            if nextTailId(prev: x, head: y, lm: lm, rule: r) != nil { return nil }
            parts = [hw, xw, yw]
        }
        return incompleteName(parts, lm: lm) ? nil : parts
    }

    static func nextPersonalOK(_ parts: [String], prev: String, src: LearnedPhrases.Source) -> Bool {
        var a = prev.lowercased()
        for i in parts.indices.dropFirst() {
            let b = parts[i - 1], c = parts[i]
            var row = src.after2(a, b)
            if row.isEmpty { row = src.after(b) }
            var own = 0, other = 0
            for n in row {
                if n.word == c { own = n.count } else if n.count > other { other = n.count }
            }
            if other > own { return false }
            a = b
        }
        return true
    }

    static func properCase(_ parts: [String], after: String?,
                           resolve: (String, String?) -> String = { DisplayCase.apply($0, after: $1) }) -> String {
        let chain = parts.indices.dropFirst().contains { DisplayCase.chainCapitalizes(parts[$0], after: parts[$0 - 1]) }
        if chain { return parts.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ") }
        return parts.indices.map { resolve(parts[$0], $0 == 0 ? after : parts[$0 - 1]) }.joined(separator: " ")
    }

    static func merge(_ words: [String], phrases: [String]) -> [String] {
        if phrases.isEmpty { return words }
        var seen = Set(words.map { $0.lowercased() })
        let add = phrases.filter { seen.insert($0.lowercased()).inserted }
        if add.isEmpty { return words }
        return Array(words.prefix(1)) + add + Array(words.dropFirst())
    }
}
