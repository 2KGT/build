public struct RetroCorrection: Equatable {
    public let backspaces: Int
    public let expected: String
    public let insert: String
    public let words: Int
    public var flipBack: Bool = false
}

struct RetroWord: Equatable {
    var raw: String
    var shown: String
    var english: Bool
    var candidate: Bool
    var cls: UInt8
    var gap: Int
    var leftNonEnglish: Bool
    var gateBit: UInt8 = 0
    var predBits: UInt8 = 0
    var strong: Bool = false
    var byFrequency: Bool = false
    var alt: String = ""
}

enum RetroEnglish {
    static let classLetters: [Character] = ["P", "O", "D", "B", "R", "C", "X"]
    static let clsP: UInt8 = 1 << 0, clsO: UInt8 = 1 << 1, clsD: UInt8 = 1 << 2
    static let clsB: UInt8 = 1 << 3, clsR: UInt8 = 1 << 4, clsC: UInt8 = 1 << 5, clsX: UInt8 = 1 << 6
    static let anchorMask: UInt8 = clsP | clsD | clsR | clsC

    static let historyCapacity = 6
    static let window = 3
    static let maxGap = 2
    static let maxWordLength = EnglishContextWords.maxLength

    static func isCandidateRaw(_ w: String) -> Bool {
        EnglishCollisions.words.contains(w) || EnglishContextWords.words.contains(w)
            || EnglishContextWords.runKeepers.contains(w)
            || w == "was" || w == "wow" || w == "yes" || w == "queue" || w == "away"
    }

    static func classBits(_ w: String) -> UInt8 { EnglishContextWords.retroClasses[w] ?? 0 }

    static func pairAllowed(_ l: UInt8, _ r: UInt8) -> Bool {
        if l == 0 { return true }
        if l & (clsO | clsB | clsC) != 0 { return true }
        if l & clsP != 0, r == 0 || r & clsB != 0 { return true }
        if l & clsD != 0, r == 0 { return true }
        if l & clsR != 0, r == 0 || r & (clsD | clsP | clsO) != 0 { return true }
        return false
    }

    static func isStrongRaw(_ w: String) -> Bool {
        var w = w
        return w.withUTF8 { b in
            guard let sc = EnglishFrequency.scores(b, count: b.count) else { return false }
            return sc.vn == 0 && sc.en >= EnglishFrequency.strongMin
        }
    }

    static func plan(_ h: [RetroWord]) -> [Int]? {
        let n = h.count
        guard n >= 2, h[n - 1].english, h[n - 1].gap > 0 else { return nil }
        let strongEnd = !h[n - 2].english
        guard !strongEnd || h[n - 1].strong else { return nil }
        var s = strongEnd ? n - 1 : n - 2
        while s > 0, h[s].gap > 0, h[s - 1].english { s -= 1 }
        var lo = s
        var k = 0
        while k < window, lo > 0, h[lo].gap > 0, h[lo - 1].candidate || h[lo - 1].english {
            lo -= 1; k += 1
        }
        guard lo < s else { return nil }
        for a in lo..<s {
            var picks: [Int] = []
            for i in a..<s where h[i].candidate { picks.append(i) }
            guard !picks.isEmpty, !strongEnd || picks.count >= 2, anchors(h, a, picks) else { continue }
            var ok = true
            for i in a..<s where !pairAllowed(h[i].cls, h[i + 1].cls) { ok = false; break }
            for i in picks where h[i].gateBit != 0 {
                if i == a || h[i - 1].predBits & h[i].gateBit == 0 { ok = false; break }
            }
            guard ok else { continue }
            if h[a].candidate, leftIsNonEnglish(h, a), picks.count < 2 { continue }
            return picks
        }
        return nil
    }

    private static func anchors(_ h: [RetroWord], _ a: Int, _ picks: [Int]) -> Bool {
        let w = h[a]
        if w.cls & anchorMask != 0 { return true }
        if w.candidate, w.cls & clsB != 0, a + 1 < h.count, h[a + 1].cls & clsP != 0,
           !hasContiguousLeft(h, a) { return true }
        if w.english, !w.candidate,
           picks.allSatisfy({ h[$0].cls & clsB != 0 && h[$0].cls & clsX == 0 }) { return true }
        return false
    }

    private static func hasContiguousLeft(_ h: [RetroWord], _ a: Int) -> Bool { h[a].gap > 0 }

    private static func leftIsNonEnglish(_ h: [RetroWord], _ a: Int) -> Bool {
        guard h[a].gap > 0 else { return false }
        if a > 0 { return !h[a - 1].english }
        return h[a].leftNonEnglish
    }

    static func correction(_ h: [RetroWord], _ picks: [Int], flipBack: Bool = false) -> RetroCorrection? {
        guard let first = picks.first else { return nil }
        var expected = String.UnicodeScalarView()
        var insert = String.UnicodeScalarView()
        for i in first..<h.count {
            if i > first {
                for _ in 0..<h[i].gap { expected.append(" "); insert.append(" ") }
            }
            expected.append(contentsOf: h[i].shown.unicodeScalars)
            let target = picks.contains(i) ? (flipBack ? h[i].alt : h[i].raw) : h[i].shown
            insert.append(contentsOf: target.unicodeScalars)
        }
        var e = Array(expected), r = Array(insert)
        var lcp = 0
        while lcp < e.count, lcp < r.count, e[lcp] == r[lcp] { lcp += 1 }
        e.removeFirst(lcp); r.removeFirst(lcp)
        var es = String.UnicodeScalarView(), rs = String.UnicodeScalarView()
        es.append(contentsOf: e); rs.append(contentsOf: r)
        return RetroCorrection(backspaces: e.count, expected: String(es), insert: String(rs),
                               words: picks.count, flipBack: flipBack)
    }
}
