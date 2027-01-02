import Foundation

enum AppFlavor {
    static let displayName = "KeyK"
    /// Công cụ ký lại (AltStore, Sideloadly, ESign…) hay đổi tên App Group: đọc tên thật lúc chạy.
    static let appGroup: String = {
        let base = "group.com.vstar.keyk"
        var groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url), let s = String(data: data, encoding: .isoLatin1),
           let a = s.range(of: "<plist"), let b = s.range(of: "</plist>"),
           let p = (try? PropertyListSerialization.propertyList(from: Data(s[a.lowerBound..<b.upperBound].utf8), format: nil)) as? [String: Any],
           let e = p["Entitlements"] as? [String: Any],
           let g = e["com.apple.security.application-groups"] as? [String] {
            groups += g
        }
        if groups.contains(base) { return base }
        return groups.first { $0.hasPrefix(base) } ?? groups.sorted().first ?? base
    }()
    static let urlScheme = "keyk"
    static let keyboardBundleID = "com.vstar.keyk.keyboard"

    static let plusProductID = "com.vstar.keyk.plus"
    static let tipProductIDs: [String] = []
    static let plusPriceHint = "69.000đ"

    static let defaultUILanguage = "vi"
    static let giphyAPIKey = "RnNNoLVfqtBnNfBuGgtS6MceWuYkVZQN"

    static let vietnameseInput = true
    static let countsKeystrokes = false
    static let spaceBarLogo = true

    static let defaultBuddy = "dragon"
    static let buddyCharacters: [String]? = nil
    static let freeBuddies = ["dragon", "chick", "boy", "cat", "girl", "panda", "shiba", "pig"]
    static let buddySkins: [String: (title: String, atlas: String)] = [
        "dragon": ("Khủng long", "keyk-dragon"),
        "chick": ("Khủng long quan", "keyk-chick"),
        "boy": ("Cu Shin", "keyk-boy"),
        "cat": ("Mèo mực", "keyk-cat"),
        "girl": ("Bé gái", "keyk-girl"),
        "panda": ("Hổ mập", "keyk-panda"),
        "shiba": ("Cún cau có", "keyk-shiba"),
        "pig": ("Trâu ngơ", "keyk-pig"),
    ]
}
