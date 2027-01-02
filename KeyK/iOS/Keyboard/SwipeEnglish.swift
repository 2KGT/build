import Foundation
import TelexCore

enum SwipeLang: UInt8, Equatable { case vi, en }

enum SwipeEnglish {
    final class Lexicon {
        struct SwipeTables {
            let keys: [UInt8]
            let keyStart: [Int32]
            let order: [Int32]
            let bucketStart: [Int32]
        }

        private let storage: NSData
        private let bytes: UnsafePointer<UInt8>
        private let offsets: [UInt32]
        let freq: [UInt8]
        var count: Int { offsets.count }

        private let lock = NSLock()
        private var swipeTables: SwipeTables?

        private init(storage: NSData, bytes: UnsafePointer<UInt8>, offsets: [UInt32], freq: [UInt8]) {
            self.storage = storage
            self.bytes = bytes
            self.offsets = offsets
            self.freq = freq
        }

        private static let emptyByte: UnsafeMutablePointer<UInt8> = {
            let p = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
            p.initialize(to: 0)
            return p
        }()
        static let empty = Lexicon(storage: NSData(), bytes: UnsafePointer(emptyByte), offsets: [], freq: [])

        static func make(_ d: NSData) -> Lexicon? {
            let total = d.length
            guard total >= 8 else { return nil }
            let b = d.bytes.assumingMemoryBound(to: UInt8.self)
            guard b[0] == 0x56, b[1] == 0x54, b[2] == 0x45, b[3] == 0x31 else { return nil }
            let n = Int(b[4]) | Int(b[5]) << 8 | Int(b[6]) << 16 | Int(b[7]) << 24
            var offsets = [UInt32](), freq = [UInt8]()
            offsets.reserveCapacity(n); freq.reserveCapacity(n)
            var p = 8
            for _ in 0..<n {
                guard p + 2 <= total else { return nil }
                let len = Int(b[p])
                guard len > 0, p + 2 + len <= total else { return nil }
                for j in (p + 2)..<(p + 2 + len) where b[j] &- 97 >= 26 { return nil }
                offsets.append(UInt32(p))
                freq.append(b[p + 1])
                p += 2 + len
            }
            return Lexicon(storage: d, bytes: b, offsets: offsets, freq: freq)
        }

        @inline(__always) private func span(_ i: Int) -> (start: Int, len: Int) {
            let p = Int(offsets[i])
            return (p + 2, Int(bytes[p]))
        }

        func word(_ i: Int) -> String {
            let s = span(i)
            return String(decoding: UnsafeBufferPointer(start: bytes + s.start, count: s.len), as: UTF8.self)
        }

        func withWordBytes<R>(_ i: Int, _ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R {
            let s = span(i)
            return try body(UnsafeBufferPointer(start: bytes + s.start, count: s.len))
        }

        func wordLength(_ i: Int) -> Int { span(i).len }

        func allWords() -> [String] { (0..<count).map(word) }

        @inline(__always) func compare(_ i: Int, _ key: UnsafeBufferPointer<UInt8>) -> Int {
            let s = span(i)
            let m = min(s.len, key.count)
            for k in 0..<m {
                let a = bytes[s.start + k], c = key[k]
                if a != c { return a < c ? -1 : 1 }
            }
            return s.len - key.count
        }

        func lowerBound(_ key: UnsafeBufferPointer<UInt8>) -> Int {
            var lo = 0, hi = count
            while lo < hi {
                let mid = (lo + hi) / 2
                if compare(mid, key) < 0 { lo = mid + 1 } else { hi = mid }
            }
            return lo
        }

        @inline(__always) func hasPrefix(_ i: Int, _ key: UnsafeBufferPointer<UInt8>) -> Bool {
            let s = span(i)
            guard s.len >= key.count else { return false }
            for k in 0..<key.count where bytes[s.start + k] != key[k] { return false }
            return true
        }

        var swipe: SwipeTables {
            lock.lock(); defer { lock.unlock() }
            if let t = swipeTables { return t }
            let t = buildSwipeTables()
            swipeTables = t
            return t
        }

        var hasSwipeTables: Bool {
            lock.lock(); defer { lock.unlock() }
            return swipeTables != nil
        }

        private func buildSwipeTables() -> SwipeTables {
            let n = count
            var keys: [UInt8] = [], keyStart: [Int32] = [0]
            keyStart.reserveCapacity(n + 1)
            var first = [Int](repeating: 0, count: n), last = first
            for i in 0..<n {
                let s = span(i)
                var prev: UInt8 = 255
                for j in s.start..<(s.start + s.len) {
                    let k = bytes[j] &- 97
                    if k != prev { keys.append(k); prev = k }
                }
                first[i] = Int(keys[Int(keyStart[i])]); last[i] = Int(keys[keys.count - 1])
                keyStart.append(Int32(keys.count))
            }
            var bucketStart = [Int32](repeating: 0, count: 677)
            for i in 0..<n { bucketStart[first[i] * 26 + last[i] + 1] += 1 }
            for bk in 0..<676 { bucketStart[bk + 1] += bucketStart[bk] }
            var fill = Array(bucketStart[0..<676])
            var order = [Int32](repeating: 0, count: n)
            for i in 0..<n {
                let bk = first[i] * 26 + last[i]
                order[Int(fill[bk])] = Int32(i); fill[bk] += 1
            }
            return SwipeTables(keys: keys, keyStart: keyStart, order: order, bucketStart: bucketStart)
        }
    }

