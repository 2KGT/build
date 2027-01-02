import Foundation

final class SwipeTyping {
    struct Outcome: Equatable {
        let committed: EngineBridge.SettledCommit?
        let word: String
        let alternatives: [String]
        var english = false
        var englishAlternatives: Set<String> = []
        var scored: [SwipeWord] = []
        var revised: Revision?
    }

    struct Revision: Equatable {
        let old: String
        let new: String
    }

    struct Revisable: Equatable {
        let word: String
        let scored: [SwipeWord]
        let sc: SwipeCase
    }

    struct Choice: Equatable {
        let word: String
        let alternatives: [String]
        var english = false
        var englishAlternatives: Set<String> = []
        var shifted = ""
    }

    private let decoder = SwipeDecoder()
    private let queue = DispatchQueue(label: "com.vstar.keyk.swipe", qos: .userInitiated)
    private(set) var layout: SwipeLayout?
    private var futo: FutoSwipe?
    private(set) var futoActive = false

    static let nextBonus: Float = 1.5
    static let curatedBonus: Float = 3.0
    static let personalWeight: Float = 0.4
    static let personalCap: Float = 1.5
    static let staticDamp: Float = 0.5
    private static let lambdaFreq = SwipeDecoder.Params().lambdaFreq
    static let lmWeight: Float = 0.15
    static let lmCap: Float = 1.0
    static let lmFloor: Float = -1.0
    static let lmLambdaFreq: Float = 1.0

    static func contextScore(_ w: String, next: Set<String>, count: (String) -> Int) -> Float {
        let c = count(w)
        let personal = c > 0 ? min(personalCap, personalWeight * log(1 + Float(c))) : 0
        return (next.contains(w) ? nextBonus : 0) + personal
    }

    struct Context {
        let next: Set<String>
        let count: (String) -> Int
        private let lmContext: SyllableLM.Context?
        private let weight: Float
        private let curated: Set<String>
        let lambdaFreq: Float
        let prev: String?
        let learnedCase: ((String) -> String?)?
        let properNouns: Bool

        init(next: Set<String>, count: @escaping (String) -> Int = { _ in 0 },
             prev: String? = nil, prev2: String? = nil, lm: SyllableLM? = nil, curated: Bool = true,
             learnedCase: ((String) -> String?)? = nil, properNouns: Bool = true) {
            self.next = next
            self.count = count
            self.prev = prev
            self.learnedCase = learnedCase
            self.properNouns = properNouns
            self.curated = curated ? prev.map { Set(CuratedPairs.next(after: $0, prev2: prev2)) } ?? [] : []
            let id1 = prev.flatMap { SyllableLM.id(of: $0) }
            if let lm, let id1 {
                lmContext = lm.context(prev2: prev2.flatMap { SyllableLM.id(of: $0) } ?? -1, prev1: id1)
            } else { lmContext = nil }
            let damp: Float = next.isEmpty ? 1 : SwipeTyping.staticDamp
            weight = SwipeTyping.lmWeight * damp
            lambdaFreq = lmContext != nil ? SwipeTyping.lmLambdaFreq : SwipeTyping.lambdaFreq
        }

        func staticScore(_ w: String) -> Float {
            guard let lmContext, let id = SyllableLM.id(of: w) else { return 0 }
            let damp: Float = next.isEmpty ? 1 : SwipeTyping.staticDamp
            return max(SwipeTyping.lmFloor * damp, min(SwipeTyping.lmCap * damp, weight * lmContext.score(id)))
        }

        func proper(_ w: String) -> String {
            properNouns ? DisplayCase.resolve(w, after: prev, learned: learnedCase) : w
        }

        func word(_ w: String) -> Float {
            SwipeTyping.contextScore(w, next: next, count: count) + staticScore(w)
                + (curated.contains(w) ? SwipeTyping.curatedBonus : 0)
        }

