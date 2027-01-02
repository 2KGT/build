import Foundation

enum TranslatePrefs {
    static let targetKey = "translateTarget"
    static let defaultTarget = "en"
    static let vietnamese = "vi"

    static let knownTargets = [
        "ar-AE", "ar-SA", "da", "de", "de-AT", "de-CH", "en", "en-AU", "en-CA", "en-GB",
        "en-IE", "en-IN", "en-NZ", "en-SG", "en-ZA", "es", "es-CL", "es-MX", "es-US", "fi",
        "fr", "fr-BE", "fr-CA", "fr-CH", "he", "hi", "id", "it", "it-CH", "ja", "ko", "ms",
        "nb", "nl", "nl-BE", "pl", "pt", "pt-PT", "ru", "sv", "th", "tr", "uk", "zh",
        "zh-HK", "zh-TW",
    ]

    static func base(_ id: String) -> String {
        String(id.split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? Substring(id)).lowercased()
    }

    static func normalized(_ v: String?) -> String {
        guard let v, !v.isEmpty, base(v) != vietnamese else { return defaultTarget }
        return v
    }

    static func target(_ d: UserDefaults?) -> String { normalized(d?.string(forKey: targetKey)) }

    static let aiKey = "translateAI"
    static func useAI(_ d: UserDefaults?) -> Bool { d?.bool(forKey: aiKey) ?? false }

    static func setTarget(_ v: String, _ d: UserDefaults?) { d?.set(normalized(v), forKey: targetKey) }

    static let extraKey = "translateExtraTargets"
    static let maxExtras = 3

    static func extraTargets(_ d: UserDefaults?) -> [String] {
        extras(StringListPref.decode(d?.string(forKey: extraKey), maxItems: 16, maxLength: 12), main: target(d))
    }
    static func extras(_ ids: [String], main: String) -> [String] {
        var seen: Set<String> = [main]
        var out: [String] = []
        for id in ids where base(id) != vietnamese && seen.insert(id).inserted {
            out.append(id)
            if out.count == maxExtras { break }
        }
        return out
    }
    static func setExtraTargets(_ ids: [String], _ d: UserDefaults?) {
        d?.set(StringListPref.encode(extras(ids, main: target(d)), maxItems: maxExtras, maxLength: 12), forKey: extraKey)
    }
    static func allTargets(_ d: UserDefaults?) -> [String] { [target(d)] + extraTargets(d) }

    static func displayName(_ id: String, uiLanguage: String = L10n.lang) -> String {
        let name = Locale(identifier: uiLanguage).localizedString(forIdentifier: id) ?? id
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func pickerTargets(_ ids: [String], uiLanguage: String = L10n.lang) -> [String] {
        let loc = Locale(identifier: uiLanguage)
        var seen = Set<String>()
        let ok = ids.filter { base($0) != vietnamese && seen.insert($0).inserted }
        return ok.map { ($0, displayName($0, uiLanguage: uiLanguage)) }
            .sorted { $0.1.compare($1.1, locale: loc) == .orderedAscending }
            .map(\.0)
    }
}

enum TranslateDirection {
    struct Pair: Equatable {
        let source: String
        let target: String
    }

    static func resolve(detected: String?, target: String) -> Pair? {
        guard let d = detected, !d.isEmpty else { return nil }
        let t = TranslatePrefs.normalized(target)
        if TranslatePrefs.base(d) == TranslatePrefs.base(t) {
            return Pair(source: t, target: TranslatePrefs.vietnamese)
        }
        return Pair(source: d, target: t)
    }
}
