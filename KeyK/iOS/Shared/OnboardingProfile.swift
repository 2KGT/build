import Foundation

enum OnboardingProfile: String, CaseIterable, Hashable {
    case vi, mixed, en

    var titleKey: String {
        switch self {
        case .vi: return LK("Chủ yếu tiếng Việt")
        case .mixed: return LK("Việt + Anh nhiều")
        case .en: return LK("Chủ yếu tiếng Anh")
        }
    }

    var example: String {
        switch self {
        case .vi: return "Chiều nay mình đi cà phê nhé"
        case .mixed: return "Chiều nay họp team, nhớ check mail nha"
        case .en: return "See you at the meeting, nhớ mang laptop nhé"
        }
    }

    var samples: [String] {
        switch self {
        case .vi: return ["Chiều nay mình đi cà phê nhé", "Cảm ơn bạn nhiều lắm"]
        case .mixed: return ["Mai họp team lúc 9h, nhớ confirm nhé", "Gửi mình file slide trước deadline nha",
                             "His car is very fast"]
        case .en: return ["See you at the meeting, nhớ mang laptop nhé", "Thanks, I will check my email tonight"]
        }
    }

    var keyboardLanguage: String { self == .en ? "en" : "vi" }

    var values: [String: Bool] {
        switch self {
        case .vi: return OnboardingSettings.defaults
        case .mixed, .en:
            return Dictionary(uniqueKeysWithValues: OnboardingSettings.keys.map { ($0, true) })
        }
    }
}

enum OnboardingSettings {
    static let keys = ["autoRestore", "contextualEnglish", RetroEnglishUI.autoKey, RetroEnglishUI.frequencyKey,
                       "spaceSwipeLanguage", "swipeEnglish"]

    static let defaults: [String: Bool] = [
        "autoRestore": true, "contextualEnglish": true, RetroEnglishUI.autoKey: false,
        RetroEnglishUI.frequencyKey: false, "spaceSwipeLanguage": false, "swipeEnglish": true,
    ]

    static func current(_ read: (String) -> Bool?) -> [String: Bool] {
        Dictionary(uniqueKeysWithValues: keys.map { ($0, read($0) ?? defaults[$0]!) })
    }

    static func current(_ d: UserDefaults?) -> [String: Bool] {
        current { d?.object(forKey: $0) as? Bool }
    }

    static func match(_ current: [String: Bool], lastChosen: OnboardingProfile?) -> OnboardingProfile? {
        if current == OnboardingProfile.vi.values { return .vi }
        if current == OnboardingProfile.mixed.values { return lastChosen == .en ? .en : .mixed }
        return nil
    }

    static func changes(from current: [String: Bool], to profile: OnboardingProfile) -> [String] {
        let target = profile.values
        return keys.filter { current[$0] != target[$0] }
    }

    static func needsConfirmation(_ current: [String: Bool], applying profile: OnboardingProfile,
                                  lastChosen: OnboardingProfile?) -> Bool {
        match(current, lastChosen: lastChosen) == nil && !changes(from: current, to: profile).isEmpty
    }

    static func apply(_ profile: OnboardingProfile, to d: UserDefaults?, now: Date = Date()) {
        guard let d else { return }
        for k in keys { d.set(profile.values[k]!, forKey: k) }
        d.set(profile.rawValue, forKey: OnboardingFlow.profileKey)
        d.set(KeyboardLanguageRequest.encode(profile.keyboardLanguage, stamp: now.timeIntervalSince1970),
              forKey: KeyboardLanguageRequest.key)
    }

    static func titleKey(_ key: String) -> String {
        switch key {
        case "autoRestore": return LK("Tự khôi phục từ tiếng Anh")
        case "contextualEnglish": return LK("Quyết định theo ngữ cảnh")
        case RetroEnglishUI.autoKey: return LK("Tự sửa từ phía trước")
        case RetroEnglishUI.frequencyKey: return LK("Đoán từ trùng theo tần suất")
        case "spaceSwipeLanguage": return LK("Vuốt phím cách đổi Tiếng Việt / Tiếng Anh")
        case "swipeEnglish": return LK("Vuốt từ tiếng Anh")
        default: return key
        }
    }
}

enum OnboardingFlow {
    static let doneKey = "onboardingDone"
    static let profileKey = "onboardingProfile"
    static let tipKey = "mixedTypingTip"

    enum Screen: Equatable { case choose, tryIt }

    static func screen(done: Bool, profile: OnboardingProfile?, keyboardEnabled: Bool,
                       vniMode: Bool = false) -> Screen? {
        if done || vniMode { return nil }
        guard profile != nil else { return .choose }
        return keyboardEnabled ? .tryIt : nil
    }

    static func screen(_ d: UserDefaults?, keyboardEnabled: Bool) -> Screen? {
        screen(done: d?.bool(forKey: doneKey) ?? true,
               profile: d?.string(forKey: profileKey).flatMap(OnboardingProfile.init(rawValue:)),
               keyboardEnabled: keyboardEnabled,
               vniMode: d?.bool(forKey: "vniMode") ?? false)
    }

    static let keyboardRuntimeKeys: Set<String> = ["kbLastSeen", "kbFullAccess", "pasteNoPrompt"]
    static let appLaunchMarkers: Set<String> = ["rowAdjustStockBase", "rowAdjustDefaultFix"]

    static func upgradeWrites(existingKeys: Set<String>, settingKeys: Set<String>) -> [String: Bool]? {
        guard !existingKeys.contains(doneKey) else { return nil }
        let markers = settingKeys.union(appLaunchMarkers).subtracting(keyboardRuntimeKeys)
        return existingKeys.isDisjoint(with: markers) ? [doneKey: false] : [doneKey: true, tipKey: true]
    }

    @discardableResult
    static func migrate(_ d: UserDefaults?, settingKeys: Set<String>) -> [String: Bool]? {
        guard let d, let w = upgradeWrites(existingKeys: Set(d.dictionaryRepresentation().keys),
                                           settingKeys: settingKeys) else { return nil }
        for (k, v) in w { d.set(v, forKey: k) }
        return w
    }

    static func finish(_ d: UserDefaults?) { d?.set(true, forKey: doneKey) }

    static func dismissTip(_ d: UserDefaults?) { d?.set(false, forKey: tipKey) }
}

enum KeyboardLanguageRequest {
    static let key = "keyboardLanguageRequest"
    static let appliedKey = "keyboardLanguageRequestApplied"

    static func encode(_ language: String, stamp: TimeInterval) -> String {
        "\(language)@\(Int64(stamp * 1000))"
    }

    static func pending(request: String?, applied: String?) -> String? {
        guard let request, request != applied,
              let lang = request.split(separator: "@").first.map(String.init),
              lang == "vi" || lang == "en" else { return nil }
        return lang
    }
}
