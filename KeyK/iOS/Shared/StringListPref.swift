import Foundation

enum StringListPref {
    static func clean(_ items: [String], maxItems: Int, maxLength: Int) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in items {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty, s.count <= maxLength, seen.insert(s).inserted else { continue }
            out.append(s)
            if out.count == maxItems { break }
        }
        return out
    }

    static func decode(_ json: String?, maxItems: Int, maxLength: Int) -> [String] {
        guard let data = json?.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return clean(arr.compactMap { $0 as? String }, maxItems: maxItems, maxLength: maxLength)
    }

    static func encode(_ items: [String], maxItems: Int, maxLength: Int) -> String {
        let c = clean(items, maxItems: maxItems, maxLength: maxLength)
        guard let data = try? JSONSerialization.data(withJSONObject: c, options: [.withoutEscapingSlashes]),
              let s = String(data: data, encoding: .utf8) else { return "[]" }
        return s
    }

    static func normalize(_ json: String, maxItems: Int, maxLength: Int) -> String? {
        guard let data = json.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) is [Any] else { return nil }
        return encode(decode(json, maxItems: maxItems, maxLength: maxLength), maxItems: maxItems, maxLength: maxLength)
    }
}

enum CustomSymbols {
    static let key = "customSymbols"
    static let maxItems = 60
    static let maxLength = 40

    static func load(_ d: UserDefaults?) -> [String] {
        StringListPref.decode(d?.string(forKey: key), maxItems: maxItems, maxLength: maxLength)
    }
    static func save(_ items: [String], _ d: UserDefaults?) {
        d?.set(StringListPref.encode(items, maxItems: maxItems, maxLength: maxLength), forKey: key)
    }
    static func adding(_ text: String, to items: [String]) -> [String]? {
        let out = StringListPref.clean(items + [text], maxItems: maxItems, maxLength: maxLength)
        return out.count > items.count ? out : nil
    }
}
