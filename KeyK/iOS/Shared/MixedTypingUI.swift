import Foundation

enum MixedTypingItem: String, CaseIterable, Hashable {
    case section
    case spaceSwipeLanguage, userDictionary
    case autoRestore, contextualEnglish, retroEnglish, englishByFrequency

    enum Placement: CaseIterable { case top, advanced }

    var placement: Placement {
        switch self {
        case .section, .spaceSwipeLanguage, .userDictionary: return .top
        case .autoRestore, .contextualEnglish, .retroEnglish, .englishByFrequency: return .advanced
        }
    }

    var viTitle: String {
        switch self {
        case .section: return MixedTypingUI.titleKey
        case .autoRestore: return LK("Tự khôi phục từ tiếng Anh")
        case .contextualEnglish: return LK("Quyết định theo ngữ cảnh")
        case .retroEnglish: return LK("Tự sửa từ phía trước")
        case .englishByFrequency: return LK("Đoán từ trùng theo tần suất")
        case .spaceSwipeLanguage: return LK("Vuốt phím cách đổi Tiếng Việt / Tiếng Anh")
        case .userDictionary: return LK("Từ điển cá nhân")
        }
    }

    var keywords: String {
        switch self {
        case .section: return "mixed trộn song ngữ bilingual tiếng anh english việt anh"
        case .autoRestore: return "english google restore khôi phục nâng cao advanced"
        case .contextualEnglish: return "context ngữ cảnh english he is nâng cao advanced"
        case .retroEnglish: return "sửa ngược retro english thử nghiệm experimental nâng cao advanced"
        case .englishByFrequency: return "tần suất frequency his hí từ trùng collision thử nghiệm experimental nâng cao advanced"
        case .spaceSwipeLanguage: return "space ngôn ngữ english language vuốt phím cách tiếng việt tiếng anh"
        case .userDictionary: return "dictionary tên riêng thuật ngữ từ tiếng anh"
        }
    }

    var storageKey: String? {
        switch self {
        case .section, .userDictionary: return nil
        case .autoRestore: return "autoRestore"
        case .contextualEnglish: return "contextualEnglish"
        case .retroEnglish: return RetroEnglishUI.autoKey
        case .englishByFrequency: return RetroEnglishUI.frequencyKey
        case .spaceSwipeLanguage: return "spaceSwipeLanguage"
        }
    }
}

enum MixedTypingUI {
    static let titleKey = LK("Gõ lẫn tiếng Anh")
    static let advancedTitleKey = LK("Nâng cao")
    static let advancedSubtitleKey = LK("Khôi phục từ tiếng Anh, ngữ cảnh, khi trùng từ, sửa từ phía trước…")

    static let advancedItems: [MixedTypingItem] = MixedTypingItem.allCases.filter { $0.placement == .advanced }

    static let vniNoteKey = LK("Gõ VNI không làm đổi từ tiếng Anh nên không cần chỉnh phần này.")

    static func groupHidden(vniMode: Bool) -> Bool { vniMode }

    enum Row: Hashable { case profilePicker, vniNote, spaceSwipeLanguage, userDictionary, advanced }

    static func rows(vniMode: Bool) -> [Row] {
        groupHidden(vniMode: vniMode)
            ? [.vniNote, .spaceSwipeLanguage, .userDictionary]
            : [.profilePicker, .spaceSwipeLanguage, .userDictionary, .advanced]
    }

    static func isVisible(_ item: MixedTypingItem, vniMode: Bool) -> Bool {
        !(groupHidden(vniMode: vniMode) && item.placement == .advanced)
    }

    static func advancedRows(contextualEnglish: Bool, vniMode: Bool) -> [MixedTypingItem] {
        if groupHidden(vniMode: vniMode) { return [] }
        return contextualEnglish ? advancedItems : advancedItems.filter { !$0.dependsOnContext }
    }
}

extension MixedTypingItem {
    var dependsOnContext: Bool { self == .retroEnglish || self == .englishByFrequency }
}

enum TelexOnly {
    static let reasonKey = LK("Chỉ áp dụng cho Telex")
}

enum SettingsDeps {
    static let needsSuggestionsKey = LK("Cần bật Thanh gợi ý")

    enum TypingAdvancedRow: CaseIterable, Hashable { case simpleTelex, freeMarking, quickTelex, consonantShorthand, modernTone, teencode, autoCircumflex }

    static func typingAdvancedRows(vniMode: Bool) -> [TypingAdvancedRow] {
        vniMode ? [.consonantShorthand, .modernTone, .teencode, .autoCircumflex] : TypingAdvancedRow.allCases
    }

    enum SwipeRow: CaseIterable, Hashable { case swipeEnglish, neuralModel, trailEffect, trailSound, practice }

    static func swipeRows(swipeTyping: Bool) -> [SwipeRow] {
        swipeTyping ? SwipeRow.allCases : []
    }

    static func telexOnlyReason(vniMode: Bool) -> String? { vniMode ? TelexOnly.reasonKey : nil }

    static func autoFixAdjacentReason(showSuggestions: Bool) -> String? {
        showSuggestions ? nil : needsSuggestionsKey
    }
}

enum SettingsSearch {
    static func fold(_ s: String) -> String {
        s.replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func words(_ query: String) -> [String] {
        fold(query).split(separator: " ").map(String.init)
    }

    static func matches(viTitle: String, keywords: String, words: [String]) -> Bool {
        let hay = fold(viTitle + " " + (L10n.en[viTitle] ?? "") + " " + keywords)
        return !words.isEmpty && words.allSatisfy { hay.contains($0) }
    }
}
