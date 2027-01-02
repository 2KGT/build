import Foundation

struct ShortcutTable: Equatable {
    private(set) var entries: [String: String]
    private(set) var hasTokenKeys: Bool

    init(_ entries: [String: String] = [:]) {
        var clean: [String: String] = [:]
        for (k, v) in entries where Self.isValidKey(k) && !v.isEmpty { clean[k] = v }
        self.entries = clean
        self.hasTokenKeys = clean.keys.contains { !Self.isWordKey($0) }
    }

    var isEmpty: Bool { entries.isEmpty }

    static func isValidKey(_ k: String) -> Bool {
        !k.isEmpty && k.count <= 64 && !k.contains(where: { $0.isWhitespace })
    }

    static func isWordKey(_ k: String) -> Bool { !k.isEmpty && k.allSatisfy { $0.isLetter } }

    static func isAlnumKey(_ k: String) -> Bool {
        var letter = false, digit = false
        for c in k {
            if c.isLetter { letter = true } else if c.isNumber { digit = true } else { return false }
        }
        return letter && digit
    }

    func expansion(for typed: String) -> String? {
        guard !typed.isEmpty else { return nil }
        if let e = entries[typed] { return e }
        let lower = typed.lowercased()
        guard lower != typed, let e = entries[lower] else { return nil }
        return Self.applyCase(typed: typed, to: e)
    }

    static func applyCase(typed: String, to e: String) -> String? {
        let letters = typed.filter { $0.isLetter }
        guard let first = letters.first else { return e }
        if letters.count >= 2, typed == typed.uppercased() { return e.uppercased() }
        let rest = letters.dropFirst()
        if first.isUppercase, String(rest) == String(rest).lowercased() {
            guard let c = e.first else { return e }
            return c.uppercased() + e.dropFirst()
        }
        return nil
    }

    func wordExpansion(composed: String, raw: String) -> String? {
        func ok(_ k: String) -> Bool { Self.isWordKey(k) || Self.isAlnumKey(k) }
        if let e = expansion(for: composed), ok(composed) { return e }
        if raw != composed, let e = expansion(for: raw), ok(raw) { return e }
        return nil
    }

    static func trailingToken(_ context: String) -> String? {
        var start = context.endIndex
        while start > context.startIndex {
            let prev = context.index(before: start)
            if context[prev].isWhitespace { break }
            start = prev
        }
        guard start < context.endIndex else { return nil }
        return String(context[start...])
    }

    func tokenExpansion(context: String) -> (token: String, expansion: String)? {
        guard hasTokenKeys, let token = Self.trailingToken(context),
              !Self.isWordKey(token), let e = expansion(for: token) else { return nil }
        return (token, e)
    }

    static func triggersWord(_ boundary: String) -> Bool {
        guard let c = boundary.first else { return false }
        return c.isWhitespace || c.isNewline || wordTriggers.contains(c)
    }
    private static let wordTriggers: Set<Character> = [
        ".", ",", ";", ":", "!", "?", ")", "]", "}", "\"", "'", "…", "”", "’", "»",
    ]

    static func triggersToken(_ boundary: String) -> Bool {
        guard let c = boundary.first else { return false }
        return c.isWhitespace || c.isNewline
    }

    static func triggersAlnum(_ boundary: String) -> Bool { triggersWord(boundary) }

    static func isGlued(word: String, context: String?) -> Bool {
        guard let ctx = context else { return false }
        guard ctx.hasSuffix(word) else { return true }
        guard let prev = ctx.dropLast(word.count).last else { return false }
        return prev.isLetter || prev.isNumber || glueChars.contains(prev)
    }
    private static let glueChars: Set<Character> = ["/", "#", "@", ".", "_", "-", ":", "\\", "~", "&", "=", "+", "%"]
}

enum ShortcutFile {
    static let header = "# KeyK — bảng gõ tắt"

    static func exportYAML(_ table: [String: String]) -> String {
        var out = header + "\n"
        for key in table.keys.sorted() {
            let value = table[key]!
            out += "\(quoteKeyIfNeeded(key)): \(quoteValueIfNeeded(value))\n"
        }
        return out
    }

