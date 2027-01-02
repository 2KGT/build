import Foundation

enum SwipeVocab {
    struct Entry {
        let word: String
        let freq: Int
        var sensitive = false
        var path: String? = nil
    }

    static let chat: [Entry] = [
        .init(word: "ko", freq: 150), .init(word: "đc", freq: 140), .init(word: "dc", freq: 120),
        .init(word: "ok", freq: 150), .init(word: "oke", freq: 100), .init(word: "okie", freq: 80),
        .init(word: "vs", freq: 110), .init(word: "mn", freq: 110), .init(word: "nma", freq: 100),
        .init(word: "ntn", freq: 110), .init(word: "nx", freq: 100), .init(word: "bt", freq: 110),
        .init(word: "ms", freq: 110), .init(word: "vd", freq: 80), .init(word: "ib", freq: 90),
        .init(word: "cmt", freq: 90), .init(word: "stt", freq: 70), .init(word: "kb", freq: 70),
        .init(word: "uk", freq: 90), .init(word: "haha", freq: 120), .init(word: "hihi", freq: 110),
        .init(word: "hehe", freq: 100), .init(word: "huhu", freq: 90), .init(word: "kaka", freq: 60),
        .init(word: "uhm", freq: 110),
    ]

    static let always: [Entry] = [.init(word: "nắc", freq: 140)]

    static let sensitiveFloor = 150

    static func sensitiveEntries(_ seed: [String: Int]) -> [Entry] {
        SensitiveWords.set.sorted { a, b in
            let fa = SwipeLexicon.fold(a), fb = SwipeLexicon.fold(b)
            if fa != fb { return fa < fb }
            let da = a.contains("đ"), db = b.contains("đ")
            if da != db { return da }
            return a < b
        }.map { Entry(word: $0, freq: min(max((seed[$0] ?? 0) * 51 / 10, 0), 255), sensitive: true) }
    }

    static let telexSkip: Set<String> = ["as", "is", "us", "of", "or", "if", "os"]

    static func telexPaths(_ w: String) -> (full: String?, family: String?) {
        let sc = Array(w.decomposedStringWithCanonicalMapping.unicodeScalars)
        guard let b = sc.first, "aeiouy".unicodeScalars.contains(b) else { return (nil, nil) }
        var horn = false, tone = ""
        for u in sc.dropFirst() {
            switch u.value {
            case 0x31B, 0x306: horn = true          // móc (ơ ư), trăng (ă)
            case 0x302: break                       // mũ: lặp chữ, gộp trên đường vuốt
            case 0x301: tone = "s"
            case 0x300: tone = "f"
            case 0x309: tone = "r"
            case 0x303: tone = "x"
            case 0x323: tone = "j"
            default: return (nil, nil)
            }
        }
        let stem = String(Character(b)) + (horn ? "w" : "")
        let full = stem + tone
        return (full.count >= 2 ? full : nil, horn && !tone.isEmpty ? stem : nil)
    }

    static let telexEntries: [Entry] = {
        let lex = SwipeLexicon.forms
        var out: [Entry] = []
        for v in ["a", "e", "i", "o", "u", "y"] {
            guard let f = SwipeLexicon.index(of: v) else { continue }
            for id in Int(lex.idStart[f])..<Int(lex.idStart[f + 1]) {
                let w = VNSuggest.display(id)
                let p = telexPaths(w)
                for path in [p.full, p.family] {
                    guard let path, !telexSkip.contains(path), SwipeLexicon.index(of: path) == nil else { continue }
                    out.append(Entry(word: w, freq: Int(VNLexicon2Data.freq(id)), path: path))
                }
            }
        }
        return out.sorted { a, b in
            if a.path != b.path { return a.path! < b.path! }
            if a.freq != b.freq { return a.freq > b.freq }
            return a.word < b.word
        }
    }()

    static let teencodeEntries: [Entry] = [Entry(word: "ẻ", freq: 140, path: "er")]

    static func entries(filter: Bool, teencode: Bool = false, shortcuts sc: [Entry] = []) -> [Entry] {
        let base = (filter ? chat + always : chat + always + sensitiveEntries(SeedData.unigrams)) + telexEntries
            + (teencode ? teencodeEntries : [])
        return sc.isEmpty ? base : base + sc.filter { !(filter && isSensitive($0.word.lowercased())) }
    }

    static let shortcutKeyFreq = 120
    static let shortcutWordFreq = 100
    static let shortcutMaxWords = 3
    static let shortcutMaxLen = 24
    static let shortcutCap = 500

    static func shortcutEntries(_ table: ShortcutTable,
                                isLexiconWord: (String) -> Bool = { lexiconFreq($0) >= 0 },
                                isEnglishWord: (String) -> Bool = { SwipeEnglish.contains($0) }) -> [Entry] {
        func swipeable(_ w: String) -> Bool {
            guard w.count >= 2, w.count <= shortcutMaxLen, w.allSatisfy({ $0.isLetter }) else { return false }
            return SwipeLexicon.fold(w).utf8.allSatisfy { $0 >= 97 && $0 <= 122 }
        }
        var keys: [String] = [], seen = Set<String>()
        for k in table.entries.keys where ShortcutTable.isWordKey(k) && k == k.lowercased() && swipeable(k) {
            keys.append(k); seen.insert(k)
        }
        keys.sort()
        var words = Set<String>()
        for v in table.entries.values {
            let parts = v.split(whereSeparator: { $0.isWhitespace })
            guard parts.count <= shortcutMaxWords else { continue }
            for p in parts {
                let w = String(p.drop(while: { !$0.isLetter }).reversed().drop(while: { !$0.isLetter }).reversed())
                    .precomposedStringWithCanonicalMapping
                let l = w.lowercased()
                guard swipeable(w), !seen.contains(l), !isLexiconWord(l), !isEnglishWord(l) else { continue }
                words.insert(w)
            }
        }
        var byLower: [String: String] = [:]
        for w in words.sorted() where byLower[w.lowercased()] == nil { byLower[w.lowercased()] = w }
        let ws = byLower.values.sorted()
        let out = keys.map { Entry(word: $0, freq: shortcutKeyFreq) } + ws.map { Entry(word: $0, freq: shortcutWordFreq) }
        return Array(out.prefix(shortcutCap))
    }

