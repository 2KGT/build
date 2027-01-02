enum CuratedPairs {
    static let pairs: Set<String> = [
        "bóc phốt", "bóp dái", "bóp vú", "chuyển khoản",
        "chốt đơn", "chờ xíu", "cà khịa", "cà na",
        "cái nịt", "còn hàng", "căng đét", "cẩu lương",
        "cố gắng", "của chóp", "dấu câu", "dấu nặng",
        "dồi ôi", "gõ dấu", "gõ nhầm", "gõ sai",
        "gõ tắt", "gõ vuốt", "khét lẹt", "kịch trần",
        "lầy lội", "lều báo", "lỗi nha", "mã giảm",
        "mãi đỉnh", "nhà mình", "nóc kịch", "phông bạt",
        "quá trời", "rảnh chưa", "rồi nha", "sống ảo",
        "tan làm", "thánh lầy", "thả thính", "thử gõ",
        "tăng ca", "ví dụ", "về chưa", "xu cà",
        "xỉu ngang", "ô dề", "được chưa", "đỉnh của",
        "đỉnh nóc", "ảo ma", "ối dồi", "ổn mà",
    ]
    static let triples: Set<String> = [
        "bản có dấu", "bản không dấu", "chữ có dấu", "chữ không dấu",
        "gì có đâu", "gõ có dấu", "gõ không dấu", "tin có dấu",
        "tin không dấu", "viết có dấu", "viết không dấu", "việt có dấu",
        "việt không dấu",
    ]
    static let nextOnly: Set<String> = [
        "check var", "chí minh", "chú rể", "cô dâu",
        "dâu chú", "hay fake", "hàn quốc", "hồ chí",
        "mò cu", "ngu vl", "nhật bản", "out trình",
        "real hay", "sờ cu", "trung quốc", "vãi lồn",
        "xịn sò", "đu trend", "đà nẵng", "đám cưới",
    ]
    static let tripleHeads: Set<String> = Set(triples.map { k in
        let p = k.split(separator: " "); return p[0] + " " + p[1]
    })
    static let tripleTails: Set<String> = Set(triples.map { k in
        let p = k.split(separator: " "); return p[1] + " " + p[2]
    })

    static func has(_ x: String?, _ a: String, _ b: String) -> Bool {
        if pairs.contains(a + " " + b) { return true }
        if let x, triples.contains(x + " " + a + " " + b) { return true }
        return false
    }

    static func swipe(_ x: String?, _ a: String, _ b: String) -> Bool {
        has(x, a, b) || nextOnly.contains(a + " " + b)
    }

    static func withNext(_ words: [String], after prev: String?, prev2: String?) -> [String] {
        guard let prev else { return words }
        let extra = next(after: prev, prev2: prev2).filter { !words.contains($0) }
        return extra.isEmpty ? words : words + extra
    }

    static func anyContext(_ a: String, _ b: String) -> Bool {
        let k = a + " " + b
        return pairs.contains(k) || tripleTails.contains(k)
    }

    static func hasTriple(_ x: String, _ a: String) -> Bool { tripleHeads.contains(x + " " + a) }

    static func next(after prev: String, prev2: String?) -> [String] {
        let p = prev.lowercased(), x = prev2?.lowercased()
        var out: [String] = []
        for k in pairs.union(nextOnly) where k.hasPrefix(p + " ") { out.append(String(k.dropFirst(p.count + 1))) }
        if let x {
            let h = x + " " + p + " "
            for k in triples where k.hasPrefix(h) { out.append(String(k.dropFirst(h.count))) }
        }
        return out.sorted()
    }
}
