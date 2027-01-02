import Foundation

enum SwipeLexicon {
    struct Forms {
        let folded: [String]
        let idStart: [Int32]
        let freq: [UInt8]
        let keys: [UInt8]
        let keyStart: [Int32]
        var count: Int { folded.count }
    }

    static let forms: Forms = {
        let n = VNLexicon2Data.count
        let off = VNLexicon2Data.offsets
        var folded: [String] = [], idStart: [Int32] = [], freq: [UInt8] = []
        var keys: [UInt8] = [], keyStart: [Int32] = [0]
        folded.reserveCapacity(1700); idStart.reserveCapacity(1701)
        var prev = Data()
        for id in 0..<n {
            let f = VNLexicon2Data.foldedSlice(Int(off[id]), Int(off[id + 1]))
            if id > 0 && f.elementsEqual(prev) { continue }
            prev = f
            folded.append(String(decoding: f, as: UTF8.self))
            idStart.append(Int32(id))
            freq.append(VNLexicon2Data.freq(id))
            var last: UInt8 = 255
            for b in f {
                let k = b &- 97
                if k != last { keys.append(k); last = k }
            }
            keyStart.append(Int32(keys.count))
        }
        idStart.append(Int32(n))
        return Forms(folded: folded, idStart: idStart, freq: freq,
                     keys: keys, keyStart: keyStart)
    }()

    static func index(of folded: String) -> Int? {
        let a = forms.folded
        var lo = 0, hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if a[mid] < folded { lo = mid + 1 } else { hi = mid }
        }
        return lo < a.count && a[lo] == folded ? lo : nil
    }

    static func fold(_ w: String) -> String {
        #if KEYK_CLI   // keyk-text-tool Linux: FoundationEssentials, không có folding (ICU)
        var out = String.UnicodeScalarView()
        for u in w.lowercased().replacingOccurrences(of: "đ", with: "d").decomposedStringWithCanonicalMapping
            .unicodeScalars where u.properties.generalCategory != .nonspacingMark {
            out.append(u)
        }
        return String(out).precomposedStringWithCanonicalMapping
        #else
        w.lowercased().replacingOccurrences(of: "đ", with: "d")
            .folding(options: .diacriticInsensitive, locale: nil)
        #endif
    }
}
