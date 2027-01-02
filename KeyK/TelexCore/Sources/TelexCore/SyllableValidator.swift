public enum SyllableValidator {

    static let onsets: Set<String> = [
        "", "b", "c", "ch", "d", "đ", "g", "gh", "gi", "h", "k", "kh", "l",
        "m", "n", "ng", "ngh", "nh", "p", "ph", "qu", "r", "s", "t", "th",
        "tr", "v", "x", "z", "dz",
        "kr",   // tên địa danh dân tộc thiểu số: Krông (Đắk Lắk)
    ]

    static let rimes: Set<String> = {
        let list = """
        a ac ach ai am an ang anh ao ap at au ay ak
        ă ăc ăm ăn ăng ăp ăt ăk
        â âc âm ân âng âp ât âu ây
        e ec em en eng eo ep et
        ê êch êm ên êng ênh êp êt êu
        i ich im in inh ip it iu ia
        ik
        iê iêc iêm iên iêng iêp iêt iêu
        ie
        o oc oi om on ong op ot
        oa oac oach oai oam oan oang oanh oao oap oat oay
        oă oăc oăm oăn oăng oăt
        oe oem oen oeo oet
        oo oong ooc
        ô ôc ôi ôm ôn ông ôp ôt
        ơ ơi ơm ơn ơp ơt
        u uc ui um un ung up ut ua
        uâ uân uâng uât uây
        uê uêch uên uênh
        uô uôc uôi uôm uôn uông uôt uơ
        uy uya uych uyn uynh uyt uyu uyên uyêt
        ư ưa ưc ưi ưm ưn ưng ưt ưu
        ưk
        ươ ươi ươm ươn ương ươp ươt ươu ươc
        y yê yêm yên yêng yêt yêu
        """
        var set = Set<String>()
        for token in list.split(whereSeparator: { $0 == " " || $0 == "\n" }) {
            set.insert(String(token))
        }
        return set
    }()

    private static func toneMask(forRime r: String) -> UInt8 {
        if r == "ưk" {
            return (1 << Tone.grave.rawValue)
                 | (1 << Tone.acute.rawValue) | (1 << Tone.dot.rawValue)
        }
        let stop = r.hasSuffix("p") || r.hasSuffix("t") || r.hasSuffix("c") || r.hasSuffix("ch")
            || r.hasSuffix("k")   // coda k (Đắk, Lắk): same stop-coda rule as c
        return stop ? (1 << Tone.acute.rawValue) | (1 << Tone.dot.rawValue) : 0b0011_1111
    }

    static let teencodeOnsets: Set<String> = ["z", "dz"]
    static let teencodeRimes: Set<String> = ["ie", "ik", "ưk"]

    static let onsetExact = ClassTrie(onsets.map { ($0, UInt8(1)) })
    static let rimeExact = ClassTrie(rimes.map { ($0, toneMask(forRime: $0)) })
    static let onsetExactStd = ClassTrie(onsets.subtracting(teencodeOnsets).map { ($0, UInt8(1)) })
    static let rimeExactStd = ClassTrie(rimes.subtracting(teencodeRimes).map { ($0, toneMask(forRime: $0)) })

    static let onsetFolded = ClassTrie(onsets.map { (String($0.map(foldBase)), UInt8(1)) })
    static let rimeFolded = ClassTrie(rimes.map { (String($0.map(foldBase)), UInt8(1)) })
    static let onsetFoldedStd = ClassTrie(onsets.subtracting(teencodeOnsets).map { (String($0.map(foldBase)), UInt8(1)) })
    static let rimeFoldedStd = ClassTrie(rimes.subtracting(teencodeRimes).map { (String($0.map(foldBase)), UInt8(1)) })

    @inline(__always)
    static func kOnsetAllows(rimeFirst c: UInt8) -> Bool {
        c == UInt8(ascii: "i") - UInt8(ascii: "a") || c == UInt8(ascii: "e") - UInt8(ascii: "a")
            || c == 28 /* ê */ || c == UInt8(ascii: "y") - UInt8(ascii: "a")
    }

    static func foldBase(_ c: Character) -> Character {
        switch c {
        case "ă", "â": return "a"
        case "ê":      return "e"
        case "ô", "ơ": return "o"
        case "ư":      return "u"
        case "đ":      return "d"
        default:       return c
        }
    }

    public static func isValidSyllable(classes: [UInt8], count n: Int, tone: Tone,
                                       teencode: Bool = true) -> Bool {
        if n == 0 { return false }
        if teencode, n == 2, classes[0] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[1] == UInt8(ascii: "y") - UInt8(ascii: "a") {
            return true
        }
        if teencode, n >= 3, tone == .grave,
           classes[n - 2] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[n - 1] == UInt8(ascii: "y") - UInt8(ascii: "a") {
            let gC = UInt8(ascii: "g") - UInt8(ascii: "a")
            let rC = UInt8(ascii: "r") - UInt8(ascii: "a")
            let zC = UInt8(ascii: "z") - UInt8(ascii: "a")
            let dC = UInt8(ascii: "d") - UInt8(ascii: "a")
            let cC = UInt8(ascii: "c") - UInt8(ascii: "a")
            let hC = UInt8(ascii: "h") - UInt8(ascii: "a")
            let hC2 = UInt8(ascii: "h") - UInt8(ascii: "a")
            if n == 3, classes[0] == gC || classes[0] == rC || classes[0] == zC
                    || classes[0] == hC2 /* hòy = thôi (19/08) */ { return true }
            if n == 4, (classes[0] == dC && classes[1] == zC)
                    || (classes[0] == cC && classes[1] == hC) { return true }
        }
        if teencode, n == 3, tone == .none, classes[0] == 32 /* đ */,
           classes[1] == UInt8(ascii: "o") - UInt8(ascii: "a"),
           classes[2] == UInt8(ascii: "u") - UInt8(ascii: "a") {
            return true
        }
        let onsetT = teencode ? onsetExact : onsetExactStd
        let rimeT = teencode ? rimeExact : rimeExactStd
        let kC = UInt8(ascii: "k") - UInt8(ascii: "a")
        let q = UInt8(ascii: "q") - UInt8(ascii: "a")
        let u = UInt8(ascii: "u") - UInt8(ascii: "a")
        let g = UInt8(ascii: "g") - UInt8(ascii: "a")
        let i = UInt8(ascii: "i") - UInt8(ascii: "a")

        var pos = 0
        while pos < n && !Tables.isVowelClass(classes[pos]) { pos += 1 }
        var onsetEnd = pos
        var quGlide = false
        if pos >= 1, classes[0] == q, pos < n, classes[pos] == u,
           pos + 1 < n, Tables.isVowelClass(classes[pos + 1]) {
            onsetEnd = pos + 1
            quGlide = true
        } else if n >= 3, classes[0] == g, classes[1] == i, Tables.isVowelClass(classes[2]) {
            onsetEnd = 2
        }

        @inline(__always) func accepts(onsetEnd: Int, rimeStart: Int) -> Bool {
            var node: Int32 = 0
            for k in 0..<onsetEnd {
                node = onsetT.step(node, classes[k])
                if node < 0 { return false }
            }
            guard onsetT.mask(node) != 0 else { return false }
            if !teencode, onsetEnd == 1, classes[0] == kC, rimeStart < n,
               !kOnsetAllows(rimeFirst: classes[rimeStart]) { return false }
            var rnode: Int32 = 0
            for k in rimeStart..<n {
                rnode = rimeT.step(rnode, classes[k])
                if rnode < 0 { return false }
            }
            return (rimeT.mask(rnode) >> tone.rawValue) & 1 == 1
        }

        if accepts(onsetEnd: onsetEnd, rimeStart: onsetEnd) { return true }
        if quGlide, accepts(onsetEnd: onsetEnd, rimeStart: pos) { return true }
        return onsetEnd != pos && accepts(onsetEnd: pos, rimeStart: pos)
    }

    public static func isValidSyllable(_ word: String, teencode: Bool = true) -> Bool {
        if word.isEmpty { return false }
        var classes = [UInt8]()
        classes.reserveCapacity(word.count)
        var tone: Tone = .none
        for ch in word.lowercased() {
            guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else {
                return false
            }
            var toneless = ch
            if let (base, t) = Tables.detoneTable[scalar.value] {
                toneless = Character(Unicode.Scalar(base)!)
                if t != .none {
                    if tone != .none { return false } // two tones
                    tone = t
                }
            }
            guard let cls = Tables.charClass[toneless] else { return false }
            classes.append(cls)
        }
        return isValidSyllable(classes: classes, count: classes.count, tone: tone, teencode: teencode)
    }

    public static func isValidPrefix(bases: [UInt8], count n: Int, teencode: Bool = true) -> Bool {
        if n == 0 { return true }
        let onsetF = teencode ? onsetFolded : onsetFoldedStd
        let rimeF = teencode ? rimeFolded : rimeFoldedStd
        @inline(__always) func cls(_ i: Int) -> UInt8 { (bases[i] & 0x7F) &- UInt8(ascii: "a") }
        for i in 0..<n where !isLetter(bases[i] & 0x7F) { return false }

        var pos = 0
        while pos < n && !isVowelAscii(bases[pos] & 0x7F) { pos += 1 }
        if pos == n {                                   // no vowel yet: partial onset
            var node: Int32 = 0
            for i in 0..<n {
                node = onsetF.step(node, cls(i))
                if node < 0 { return false }
            }
            return true                                 // any live trie node = valid prefix
        }

        if teencode, n == 2, bases[0] == UInt8(ascii: "o"), bases[1] == UInt8(ascii: "y") {
            return true
        }
        if teencode, n >= 3, bases[n - 2] == UInt8(ascii: "o"), bases[n - 1] == UInt8(ascii: "y") {
            let b0 = bases[0] & 0x7F, b1 = bases[1] & 0x7F
            if n == 3, b0 == UInt8(ascii: "g") || b0 == UInt8(ascii: "r")
                    || b0 == UInt8(ascii: "z") || b0 == UInt8(ascii: "d")
                    || b0 == UInt8(ascii: "h") {
                return true
            }
            if n == 4, (b0 == UInt8(ascii: "d") && b1 == UInt8(ascii: "z"))
                    || (b0 == UInt8(ascii: "c") && b1 == UInt8(ascii: "h")) {
                return true
            }
        }
        if teencode, n == 3, bases[0] & 0x7F == UInt8(ascii: "d"),
           bases[1] == UInt8(ascii: "o"), bases[2] == UInt8(ascii: "u") {
            return true
        }
        let quAlt = (bases[0] & 0x7F == UInt8(ascii: "q")
                     && bases[pos] == UInt8(ascii: "u")) ? pos + 1 : -1   // unmarked u only
        let giAlt = (bases[0] & 0x7F == UInt8(ascii: "g")
                     && n >= 2 && bases[1] == UInt8(ascii: "i")) ? 2 : -1

        for (onsetEnd, rimeStart) in [(pos, pos), (quAlt, quAlt), (giAlt, giAlt), (quAlt, pos)] {
            guard onsetEnd >= 0, onsetEnd <= n else { continue }
            var node: Int32 = 0
            var ok = true
            for i in 0..<onsetEnd {
                node = onsetF.step(node, cls(i))
                if node < 0 { ok = false; break }
            }
            guard ok, onsetF.mask(node) != 0 else { continue }
            var rnode: Int32 = 0
            ok = true
            for i in rimeStart..<n {
                rnode = rimeF.step(rnode, cls(i))
                if rnode < 0 { ok = false; break }
            }
            if ok { return true }                        // any live trie node = valid prefix
        }
        return false
    }

    public static func isValidPrefix(_ word: String, teencode: Bool = true) -> Bool {
        if word.isEmpty { return true }
        var bases = [UInt8]()
        bases.reserveCapacity(word.count)
        for ch in word.lowercased() {
            guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
            var toneless = ch
            if let (base, _) = Tables.detoneTable[scalar.value] {
                toneless = Character(Unicode.Scalar(base)!)
            }
            guard Tables.charClass[toneless] != nil else { return false }
            let folded = foldBase(toneless)
            guard let a = folded.asciiValue else { return false }
            bases.append(a | (folded == toneless ? 0 : 0x80))
        }
        return isValidPrefix(bases: bases, count: bases.count, teencode: teencode)
    }

    public static func isSpellingError(_ word: String, teencode: Bool = true) -> Bool {
        if word.isEmpty { return false }
        var classes = [UInt8]()
        classes.reserveCapacity(word.count)
        var tone: Tone = .none
        for ch in word.lowercased() {
            guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else {
                return false  // not a letter word (VNI literal digit…): not judged
            }
            var toneless = ch
            if let (base, t) = Tables.detoneTable[scalar.value] {
                toneless = Character(Unicode.Scalar(base)!)
                if t != .none {
                    if tone != .none { return true }  // two tones: never a syllable
                    tone = t
                }
            }
            guard let cls = Tables.charClass[toneless] else { return false }
            classes.append(cls)
        }
        let n = classes.count
        if isValidSyllable(classes: classes, count: n, tone: tone, teencode: teencode) { return false }
        if !isValidPrefix(word, teencode: teencode) { return true }
        if !teencode, n >= 2, classes[0] == UInt8(ascii: "k") - UInt8(ascii: "a"),
           Tables.isVowelClass(classes[1]), !kOnsetAllows(rimeFirst: classes[1]) { return true }
        if tone == .grave || tone == .hook || tone == .tilde {
            return isValidSyllable(classes: classes, count: n, tone: .acute, teencode: teencode)
        }
        return false
    }
}

struct ClassTrie: Sendable {
    private let next: [Int32]
    private let masks: [UInt8]

    init(_ words: some Sequence<(String, UInt8)>) {
        let stride = Tables.classCount
        var next = [Int32](repeating: -1, count: stride)
        var masks: [UInt8] = [0]
        outer: for (w, accept) in words {
            var path = [Int]()
            for ch in w {
                guard let c = Tables.charClass[ch] else { continue outer }
                path.append(Int(c))
            }
            var node = 0
            for c in path {
                let slot = node * stride + c
                if next[slot] < 0 {
                    next[slot] = Int32(masks.count)
                    next.append(contentsOf: repeatElement(-1, count: stride))
                    masks.append(0)
                }
                node = Int(next[slot])
            }
            masks[node] |= max(accept, 1)
        }
        self.next = next
        self.masks = masks
    }

    @inline(__always)
    func step(_ node: Int32, _ cls: UInt8) -> Int32 {
        guard cls < UInt8(Tables.classCount) else { return -1 }
        return next[Int(node) * Tables.classCount + Int(cls)]
    }

    @inline(__always)
    func mask(_ node: Int32) -> UInt8 { masks[Int(node)] }
}