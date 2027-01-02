import Foundation
import CoreGraphics

enum TelexSpell {
    static func variants(_ syllable: String) -> [(keys: String, share: Float)]? {
        var chars: [String] = []
        var tone: Character?
        for u in syllable.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u.value {
            case 0x302:
                guard let k = chars.last else { return nil }
                chars[chars.count - 1] = k + k
            case 0x306, 0x31B:
                guard let k = chars.last else { return nil }
                chars[chars.count - 1] = k + "w"
            case 0x301: tone = "s"
            case 0x300: tone = "f"
            case 0x309: tone = "r"
            case 0x303: tone = "x"
            case 0x323: tone = "j"
            case 0x111: chars.append("dd")
            case 0x61...0x7A: chars.append(String(Character(u)))
            default: return nil
            }
        }
        if chars.isEmpty { return nil }
        var lastVowel = -1
        for (i, c) in chars.enumerated() where "aeiouy".contains(c.first!) { lastVowel = i }
        var cores: [[String]] = [chars]
        if chars.count >= 2 {
            for i in 0..<(chars.count - 1) where chars[i] == "uw" && chars[i + 1] == "ow" {
                var c = chars; c[i] = "u"; cores.append(c)
            }
        }
        var out: [(keys: String, share: Float)] = []
        let share = 1 / Float(cores.count)
        for c in cores {
            let all = c.joined()
            guard let t = tone else { out.append((all, share)); continue }
            let hasCoda = lastVowel >= 0 && lastVowel < c.count - 1
            if !hasCoda { out.append((all + String(t), share)); continue }
            out.append((all + String(t), share * 0.6))
            let head = c[0...lastVowel].joined(), coda = c[(lastVowel + 1)...].joined()
            out.append((head + String(t) + coda, share * 0.4))
        }
        return out
    }
}

final class KeyTrie {
    private let edgeStart: [Int32]   // [node] → dải cạnh; count = nodes + 1
    private let edgeKey: [UInt8]     // 0…25, tăng dần trong dải
    private let edgeTo: [Int32]
    private let weights: [Float]
    private let blob: Mapped?

    private struct Mapped {
        let data: NSData             // giữ vùng map sống; `p` trỏ vào nó (NSData bất biến ⇒ con trỏ cố định)
        let p: UnsafeRawPointer
        let nodes: Int, startOff: Int, weightOff: Int, keyOff: Int
        @inline(__always) func u32(_ off: Int) -> Int {
            Int(UInt32(littleEndian: p.loadUnaligned(fromByteOffset: off, as: UInt32.self)))
        }
    }

    var nodeCount: Int { blob?.nodes ?? weights.count }
    var isMapped: Bool { blob != nil }

    private init(edgeStart: [Int32], edgeKey: [UInt8], edgeTo: [Int32], weights: [Float]) {
        self.edgeStart = edgeStart; self.edgeKey = edgeKey; self.edgeTo = edgeTo; self.weights = weights
        blob = nil
    }

    private init(_ m: Mapped) {
        edgeStart = []; edgeKey = []; edgeTo = []; weights = []
        blob = m
    }

    static func mapped(_ d: NSData) -> KeyTrie? {
        guard let h = KeyPriorBlob.header(d) else { return nil }
        let n = h.nodes, base = KeyPriorBlob.headerSize
        return KeyTrie(Mapped(data: d, p: d.bytes, nodes: n, startOff: base, weightOff: base + 4 * (n + 1),
                              keyOff: base + 8 * n + 4))
    }

    func child(_ node: Int, _ key: Int) -> Int {
        if let m = blob {
            var e = m.u32(m.startOff + 4 * node); let end = m.u32(m.startOff + 4 * (node + 1))
            while e < end {
                let k = Int(m.p.load(fromByteOffset: m.keyOff + e, as: UInt8.self))
                if k == key { return e + 1 }
                if k > key { return -1 }
                e += 1
            }
            return -1
        }
        var e = Int(edgeStart[node]); let end = Int(edgeStart[node + 1])
        while e < end {
            let k = Int(edgeKey[e])
            if k == key { return Int(edgeTo[e]) }
            if k > key { return -1 }
            e += 1
        }
        return -1
    }