        func englishFreqShift(_ w: String) -> Float {
            guard lmContext != nil, let i = SwipeEnglish.index(of: w) else { return 0 }
            return -(SwipeTyping.lambdaFreq - SwipeTyping.lmLambdaFreq) * Float(SwipeEnglish.lexicon.freq[i]) / 255
        }

        func folded(_ f: String) -> Float {
            guard let i = SwipeLexicon.index(of: f),
                  let best = SwipeDecoder.expand(f, limit: 1, lambdaFreq: lambdaFreq, context: word).first
            else { return 0 }
            let d = best.score - SwipeTyping.lambdaFreq * Float(SwipeLexicon.forms.freq[i]) / 255
            return lmContext != nil ? d : max(0, d)
        }
    }

    func setLayout(_ l: SwipeLayout, prepare: Bool) {
        guard l != layout else { return }
        layout = l
        let d = decoder
        queue.async { [weak self] in
            d.setLayout(l)
            if let f = self?.futo { f.setLayout(l); if prepare { f.load() } }
            if prepare {
                d.prepare()
                _ = SyllableLM.shared       // map mô hình trigram (vnlm.bin — thanh gợi ý dùng chung)
            }
        }
    }

    func refreshVocab() {
        guard layout != nil else { return }
        let d = decoder
        queue.async { d.prepare() }
    }

    func setFuto(enabled: Bool) {
        let was = futoActive
        futoActive = enabled
        let l = layout
        queue.async { [weak self] in
            guard let self else { return }
            if !enabled { self.futo = nil; return }
            if !was || self.futo == nil { self.futo = FutoSwipe(source: FutoSwipe.bundledWeights) }
            if let f = self.futo, let l { f.setLayout(l); f.load() }
        }
    }

    func releaseFuto() {
        guard futoActive else { return }
        queue.async { [weak self] in self?.futo?.release() }
    }

    func preloadEnglish() {
        queue.async { _ = SwipeEnglish.lexicon.swipe }
    }

    func resolve(_ path: SwipePath, contextWords: [String], count: @escaping (String) -> Int = { _ in 0 },
                 prev: String? = nil,
                 prev2: String? = nil, lm: SyllableLM? = SyllableLM.shared,
                 english: SwipeEnglishPrior? = nil, englishOnly: Bool = false,
                 learnedCase: ((String) -> String?)? = nil, properNouns: Bool = true,
                 case sc: SwipeCase) -> Choice? {
        resolveFull(path, contextWords: contextWords, count: count, prev: prev,
                    prev2: prev2, lm: lm, english: english, englishOnly: englishOnly,
                    learnedCase: learnedCase, properNouns: properNouns, case: sc)?.choice
    }

    private func resolveFull(_ path: SwipePath, contextWords: [String], count: @escaping (String) -> Int,
                             prev: String?, prev2: String?, lm: SyllableLM?,
                             english: SwipeEnglishPrior?, englishOnly: Bool = false,
                             learnedCase: ((String) -> String?)? = nil, properNouns: Bool = true,
                             case sc: SwipeCase)
        -> (choice: Choice, cands: [SwipeCandidate], ctx: Context)? {
        guard layout != nil, path.count >= 2 else { return nil }
        let ctx = Context(next: Self.contextSet(contextWords, prev: prev, prev2: prev2), count: count,
                          prev: prev, prev2: prev2, lm: lm, learnedCase: learnedCase, properNouns: properNouns)
        let d = decoder
        let next = ctx.next
        let enCtx: ((String) -> Float)? = english == nil ? nil : { w in
            Self.contextScore(w, next: next, count: count) + ctx.englishFreqShift(w)
        }
        let cands = queue.sync { () -> [SwipeCandidate] in
            if let f = futo {
                if let r = f.decode(path, topK: 5, context: ctx.folded, english: english, englishContext: enCtx,
                                    shark: d) { return r }
                queue.async { f.load() }
            }
            return d.decode(path, topK: 5, context: ctx.folded, english: english, englishContext: enCtx)
        }
        let pool = englishOnly ? Self.englishOnly(cands) : cands
        return Self.pick(pool, context: ctx, case: sc).map { ($0, pool, ctx) }
    }