    nonisolated(unsafe) private static var shortcutStore: [Entry] = []
    nonisolated(unsafe) private static var shortcutSig: [String] = []

    static var shortcuts: [Entry] {
        lock.lock(); defer { lock.unlock() }
        return shortcutStore
    }

    @discardableResult
    static func setShortcuts(_ table: ShortcutTable?) -> Bool {
        let e = table.map { shortcutEntries($0) } ?? []
        let sig = e.map { "\($0.word)\t\($0.freq)" }
        lock.lock(); defer { lock.unlock() }
        guard sig != shortcutSig else { return false }
        shortcutStore = e; shortcutSig = sig
        cache.removeAll()
        return true
    }

    static func lexiconFreq(_ word: String) -> Int {
        guard let i = SwipeLexicon.index(of: SwipeLexicon.fold(word)) else { return -1 }
        let lex = SwipeLexicon.forms
        for id in Int(lex.idStart[i])..<Int(lex.idStart[i + 1]) where VNSuggest.display(id) == word {
            return Int(VNLexicon2Data.freq(id))
        }
        return -1
    }

    final class Vocab {
        let filter: Bool
        let forms: SwipeLexicon.Forms
        let words: [String: [SwipeWord]]
        private let extraIndex: [String: Int]

        init(filter: Bool, forms: SwipeLexicon.Forms, words: [String: [SwipeWord]], extraIndex: [String: Int]) {
            self.filter = filter; self.forms = forms; self.words = words; self.extraIndex = extraIndex
        }

        func index(of folded: String) -> Int? {
            SwipeLexicon.index(of: folded) ?? extraIndex[folded]
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var filterOn = true
    nonisolated(unsafe) private static var teenOn = false
    private struct Mode: Hashable { let filter: Bool; let teen: Bool }
    nonisolated(unsafe) private static var cache: [Mode: Vocab] = [:]
    private static var mode: Mode { Mode(filter: filterOn, teen: teenOn) }

    static var filterSensitive: Bool {
        get { lock.lock(); defer { lock.unlock() }; return filterOn }
        set { lock.lock(); filterOn = newValue; lock.unlock() }
    }

    static var teencode: Bool {
        get { lock.lock(); defer { lock.unlock() }; return teenOn }
        set { lock.lock(); teenOn = newValue; lock.unlock() }
    }

    static var current: Vocab {
        lock.lock(); defer { lock.unlock() }
        let m = mode
        if let v = cache[m] { return v }
        let v = build(filter: m.filter, teencode: m.teen, shortcuts: shortcutStore)   // đang giữ lock: KHÔNG gọi `shortcuts`
        cache[m] = v
        return v
    }

    static func purge(keepActive: Bool) {
        lock.lock(); defer { lock.unlock() }
        if keepActive { let m = mode; cache = cache.filter { $0.key == m } } else { cache.removeAll() }
    }

    static var cachedModes: Set<Bool> { lock.lock(); defer { lock.unlock() }; return Set(cache.keys.map(\.filter)) }

    static func isSensitive(_ word: String) -> Bool { SensitiveWords.set.contains(word) }

    static func build(filter: Bool, teencode: Bool = false, shortcuts: [Entry] = []) -> Vocab {
        let lex = SwipeLexicon.forms
        var words: [String: [SwipeWord]] = [:]
        for e in entries(filter: filter, teencode: teencode, shortcuts: shortcuts) {
            let f = e.path ?? SwipeLexicon.fold(e.word)
            let lf = e.path != nil || SwipeLexicon.index(of: f) == nil ? -1 : lexiconFreq(e.word)
            let fr = lf < 0 && e.sensitive ? max(e.freq, sensitiveFloor) : e.freq
            if lf >= fr { continue }
            if words[f]?.contains(where: { $0.word == e.word }) == true { continue }   // "ko" chat + khoá gõ tắt
            words[f, default: []].append(SwipeWord(word: e.word, score: Float(fr)))
        }
        let added = words.keys.filter { SwipeLexicon.index(of: $0) == nil }.sorted()
        let fc = lex.count
        let n = lex.idStart[fc]
        var keys = lex.keys
        var keyStart = lex.keyStart
        for a in added {
            var last: UInt8 = 255
            for b in a.utf8 {
                let k = b &- 97
                if k != last { keys.append(k); last = k }
            }
            keyStart.append(Int32(keys.count))
        }
        let forms = SwipeLexicon.Forms(
            folded: lex.folded + added,
            idStart: Array(lex.idStart.prefix(fc)) + Array(repeating: n, count: added.count + 1),
            freq: (lex.folded + added).enumerated().map { k, f in
                let ex = words[f]?.map { Int($0.score) }.max() ?? 0
                return UInt8(k < fc ? max(Int(lex.freq[k]), ex) : ex)
            },
            keys: keys, keyStart: keyStart)
        var extraIndex: [String: Int] = [:]
        for (k, a) in added.enumerated() { extraIndex[a] = fc + k }
        return Vocab(filter: filter, forms: forms, words: words, extraIndex: extraIndex)
    }
}