    private static let loadLock = NSLock()
    private static var loaded: Lexicon?
    private static var topCache: [String]?

    static var lexicon: Lexicon {
        loadLock.lock(); defer { loadLock.unlock() }
        if let l = loaded { return l }
        #if DEBUG
        debugLoads += 1
        #if !os(Linux)
        if Thread.isMainThread { debugMainThreadLoads += 1 }
        #endif
        #endif
        let l = load()
        loaded = l
        return l
    }

    static var lexiconIfLoaded: Lexicon? {
        guard loadLock.try() else { return nil }    // đang nạp ở luồng khác
        let l = loaded
        loadLock.unlock()
        if l == nil { warmUp() }
        return l
    }

    static func warmUp() {
        #if os(Linux)
        _ = top
        #else
        warmFlagLock.lock()
        let schedule = !warmScheduled
        if schedule { warmScheduled = true }
        warmFlagLock.unlock()
        guard schedule else { return }
        #if DEBUG
        debugWarmSchedules += 1
        #endif
        DispatchQueue.global(qos: .utility).async {
            _ = top
            warmFlagLock.lock(); warmScheduled = false; warmFlagLock.unlock()
        }
        #endif
    }
    #if !os(Linux)
    private static let warmFlagLock = NSLock()
    private static var warmScheduled = false
    #endif

    #if DEBUG
    static var debugLoads = 0
    static var debugMainThreadLoads = 0
    static var debugWarmSchedules = 0
    static var debugWarmPending: Bool {
        #if os(Linux)
        return false
        #else
        warmFlagLock.lock(); defer { warmFlagLock.unlock() }
        return warmScheduled
        #endif
    }
    static var debugIsLoaded: Bool {
        loadLock.lock(); defer { loadLock.unlock() }
        return loaded != nil
    }
    static func debugUnload() {
        loadLock.lock(); defer { loadLock.unlock() }
        loaded = nil; topCache = nil
    }
    #endif

    private static func load() -> Lexicon {
        #if KEYK_CLI   // công cụ văn bản Linux (linux/engine-capi: keyk-text-tool)
        let url = VTDataFile.url("enlexicon.bin")
        #else
        final class BundleToken {}
        let url = VTBundleResource.url("enlexicon", "bin", anchor: BundleToken.self)
        #endif
        guard let url, let d = try? NSData(contentsOf: url, options: .alwaysMapped) else { return .empty }
        return Lexicon.make(d) ?? .empty
    }

    static func parse(_ d: Data) -> Lexicon? { Lexicon.make(NSData(data: d)) }

    static func index(of word: String) -> Int? { index(of: word, in: lexicon) }

    static func contains(_ word: String) -> Bool { index(of: word) != nil }

    static func containsIfLoaded(_ word: String) -> Bool? {
        lexiconIfLoaded.map { index(of: word, in: $0) != nil }
    }

    static func index(of word: String, in lex: Lexicon) -> Int? {
        var w = word
        return w.withUTF8 { key -> Int? in
            if key.contains(where: { $0 >= 0x80 }) { return nil }
            let lo = lex.lowerBound(key)
            return lo < lex.count && lex.compare(lo, key) == 0 ? lo : nil
        }
    }

    static func completions(_ typed: String, limit: Int = 24, in lex: Lexicon = lexicon) -> [VNSuggest.Match] {
        var low = typed.lowercased()
        guard !low.isEmpty, limit > 0,
              low.unicodeScalars.allSatisfy({ $0.value >= 97 && $0.value <= 122 }) else { return [] }
        var hits = low.withUTF8 { key -> [(f: UInt8, i: Int)] in
            var hits: [(f: UInt8, i: Int)] = []
            var i = lex.lowerBound(key)
            while i < lex.count, lex.hasPrefix(i, key) {
                if lex.wordLength(i) != key.count { hits.append((lex.freq[i], i)) }
                i += 1
            }
            return hits
        }
        hits.sort { $0.f != $1.f ? $0.f > $1.f : $0.i < $1.i }
        return hits.prefix(limit).map { VNSuggest.Match(word: matchCase(lex.word($0.i), typed), freq: Int($0.f)) }
    }

