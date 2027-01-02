import Foundation

enum RetroEnglishUI {
    static let autoKey = "retroactiveEnglish"
    static let frequencyKey = "englishByFrequency"

    static func switchVisible(contextualEnglish: Bool, vniMode: Bool = false) -> Bool {
        contextualEnglish && !vniMode
    }

    static var undoChipLabel: String {
        "\u{21A9}\u{FE0E} " + (L10n.isEnglish ? "Undo" : "Khôi phục")
    }
}
