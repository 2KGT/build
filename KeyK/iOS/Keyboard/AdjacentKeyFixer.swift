import Foundation

enum AdjacentKeyFixer {
    private static let rows: [(keys: [Character], offset: Double)] = [
        (Array("qwertyuiop"), 0), (Array("asdfghjkl"), 0.5), (Array("zxcvbnm"), 1.5),
    ]

    static let neighbors: [Character: [Character]] = neighborTable(rows)

    static let physicalNeighbors: [Character: [Character]] = neighborTable([
        (Array("qwertyuiop"), 0), (Array("asdfghjkl"), 0.25), (Array("zxcvbnm"), 0.75),
    ], diagonal: 0.8)

    private static func neighborTable(_ rows: [(keys: [Character], offset: Double)],
                                      diagonal: Double = 0.6) -> [Character: [Character]] {
        var pos: [Character: (row: Int, x: Double)] = [:]
        for (r, row) in rows.enumerated() {
            for (i, k) in row.keys.enumerated() { pos[k] = (r, row.offset + Double(i)) }
        }
        var out: [Character: [Character]] = [:]
        for (k, p) in pos {
            out[k] = pos.filter { other, q in
                other != k && ((q.row == p.row && abs(q.x - p.x) <= 1.01)
                    || (abs(q.row - p.row) == 1 && abs(q.x - p.x) <= diagonal))
            }.map(\.key).sorted()
        }
        return out
    }

    static func correction(raw: String,
                           compose: (String) -> String,
                           frequency: (String) -> Int?,
                           hasCompletion: (String) -> Bool) -> String? {
        let keys = Array(raw)
        guard (2...10).contains(keys.count),
              keys.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        let lower = keys.map { Character($0.lowercased()) }
        let current = compose(String(lower))
        if frequency(current) != nil || hasCompletion(current) { return nil }

        var best: (word: String, freq: Int)?
        func consider(_ cand: [Character]) {
            let w = compose(String(cand))
            guard w != current, let f = frequency(w) else { return }
            if best == nil || f > best!.freq { best = (w, f) }
        }
        var alive: [String: Bool] = [:]
        func isAlive(_ p: ArraySlice<Character>) -> Bool {
            let key = String(p)
            if let v = alive[key] { return v }
            let v = hasCompletion(stripTones(compose(key)))
            alive[key] = v
            return v
        }
        func firstDead(_ c: [Character], from: Int) -> Int {
            var k = from
            while k < c.count, isAlive(c[...k]) { k += 1 }
            return k
        }
        let dead0 = firstDead(lower, from: 0)
        let editable = lower.indices.filter { $0 <= dead0 }
        for i in editable where i + 1 < lower.count && lower[i] != lower[i + 1] {
            var c = lower; c.swapAt(i, i + 1); consider(c)
        }
        if best == nil {
            for i in editable {
                for n in neighbors[lower[i]] ?? [] { var c = lower; c[i] = n; consider(c) }
            }
        }
        if best == nil, lower.count <= 8 {
            for i in editable {
                for a in neighbors[lower[i]] ?? [] {
                    var ci = lower; ci[i] = a
                    let deadI = firstDead(ci, from: i)
                    guard deadI > i else { continue }        // sửa i vẫn chết ngay tại i
                    for j in lower.indices where j > i && j <= deadI {
                        for b in neighbors[lower[j]] ?? [] {
                            var c = ci; c[j] = b; consider(c)
                        }
                    }
                }
            }
        }
        guard var w = best?.word else { return nil }
        if keys.first?.isUppercase == true, let f = w.first {       // giữ hoa đầu câu
            w = f.uppercased() + w.dropFirst()
        }
        return w
    }