    func node(_ raw: String) -> Int {
        var n = 0
        for u in raw.unicodeScalars {
            var v = Int(u.value)
            if v >= 0x41 && v <= 0x5A { v += 32 }
            let k = v - 0x61
            guard k >= 0 && k < 26 else { return -1 }
            n = child(n, k)
            if n < 0 { return -1 }
        }
        return n
    }

    func weight(_ node: Int) -> Float {
        if let m = blob { return Float(bitPattern: UInt32(m.u32(m.weightOff + 4 * node))) }
        return weights[node]
    }

    func endShare(_ node: Int) -> Float {
        let w = weight(node)
        guard w > 0 else { return 0 }
        var sum: Float = 0
        for k in 0..<26 {
            let c = child(node, k)
            if c >= 0 { sum += weight(c) }
        }
        return 1 - sum / w
    }

    final class Builder {
        private var children: [Int: Int] = [:]
        private var weights: [Float] = [0]

        func add(_ keys: String, _ w: Float) {
            guard w > 0, !keys.isEmpty,
                  keys.unicodeScalars.allSatisfy({ $0.value >= 0x61 && $0.value <= 0x7A }) else { return }
            var n = 0
            weights[0] += w
            for u in keys.unicodeScalars {
                let key = n * 32 + Int(u.value - 0x61)
                let c: Int
                if let e = children[key] { c = e } else { c = weights.count; weights.append(0); children[key] = c }
                weights[c] += w
                n = c
            }
        }

        func build() -> KeyTrie {
            let n = weights.count
            let edges = children.sorted { $0.key < $1.key }
            var start = [Int32](repeating: 0, count: n + 1)
            for (k, _) in edges { start[k / 32 + 1] += 1 }
            for i in 0..<n { start[i + 1] += start[i] }
            var key = [UInt8](repeating: 0, count: edges.count), to = [Int32](repeating: 0, count: edges.count)
            for (i, e) in edges.enumerated() { key[i] = UInt8(e.key % 32); to[i] = Int32(e.value) }
            return KeyTrie(edgeStart: start, edgeKey: key, edgeTo: to, weights: weights)
        }
    }
}

enum KeyPriorBlob {
    static let magic: UInt32 = 0x504B_5456   // "VTKP" LE
    static let version: UInt32 = 1
    static let headerSize = 32

    struct Header { let nodes: Int, edges: Int, inputCrc: UInt32, lambda: Float, englishShare: Float }

    static func header(_ d: NSData) -> Header? {
        guard d.length >= headerSize else { return nil }
        let p = d.bytes
        func u32(_ o: Int) -> UInt32 { UInt32(littleEndian: p.loadUnaligned(fromByteOffset: o, as: UInt32.self)) }
        guard u32(0) == magic, u32(4) == version else { return nil }
        let n = Int(u32(8)), e = Int(u32(12))
        guard n > 0, e == n - 1, d.length >= headerSize + 8 * n + 4 + e else { return nil }
        return Header(nodes: n, edges: e, inputCrc: u32(16), lambda: Float(bitPattern: u32(20)),
                      englishShare: Float(bitPattern: u32(24)))
    }
}

struct TouchTargetParams {
    var sigmaX: Float, sigmaY: Float
    var coreX: Float, coreY: Float
    var reach: Float
    var margin: Float
    var floor: Float
}

enum TouchTarget {
    static let defaultParams = TouchTargetParams(
        sigmaX: 0.30, sigmaY: 0.30, coreX: 0.25, coreY: 0.25, reach: 0.45, margin: 1.0, floor: 0.20)