    static func contextSet(_ words: [String], prev: String?, prev2: String? = nil,
                           filter: Bool = SwipeVocab.filterSensitive) -> Set<String> {
        Set(SensitiveWords.dropPairs(SensitiveWords.chain(after: prev, prev2: prev2) + words, after: prev, prev2: prev2,
                                     enabled: filter).map { $0.lowercased() })
    }

    static func englishOnly(_ cands: [SwipeCandidate]) -> [SwipeCandidate] {
        cands.filter { $0.lang == .en }
    }

    static func pick(_ folded: [String], contextWords: Set<String>,
                     count: @escaping (String) -> Int = { _ in 0 }, case sc: SwipeCase) -> Choice? {
        pick(folded.map { SwipeCandidate(folded: $0, score: 0) },
             context: Context(next: contextWords, count: count), case: sc)
    }

    static func pick(_ folded: [String], context: Context, case sc: SwipeCase) -> Choice? {
        pick(folded.map { SwipeCandidate(folded: $0, score: 0) }, context: context, case: sc)
    }

    static func pick(_ cands: [SwipeCandidate], context: Context, case sc: SwipeCase) -> Choice? {
        let ctx: (String) -> Float = context.word
        let lam = context.lambdaFreq
        func words(_ c: SwipeCandidate, _ limit: Int) -> [String] {
            c.lang == .en ? [c.folded]
                : SwipeDecoder.expand(c.folded, limit: limit, lambdaFreq: lam, context: ctx).map(\.word)
        }
        guard let top = cands.first else { return nil }
        let expanded = words(top, 6)
        guard let best = expanded.first else { return nil }
        var english: Set<String> = top.lang == .en ? [best] : []
        let variants = expanded.dropFirst()
        var others: [String] = []
        for c in cands.dropFirst().prefix(2) {
            guard let w = words(c, 1).first else { continue }
            others.append(w)
            if c.lang == .en { english.insert(w) }
        }
        var alts: [String] = []
        var vi = variants.makeIterator(), oi = others.makeIterator()
        while alts.count < 3 {
            var added = false
            for next in [vi.next(), oi.next()] {
                guard let w = next else { continue }
                added = true
                if w != best, !alts.contains(w), alts.count < 3 { alts.append(w) }
            }
            if !added { break }
        }
        let isOther: (String) -> Bool = { english.contains($0) != (top.lang == .en) }
        if !alts.contains(where: isOther),
           let c = cands.dropFirst().first(where: { $0.lang != top.lang && !words($0, 1).isEmpty }),
           let w = words(c, 1).first, w != best {
            if c.lang == .en { english.insert(w) } else { english.remove(w) }
            alts.removeAll { $0 == w }
            if alts.count >= 3 { alts.removeLast() }
            alts.append(w)
        }
        let cased: (String) -> String = { sc.apply($0, proper: context.proper) }
        return Choice(word: cased(best), alternatives: alts.map(cased), english: top.lang == .en,
                      englishAlternatives: Set(alts.filter { english.contains($0) }.map(cased)),
                      shifted: sc.apply(best))
    }

