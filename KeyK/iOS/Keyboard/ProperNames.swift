import Foundation

enum ProperNames {
    static let strongLimit = 2
    static let minPrefix = 2

    struct Match: Equatable {
        let name: String
        let context: [String]
        let strong: Bool
    }

    struct Syl: Equatable {
        let fold: String
        let base: String
        let tone: Int
        var plain: Bool { fold == base && tone == 0 }
    }

    struct Entry {
        let name: String
        let category: String
        let syls: [Syl]
    }

    private final class Index {
        let entries: [Entry]
        let byFirst: [String: [Int]]
        let byTwo: [String: [Int]]
        init(entries: [Entry], byFirst: [String: [Int]], byTwo: [String: [Int]]) {
            self.entries = entries; self.byFirst = byFirst; self.byTwo = byTwo
        }
    }

    private static let lock = NSLock()
    private static var index: Index?

    static var isLoaded: Bool { lock.lock(); defer { lock.unlock() }; return index != nil }

    static func unloadForTest() { lock.lock(); index = nil; lock.unlock() }

    static func entries() -> [Entry] { load().entries }

    private static func load() -> Index {
        lock.lock(); defer { lock.unlock() }
        if let ix = index { return ix }
        let entries = parse(ProperNamesData.text)
        var first: [String: [Int]] = [:]
        var two: [String: [Int]] = [:]
        first.reserveCapacity(entries.count * 2)
        for (i, e) in entries.enumerated() {
            first[e.syls[0].fold, default: []].append(i)
            if e.syls.count >= 3 { two[e.syls[0].fold + " " + e.syls[1].fold, default: []].append(i) }
        }
        let ix = Index(entries: entries, byFirst: first, byTwo: two)
        index = ix
        return ix
    }

    static func parse(_ text: String) -> [Entry] {
        var out: [Entry] = []
        out.reserveCapacity(512)
        var cat = ""
        for sub in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(sub)
            if line.hasPrefix("#") { continue }
            if line.hasPrefix("@") { cat = String(line.dropFirst()); continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
            if parts.count < 2 { continue }
            out.append(Entry(name: line, category: cat, syls: parts.map(syl)))
        }
        return out
    }

    static func syl(_ w: String) -> Syl {
        var base = String.UnicodeScalarView()
        var fold = String.UnicodeScalarView()
        var tone = 0
        for u in w.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            let t = toneOf(u.value)
            if t > 0 { tone = t; continue }
            base.append(u)
            if u.properties.generalCategory == .nonspacingMark { continue }
            fold.append(u == "đ" ? "d" : u)
        }
        return Syl(fold: String(fold), base: String(base).precomposedStringWithCanonicalMapping, tone: tone)
    }

    private static func toneOf(_ v: UInt32) -> Int {
        switch v {
        case 0x301: return 1
        case 0x300: return 2
        case 0x309: return 3
        case 0x303: return 4
        case 0x323: return 5
        default: return 0
        }
    }

    private static func same(_ s: Syl, _ t: Syl) -> Bool {
        t.plain ? s.fold == t.fold : (s.base == t.base && s.tone == t.tone)
    }

    private static func exact(_ s: Syl, _ t: Syl) -> Bool { s.base == t.base && s.tone == t.tone }

    private static func prefix(_ s: Syl, _ t: Syl) -> Bool {
        t.plain ? s.fold.hasPrefix(t.fold) : (s.base.hasPrefix(t.base) && (t.tone == 0 || s.tone == t.tone))
    }

    private static func word(_ w: String?) -> String? {
        guard let w, !w.isEmpty, !w.contains(" ") else { return nil }
        return w
    }

    static func lookup(_ typed: String, prev: String?, prev2: String?) -> [Match] {
        if typed.isEmpty || typed.contains(" ") { return [] }
        let ix = load()
        let t = syl(typed)
        if t.fold.isEmpty { return [] }
        var strong: [Match] = []
        var weak: Match?
        let w1 = word(prev)
        let w2 = w1 == nil ? nil : word(prev2)
        let p1 = w1.map(syl)
        let p2 = w2.map(syl)
        func has(_ name: String) -> Bool { strong.contains { $0.name == name } || weak?.name == name }
        if let p1, let p2, let w1, let w2, let list = ix.byTwo[p2.fold + " " + p1.fold] {
            for i in list {
                if strong.count >= strongLimit { break }
                let e = ix.entries[i]
                if same(e.syls[0], p2) && same(e.syls[1], p1) && prefix(e.syls[2], t) && !has(e.name) {
                    strong.append(Match(name: e.name, context: [w2, w1], strong: true))
                }
            }
        }
        if let p1, let w1, let list = ix.byFirst[p1.fold] {
            var partial: Int?
            var partials = 0
            for i in list {
                let e = ix.entries[i]
                if !same(e.syls[0], p1) || has(e.name) { continue }
                if same(e.syls[1], t) {
                    if strong.count < strongLimit { strong.append(Match(name: e.name, context: [w1], strong: true)) }
                } else if prefix(e.syls[1], t) {
                    if partial == nil { partial = i }
                    partials += 1
                }
            }
            if let i = partial {
                let name = ix.entries[i].name
                if partials == 1 && t.fold.count >= minPrefix && strong.count < strongLimit {
                    strong.append(Match(name: name, context: [w1], strong: true))
                } else if weak == nil {
                    weak = Match(name: name, context: [w1], strong: false)
                }
            }
        }
        if weak == nil && strong.isEmpty, let list = ix.byFirst[t.fold] {
            for i in list where exact(ix.entries[i].syls[0], t) {
                weak = Match(name: ix.entries[i].name, context: [], strong: false)
                break
            }
        }
        if let weak { return strong + [weak] }
        return strong
    }

    static func place(_ words: [String], front: [String], back: [String]) -> [String] {
        let merged = PhraseSuggest.merge(words, phrases: front)
        if back.isEmpty { return merged }
        var seen = Set(merged.map { $0.lowercased() })
        let add = back.filter { seen.insert($0.lowercased()).inserted }
        return add.isEmpty ? merged : merged + add
    }
}