    static func inCore(_ p: CGPoint, _ r: CGRect, _ q: TouchTargetParams = defaultParams) -> Bool {
        let inX = Float(min(p.x - r.minX, r.maxX - p.x)), inY = Float(min(p.y - r.minY, r.maxY - p.y))
        return inX > q.coreX * Float(r.width) && inY > q.coreY * Float(r.height)
    }

    static func choose(_ p: CGPoint, rects: [CGRect], keys: [Character], nearest: Int,
                       prior: (Character) -> Float?, params q: TouchTargetParams = defaultParams) -> Int {
        guard nearest >= 0, nearest < rects.count, nearest < keys.count else { return nearest }
        let r = rects[nearest]
        let w = Float(r.width), h = Float(r.height)
        guard w > 0, h > 0, isLetter(keys[nearest]), !inCore(p, r, q),
              let p0 = prior(keys[nearest]) else { return nearest }
        var best = nearest
        var bestS = score(p, r, w, h, p0, q) + q.margin
        let lim = CGFloat(q.reach * w)
        for i in rects.indices where i != nearest && i < keys.count && isLetter(keys[i]) {
            let f = rects[i]
            let dx = max(f.minX - p.x, 0, p.x - f.maxX), dy = max(f.minY - p.y, 0, p.y - f.maxY)
            if dx > lim || dy > lim || dx * dx + dy * dy > lim * lim { continue }
            guard let pi = prior(keys[i]) else { continue }
            let s = score(p, f, w, h, pi, q)
            if s > bestS { best = i; bestS = s }
        }
        return best
    }

    @inline(__always) static func isLetter(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return (a >= 0x61 && a <= 0x7A) || (a >= 0x41 && a <= 0x5A)
    }

    private static func score(_ p: CGPoint, _ f: CGRect, _ w: Float, _ h: Float, _ prior: Float,
                              _ q: TouchTargetParams) -> Float {
        let ux = Float(p.x - f.midX) / (q.sigmaX * w)
        let uy = Float(p.y - f.midY) / (q.sigmaY * h)
        let pr = (1 - q.floor) * prior + q.floor / 26
        return -0.5 * (ux * ux + uy * uy) + logf(pr)
    }
}

enum SpaceGap {
    enum Mode { case telex, vni, english }

    static let minLetters = 2
    static let minEnd: Float = 1e-3

    static func contains(_ p: CGPoint, letter r: CGRect, space s: CGRect) -> Bool {
        p.y >= r.maxY && p.y < s.minY && p.x >= s.minX && p.x < s.maxX
    }

    static func endsWord(_ raw: String, key: Character, mode: Mode, trie: KeyTrie) -> Bool {
        guard let a = key.asciiValue else { return false }
        let k = Int(a | 0x20) - 0x61
        guard k >= 0, k < 26, has(bottomRow, k) else { return false }
        var letters = KeyRun(), base = KeyRun(), tone = -1
        for b in raw.utf8 {
            let c = Int(b | 0x20) - 0x61
            if c >= 0, c < 26 {
                if mode == .vni, isTelexOnly(c, after: letters) { return false }
                guard letters.insert(c, at: letters.count), base.insert(c, at: base.count) else { return false }
            } else if mode == .vni, b >= 0x30, b <= 0x39 {
                guard applyVNI(Int(b) - 0x30, &base, &tone) else { return false }
            } else { return false }
        }
        guard letters.count >= minLetters, k != letters[letters.count - 1] else { return false }  // lặp chữ: "nhaa", nn → ng
        if mode == .telex, has(toneMarks, k) { return false }
        let n = base.node(in: trie)
        guard n > 0 else { return false }
        let w = tone < 0 ? n : trie.child(n, tone)
        guard w > 0, trie.child(w, k) < 0, trie.endShare(w) > minEnd else { return false }
        return mode == .english || !has(codas, k) || !isOpen(letters)
    }

