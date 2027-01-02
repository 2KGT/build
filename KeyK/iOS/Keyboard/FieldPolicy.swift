import UIKit

enum FieldPolicy {
    static func passthrough(keyboardType: UIKeyboardType,
                            contentType: UITextContentType?) -> Bool {
        switch keyboardType {
        case .emailAddress, .URL: return true
        default: break
        }
        guard let c = contentType else { return false }
        let literal: Set<UITextContentType> = [
            .username, .emailAddress, .URL, .oneTimeCode, .password, .newPassword,
        ]
        return literal.contains(c)
    }

    static func emailCompose(keyboardType: UIKeyboardType, contentType: UITextContentType?) -> Bool {
        guard keyboardType == .emailAddress || (contentType == .emailAddress && keyboardType != .URL) else {
            return false
        }
        guard let c = contentType else { return true }
        return ![UITextContentType.username, .URL, .oneTimeCode, .password, .newPassword].contains(c)
    }

    static func urlCompose(keyboardType: UIKeyboardType, contentType: UITextContentType?) -> Bool {
        guard keyboardType == .URL || (contentType == .URL && keyboardType != .emailAddress) else { return false }
        guard let c = contentType else { return true }
        return ![UITextContentType.username, .emailAddress, .oneTimeCode, .password, .newPassword].contains(c)
    }
}

struct EmailTokenGuard: Equatable {
    static func isSeparator(_ c: Character) -> Bool { c.isWhitespace || c == "," || c == ";" }
    static func isMark(_ c: Character) -> Bool { c == "@" || c == "." || c == "/" || c == ":" }
    static func hasMark<S: StringProtocol>(_ s: S) -> Bool { s.contains(where: isMark) }
    static func tokenTail(_ context: String) -> Substring {
        guard let i = context.lastIndex(where: isSeparator) else { return context[...] }
        return context[context.index(after: i)...]
    }

    private(set) var synced = false
    private(set) var literal = false
    private var prefixMark = false
    private(set) var shown = ""
    private(set) var raw = ""

    mutating func invalidate() { self = EmailTokenGuard() }

    mutating func sync(context: String?) {
        let tail = context.map(Self.tokenTail) ?? ""
        prefixMark = Self.hasMark(tail)
        literal = prefixMark
        shown = ""; raw = ""
        synced = true
    }

    func needsRestore(_ text: String) -> Bool { !literal && Self.hasMark(text) }

    func restorePlan(composed: String, composedRaw: String) -> (shown: String, raw: String)? {
        let s = shown + composed, r = raw + composedRaw
        return s == r ? nil : (s, r)
    }

    mutating func appended(shown s: String, raw r: String, text: String = "") {
        if let i = text.lastIndex(where: Self.isSeparator) {
            let rest = String(text[text.index(after: i)...])
            prefixMark = false
            shown = rest; raw = rest
            literal = Self.hasMark(rest)
            synced = true
            return
        }
        shown += s + text; raw += r + text
        if Self.hasMark(text) || Self.hasMark(s) { literal = true }
    }

    mutating func restored(to r: String, text: String) {
        shown = ""; raw = ""
        appended(shown: r, raw: r, text: text)
    }

    mutating func deletedOne() {
        guard synced else { return }
        guard let last = shown.last else { invalidate(); return }
        if raw.last == last {
            shown.removeLast(); raw.removeLast()
        } else {
            shown.removeLast()
            prefixMark = prefixMark || Self.hasMark(shown)
            shown = ""; raw = ""
        }
        literal = prefixMark || Self.hasMark(shown)
    }
}

extension FieldPolicy {
    static func autoShift(autocap: UITextAutocapitalizationType?, before: String) -> Bool? {
        switch autocap ?? .sentences {
        case .none: return nil
        case .allCharacters: return true
        case .words:
            return before.isEmpty || before.last?.isWhitespace == true
        case .sentences:
            return before.isEmpty
                || (before.hasSuffix(" ") && endsSentence(before))
                || before.hasSuffix("\n")
        @unknown default: return nil
        }
    }

    static func endsSentence(_ before: String) -> Bool {
        var pastSpace = false
        for ch in before.reversed() {
            if !pastSpace {
                if ch.unicodeScalars.allSatisfy({ CharacterSet.whitespaces.contains($0) }) { continue }
                pastSpace = true
            }
            if isClosingPunct(ch) { continue }
            return ch == "." || ch == "!" || ch == "?"
        }
        return false
    }

    private static func isClosingPunct(_ ch: Character) -> Bool {
        if ch == "\"" || ch == "'" { return true }
        guard ch.unicodeScalars.count == 1, let u = ch.unicodeScalars.first else { return false }
        switch u.properties.generalCategory {
        case .closePunctuation, .finalPunctuation: return true
        default: return false
        }
    }

    static func autoShift(enabled: Bool, autocap: UITextAutocapitalizationType?,
                          before: () -> String) -> Bool? {
        guard enabled else { return nil }
        return autoShift(autocap: autocap, before: before())
    }

    static func hostEchoKeepsHandShift(byHand: Bool, before: String?, decidedOn: String?) -> Bool {
        guard byHand, let before, let decidedOn else { return false }
        return before == decidedOn
    }
}

extension FieldPolicy {
    static func shortcutsAllowed(webSearch: Bool, tokenGuarded: Bool, inAddressBar: Bool) -> Bool {
        !tokenGuarded && (!webSearch || inAddressBar)
    }
}