    private static func quoteKeyIfNeeded(_ k: String) -> String {
        let needs = k.contains(":") || k.hasPrefix("#") || k.hasPrefix(";") || k.hasPrefix("//")
            || k.hasPrefix("\"") || k.hasPrefix("'")
        return needs ? "\"" + escape(k) + "\"" : k
    }

    private static func quoteValueIfNeeded(_ v: String) -> String {
        if v.contains("\n") || v.contains("\r") { return "\"" + escape(v) + "\"" }
        let needs = v.hasPrefix(" ") || v.hasSuffix(" ") || v.hasPrefix("'") || v.hasPrefix("\"") || v.hasPrefix("#")
        return needs ? "\"\(v)\"" : v
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
    }

    private static func unescape(_ s: String) -> String {
        guard s.contains("\\") else { return s }
        var out = ""
        var it = s.makeIterator()
        while let c = it.next() {
            guard c == "\\" else { out.append(c); continue }
            guard let n = it.next() else { out.append("\\"); break }
            switch n {
            case "n": out.append("\n")
            case "t": out.append("\t")
            case "\\": out.append("\\")
            case "\"": out.append("\"")
            default: out.append("\\"); out.append(n)
            }
        }
        return out
    }

    static func parse(_ text: String) -> [String: String] {
        let text = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        if let data = text.data(using: .utf8),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String], !dict.isEmpty {
            return ShortcutTable(dict).entries
        }
        var out: [String: String] = [:]
        for rawLine in text.split(omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") || line.hasPrefix("//") { continue }
            var key: String
            var rest: Substring
            if line.hasPrefix("\""), let (k, after) = quotedPrefix(Substring(line)) {
                let r = after.drop(while: { $0 == " " || $0 == "\t" })
                guard r.first == ":" else { continue }
                key = k; rest = r.dropFirst()
            } else {
                guard let colon = line.firstIndex(of: ":") else { continue }
                key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                rest = line[line.index(after: colon)...]
            }
            var value = rest.trimmingCharacters(in: .whitespaces)
            if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
                value = unescape(String(value.dropFirst().dropLast()))
            } else if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
                value = String(value.dropFirst().dropLast())
            }
            key = key.trimmingCharacters(in: .whitespaces)
            guard ShortcutTable.isValidKey(key), !value.isEmpty else { continue }
            out[key] = value
        }
        return out
    }

    private static func quotedPrefix(_ s: Substring) -> (String, Substring)? {
        var i = s.index(after: s.startIndex)
        var raw = ""
        while i < s.endIndex {
            let c = s[i]
            if c == "\\" {
                let n = s.index(after: i)
                guard n < s.endIndex else { return nil }
                raw.append(c); raw.append(s[n])
                i = s.index(after: n)
                continue
            }
            if c == "\"" { return (unescape(raw), s[s.index(after: i)...]) }
            raw.append(c)
            i = s.index(after: i)
        }
        return nil
    }

    static func merge(_ current: [String: String], _ imported: [String: String])
        -> (table: [String: String], added: Int, replaced: Int) {
        var out = current
        var added = 0, replaced = 0
        for (k, v) in imported {
            if let old = out[k] { if old != v { replaced += 1 } } else { added += 1 }
            out[k] = v
        }
        return (out, added, replaced)
    }

    static let suggested: [String: String] = [
        "ko": "không",
        "dc": "được",
        "đc": "được",
        "vs": "với",
        "mn": "mọi người",
        "trc": "trước",
        "cty": "công ty",
        "bsi": "bác sĩ",
        "stk": "số tài khoản",
        "->": "→",
    ]

    static let storeKey = "shortcuts"
    static let enabledKey = "shortcutsEnabled"
}

enum ShortcutOrder {
    static let storeKey = "shortcutsAdded"

    static func times(from d: UserDefaults?) -> [String: Int64] {
        (d?.dictionary(forKey: storeKey) ?? [:]).compactMapValues { ($0 as? NSNumber)?.int64Value }
    }
    static func setTimes(_ t: [String: Int64], in d: UserDefaults?) {
        d?.set(t.mapValues { NSNumber(value: $0) }, forKey: storeKey)
    }