    private static func bits(_ s: StaticString) -> UInt32 {
        s.withUTF8Buffer { $0.reduce(0) { $0 | 1 << UInt32($1 - 0x61) } }
    }
    private static let vowels = bits("aeiouy"), toneMarks = bits("sfrxjzw"), doubles = bits("aeod"), codas = bits("cmn")
    private static let bottomRow = bits("zxcvbnm")
    @inline(__always) private static func has(_ set: UInt32, _ k: Int) -> Bool { set >> UInt32(k) & 1 == 1 }

    struct KeyRun {
        private var bits: UInt64 = 0
        private(set) var count = 0
        subscript(i: Int) -> Int { Int(bits >> UInt64(5 * i) & 31) }
        mutating func insert(_ k: Int, at i: Int) -> Bool {
            guard count < TelexKeyPrior.maxRaw else { return false }
            let s = UInt64(5 * i), low = bits & (1 << s - 1)
            bits = low | UInt64(k) << s | (bits >> s) << (s + 5)
            count += 1
            return true
        }
        func lastIndex(_ k: Int) -> Int {
            var i = count - 1
            while i >= 0, self[i] != k { i -= 1 }
            return i
        }
        func node(in trie: KeyTrie) -> Int {
            var n = 0
            for i in 0..<count {
                n = trie.child(n, self[i])
                if n < 0 { return -1 }
            }
            return n
        }
    }

    private static func isOpen(_ r: KeyRun) -> Bool {
        var v1 = -1, v2 = -1
        for i in 0..<r.count {
            let c = r[i]
            if has(vowels, c) {
                if c == v2, has(doubles, c) { continue }                       // aa ee oo = mũ
                v1 = v2; v2 = c
            } else if v2 >= 0 {
                if has(toneMarks, c) || (c == 3 && r[0] == 3) { continue }     // dấu; d thứ hai = đ
                return false
            }
        }
        switch v2 {
        case -1: return false
        case 8: return !(v1 == 0 || v1 == 14 || v1 == 20)                      // ai oi ui
        case 24: return v1 != 0                                                // ay
        case 14: return !(v1 == 0 || v1 == 4)                                  // ao eo
        case 20: return !(v1 == 0 || v1 == 4 || v1 == 8 || v1 == 14)           // au eu iu ou
        default: return true
        }
    }

    private static func isTelexOnly(_ c: Int, after r: KeyRun) -> Bool {
        if c == 22 || c == 5 || c == 9 || c == 25 { return true }              // w f j z
        guard r.count > 0 else { return false }
        if c == r[r.count - 1] { return true }                                 // aa ee oo dd
        guard c == 18 || c == 17 || c == 23 else { return false }              // s r x sau nguyên âm
        for i in 0..<r.count where has(vowels, r[i]) { return true }
        return false
    }

    private static func applyVNI(_ d: Int, _ r: inout KeyRun, _ tone: inout Int) -> Bool {
        func marked(_ i: Int) -> Bool { i + 1 < r.count && (r[i + 1] == r[i] || r[i + 1] == 22) }
        func isVowel(at i: Int) -> Bool { has(vowels, r[i]) }
        switch d {
        case 0:
            guard tone >= 0 else { return false }
            tone = -1
            return true
        case 1...5:
            var seen = false
            for i in 0..<r.count where isVowel(at: i) { seen = true }
            let t = d == 1 ? 18 : d == 2 ? 5 : d == 3 ? 17 : d == 4 ? 23 : 9   // s f r x j
            guard seen, t != tone else { return false }                        // lặp = bỏ dấu
            tone = t
            return true
        case 6:
            let i = max(r.lastIndex(0), r.lastIndex(4), r.lastIndex(14))
            guard i >= 0, !(i > 0 && r[i - 1] == r[i]), !marked(i) else { return false }
            return r.insert(r[i], at: i + 1)
        case 7:
            let o = r.lastIndex(14), i = o >= 0 ? o : r.lastIndex(20)
            guard i >= 0, !(i > 0 && r[i - 1] == r[i]), !marked(i) else { return false }
            return r.insert(22, at: i + 1)
        case 8:
            let i = r.lastIndex(0)
            guard i >= 0, !(i > 0 && r[i - 1] == 0), !marked(i) else { return false }
            return r.insert(22, at: i + 1)
        default:
            guard r.count > 0, r[0] == 3, !(r.count > 1 && r[1] == 3) else { return false }
            return r.insert(3, at: 1)
        }
    }
}

