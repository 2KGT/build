import Foundation

enum VNSuggest {

    struct Match: Equatable {
        let word: String
        let freq: Int
        var id: Int = -1
    }

    private static let decomposeTable: [Character: (base: UInt8, attr: UInt8)] = {
        var m: [Character: (UInt8, UInt8)] = [:]
        let bases: [(Character, [Character?])] = [
            ("a", ["a", "â", "ă"]),
            ("e", ["e", "ê", nil]),
            ("o", ["o", "ô", "ơ"]),
            ("u", ["u", nil, "ư"]),
            ("i", ["i", nil, nil]),
            ("y", ["y", nil, nil]),
        ]
        let tones: [Character] = ["\u{301}", "\u{300}", "\u{309}", "\u{303}", "\u{323}"]
        for (base, variants) in bases {
            for (q, v) in variants.enumerated() {
                guard let v else { continue }
                m[v] = (UInt8(base.asciiValue!), UInt8(q << 3))
                for (t, mark) in tones.enumerated() {
                    let composed = String(v) + String(mark)
                    let nfc = composed.precomposedStringWithCanonicalMapping
                    if let ch = nfc.count == 1 ? nfc.first : nil {
                        m[ch] = (UInt8(base.asciiValue!), UInt8(q << 3 | (t + 1)))
                    }
                }
            }
        }
        m["đ"] = (UInt8(ascii: "d"), UInt8(3 << 3))
        for scalar in UInt8(ascii: "a")...UInt8(ascii: "z") {
            let ch = Character(UnicodeScalar(scalar))
            if m[ch] == nil { m[ch] = (scalar, 0) }
        }
        return m
    }()

    private static let offsets: [UInt32] = VNLexicon2Data.offsets
    private static let dispOffsets: [UInt32] = VNLexicon2Data.dispOffsets

    private static func foldedEntry(_ id: Int) -> Data {
        VNLexicon2Data.foldedSlice(Int(offsets[id]), Int(offsets[id + 1]))
    }

    static func display(_ id: Int) -> String {
        let lo = Int(id == 0 ? 0 : dispOffsets[id])
        let hi = Int(dispOffsets[id + 1])
        return String(decoding: VNLexicon2Data.displaySlice(lo, hi), as: UTF8.self)
    }

    private static func decompose(_ s: String) -> [(base: UInt8, attr: UInt8)]? {
        var out: [(UInt8, UInt8)] = []
        out.reserveCapacity(s.count)
        for ch in s.precomposedStringWithCanonicalMapping.lowercased() {
            guard let d = decomposeTable[ch] else { return nil }
            out.append(d)
        }
        return out.isEmpty ? nil : out
    }

    static func matches(_ typed: String, poolLimit: Int = 24,
                        excluding: String = "") -> [Match] {
        guard let dec = decompose(typed) else { return [] }
        let prefix = dec.map { $0.base }
        let excludingLower = excluding.lowercased()

        let ids: [Int]
        if prefix.count == 1 {
            ids = VNLexicon2Data.firstCharTop[Character(UnicodeScalar(prefix[0]))] ?? []
        } else {
            ids = Array(range(ofFoldedPrefix: prefix))
        }

        var pool: [(Int, Int)] = []   // (freq, id)
        for id in ids {
            let f = foldedEntry(id)
            guard f.count >= prefix.count else { continue }
            var ok = true
            let attrBase = Int(offsets[id])
            for (i, (b, a)) in dec.enumerated() {
                let fi = f.index(f.startIndex, offsetBy: i)
                if f[fi] != b { ok = false; break }
                let cand = VNLexicon2Data.attr(attrBase + i)
                let q = a >> 3, t = a & 7
                if q != 0 && q != cand >> 3 { ok = false; break }
                if t != 0 && t != cand & 7 { ok = false; break }
            }
            guard ok else { continue }
            pool.append((Int(VNLexicon2Data.freq(id)), id))
        }
        pool.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
        var out: [Match] = []
        for (f, id) in pool {
            let w = display(id)
            if w == excludingLower { continue }
            out.append(Match(word: w, freq: f, id: id))
            if out.count >= poolLimit { break }
        }
        return out
    }

    static func contains(_ word: String) -> Bool {
        guard let dec = decompose(word) else { return false }
        let prefix = dec.map { $0.base }
        for id in range(ofFoldedPrefix: prefix) {
            let f = foldedEntry(id)
            guard f.count == prefix.count else { continue }
            if display(id) == word.lowercased() { return true }
        }
        return false
    }

    static func lexiconId(of word: String) -> Int? {
        let w = SyllableLM.normalize(word)
        guard let dec = decompose(w) else { return nil }
        let prefix = dec.map { $0.base }
        for id in range(ofFoldedPrefix: prefix) {
            guard foldedEntry(id).count == prefix.count else { continue }
            if display(id) == w { return id }
        }
        return nil
    }

    static func freq(id: Int) -> Int { Int(VNLexicon2Data.freq(id)) }

    static func frequency(of word: String) -> Int? {
        guard let dec = decompose(word) else { return nil }
        let prefix = dec.map { $0.base }
        let w = word.lowercased()
        for id in range(ofFoldedPrefix: prefix) {
            guard foldedEntry(id).count == prefix.count else { continue }
            if display(id) == w { return Int(VNLexicon2Data.freq(id)) }
        }
        return nil
    }

    private static func range(ofFoldedPrefix prefix: [UInt8]) -> Range<Int> {
        func cmp(_ id: Int) -> Int {
            let f = foldedEntry(id)
            var i = f.startIndex
            for p in prefix {
                if i == f.endIndex { return -1 }          // entry ngắn hơn prefix
                if f[i] != p { return f[i] < p ? -1 : 1 }
                i = f.index(after: i)
            }
            return 0
        }
        var lo = 0, hi = VNLexicon2Data.count
        while lo < hi {                                   // lower bound
            let mid = (lo + hi) / 2
            if cmp(mid) < 0 { lo = mid + 1 } else { hi = mid }
        }
        let start = lo
        hi = VNLexicon2Data.count
        while lo < hi {                                   // upper bound
            let mid = (lo + hi) / 2
            if cmp(mid) <= 0 { lo = mid + 1 } else { hi = mid }
        }
        return start..<lo
    }
}
