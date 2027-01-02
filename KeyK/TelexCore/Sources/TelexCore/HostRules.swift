import Foundation

public enum HostRules {
    public static let prefix = "@"

    public static let allowedModes: Set<String> = ["passthrough", "marked"]

    public static func isHostKey(_ id: String) -> Bool { id.hasPrefix(prefix) }
    public static func key(forHost host: String) -> String { prefix + host }
    public static func host(ofKey id: String) -> String? {
        isHostKey(id) ? String(id.dropFirst(prefix.count)) : nil
    }

    public static func normalize(_ input: String) -> String? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasPrefix(prefix) { s.removeFirst(prefix.count) }
        if let r = s.range(of: "://") { s = String(s[r.upperBound...]) }
        if let i = s.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) { s = String(s[..<i]) }
        if let at = s.lastIndex(of: "@") { s = String(s[s.index(after: at)...]) }   // user:pass@host
        if let colon = s.lastIndex(of: ":") { s = String(s[..<colon]) }             // :port
        while s.hasSuffix(".") { s.removeLast() }
        guard !s.isEmpty, s.count <= 253, !s.hasPrefix("."), !s.contains("..") else { return nil }
        guard s.unicodeScalars.allSatisfy({
            ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39)
                || $0 == "-" || $0 == "."
        }) else { return nil }
        guard s == "localhost" || s.contains(".") else { return nil }
        return s
    }

    static let bundleIDLeads: Set<String> = [
        "com", "org", "net", "io", "dev", "app", "co", "me", "us", "uk", "de", "fr", "jp", "cn",
        "vn", "ai", "edu", "gov", "info", "tv", "eu", "ch", "nl", "se", "ru", "au", "ca", "it",
        "es", "at", "be", "pl", "kr", "in", "br", "xyz", "tech", "sh", "is", "to", "fm", "im",
    ]

    public static func looksLikeHost(_ text: String, isInstalledApp: (String) -> Bool) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix(prefix) { return normalize(t) != nil }
        guard let host = normalize(t) else { return false }
        if t.contains("://") || t.contains("/") || t.contains(":") { return true }
        if isInstalledApp(t) { return false }
        if t != t.lowercased() { return false }            // bundle ids carry capitals, hosts do not
        let labels = host.split(separator: ".").map(String.init)
        guard let lead = labels.first, let last = labels.last else { return false }
        if host == "localhost" { return true }
        if labels.count == 4, labels.allSatisfy({ UInt8($0) != nil }) { return true }   // IPv4
        return bundleIDLeads.contains(last) && !bundleIDLeads.contains(lead)
    }

    public static func mode(forHost host: String?, rules: [String: String]) -> String? {
        guard let host = host?.lowercased(), !host.isEmpty, !rules.isEmpty else { return nil }
        var candidate = Substring(host)
        while true {
            if let m = rules[prefix + candidate], allowedModes.contains(m) { return m }
            guard let dot = candidate.firstIndex(of: ".") else { return nil }
            candidate = candidate[candidate.index(after: dot)...]
            if !candidate.contains(".") && candidate != "localhost" { return nil }   // never match a bare TLD
        }
    }
}