struct FieldTraits: Equatable {
    var keyboardType: UIKeyboardType = .default
    var returnKeyType: UIReturnKeyType = .default
    var appearance: UIKeyboardAppearance = .default
    var autocorrection: UITextAutocorrectionType = .default
    var contentType: UITextContentType?
    var secure = false

    var passthrough: Bool {
        FieldPolicy.passthrough(keyboardType: keyboardType, contentType: contentType)
    }

    var emailCompose: Bool {
        !secure && FieldPolicy.emailCompose(keyboardType: keyboardType, contentType: contentType)
    }

    var urlCompose: Bool {
        !secure && FieldPolicy.urlCompose(keyboardType: keyboardType, contentType: contentType)
    }

    var tokenGuarded: Bool { emailCompose || urlCompose }

    var telexLiteral: Bool { passthrough && !tokenGuarded }

    var allowsMathResults: Bool { !passthrough && !secure }

    var allowsSuggestions: Bool { !secure && (autocorrection != .no || inputKind == .email) }

    var allowsAutoSpace: Bool {
        !passthrough && !secure && inputKind == .normal
    }

    var inputKind: KeyboardView.InputKind {
        switch keyboardType {
        case .numberPad, .numbersAndPunctuation, .decimalPad,
             .phonePad, .asciiCapableNumberPad:
            return .number
        case .emailAddress: return .email
        case .URL: return .url
        case .webSearch: return .search
        default: return .normal
        }
    }

    var logDescription: String {
        "keyboardType=\(keyboardType.rawValue) returnKeyType=\(returnKeyType.rawValue)"
            + " autocorrectionType=\(autocorrection.rawValue)"
            + " textContentType=\(contentType?.rawValue ?? "nil") secure=\(secure ? 1 : 0)"
    }

    static func needsReconfigure(old: FieldTraits?, new: FieldTraits) -> Bool {
        old != new
    }
}

extension FieldTraits {
    var sensitive: Bool {
        if secure { return true }
        guard let c = contentType else { return false }
        return [UITextContentType.password, .newPassword, .oneTimeCode].contains(c)
    }

    var preferredClipKind: ClipChip.Kind? {
        if let c = contentType {
            let address: Set<UITextContentType> = [.fullStreetAddress, .streetAddressLine1, .streetAddressLine2,
                                                   .addressCity, .addressState, .addressCityAndState, .sublocality, .location]
            if address.contains(c) { return .address }
            if c == .telephoneNumber { return .phone }
            if c == .oneTimeCode { return .otp }
        }
        if keyboardType == .phonePad || keyboardType == .namePhonePad { return .phone }
        return nil
    }

    var wantsURLChips: Bool { inputKind == .url || inputKind == .search }

    var appNoSuggestions: Bool {
        autocorrection == .no && !sensitive && !passthrough && inputKind != .number
    }

    var lowercaseSuggestions: Bool {
        guard !sensitive else { return false }
        if inputKind == .url || inputKind == .search { return true }
        switch returnKeyType {
        case .go, .search, .google, .yahoo: return true
        default: return false
        }
    }
}

struct LiteralFieldOverride: Equatable {
    static func eligible(_ t: FieldTraits?) -> Bool {
        guard let t, t.contentType == .oneTimeCode, !t.secure else { return false }
        guard t.keyboardType != .emailAddress, t.keyboardType != .URL else { return false }
        return t.telexLiteral
    }

    private(set) var active = false

    mutating func choose(_ lang: KeyboardLanguage, in t: FieldTraits?) -> Bool {
        guard Self.eligible(t) else { active = false; return false }
        active = lang == .vi
        return true
    }

    mutating func fieldLeft() { active = false }

    func telexLiteral(_ t: FieldTraits) -> Bool {
        t.telexLiteral && !(active && Self.eligible(t))
    }

    func engineLanguage(global: KeyboardLanguage, traits t: FieldTraits?) -> KeyboardLanguage {
        active && Self.eligible(t) ? .vi : global
    }

    func shownLanguage(global: KeyboardLanguage, traits t: FieldTraits?) -> KeyboardLanguage {
        guard Self.eligible(t) else { return global }
        return active ? .vi : .en
    }
}

enum StripMode: Equatable {
    case off
    case blank
    case tools
    case full

    var shown: Bool { self == .tools || self == .full }

    static func of(showSuggestions: Bool, traits t: FieldTraits, incognito: Bool,
                   suggestAnyway: Bool = false) -> StripMode {
        guard showSuggestions else { return .off }
        if t.allowsSuggestions { return .full }
        if overridesAppNoSuggest(suggestAnyway, traits: t, incognito: incognito) { return .full }
        if t.sensitive || incognito || t.inputKind == .number { return .blank }
        return .tools
    }

    static func overridesAppNoSuggest(_ suggestAnyway: Bool, traits t: FieldTraits, incognito: Bool) -> Bool {
        suggestAnyway && t.appNoSuggestions && !t.allowsSuggestions && !incognito
    }

    static func learns(learnWords: Bool, traits t: FieldTraits?, incognito: Bool) -> Bool {
        learnWords && !incognito && t?.emailCompose != true   // ô email: không học tên/địa chỉ
    }

    static func prefersURLChips(before: String, after: String) -> Bool {
        if before.isEmpty && after.isEmpty { return true }
        let token = before.reversed().prefix { !$0.isWhitespace }
        return token.contains(".") || String(token.reversed()).contains("://")
    }
}