    static func toneSlipCorrection(raw: String, compose: (String) -> String,
                                   frequency: (String) -> Int?) -> String? {
        let keys = Array(raw)
        guard (3...10).contains(keys.count),
              keys.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        let lower = keys.map { Character($0.lowercased()) }
        let current = compose(String(lower))
        guard let curFreq = frequency(current) else { return nil }
        var best: String?
        var bestKey = -1
        for i in 1..<(lower.count - 1) {
            guard "sfrxj".contains(lower[i]), "aeiouyw".contains(lower[i - 1]) else { continue }
            for n in neighbors[lower[i]] ?? [] {
                var c = lower; c[i] = n
                let w = compose(String(c))
                guard w != current, let f = frequency(w) else { continue }
                let doubled = n == lower[i - 1] && "aeo".contains(n)
                guard f >= curFreq - (doubled ? 10 : 0) else { continue }
                let key = (doubled ? 1 << 16 : 0) + f
                if key > bestKey { best = w; bestKey = key }
            }
        }
        guard var w = best else { return nil }
        if keys[0].isUppercase, let f = w.first { w = f.uppercased() + w.dropFirst() }
        return w
    }

    struct Candidate: Equatable {
        let word: String
        let freq: Int
        let pos: Int
        let key: Character
        var deletion = false
    }

    static func oneEditCandidates(_ lower: String, compose: (String) -> String,
                                  frequency: (String) -> Int?,
                                  hasCompletion: (String) -> Bool,
                                  neighbors: [Character: [Character]] = neighbors) -> [Candidate] {
        let c0 = Array(lower)
        let current = compose(lower)
        var out: [Candidate] = []
        var k = 0
        while k < c0.count, hasCompletion(stripTones(compose(String(c0[...k])))) { k += 1 }
        for i in c0.indices where i <= k {
            for n in neighbors[c0[i]] ?? [] {
                var c = c0; c[i] = n
                let w = compose(String(c))
                guard w != current, let f = frequency(w) else { continue }
                out.append(Candidate(word: w, freq: f, pos: i, key: n))
            }
        }
        return out
    }

    static func keyPosition(_ c: Character) -> (row: Int, x: Double)? {
        for (r, row) in rows.enumerated() {
            if let i = row.keys.firstIndex(of: c) { return (r, row.offset + Double(i)) }
        }
        return nil
    }

    static func stripTones(_ s: String) -> String {
        let tones: Set<UInt32> = [0x300, 0x301, 0x303, 0x309, 0x323]
        var out = String.UnicodeScalarView()
        for u in s.decomposedStringWithCanonicalMapping.unicodeScalars where !tones.contains(u.value) {
            out.append(u)
        }
        return String(out).precomposedStringWithCanonicalMapping
    }

    final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var map: [String: String?] = [:]
        private let capacity: Int
        init(capacity: Int = 256) { self.capacity = capacity }

        func value(for raw: String, compute: () -> String?) -> String? {
            lock.lock()
            if let hit = map[raw] { lock.unlock(); return hit }
            lock.unlock()
            let v = compute()
            lock.lock()
            if map.count >= capacity { map.removeAll(keepingCapacity: true) }
            map[raw] = .some(v)
            lock.unlock()
            return v
        }
        var count: Int { lock.lock(); defer { lock.unlock() }; return map.count }
    }

    #if canImport(UIKit)   // EngineBridge chỉ có ở bàn phím iOS
    static func lexiconCorrection(raw: String, bridge: EngineBridge) -> String? {
        bridge.adjacentFixCache.value(for: raw) {
            correction(raw: raw,
                       compose: { bridge.composeTrial($0) },
                       frequency: { VNSuggest.frequency(of: $0) },
                       hasCompletion: { !VNSuggest.matches($0, poolLimit: 1).isEmpty })
        }
    }

    static func lexiconToneSlip(raw: String, bridge: EngineBridge) -> String? {
        guard !bridge.vniMode else { return nil }
        return bridge.adjacentFixCache.value(for: "\u{1}" + raw) {
            toneSlipCorrection(raw: raw, compose: { bridge.composeTrial($0) },
                               frequency: { VNSuggest.frequency(of: $0) })
        }
    }
    #endif
}