    static func topWords(limit: Int, in lex: Lexicon = lexicon) -> [String] {
        guard limit > 0 else { return [] }
        return lex.freq.indices.sorted { lex.freq[$0] != lex.freq[$1] ? lex.freq[$0] > lex.freq[$1] : $0 < $1 }
            .prefix(limit).map { lex.word($0) }
    }

    static var top: [String] {
        loadLock.lock()
        if let t = topCache { loadLock.unlock(); return t }
        loadLock.unlock()
        let t = topWords(limit: 12)
        loadLock.lock(); topCache = t; loadLock.unlock()
        return t
    }

    static var topIfLoaded: [String]? {
        guard loadLock.try() else { return nil }
        let t = topCache
        loadLock.unlock()
        if t == nil { warmUp() }
        return t
    }

    static func matchCase(_ w: String, _ typed: String) -> String {
        guard let f = typed.first, f.isUppercase else { return w }
        if typed.count > 1, typed.allSatisfy({ $0.isUppercase }) { return w.uppercased() }
        return w.prefix(1).uppercased() + w.dropFirst()
    }
}

struct SwipeEnglishPrior: Equatable {
    var bias: Float
    var margin: Float
}

enum SwipeLangContext {
    enum Kind: Equatable { case vi, en, neutral }

    static let defaultPrior = SwipeEnglishPrior(bias: -0.9, margin: 0.3)
    static let englishPrior = SwipeEnglishPrior(bias: 0.2, margin: 0)
    static let onlyEnglishPrior = SwipeEnglishPrior(bias: 4, margin: 0)

    static func classify(_ word: String?, swipedEnglish: Bool = false) -> Kind {
        guard let raw = word, !raw.isEmpty else { return .neutral }
        if swipedEnglish { return .en }
        let w = raw.lowercased()
        guard w.unicodeScalars.allSatisfy({ $0.value >= 97 && $0.value <= 122 }) else {
            return w.unicodeScalars.contains { $0.value > 127 } ? .vi : .neutral
        }
        if EnglishContextLookup.isNeutralLoanword(w) { return .neutral }
        if EnglishContextLookup.opensEnglishRun(w) { return .en }
        let vnForm = SwipeLexicon.index(of: w) != nil
        if SwipeEnglish.contains(w) { return vnForm ? .neutral : .en }
        return vnForm ? .vi : .neutral
    }

    static func prior(prev1: Kind, prev2: Kind) -> SwipeEnglishPrior { prior([prev1, prev2]) }

    struct Continuity: Equatable {
        var decay: Float = 0.6
        var enBias: Float = 0.2
        var enGain: Float = 0.5
        var enCap: Float = 2
        var viBias: Float = 0
        var viMargin: Float = 0
        var viCap: Float = 2
    }

    static let continuity = Continuity()
    static let window = 3

    static func prior(_ kinds: [Kind], _ c: Continuity = continuity) -> SwipeEnglishPrior {
        let en = run(kinds, .en, stop: .vi, c.decay)
        if en >= 1 { return SwipeEnglishPrior(bias: c.enBias + c.enGain * (min(en, c.enCap) - 1), margin: 0) }
        if en > 0 {
            return SwipeEnglishPrior(bias: defaultPrior.bias + (c.enBias - defaultPrior.bias) * en,
                                     margin: defaultPrior.margin * (1 - en))
        }
        let vi = min(run(kinds, .vi, stop: .en, c.decay), c.viCap)
        if vi <= 0 { return defaultPrior }
        return SwipeEnglishPrior(bias: defaultPrior.bias - c.viBias * vi, margin: defaultPrior.margin + c.viMargin * vi)
    }

    private static func run(_ kinds: [Kind], _ same: Kind, stop: Kind, _ decay: Float) -> Float {
        var s: Float = 0, w: Float = 1
        for k in kinds.prefix(3) {
            if k == stop { break }
            if k == same { s += w }
            w *= decay
        }
        return s
    }

    static func kinds(composing: Bool, pending: String?, pendingEnglish: Bool, recent: [String],
                      english: (String?) -> Bool) -> [Kind] {
        var out: [Kind] = []
        out.reserveCapacity(window)
        if composing { out.append(classify(pending, swipedEnglish: pendingEnglish)) }
        for w in recent.reversed() where out.count < window {
            out.append(classify(w, swipedEnglish: english(w)))
        }
        return out
    }
}
