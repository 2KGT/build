import Foundation

enum LearnedPhrases {
    static let minPair = 3
    static let minShare = 0.2
    static let minExt = 2
    static let extShare = 0.6
    static let extKeep = 0.5
    static let maxParts = 4
    static let maxHeads = 4
    static let nextPerHead = 2

    typealias Count = (word: String, count: Int)

    struct Source {
        let after: (String) -> [Count]
        let after2: (String, String) -> [Count]
    }

    static func heads(_ typed: String, pool: [String]) -> [String] {
        var out: [String] = []
        for w in [typed] + pool {
            if out.count == maxHeads { break }
            let k = w.lowercased()
            if !k.isEmpty && !out.contains(k) { out.append(k) }
        }
        return out
    }

    static func build(_ heads: [String], src: Source, limit: Int, prev: String? = nil, prev2: String? = nil,
                      allowed: (String, String?, String?) -> Bool = { _, _, _ in true }) -> [PhraseSuggest.Phrase] {
        guard limit > 0 else { return [] }
        let prevLow = prev?.lowercased()
        var out: [PhraseSuggest.Phrase] = []
        for h in heads {
            let row = src.after(h)
            if row.isEmpty || !allowed(h, prevLow, prev2) { continue }
            let total = row.reduce(0) { $0 + $1.count }
            var taken = 0
            for n in ranked(row) {
                if taken == nextPerHead || n.count < minPair || Double(n.count) < minShare * Double(total) { break }
                if n.word == h || !allowed(n.word, h, prevLow) { continue }
                var parts = [h, n.word]
                var link = n.count
                while parts.count < maxParts {
                    let ext = src.after2(parts[parts.count - 2], parts[parts.count - 1])
                    guard let top = ranked(ext).first else { break }
                    let sum = ext.reduce(0) { $0 + $1.count }
                    if top.count < minExt || Double(top.count) < extShare * Double(sum) || Double(top.count) < extKeep * Double(link) { break }
                    if parts.contains(top.word) || !allowed(top.word, parts[parts.count - 1], parts[parts.count - 2]) { break }
                    parts.append(top.word); link = top.count
                }
                out.append(PhraseSuggest.Phrase(parts: parts, score: Double(n.count)))
                taken += 1
            }
        }
        let sorted = out.enumerated().sorted { a, b in
            a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
        }.map(\.element)
        var seen = Set<String>(), res: [PhraseSuggest.Phrase] = []
        for p in sorted where seen.insert(p.text).inserted {
            res.append(p)
            if res.count == limit { break }
        }
        return res
    }

    private static func ranked(_ row: [Count]) -> [Count] {
        row.sorted { a, b in
            a.count != b.count ? a.count > b.count : a.word.utf16.lexicographicallyPrecedes(b.word.utf16)
        }
    }

    static func combine(_ learned: [PhraseSuggest.Phrase], fixed: [PhraseSuggest.Phrase], limit: Int) -> [PhraseSuggest.Phrase] {
        if learned.isEmpty { return fixed }
        var seen = Set<String>()
        return Array((learned + fixed).filter { seen.insert($0.text).inserted }.prefix(limit))
    }
}

extension UserLangModel {
    func learnedSource(seed: [String: Int]) -> LearnedPhrases.Source {
        LearnedPhrases.Source(
            after: { [unowned self] h in self.learnedCounts(after: h) { seed[SeedPairs.key(h, $0)] ?? 0 } },
            after2: { [unowned self] a, b in self.learnedCounts(after: a, b) })
    }
}

enum SeedPairs {
    private static let lock = NSLock()
    private static var map: [String: Int]?

    static func key(_ a: String, _ b: String) -> String { a + UserLangModel.sep + b }

    static func warm(load: () -> [(String, String, Int)] = { SeedData.bigrams }) {
        lock.lock(); let have = map != nil; lock.unlock()
        if have { return }
        var m: [String: Int] = [:]
        for (a, b, c) in load() { m[key(a, b)] = c }
        lock.lock(); if map == nil { map = m }; lock.unlock()
    }

    static var ifLoaded: [String: Int]? { lock.lock(); defer { lock.unlock() }; return map }

    static func setForTest(_ m: [String: Int]?) { lock.lock(); map = m; lock.unlock() }
}