    static func nowMs(_ d: Date = Date()) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    static func sorted<S: Sequence>(_ keys: S, times: [String: Int64]) -> [String] where S.Element == String {
        keys.sorted { a, b in
            switch (times[a], times[b]) {
            case let (x?, y?): return x != y ? x > y : a < b
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return a < b
            }
        }
    }

    static func changedKeys(from old: [String: String], to new: [String: String]) -> [String] {
        new.compactMap { old[$0.key] == $0.value ? nil : $0.key }
    }

    static func stamped<S: Sequence>(_ times: [String: Int64], keys: S, now: Int64,
                                     table: [String: String]) -> [String: Int64] where S.Element == String {
        var out = times.filter { table[$0.key] != nil }
        for k in keys where table[k] != nil { out[k] = now }
        return out
    }

    static func updated(_ times: [String: Int64], from old: [String: String], to new: [String: String],
                        now: Int64) -> [String: Int64] {
        stamped(times, keys: changedKeys(from: old, to: new), now: now, table: new)
    }

    static func imported(_ times: [String: Int64], fileTimes: [String: Int64]?, old: [String: String],
                         file: [String: String], table: [String: String], now: Int64) -> [String: Int64] {
        var out = updated(times, from: old, to: table, now: now)
        guard let fileTimes else { return out }
        for k in file.keys where table[k] != nil { out[k] = fileTimes[k] }
        return out
    }
}

enum ShortcutLearning {
    static func words(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init)
    }
}

enum SystemTextReplacement {
    static let enabledKey = "useSystemTextReplacement"
    static let snapshotKey = "systemTextReplacementSnapshot"
    static let maxEntries = 2000
    static let snapshotSampleCount = 20

    static func entries(from pairs: [(input: String, text: String)]) -> [String: String] {
        var out: [String: String] = [:]
        for p in pairs.prefix(maxEntries) {
            let k = p.input.trimmingCharacters(in: .whitespaces)
            guard p.input != p.text, k != p.text, !p.text.isEmpty, ShortcutTable.isValidKey(k) else { continue }
            if out[k] == nil { out[k] = p.text }
        }
        return out
    }

    static func merged(own: [String: String], system: [String: String]) -> ShortcutTable {
        guard !system.isEmpty else { return ShortcutTable(own) }
        let ownLower = Set(own.keys.map { $0.lowercased() })
        var all = own
        for (k, v) in system where !ownLower.contains(k.lowercased()) { all[k] = v }
        return ShortcutTable(all)
    }

    struct Snapshot: Equatable {
        var count: Int
        var sample: [String]

        init(count: Int, sample: [String]) { self.count = count; self.sample = sample }

        init(_ entries: [String: String]) {
            count = entries.count
            sample = Array(entries.keys.sorted().prefix(SystemTextReplacement.snapshotSampleCount))
        }

        var plist: [String: Any] { ["count": count, "sample": sample] }

        init?(plist: Any?) {
            guard let d = plist as? [String: Any], let c = d["count"] as? Int else { return nil }
            count = c
            sample = d["sample"] as? [String] ?? []
        }
    }

    static func writeSnapshot(_ s: Snapshot, to d: UserDefaults?) {
        guard let d, Snapshot(plist: d.object(forKey: snapshotKey)) != s else { return }
        d.set(s.plist, forKey: snapshotKey)
    }

    static func readSnapshot(_ d: UserDefaults?) -> Snapshot? {
        Snapshot(plist: d?.object(forKey: snapshotKey))
    }
}

final class SupplementaryLexiconCache {
    typealias Pairs = [(input: String, text: String)]
    private let request: (@escaping (Pairs) -> Void) -> Void
    private(set) var pairs: Pairs?
    private var waiting: [(Pairs) -> Void] = []
    private(set) var requestCount = 0

    init(request: @escaping (@escaping (Pairs) -> Void) -> Void) { self.request = request }

    func get(_ completion: @escaping (Pairs) -> Void) {
        if let pairs { completion(pairs); return }
        waiting.append(completion)
        guard waiting.count == 1 else { return }
        requestCount += 1
        request { [weak self] p in
            let deliver = {
                guard let self else { return }
                self.pairs = p
                let w = self.waiting
                self.waiting = []
                w.forEach { $0(p) }
            }
            if Thread.isMainThread { deliver() } else { DispatchQueue.main.async(execute: deliver) }
        }
    }
}
