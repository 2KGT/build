import Foundation

struct NumberChip: Equatable {
    let display: String
    let replace: String
    let insert: String
}

enum NumberChips {
    static let maxDigits = 30
    static let maxPlainDigits = 12

    struct Dec: Equatable {
        var negative: Bool
        var int: String    // không số 0 thừa đầu; "0" cho số 0
        var frac: String   // không số 0 thừa cuối

        init(negative: Bool, int: String, frac: String) {
            var i = String(int.drop { $0 == "0" })
            if i.isEmpty { i = "0" }
            var f = frac
            while f.last == "0" { f.removeLast() }
            self.int = i; self.frac = f
            self.negative = negative && !(i == "0" && f.isEmpty)
        }

        func shifted(_ e: Int) -> Dec {
            let f = frac + String(repeating: "0", count: max(0, e - frac.count))
            return Dec(negative: negative, int: int + f.prefix(e), frac: String(f.dropFirst(e)))
        }
    }

    struct Literal {
        let value: Dec
        let groupSep: Character?
        let decSep: Character?
    }

    private static func isDigit(_ c: Character) -> Bool { c >= "0" && c <= "9" }

    static func parseNumber(_ s: String) -> Literal? {
        let chars = Array(s)
        guard let f = chars.first, let l = chars.last, isDigit(f), isDigit(l),
              chars.allSatisfy({ isDigit($0) || $0 == "." || $0 == "," }) else { return nil }
        let dots = chars.filter { $0 == "." }.count
        let commas = chars.filter { $0 == "," }.count
        var groupSep: Character? = nil
        var decSep: Character? = nil
        if dots > 0 && commas > 0 {
            let lastDot = chars.lastIndex(of: ".")!, lastComma = chars.lastIndex(of: ",")!
            decSep = lastDot > lastComma ? "." : ","
            groupSep = decSep == "." ? "," : "."
            if (decSep == "." ? dots : commas) != 1 { return nil }
        } else if commas > 0 {
            if commas == 1 { decSep = "," } else { groupSep = "," }
        } else if dots > 0 {
            if dots > 1 {
                groupSep = "."
            } else {
                let i = chars.firstIndex(of: ".")!
                let head = chars[..<i], tail = chars[(i + 1)...]
                if tail.count == 3, (1...3).contains(head.count), head.first != "0" {
                    groupSep = "."
                } else {
                    decSep = "."
                }
            }
        }
        var intPart = s[...], frac = ""[...]
        if let d = decSep, let i = s.firstIndex(of: d) {
            intPart = s[..<i]; frac = s[s.index(after: i)...]
        }
        var digits = ""
        if let g = groupSep {
            let groups = intPart.split(separator: g, omittingEmptySubsequences: false)
            guard let g0 = groups.first, (1...3).contains(g0.count),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }),
                  groups.allSatisfy({ $0.allSatisfy(isDigit) }) else { return nil }
            digits = groups.joined()
        } else {
            guard intPart.allSatisfy(isDigit) else { return nil }
            digits = String(intPart)
        }
        guard !digits.isEmpty, frac.allSatisfy(isDigit),
              digits.count <= maxDigits, frac.count <= maxDigits else { return nil }
        return Literal(value: Dec(negative: false, int: digits, frac: String(frac)),
                       groupSep: groupSep, decSep: decSep)
    }

    private static let digitWords = ["không", "một", "hai", "ba", "bốn",
                                     "năm", "sáu", "bảy", "tám", "chín"]

    private static func readTriple(_ n: Int, full: Bool, le: Bool) -> [String] {
        let h = n / 100, t = (n / 10) % 10, u = n % 10
        var w: [String] = []
        if full || h > 0 { w += [digitWords[h], "trăm"] }
        switch t {
        case 0:
            if u > 0 {
                if !w.isEmpty { w.append(le ? "lẻ" : "linh") }
                w.append(digitWords[u])
            }
        case 1:
            w.append("mười")
            if u == 5 { w.append("lăm") } else if u > 0 { w.append(digitWords[u]) }
        default:
            w += [digitWords[t], "mươi"]
            if u == 1 { w.append("mốt") } else if u == 5 { w.append("lăm") }
            else if u > 0 { w.append(digitWords[u]) }
        }
        return w
    }

    private static func readBelowBillion(_ n: Int, leading: Bool, le: Bool) -> [String] {
        var out: [String] = []
        var first = leading
        for (g, unit) in [(n / 1_000_000, "triệu"), ((n / 1000) % 1000, "nghìn"), (n % 1000, "")]
        where g > 0 {
            out += readTriple(g, full: !first, le: le)
            if !unit.isEmpty { out.append(unit) }
            first = false
        }
        return out
    }

    static func readInteger(_ digits: String, le: Bool = false) -> String {
        if digits.allSatisfy({ $0 == "0" }) { return "không" }
        var chunks: [Int] = []          // khối 9 chữ số, khối cao trước
        var rest = Substring(digits)
        while !rest.isEmpty {
            chunks.insert(Int(rest.suffix(9))!, at: 0)
            rest = rest.dropLast(min(9, rest.count))
        }
        while chunks.first == 0 { chunks.removeFirst() }
        var words = readBelowBillion(chunks[0], leading: true, le: le)
        for c in chunks.dropFirst() {
            words.append("tỷ")
            if c > 0 { words += readBelowBillion(c, leading: false, le: le) }
        }
        return words.joined(separator: " ")
    }

    static func read(_ d: Dec, le: Bool = false) -> String {
        var s = readInteger(d.int, le: le)
        if !d.frac.isEmpty {
            let f = d.frac
            let fw = f.count <= 2 && f.first != "0"
                ? readInteger(f, le: le)
                : f.map { digitWords[Int(String($0))!] }.joined(separator: " ")
            s += " phẩy " + fw
        }
        return d.negative ? "âm " + s : s
    }

    static func spell(_ canonical: String, le: Bool = false) -> String? {
        var s = Substring(canonical)
        let neg = s.first == "-"
        if neg { s = s.dropFirst() }
        let parts = s.split(separator: ",", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(isDigit) }),
              parts[0].count <= maxDigits else { return nil }
        return read(Dec(negative: neg, int: String(parts[0]),
                        frac: parts.count > 1 ? String(parts[1]) : ""), le: le)
    }

    private static let multipliers: [String: Int] = [
        "k": 3, "nghìn": 3, "ngàn": 3, "nghin": 3, "ngan": 3,
        "tr": 6, "triệu": 6, "trieu": 6,
        "tỷ": 9, "tỉ": 9, "ty": 9,
    ]
    private static let currencies: Set<String> = ["đ", "₫", "đồng", "vnd", "vnđ"]

    struct Amount: Equatable {
        let value: Dec
        let multiplier: Bool      // có k/tr/tỷ
        let currency: String?     // đ ₫ đồng vnd vnđ (đã lowercase)
        let grouped: Bool         // viết có phân nhóm nghìn
    }

    static func parseAmount(_ token: String) -> Amount? {
        let words = token.split(separator: " ", omittingEmptySubsequences: false)
        guard (1...2).contains(words.count) else { return nil }
        var w = Substring(words[0])
        let neg = w.first == "-" || w.first == "\u{2212}"
        if neg { w = w.dropFirst() }
        let numPart = w.prefix { isDigit($0) || $0 == "." || $0 == "," }
        guard let lit = parseNumber(String(numPart)) else { return nil }
        var suffix = w.dropFirst(numPart.count)
        if words.count == 2 {
            guard suffix.isEmpty, !words[1].isEmpty else { return nil }
            suffix = words[1]
        }
        let unit = String(suffix.prefix { !isDigit($0) }).lowercased()
        let tail = suffix.dropFirst(suffix.prefix { !isDigit($0) }.count)
        guard tail.allSatisfy(isDigit) else { return nil }
        if words.count == 2, unit.isEmpty || !tail.isEmpty { return nil }   // "12 5" không phải 1 số
        let value = Dec(negative: neg, int: lit.value.int, frac: lit.value.frac)
        let grouped = lit.groupSep != nil
        if unit.isEmpty {
            return Amount(value: value, multiplier: false, currency: nil, grouped: grouped)
        }
        if let e = multipliers[unit] {
            var v = value
            if !tail.isEmpty {   // "1tr2" = 1,2 triệu — chỉ sau số nguyên trơn, ≤3 chữ số
                guard lit.groupSep == nil, lit.decSep == nil, tail.count <= 3 else { return nil }
                v = Dec(negative: neg, int: lit.value.int, frac: String(tail))
            }
            v = v.shifted(e)
            guard v.int.count <= maxDigits else { return nil }
            return Amount(value: v, multiplier: true, currency: nil, grouped: grouped)
        }
        if currencies.contains(unit), tail.isEmpty {
            return Amount(value: value, multiplier: false, currency: unit, grouped: grouped)
        }
        return nil
    }

    static func group(_ digits: String, sep: Character) -> String {
        var out = ""
        for (i, c) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(sep) }
            out.append(c)
        }
        return out
    }

    static func formatMoney(_ d: Dec, symbol: String = "₫") -> String? {
        guard d.frac.isEmpty else { return nil }
        let body = (d.negative ? "-" : "") + group(d.int, sep: ".")
        return symbol == "đ" ? body + "đ" : body + " " + symbol
    }

    static func digitNearCaret(_ before: String) -> Bool {
        var tokens = 0, inToken = false
        for ch in before.reversed() {
            if ch.isNumber { return true }
            if ch.isWhitespace {
                if inToken { tokens += 1; inToken = false; if tokens >= 2 { return false } }
            } else {
                inToken = true
            }
        }
        return false
    }

    static func chip(before: String, le: Bool = false) -> NumberChip? {
        if before.hasSuffix("=") { return nil }
        var ctx = Substring(before)
        let hadSpace = ctx.hasSuffix(" ")
        if hadSpace { ctx = ctx.dropLast() }
        guard let last = ctx.last, !last.isWhitespace else { return nil }
        func lastWord(_ s: Substring) -> Substring {
            guard let i = s.lastIndex(where: { $0.isWhitespace }) else { return s }
            return s[s.index(after: i)...]
        }
        let w1 = lastWord(ctx)
        var token = String(w1)
        var amount = parseAmount(token)
        let rest1 = ctx.dropLast(w1.count)
        if rest1.hasSuffix(" ") {
            let w0 = lastWord(rest1.dropLast())
            if !w0.isEmpty, let a = parseAmount(w0 + " " + w1), a.multiplier || a.currency != nil {
                token = w0 + " " + w1; amount = a
            }
        }
        guard let a = amount else { return nil }
        let prefix = ctx.dropLast(token.count)
        let text: String?
        if a.multiplier {
            text = formatMoney(a.value, symbol: "₫")
        } else if let cur = a.currency {
            if (cur == "đ" || cur == "₫"), !a.grouped, a.value.int.count >= 4, a.value.frac.isEmpty {
                text = formatMoney(a.value, symbol: cur)
            } else {
                text = read(a.value, le: le) + " đồng"
            }
        } else {
            let plain = !a.grouped && !token.contains(",") && !token.contains(".")
            let digits = token.filter(isDigit)
            if plain && ((digits.count > 1 && digits.first == "0") || digits.count > maxPlainDigits) {
                return nil
            }
            text = read(a.value, le: le)
        }
        guard var t = text else { return nil }
        if atSentenceStart(prefix), let f = t.first, f.isLetter {
            t = f.uppercased() + t.dropFirst()
        }
        let sp = hadSpace ? " " : ""
        return NumberChip(display: t, replace: token + sp, insert: t + sp)
    }

    static func atSentenceStart(_ prefix: Substring) -> Bool {
        if prefix.hasSuffix("\n") { return true }
        let t = prefix.reversed().drop { $0 == " " || $0 == "\t" }
        guard let c = t.first else { return true }
        return c == "." || c == "!" || c == "?" || c == "\n"
    }
}