final class TouchContext {
    static let share: Float = 0.5
    static let maxWords = 64
    static let maxKeys = maxWords * 4

    private var keys = [UInt64](repeating: 0, count: maxKeys)
    private var weights = [Float](repeating: 0, count: maxKeys)
    private(set) var count = 0
    private var topId = [Int32](repeating: 0, count: maxWords)
    private var topScore = [Float](repeating: 0, count: maxWords)

    @discardableResult
    func prepare(prev: String, prev2: String?, lm: SyllableLM, trie: KeyTrie) -> Bool {
        count = 0
        guard let id1 = VNSuggest.lexiconId(of: prev),
              let ctx = lm.context(prev2: prev2.flatMap { VNSuggest.lexiconId(of: $0) } ?? -1, prev1: id1) else { return false }
        var n = 0
        ctx.forEachNext { id, pmi in
            let s = pmi + TelexKeyPrior.lambda * Float(VNSuggest.freq(id: id) - 255)
            if n == Self.maxWords, s <= topScore[n - 1] { return }
            var j = n < Self.maxWords ? n : n - 1
            if n < Self.maxWords { n += 1 }
            while j > 0, topScore[j - 1] < s { topScore[j] = topScore[j - 1]; topId[j] = topId[j - 1]; j -= 1 }
            topScore[j] = s; topId[j] = Int32(id)
        }
        let total = trie.weight(0)
        guard n > 0, total > 0 else { return false }
        var sum: Float = 0
        for i in 0..<n { topScore[i] = expf(topScore[i]); sum += topScore[i] }
        let mass = sum / total, m = min(1, mass)
        let scale = Self.share * (m / mass) / (1 - Self.share * m)
        for i in 0..<n {
            let w = topScore[i] * scale
            Self.spell(Int(topId[i])) { packed, share in
                guard count < Self.maxKeys else { return }
                keys[count] = packed; weights[count] = w * share; count += 1
            }
        }
        return count > 0
    }

    func weight(_ prefix: UInt64, _ len: Int) -> Float {
        guard len <= TelexKeyPrior.maxRaw else { return 0 }
        let mask: UInt64 = 1 << UInt64(5 * len) - 1
        var sum: Float = 0
        for i in 0..<count {
            let k = keys[i]
            if k & mask == prefix, Int(k >> 60) >= len { sum += weights[i] }
        }
        return sum
    }

    static func spell(_ id: Int, _ body: (UInt64, Float) -> Void) {
        let lo = Int(VNLexicon2Data.offsets[id]), hi = Int(VNLexicon2Data.offsets[id + 1])
        var tone = -1, lastVowel = -1, horned = -1
        for i in lo..<hi {
            let c = folded(i), a = VNLexicon2Data.attr(i)
            if a & 7 != 0 { tone = [18, 5, 17, 23, 9][Int(a & 7) - 1] }     // s f r x j
            if isVowel(c) { lastVowel = i }
            if horned < 0, i + 1 < hi, c == 20, a >> 3 == 2, folded(i + 1) == 14,
               VNLexicon2Data.attr(i + 1) >> 3 == 2 { horned = i }           // ươ: "uwow" hoặc "uow"
        }
        let hasCoda = lastVowel >= 0 && lastVowel < hi - 1
        let cores: Float = horned >= 0 ? 0.5 : 1
        for core in 0..<(horned >= 0 ? 2 : 1) {
            for place in 0..<(tone >= 0 && hasCoda ? 2 : 1) {                // dấu cuối từ / ngay sau nguyên âm
                var v: UInt64 = 0, n = 0
                func put(_ k: Int) { if n < TelexKeyPrior.maxRaw { v |= UInt64(k) << UInt64(5 * n) }; n += 1 }
                for i in lo..<hi {
                    let c = folded(i), q = VNLexicon2Data.attr(i) >> 3
                    put(c)
                    if q == 1 || q == 3 { put(c) } else if q == 2, !(core == 1 && i == horned) { put(22) }
                    if place == 1, i == lastVowel { put(tone) }
                }
                if place == 0, tone >= 0 { put(tone) }
                guard n <= TelexKeyPrior.maxRaw else { continue }
                body(v | UInt64(n) << 60, tone >= 0 && hasCoda ? cores * (place == 0 ? 0.6 : 0.4) : cores)
            }
        }
    }

