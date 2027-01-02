import Foundation

enum SensitiveWords {
    static func filter(_ words: [String], enabled: Bool) -> [String] {
        enabled ? words.filter { !set.contains($0.lowercased()) } : words
    }

    static func filter(_ words: [String], after prev: String?, prev2: String? = nil, enabled: Bool) -> [String] {
        guard enabled else { return words }
        let gated = prev.flatMap { pairs[$0.lowercased()] }
        let gated3 = tripleGate(prev2, prev)
        return words.filter { w in
            let l = w.lowercased()
            return !set.contains(l) && gated?.contains(l) != true && gated3?.contains(l) != true
        }
    }

    static func dropPairs(_ words: [String], after prev: String?, prev2: String? = nil, enabled: Bool) -> [String] {
        guard enabled else { return words }
        let g = prev.flatMap { pairs[$0.lowercased()] }, g3 = tripleGate(prev2, prev)
        guard g != nil || g3 != nil else { return words }
        return words.filter { w in
            let l = w.lowercased()
            return g?.contains(l) != true && g3?.contains(l) != true
        }
    }

    static func isPair(_ prev: String?, _ word: String) -> Bool {
        guard let prev else { return false }
        return pairs[prev.lowercased()]?.contains(word.lowercased()) == true
    }

    static func isTriple(_ prev2: String?, _ prev: String?, _ word: String) -> Bool {
        tripleGate(prev2, prev)?.contains(word.lowercased()) == true
    }

    static func chain(after prev: String?, prev2: String?) -> [String] {
        guard let prev, let prev2, !chains.isEmpty else { return [] }
        return chains[prev2.lowercased() + " " + prev.lowercased()] ?? []
    }

    private static func tripleGate(_ prev2: String?, _ prev: String?) -> Set<String>? {
        guard let prev, let prev2 else { return nil }
        return triples[prev2.lowercased() + " " + prev.lowercased()]
    }

    static let set: Set<String> = [
        "đcm", "đm", "dm", "dcm", "vcl", "vkl", "vl", "cl", "clgt", "cmnr",
        "cứt", "lồn", "cặc", "buồi", "đĩ", "điếm", "đụ", "địt",
        "tml", "sml", "dâm", "đkm", "dkm", "buscu",
        "đéo", "nứng", "chịch", "trym", "loz", "cmm", "cmn", "đmm", "dmm", "đcmm", "dcmm", "clm", "clg", "vcc", "dume",
        "cc", "đb", "lìn", "fuckboy",
        "fuck", "shit", "bitch", "wtf", "motherfucker", "asshole", "bullshit", "dick", "dickhead", "pussy",
        "bastard", "dumbass", "fucking", "fucked", "fucker", "shitty", "stfu",
    ]

    static let english: [String] = [
        "asshole", "bastard", "bitch", "bullshit", "dick", "dickhead", "dumbass", "fuck", "fucked", "fucker",
        "fucking", "motherfucker", "pussy", "shit", "shitty", "stfu", "wtf",
    ]
    static let englishFreq = 150

    static let pairs: [String: Set<String>] = [
        "bú": ["cu"],
        "bố": ["mày"],
        "chó": ["chết", "má"],
        "chúa": ["phòng"],
        "chơi": ["cave", "gái"],
        "clip": ["nóng"],
        "cái": ["mâm"],
        "cò": ["hương"],
        "damn": ["it"],
        "fuck": ["boy"],
        "kích": ["dục"],
        "láo": ["chó"],
        "lùn": ["tịt"],
        "lộ": ["clip"],
        "massage": ["kích"],
        "má": ["mày"],
        "móc": ["lốp"],
        "mẹ": ["mày"],
        "như": ["cột"],
        "nâng": ["bi"],
        "não": ["phẳng"],
        "nện": ["nhau"],
        "phang": ["nhau"],
        "phim": ["heo"],
        "piss": ["off"],
        "quay": ["tay"],
        "rờ": ["cu"],
        "sờ": ["chim", "cu"],
        "thằng": ["chó", "khốn", "mặt", "ngu", "điên"],
        "vãi": ["đái"],
        "xoạc": ["nhau"],
        "óc": ["lợn"],
        "đù": ["má"],
        "đậu": ["má"],
        "đồ": ["chó", "khốn", "ngu", "điên"],
    ]
    static let chains: [String: [String]] = [
        "bố mày": ["đây"],
        "bố tiên": ["sư"],
        "cha mày": ["chứ"],
        "con đĩ": ["mẹ"],
        "cái máu": ["lồn"],
        "cút con": ["mẹ"],
        "mả cha": ["mày"],
        "mặt dày": ["vãi"],
        "mặt lồn": ["ra"],
        "mẹ kiếp": ["mày"],
        "ngu như": ["chó", "lợn"],
        "real hay": ["fake"],
        "thằng ất": ["ơ"],
        "tiên sư": ["bố"],
        "tổ cha": ["mày"],
        "vãi cả": ["lồn", "chưởng"],
        "óc bã": ["đậu"],
        "ông mày": ["đây"],
        "đcm thằng": ["này"],
        "đéo ai": ["thèm"],
        "đéo hiểu": ["sao"],
        "địt con": ["mẹ"],
        "địt cụ": ["mày"],
        "đồ chó": ["má"],
        "đồ ăn": ["hại"],
    ]
    static let triples: [String: Set<String>] = [
        "bố mày": ["đây"],
        "bố tiên": ["sư"],
        "cha mày": ["chứ"],
        "con mất": ["dạy"],
        "con đĩ": ["mẹ"],
        "câm mồm": ["lại"],
        "cút con": ["mẹ"],
        "im mồm": ["đi"],
        "mả cha": ["mày"],
        "mặt dày": ["vãi"],
        "mặt lồn": ["ra"],
        "mẹ kiếp": ["mày"],
        "ngu như": ["bò", "chó", "lợn"],
        "thằng khốn": ["nạn"],
        "thằng mất": ["dạy"],
        "thằng ất": ["ơ"],
        "tiên sư": ["bố"],
        "tổ cha": ["mày"],
        "vcl thật": ["sự"],
        "óc bã": ["đậu"],
        "ông mày": ["đây"],
        "đcm thằng": ["này"],
        "đm cuộc": ["đời"],
        "đéo ai": ["thèm"],
        "đéo hiểu": ["sao"],
        "đéo quan": ["tâm"],
        "địt con": ["mẹ"],
        "địt cụ": ["mày"],
        "đồ con": ["lợn"],
        "đồ khốn": ["nạn"],
        "đồ mất": ["dạy"],
        "đồ ăn": ["hại"],
    ]
}