    func finish(_ path: SwipePath, case sc: SwipeCase, contextWords: [String],
                count: @escaping (String) -> Int = { _ in 0 }, prev: String? = nil,
                prev2: String? = nil, english: SwipeEnglishPrior? = nil, englishOnly: Bool = false,
                previous: Revisable? = nil, previousLiteral: String? = nil,
                nextWords: ((String, String?) -> [String])? = nil,
                lm: SyllableLM? = SyllableLM.shared, learnedCase: ((String) -> String?)? = nil,
                properNouns: Bool = true,
                bridge: EngineBridge, proxy: TextProxyLike) -> Outcome? {
        guard let full = resolveFull(path, contextWords: contextWords, count: count, prev: prev,
                                     prev2: prev2, lm: lm, english: english,
                                     englishOnly: englishOnly, learnedCase: learnedCase,
                                     properNouns: properNouns, case: sc) else {
            TouchLog.write("swipe: không có ứng viên (pts=\(path.count))")
            return nil
        }
        var r = full.choice
        var scored = r.english ? [] : SwipeRevise.scored(full.cands, context: full.ctx.word,
                                                        lambdaFreq: full.ctx.lambdaFreq)
        var revised: Revision?
        if let rec = previous, !r.english,
           let new = SwipeRevise.revise(rec.scored, current: rec.word.lowercased(), prev: prev2,
                                        next: SwipeRevise.nextPool(full.cands, context: full.ctx.word,
                                                                   lambdaFreq: full.ctx.lambdaFreq),
                                        lm: lm) {
            let newCased = rec.sc.apply(new, proper: {
                properNouns ? DisplayCase.resolve($0, after: prev2, learned: learnedCase) : $0
            })
            if proxy.contextBeforeInput?.hasSuffix(rec.word) == true,
               bridge.replaceSwipeWord(with: newCased, accepted: false, proxy: proxy) {
                revised = Revision(old: rec.word, new: newCased)
                let nctx = Context(next: Self.contextSet(nextWords?(new, prev2) ?? [], prev: new, prev2: prev2),
                                   count: count, prev: new, prev2: prev2, lm: lm, learnedCase: learnedCase,
                                   properNouns: properNouns)
                let re = SwipeRevise.rerank(full.cands, old: full.ctx.word, oldLambda: full.ctx.lambdaFreq,
                                            new: nctx.word, newLambda: nctx.lambdaFreq)
                if let c = Self.pick(re, context: nctx, case: sc) {
                    r = c
                    scored = c.english ? [] : SwipeRevise.scored(re, context: nctx.word, lambdaFreq: nctx.lambdaFreq)
                }
                TouchLog.write("swipe: sửa từ trước (\(rec.word.count)→\(newCased.count) ký tự)")
            }
        }
        if properNouns, let base = previous?.word ?? previousLiteral, sc != .upper {
            let onScreen = revised?.new ?? base
            if let f = onScreen.first, !f.isUppercase,
               DisplayCase.chainCapitalizes(r.word.lowercased(), after: onScreen),
               proxy.contextBeforeInput?.hasSuffix(onScreen) == true {
                let cap = onScreen.prefix(1).uppercased() + onScreen.dropFirst()
                if bridge.replaceSwipeWord(with: cap, literal: previous == nil, accepted: false, proxy: proxy) {
                    revised = Revision(old: revised?.old ?? base, new: cap)
                }
            }
        }
        if let e = bridge.swipeShortcutExpansion(for: r.shifted), e != r.shifted {
            let key = r.shifted
            r = Choice(word: e, alternatives: Array(([key] + r.alternatives.filter { $0 != key && $0 != e }).prefix(3)),
                       english: true, englishAlternatives: r.englishAlternatives.union([key]), shifted: key)
            let committed = bridge.insertSwipeWord(e, shortcutKey: key, proxy: proxy)
            TouchLog.write("swipe: khoá gõ tắt (\(key.count)→\(e.count) ký tự)")
            return Outcome(committed: committed, word: e, alternatives: r.alternatives, english: false,
                           englishAlternatives: r.englishAlternatives, scored: [], revised: revised)
        }
        let committed = bridge.insertSwipeWord(r.word, literal: r.english, proxy: proxy)
        if TouchLog.enabled {
            TouchLog.write(String(format: "swipe: pts=%d len=%.0f ms=%.0f alts=%d",
                                  path.count, path.length, path.duration * 1000, r.alternatives.count))
        }
        return Outcome(committed: committed, word: r.word, alternatives: r.alternatives,
                       english: r.english, englishAlternatives: r.englishAlternatives,
                       scored: scored, revised: revised)
    }

    static func fold(_ w: String) -> String { SwipeLexicon.fold(w) }
}