    private static func folded(_ i: Int) -> Int { Int(VNLexicon2Data.blob[VNLexicon2Data.sections.folded + i]) - 0x61 }
    private static func isVowel(_ c: Int) -> Bool { c == 0 || c == 4 || c == 8 || c == 14 || c == 20 || c == 24 }
}

final class SentenceContext {
    typealias Run = (@escaping () -> Void) -> Void
    private let buffer = TouchContext()
    private let background: Run, main: Run
    private let model: () -> (SyllableLM, KeyTrie)?
    private var words: (String, String?)?          // bộ đệm đang ứng với
    private var wanted: (String, String?)?         // chờ soạn (từ mới tới khi nền đang bận)
    private var busy = false
    private var dropped = false                    // lượt đang chạy ở nền không còn cần

    init(background: @escaping Run, main: @escaping Run, model: @escaping () -> (SyllableLM, KeyTrie)?) {
        self.background = background; self.main = main; self.model = model
    }

    func update(prev: String?, prev2: String?) {
        guard let prev else { reset(); return }
        if let w = words, w == (prev, prev2) { return }
        words = nil
        wanted = (prev, prev2)
        if !busy { start() }
    }

    private func start() {
        guard let w = wanted else { return }
        wanted = nil; busy = true
        background { [buffer, model, main, weak self] in
            var ok = false
            if let (lm, trie) = model() { ok = buffer.prepare(prev: w.0, prev2: w.1, lm: lm, trie: trie) }
            main {
                guard let self else { return }
                self.busy = false
                if self.wanted != nil { self.start() } else if ok, !self.dropped { self.words = w }
                self.dropped = false
            }
        }
    }

    func reset() { words = nil; wanted = nil; dropped = busy }

    func current(prev: String?, prev2: String?) -> TouchContext? {
        guard !busy, let prev, let w = words, w.0 == prev, w.1 == prev2 else { return nil }
        return buffer
    }
}

final class TelexKeyPrior: @unchecked Sendable {
    let trie: KeyTrie
    init(trie: KeyTrie) { self.trie = trie }

    static let maxRaw = 12
    static let lambda: Float = 0.06
    static let englishShare: Float = 0.1

    func forTyping(_ raw: String, vniMode: Bool, context: TouchContext? = nil) -> ((Character) -> Float?)? {
        vniMode ? nil : forRaw(raw, context: context)
    }

