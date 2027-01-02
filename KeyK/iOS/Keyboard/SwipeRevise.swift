import Foundation

enum SwipeRevise {
    static let rightWeight: Float = 0.1
    static let rightCap: Float = 1.0
    static let rightFloor: Float = -1.0
    static let margin: Float = 0.1
    static let typedRightWeight: Float = 0.15
    static let typedMargin: Float = 0.3
    static let poolForms = 3
    static let poolWords = 8
    static let maxCandidates = 12
    static let nextPoolWords = 8
    static let nextMaxCandidates = 16
    static let jointWeight: Float = SwipeTyping.lmWeight

    static func scored(_ cands: [SwipeCandidate], context: ((String) -> Float)?,
                       lambdaFreq: Float, poolWords: Int = poolWords,
                       maxCandidates: Int = maxCandidates) -> [SwipeWord] {
        guard let first = cands.first, first.lang == .vi else { return [] }
        var out: [(SwipeWord, Int)] = []
        for c in cands.prefix(poolForms) where c.lang == .vi {
            let ex = SwipeDecoder.expand(c.folded, limit: poolWords, lambdaFreq: lambdaFreq, context: context)
            guard let top = ex.first else { continue }
            let geom = c.score - top.score
            for w in ex { out.append((SwipeWord(word: w.word, score: geom + w.score), out.count)) }
        }
        out.sort { $0.0.score != $1.0.score ? $0.0.score > $1.0.score : $0.1 < $1.1 }
        return out.prefix(maxCandidates).map { $0.0 }
    }

    static func nextPool(_ cands: [SwipeCandidate], context: ((String) -> Float)?,
                         lambdaFreq: Float) -> [SwipeWord] {
        scored(cands, context: context, lambdaFreq: lambdaFreq, poolWords: nextPoolWords,
               maxCandidates: nextMaxCandidates)
    }

    static func rerank(_ cands: [SwipeCandidate], old: ((String) -> Float)?, oldLambda: Float,
                       new: ((String) -> Float)?, newLambda: Float) -> [SwipeCandidate] {
        let re = cands.map { c -> SwipeCandidate in
            guard c.lang == .vi,
                  let o = SwipeDecoder.expand(c.folded, limit: 1, lambdaFreq: oldLambda, context: old).first,
                  let n = SwipeDecoder.expand(c.folded, limit: 1, lambdaFreq: newLambda, context: new).first
            else { return c }
            return SwipeCandidate(folded: c.folded, score: c.score - o.score + n.score)
        }
        return re.enumerated().sorted {
            $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset
        }.map(\.element)
    }

    static func curatedBonus(_ x: String?, _ c: String, _ n: String) -> Float {
        CuratedPairs.swipe(x, c, n) ? SwipeTyping.curatedBonus : 0
    }

    static func rightScore(_ lm: SyllableLM, prev: Int, cand: Int, next: Int,
                           weight: Float = rightWeight) -> Float {
        guard let ctx = lm.context(prev2: prev, prev1: cand) else { return 0 }
        return clampRight(weight * ctx.score(next))
    }

    private static func clampRight(_ v: Float) -> Float { max(rightFloor, min(rightCap, v)) }

    static func revise(_ scored: [SwipeWord], current: String, prev: String?, next: [SwipeWord],
                       lm: SyllableLM? = SyllableLM.shared, margin: Float = margin,
                       weight: Float = jointWeight) -> String? {
        guard let lm, scored.count >= 2, !next.isEmpty else { return nil }
        let prevId = prev.flatMap { SyllableLM.id(of: $0) } ?? -1
        let curCtx = SyllableLM.id(of: current).flatMap { lm.context(prev2: prevId, prev1: $0) }
        let nextIds = next.map { SyllableLM.id(of: $0.word) }
        var base = [Float](repeating: 0, count: next.count)
        for k in next.indices {
            var v = next[k].score
            if let curCtx, let id = nextIds[k] { v -= clampRight(weight * curCtx.score(id)) }
            base[k] = v
        }
        var cur: Float?
        var best: String?
        var bestScore = -Float.infinity
        for w in scored {
            guard let id = SyllableLM.id(of: w.word) else { continue }
            let ctx = lm.context(prev2: prevId, prev1: id)
            var nb = -Float.infinity
            for k in next.indices {
                var v = base[k]
                if let ctx, let nid = nextIds[k] { v += clampRight(weight * ctx.score(nid)) }
                if w.word != current { v += curatedBonus(prev, w.word, next[k].word) }
                if v > nb { nb = v }
            }
            let s = w.score + nb
            if w.word == current { cur = s }
            if s > bestScore { bestScore = s; best = w.word }
        }
        guard let cur, let best, best != current, bestScore - cur >= margin else { return nil }
        return best
    }

    static func revise(_ scored: [SwipeWord], current: String, prev: String?, next: String,
                       lm: SyllableLM? = SyllableLM.shared, margin: Float = margin,
                       weight: Float = rightWeight) -> String? {
        guard let lm, scored.count >= 2, let nextId = SyllableLM.id(of: next) else { return nil }
        let prevId = prev.flatMap { SyllableLM.id(of: $0) } ?? -1
        var cur: Float?
        var best: String?
        var bestScore = -Float.infinity
        for w in scored {
            guard let id = SyllableLM.id(of: w.word) else { continue }
            let s = w.score + rightScore(lm, prev: prevId, cand: id, next: nextId, weight: weight)
                + curatedBonus(prev, w.word, next)
            if w.word == current { cur = s }
            if s > bestScore { bestScore = s; best = w.word }
        }
        guard let cur, let best, best != current, bestScore - cur >= margin else { return nil }
        return best
    }

    struct Typed: Equatable {
        let word: String
        let scored: [SwipeWord]
        let sc: SwipeCase
        let prev: String?
    }

    struct TypedEdit: Equatable {
        let old: String
        let new: String
        let typed: String
        let boundary: String
        var tail: String { old + " " + typed + boundary }
        var replacement: String { new + " " + typed + boundary }
    }

    static func reviseTyped(_ p: Typed, typed: String, boundary: String, before: String?,
                            lm: SyllableLM? = SyllableLM.shared, margin: Float = typedMargin,
                            weight: Float = typedRightWeight,
                            learnedCase: ((String) -> String?)? = nil) -> TypedEdit? {
        guard !typed.isEmpty, let b0 = boundary.first, !b0.isLetter, !b0.isNumber, let before else { return nil }
        let e0 = TypedEdit(old: p.word, new: p.word, typed: typed, boundary: boundary)
        guard before.hasSuffix(e0.tail) else { return nil }
        if let c = before.dropLast(e0.tail.count).last, c.isLetter || c.isNumber { return nil }
        guard let new = revise(p.scored, current: p.word.lowercased(), prev: p.prev, next: typed.lowercased(),
                               lm: lm, margin: margin, weight: weight) else { return nil }
        let cased = p.sc.apply(new, proper: { DisplayCase.resolve($0, after: p.prev, learned: learnedCase) })
        return cased == p.word ? nil : TypedEdit(old: p.word, new: cased, typed: typed, boundary: boundary)
    }

    static func apply(_ e: TypedEdit, undo: Bool = false, proxy: TextProxyLike) -> Bool {
        let (from, to) = undo ? (e.replacement, e.tail) : (e.tail, e.replacement)
        guard proxy.contextBeforeInput?.hasSuffix(from) == true else { return false }
        for _ in 0..<from.count { proxy.deleteBackward() }
        proxy.insertText(to)
        return true
    }
}
