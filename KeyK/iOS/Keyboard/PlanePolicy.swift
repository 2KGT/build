enum PlanePolicy {
    static func returnToLettersOnSpace(inSymbolPlane: Bool, typedInPlane: Bool,
                                       numericField: Bool) -> Bool {
        inSymbolPlane && typedInPlane && !numericField
    }

    static let clauseEnders: Set<String> = [",", "\"", "'", ";", "&", "$", "@",
                                            "\u{2026}", "\u{201D}", "\u{2019}", "\u{00BB}"]
    static let digitSeparators: Set<String> = [".", ",", ":"]

    static func returnToLettersAfterSymbol(_ inserted: String, mode: SymbolReturn = .auto,
                                           inSymbolPlane: Bool, numericField: Bool,
                                           before: Character?) -> Bool {
        guard inSymbolPlane, !numericField, !inserted.isEmpty else { return false }
        switch mode {
        case .off: return false
        case .auto: guard clauseEnders.contains(inserted) else { return false }
        case .always: guard !isNumeral(inserted) else { return false }
        }
        if digitSeparators.contains(inserted), let b = before, b.isASCII, b.isNumber { return false }
        return true
    }

    static func isNumeral(_ s: String) -> Bool {
        !s.isEmpty && s.unicodeScalars.allSatisfy {
            switch $0.properties.generalCategory {
            case .decimalNumber, .letterNumber, .otherNumber: return true
            default: return false
            }
        }
    }

    static func needsBefore(_ inserted: String, mode: SymbolReturn) -> Bool {
        mode != .off && digitSeparators.contains(inserted)
    }

    static func shiftOnReturnToLetters(autoShift: Bool?) -> Bool {
        autoShift ?? false
    }

    enum Target { case letters, symbols, emoji, emojiSearch, templates }

    static func clearsShiftLeavingLetters(to target: Target) -> Bool {
        switch target {
        case .symbols, .emoji, .emojiSearch: return true
        case .letters, .templates: return false
        }
    }
}