    func forRaw(_ raw: String, context: TouchContext? = nil) -> ((Character) -> Float?)? {
        guard raw.unicodeScalars.count <= Self.maxRaw else { return nil }
        let n = trie.node(raw)
        guard n >= 0 else { return nil }
        let total = trie.weight(n)
        guard total > 0 else { return nil }
        let trie = self.trie
        if let context, context.count > 0 {
            var prefix: UInt64 = 0, len = 0
            for b in raw.utf8 { prefix |= UInt64((b | 0x20) - 0x61) << UInt64(5 * len); len += 1 }   // trie.node ≥ 0 ⇒ toàn a–z
            let added = context.weight(prefix, len)
            if added > 0 {
                let sum = total + added, n1 = len, p1 = prefix
                return { ch in
                    guard let a = ch.asciiValue, Self.isLetter(a) else { return nil }
                    let k = Int(a | 0x20) - 0x61
                    let c = trie.child(n, k)
                    let next = n1 < Self.maxRaw ? context.weight(p1 | UInt64(k) << UInt64(5 * n1), n1 + 1) : 0
                    return ((c < 0 ? 0 : trie.weight(c)) + next) / sum
                }
            }
        }
        return { ch in
            guard let a = ch.lowercased().unicodeScalars.first, ch.unicodeScalars.count == 1 else { return nil }
            let k = Int(a.value) - 0x61
            guard k >= 0 && k < 26 else { return nil }
            let c = trie.child(n, k)
            return c < 0 ? 0 : trie.weight(c) / total
        }
    }

    @inline(__always) private static func isLetter(_ a: UInt8) -> Bool { (a | 0x20) >= 0x61 && (a | 0x20) <= 0x7A }

    static func build(syllables: [(String, Int)], english: [(String, Int)] = [], chat: [(String, Int)] = [],
                      lambda: Float = lambda, englishShare: Float = englishShare) -> TelexKeyPrior {
        let b = KeyTrie.Builder()
        for (s, f) in syllables {
            let w = expf(lambda * Float(f - 255))
            for v in TelexSpell.variants(s) ?? [] { b.add(v.keys, w * v.share) }
        }
        if englishShare > 0 { for (word, f) in english { b.add(word, englishShare * expf(lambda * Float(f - 255))) } }
        for (word, f) in chat { b.add(word, expf(lambda * Float(f - 255))) }
        return TelexKeyPrior(trie: b.build())
    }

    static func chatWords(_ seed: [String: Int]) -> [(String, Int)] {
        seed.filter { w, _ in !w.isEmpty && w.unicodeScalars.allSatisfy { $0.value >= 0x61 && $0.value <= 0x7A } }
            .map { ($0.key, min(max($0.value * 51 / 10, 0), 255)) }
            .sorted { $0.0 < $1.0 }
    }

    static func fromLexicon(lambda: Float = lambda, englishShare: Float = englishShare) -> TelexKeyPrior {
        var syl: [(String, Int)] = []
        syl.reserveCapacity(VNLexicon2Data.count)
        for id in 0..<VNLexicon2Data.count { syl.append((VNSuggest.display(id), VNSuggest.freq(id: id))) }
        let lx = SwipeEnglish.lexicon
        let en: [(String, Int)] = (0..<lx.count).map { (lx.word($0), Int(lx.freq[$0])) }
        let chat = chatWords(SeedData.unigrams).filter { !VNSuggest.contains($0.0) }
        return build(syllables: syl, english: en, chat: chat, lambda: lambda, englishShare: englishShare)
    }

    static func fromAsset(_ url: URL? = assetURL) -> TelexKeyPrior? {
        guard let url, let d = try? NSData(contentsOf: url, options: .alwaysMapped),
              let h = KeyPriorBlob.header(d), h.lambda == lambda, h.englishShare == englishShare,
              let t = KeyTrie.mapped(d) else { return nil }
        return TelexKeyPrior(trie: t)
    }

    static var assetURL: URL? {
        final class BundleToken {}
        return Bundle(for: BundleToken.self).url(forResource: "keyprior", withExtension: "bin")
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: TelexKeyPrior?

    static var sharedIfReady: TelexKeyPrior? { lock.lock(); defer { lock.unlock() }; return cached }

    @discardableResult
    static func warmUp() -> TelexKeyPrior {
        if let c = sharedIfReady { return c }
        let p = fromAsset() ?? fromLexicon()
        lock.lock(); defer { lock.unlock() }
        if let c = cached { return c }
        cached = p
        return p
    }

    static func warmUpInBackground() {
        guard sharedIfReady == nil else { return }
        DispatchQueue.global(qos: .utility).async { warmUp() }
    }
}
