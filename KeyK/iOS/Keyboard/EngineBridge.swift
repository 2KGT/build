import Foundation
import TelexCore

protocol TextProxyLike {
    func insertText(_ text: String)
    func deleteBackward()
    var isSecure: Bool { get }
    var contextBeforeInput: String? { get }
    var contextAfterInput: String? { get }
    var hasSelection: Bool { get }
    func moveCaret(by utf16Offset: Int) -> Bool
}

extension TextProxyLike {
    func moveCaret(by utf16Offset: Int) -> Bool { false }
}

struct KeyboardSettings {
    var freeMarking = true
    var simpleTelex = false
    var liveSpellCheck = true
    var autoRestore = true
    var quickTelex = true
    var consonantShorthand = false
    var modernTone = false
    var teencode = false
    var autoCircumflex = false
    var showSuggestions = true
    var learnWords = true      // đi theo showSuggestions (không còn toggle riêng)
    var filterSensitive = true
    var hapticFeedback = false // rung phím — chỉ hoạt động khi có Full Access
    var hapticStrength = KeyHaptics.defaultPercent
    var keySound = false
    var keySoundVolume = 50
    var keySoundStyle = KeySoundStyle.defaultStyle.rawValue
    var autoFixAdjacent = true
    var contextualEnglish = true
    var retroEnglishAuto = false
    var englishByFrequency = false
    var reEditWord = true
    var swipeTyping = false
    var swipeEnglish = true
    var swipeFuto = false
    var vniMode = false
    var smartTouch = true
    var shortcutsEnabled = true
    var shortcutsInAddressBar = false
    var shortcuts = ShortcutTable()
    var useSystemTextReplacement = true
    var addTonesChip = false
    var numberChips = true
    var phraseSuggestions = true
    var properNameSuggestions = true
    var rawKeysSuggestion = true
    var mathResults = true
    var textToolsEnabled = true
    var aiProofread = false
    var suggestInNoSuggestFields = true
    var emojiSuggest = true
    var suggestionCount = SuggestionCount.auto
    var pasteButton = true
    var autoCapitalize = true
    var spaceSwipeLanguage = false
    var trackpadSpeed = TrackpadSpeed.defaultValue
    var autoSpaceAfterPunct = false
    var doubleSpacePeriod = DoubleSpacePeriod.defaultValue
    var swipeKeyCommands = false
    var autoCorrect = true
    var longPressNumbers = true
    var longPressSymbols = false
    var flickDownAlternates = false
    var holdShiftSymbols = true
    var templatesSendLabel = false

    #if DEBUG
    nonisolated(unsafe) static var debugLoadCount = 0
    #endif
    static let keySoundMigrationMarkers: Set<String> = KeyGeometry.StockSize.userStateKeys
        .union(OnboardingFlow.appLaunchMarkers).union(["keySoundVolume", "keySoundStyle"])
    nonisolated(unsafe) private static var keySoundMigrationMemo: (id: ObjectIdentifier, writes: [String: Any])?
    static func keySoundMigration(_ d: UserDefaults) -> [String: Any]? {
        if d.bool(forKey: KeySoundMigration.flagKey) { return nil }
        if let m = keySoundMigrationMemo, m.id == ObjectIdentifier(d) { return m.writes }
        guard let w = KeySoundMigration.migrateIfNeeded(d, markers: keySoundMigrationMarkers) else { return nil }
        if !d.bool(forKey: KeySoundMigration.flagKey) { keySoundMigrationMemo = (ObjectIdentifier(d), w) }
        return w
    }

    static func load() -> KeyboardSettings {
        #if DEBUG
        debugLoadCount += 1
        #endif
        var s = KeyboardSettings()
        guard let d = UserDefaultsProvider.shared else { return s }
        if d.object(forKey: "freeMarking") != nil { s.freeMarking = d.bool(forKey: "freeMarking") }
        if d.object(forKey: "simpleTelex") != nil { s.simpleTelex = d.bool(forKey: "simpleTelex") }
        if d.object(forKey: "liveSpellCheck") != nil { s.liveSpellCheck = d.bool(forKey: "liveSpellCheck") }
        if d.object(forKey: "autoRestore") != nil { s.autoRestore = d.bool(forKey: "autoRestore") }
        if d.object(forKey: "quickTelex") != nil { s.quickTelex = d.bool(forKey: "quickTelex") }
        if d.object(forKey: "consonantShorthand") != nil { s.consonantShorthand = d.bool(forKey: "consonantShorthand") }
        if d.object(forKey: "modernTone") != nil { s.modernTone = d.bool(forKey: "modernTone") }
        if d.object(forKey: "teencode") != nil { s.teencode = d.bool(forKey: "teencode") }
        if d.object(forKey: "autoCircumflex") != nil { s.autoCircumflex = d.bool(forKey: "autoCircumflex") }
        if d.object(forKey: "showSuggestions") != nil { s.showSuggestions = d.bool(forKey: "showSuggestions") }
        if d.object(forKey: "filterSensitive") != nil { s.filterSensitive = d.bool(forKey: "filterSensitive") }
        if d.object(forKey: "hapticFeedback") != nil { s.hapticFeedback = d.bool(forKey: "hapticFeedback") }
        if d.object(forKey: "hapticStrength") != nil { s.hapticStrength = max(10, min(100, d.integer(forKey: "hapticStrength"))) }
        if d.object(forKey: "keySound") != nil { s.keySound = d.bool(forKey: "keySound") }
        if d.object(forKey: "keySoundVolume") != nil { s.keySoundVolume = max(0, min(100, d.integer(forKey: "keySoundVolume"))) }
        if let v = d.string(forKey: "keySoundStyle"), KeySoundStyle(rawValue: v) != nil { s.keySoundStyle = v }
        if let w = keySoundMigration(d) {   // #210: một lần; đã chạy ⇒ chỉ một lần đọc bool
            if let v = w["keySound"] as? Bool { s.keySound = v }
            if let v = w["keySoundStyle"] as? String { s.keySoundStyle = v }
        }
        if d.object(forKey: "autoFixAdjacent") != nil { s.autoFixAdjacent = d.bool(forKey: "autoFixAdjacent") }
        if d.object(forKey: "contextualEnglish") != nil { s.contextualEnglish = d.bool(forKey: "contextualEnglish") }
        if d.object(forKey: RetroEnglishUI.autoKey) != nil { s.retroEnglishAuto = d.bool(forKey: RetroEnglishUI.autoKey) }
        if d.object(forKey: RetroEnglishUI.frequencyKey) != nil { s.englishByFrequency = d.bool(forKey: RetroEnglishUI.frequencyKey) }
        if d.object(forKey: "reEditWord") != nil { s.reEditWord = d.bool(forKey: "reEditWord") }
        if d.object(forKey: "swipeTyping") != nil { s.swipeTyping = d.bool(forKey: "swipeTyping") }
        if d.object(forKey: "swipeEnglish") != nil { s.swipeEnglish = d.bool(forKey: "swipeEnglish") }
        if d.object(forKey: "swipeFuto") != nil { s.swipeFuto = d.bool(forKey: "swipeFuto") }
        if d.object(forKey: "vniMode") != nil { s.vniMode = d.bool(forKey: "vniMode") }
        if d.object(forKey: "smartTouch") != nil { s.smartTouch = d.bool(forKey: "smartTouch") }
        if d.object(forKey: ShortcutFile.enabledKey) != nil { s.shortcutsEnabled = d.bool(forKey: ShortcutFile.enabledKey) }
        if s.shortcutsEnabled, let dict = d.dictionary(forKey: ShortcutFile.storeKey) as? [String: String] {
            s.shortcuts = ShortcutTable(dict)
        }
        if d.object(forKey: SystemTextReplacement.enabledKey) != nil {
            s.useSystemTextReplacement = d.bool(forKey: SystemTextReplacement.enabledKey)
        }
        let flags: [(String, WritableKeyPath<KeyboardSettings, Bool>)] = [
            ("addTonesChip", \.addTonesChip), ("numberChips", \.numberChips),
            ("phraseSuggestions", \.phraseSuggestions), ("properNameSuggestions", \.properNameSuggestions),
            ("rawKeysSuggestion", \.rawKeysSuggestion),
            ("shortcutsInAddressBar", \.shortcutsInAddressBar),
            ("mathResults", \.mathResults), ("textToolsEnabled", \.textToolsEnabled),
            (PlusFeature.aiProofreadKey, \.aiProofread),
            ("suggestInNoSuggestFields", \.suggestInNoSuggestFields),
            ("emojiSuggest", \.emojiSuggest), ("pasteButton", \.pasteButton),
            ("autoCapitalize", \.autoCapitalize), ("spaceSwipeLanguage", \.spaceSwipeLanguage),
            ("longPressNumbers", \.longPressNumbers), ("longPressSymbols", \.longPressSymbols),
            ("holdShiftSymbols", \.holdShiftSymbols), ("flickDownAlternates", \.flickDownAlternates),
            ("autoCorrect", \.autoCorrect), ("autoSpaceAfterPunct", \.autoSpaceAfterPunct),
            (DoubleSpacePeriod.key, \.doubleSpacePeriod),
            ("swipeKeyCommands", \.swipeKeyCommands), (TemplateSend.key, \.templatesSendLabel)]
        for (k, kp) in flags where d.object(forKey: k) != nil { s[keyPath: kp] = d.bool(forKey: k) }
        s.suggestionCount = SuggestionCount.load(d)
        s.trackpadSpeed = TrackpadSpeed.load(d)
        s.learnWords = s.showSuggestions   // bật gợi ý = bật học (quyết định 2026-07-24)
        return s
    }

    func textToolsActive(unlocked: Bool = PlusGate.isUnlocked(.textTools)) -> Bool {
        unlocked && textToolsEnabled
    }
}

enum UserDefaultsProvider {
    nonisolated(unsafe) static var shared: UserDefaults? =
        UserDefaults(suiteName: AppFlavor.appGroup)
}

final class EngineBridge {
    private var engine = TelexEngine()
    private let settings: KeyboardSettings

    var passthrough = false

    var emailField = false { didSet { email.invalidate() } }
    private var email = EmailTokenGuard()
    private var emailActive: Bool { emailField && !englishMode }

    var reachBackAllowed = true
    private var editingFinishedWord = false

    var shortcutsAllowed = true

    private struct ExpansionUndo {
        let typed: String
        let expansion: String
        let boundary: String
        var autoCorrect = false
        var retro = false
    }
    private var expansionUndo: ExpansionUndo? { didSet { retroOffer = nil } }

    private(set) var retroOffer: RetroCorrection?
    var retroUndoAvailable: Bool { expansionUndo?.retro == true }
    var revertedRetro = false
    private(set) var expandedAtLastBoundary = false

    var autoCorrector: ((String) -> String?)?
    var revertedAutoCorrect: String?
    var autoCorrectUndo: (original: String, fixed: String)? {
        guard let u = expansionUndo, u.autoCorrect else { return nil }
        return (u.typed, u.expansion)
    }

    private var lastWasOwnBoundary = false

    private struct LetterUndo {
        let engine: TelexEngine
        let removed: String      // chữ phím đó đã xoá khỏi màn hình
        let inserted: String     // chữ phím đó đã chèn
        let ownBoundary: Bool
        var swipe: SwipeOpen? = nil
        var settled: SettledCommit? = nil
        var enWord = ""
    }
    private var letterUndo: LetterUndo?
    var letterUndoEnabled = true

    struct SwipeOpen: Equatable {
        var fresh = true
        var accepted = false
        var literal: String? = nil
        var shortcutKey: String? = nil
    }
    struct SettledCommit: Equatable {
        let word: String
        let accepted: Bool
    }
    private var swipeOpen: SwipeOpen?
    private var settledCommit: SettledCommit?

    private(set) var englishMode = false
    private var enWord = ""

    private var shortcutTable: ShortcutTable

    var effectiveShortcuts: ShortcutTable {
        settings.shortcutsEnabled ? shortcutTable : ShortcutTable()
    }

    func swipeShortcutExpansion(for word: String) -> String? {
        guard settings.shortcutsEnabled, shortcutsAllowed, !passthrough, !emailField,
              !shortcutTable.isEmpty, ShortcutTable.isWordKey(word) else { return nil }
        return shortcutTable.expansion(for: word)
    }

    func setSystemReplacements(_ system: [String: String]) {
        guard settings.shortcutsEnabled, settings.useSystemTextReplacement else { return }
        shortcutTable = SystemTextReplacement.merged(own: settings.shortcuts.entries, system: system)
        onShortcutsChanged?(shortcutTable)
    }

    var onShortcutsChanged: ((ShortcutTable) -> Void)?

    init(settings: KeyboardSettings = .load()) {
        self.settings = settings
        self.shortcutTable = settings.shortcuts
        engine = EngineBridge.configuredEngine(settings)
    }

    static func configuredEngine(_ settings: KeyboardSettings) -> TelexEngine {
        var engine = TelexEngine()
        engine.freeMarking = settings.freeMarking
        engine.simpleTelex = settings.simpleTelex
        engine.liveSpellCheck = settings.liveSpellCheck
        engine.eagerEnglishRestore = settings.autoRestore
        engine.quickTelex = settings.quickTelex
        engine.consonantShorthand = settings.consonantShorthand
        engine.modernTone = settings.modernTone
        engine.teencode = settings.teencode
        engine.autoCircumflex = settings.autoCircumflex
        engine.contextualEnglish = settings.contextualEnglish
        engine.vniMode = settings.vniMode
        engine.retroactiveEnglish = settings.contextualEnglish
        engine.englishByFrequency = settings.englishByFrequency
        return engine
    }

    private(set) var continued: (before: String, word: String)?

    func letter(_ ch: Character, proxy: TextProxyLike) {
        letterUndo = nil
        expansionUndo = nil
        continued = nil
        guard !proxy.isSecure, !passthrough else {
            proxy.insertText(String(ch))
            letterUndo = LetterUndo(engine: engine, removed: "", inserted: String(ch),
                                    ownBoundary: lastWasOwnBoundary)
            return
        }
        if emailActive {
            if !email.synced { email.sync(context: proxy.contextBeforeInput) }
            if email.literal {                        // token địa chỉ: phím thô, ⌫ thường
                proxy.insertText(String(ch))
                email.appended(shown: String(ch), raw: String(ch))
                lastWasOwnBoundary = false
                return
            }
        }
        if swipeOpen != nil {
            letterAfterSwipe(ch, proxy: proxy)
            return
        }
        letterCore(ch, proxy: proxy)
        letterUndo?.settled = settledCommit
    }

    @discardableResult
    func setEnglish(_ on: Bool, proxy: TextProxyLike) -> String {
        guard on != englishMode else { return "" }
        let final = isComposing ? boundary("", proxy: proxy, expand: false) : ""
        englishMode = on
        engine.reset(); engine.forgetLastCommit()
        enWord = ""; letterUndo = nil; swipeOpen = nil; lastWasOwnBoundary = true
        email.invalidate()
        return final
    }

    func convertComposing(toEnglish: Bool, proxy: TextProxyLike) -> Bool {
        guard toEnglish != englishMode, swipeOpen == nil, isComposing, !proxy.isSecure,
              !passthrough, !emailField else { return false }
        let shown = typedWord
        guard CompositionSync.canDelete(shown.count, expected: shown,
                                        context: { proxy.contextBeforeInput }, threshold: 1) else { return false }
        let target: String
        if toEnglish {
            target = engine.rawKeystrokes
            guard !target.isEmpty else { return false }
            engine.reset(); engine.forgetLastCommit()
            enWord = target
        } else {
            let raw = enWord
            let snapshot = engine
            for ch in raw { _ = engine.feed(ch) }
            guard engine.rawKeystrokes == raw else { engine = snapshot; return false }  // phím engine không nhận / tràn
            target = engine.composed
            enWord = ""
        }
        englishMode = toEnglish
        letterUndo = nil; expansionUndo = nil; lastWasOwnBoundary = false
        email.invalidate()
        if target != shown {
            for _ in 0..<shown.count { proxy.deleteBackward() }
            proxy.insertText(target)
        }
        TouchLog.write("lang flick: convert word → \(toEnglish ? "en" : "vi")")
        return true
    }

    @discardableResult
    func flickLanguage(toEnglish: Bool, convertWord: Bool, proxy: TextProxyLike) -> String {
        if convertWord, convertComposing(toEnglish: toEnglish, proxy: proxy) { return "" }
        return setEnglish(toEnglish, proxy: proxy)
    }

    var vniMode: Bool { settings.vniMode }

    func vniDigit(_ ch: Character, proxy: TextProxyLike) -> Bool {
        guard settings.vniMode, !englishMode, ch.isASCII, ch.isNumber, !proxy.isSecure, !passthrough else { return false }
        if emailActive, email.literal { return false }  // token địa chỉ: số là số
        if let open = swipeOpen {
            guard open.literal == nil, !engine.isEmpty else { return false }
            let snapshot = engine
            let before = engine.composed
            let action = engine.feed(ch)
            if case .replace(let bs, let insert) = action, bs > 0,
               engine.composed != before + String(ch),
               safeToApply(action, expected: before, proxy: proxy) {
                letterUndo = nil
                apply(action, literal: String(ch), proxy: proxy)
                letterUndo = LetterUndo(engine: snapshot, removed: String(before.suffix(bs)),
                                        inserted: insert, ownBoundary: false,
                                        swipe: open, settled: settledCommit)
                swipeOpen = SwipeOpen(fresh: false, accepted: open.accepted)
                lastWasOwnBoundary = false
                return true
            }
            engine = snapshot
            return false
        }
        if !engine.isEmpty {
            letter(ch, proxy: proxy)
            return true
        }
        let midOnly = ch == "6" || ch == "9"
        guard !lastWasOwnBoundary, settings.reEditWord, canReachBack,
              isReEditKey(ch) || isVowelReEditKey(ch) || midOnly else {
            return false
        }
        if midOnly, !(proxy.contextAfterInput?.first?.isLetter ?? false) { return false }
        letterUndo = nil
        return seedWordBeforeCaret(then: ch, proxy: proxy, vietnameseOnly: !isReEditKey(ch))
    }

    private func letterAfterSwipe(_ ch: Character, proxy: TextProxyLike) {
        guard var open = swipeOpen else { return }
        let stroked = swipeStroke
        swipeStroke = nil
        var again = false
        if open.literal == nil, !settings.vniMode, ch == "d" || ch == "D" {
            if let u = stroked, engine.composed == u.new,
               CompositionSync.canDelete(u.new.count, expected: u.new, context: { proxy.contextBeforeInput }) {
                for _ in 0..<u.new.count { proxy.deleteBackward() }
                proxy.insertText(u.old)
                engine = u.engine
                open = u.open
                swipeOpen = open
                editingFinishedWord = false
                again = true
            } else if Self.strokeReEditApplies(to: engine.composed) {
                let snapshot = engine
                let old = engine.composed
                if strokeWord(old, proxy: proxy) {
                    letterUndo = LetterUndo(engine: snapshot, removed: old, inserted: engine.composed,
                                            ownBoundary: false, swipe: open, settled: settledCommit)
                    swipeStroke = SwipeStroke(old: old, new: engine.composed, engine: snapshot, open: open)
                    swipeOpen = SwipeOpen(fresh: false, accepted: open.accepted)
                    lastWasOwnBoundary = false
                    return
                }
            }
        }
        defer { if again { letterCore(ch, proxy: proxy); letterUndo = nil } }
        let snapshot = engine
        let before = open.literal ?? engine.composed
        if open.literal == nil, isReEditKey(ch) {
            let action = engine.feed(ch)
            if case .replace(let bs, let insert) = action, bs > 0,
               engine.composed != before + String(ch),
               safeToApply(action, expected: before, proxy: proxy) {
                apply(action, literal: String(ch), proxy: proxy)
                letterUndo = LetterUndo(engine: snapshot, removed: String(before.suffix(bs)),
                                        inserted: insert, ownBoundary: false,
                                        swipe: open, settled: settledCommit)
                swipeOpen = SwipeOpen(fresh: false, accepted: open.accepted)
                lastWasOwnBoundary = false
                return
            }
            engine = snapshot
            if freeMarkWord(before, key: ch, proxy: proxy) {   // chế độ chặt: w vẫn sửa từ vuốt
                swipeOpen = SwipeOpen(fresh: false, accepted: open.accepted)
                lastWasOwnBoundary = false
                return
            }
        }
        let settledBefore = settledCommit
        let final = boundary(" ", proxy: proxy)      // xoá swipeOpen + letterUndo
        settledCommit = SettledCommit(word: final, accepted: open.accepted)
        letterCore(ch, proxy: proxy)
        guard let u = letterUndo, u.removed.isEmpty else { letterUndo = nil; return }
        letterUndo = LetterUndo(engine: snapshot, removed: before, inserted: final + " " + u.inserted,
                                ownBoundary: false, swipe: open, settled: settledBefore)
    }

    func takeSettledCommit() -> SettledCommit? {
        defer { settledCommit = nil }
        return settledCommit
    }

    var isSwipeWordOpen: Bool { swipeOpen != nil }
    var isFreshSwipeWord: Bool { swipeOpen?.fresh == true }
    var openWordAccepted: Bool { swipeOpen?.accepted ?? false }

    @discardableResult
    func insertSwipeWord(_ word: String, accepted: Bool = false, literal: Bool = false,
                         shortcutKey: String? = nil, proxy: TextProxyLike) -> SettledCommit? {
        letterUndo = nil
        expansionUndo = nil
        var committed = settledCommit
        settledCommit = nil
        if !engine.isEmpty || swipeOpen?.literal != nil || !enWord.isEmpty {
            let wasAccepted = swipeOpen?.accepted ?? false
            let final = boundary(" ", proxy: proxy, expand: false)
            if !final.isEmpty { committed = SettledCommit(word: final, accepted: wasAccepted) }
        } else if SwipeSpacing.needsLeadingSpace(before: proxy.contextBeforeInput) {
            engine.forgetLastCommit()                  // ⌫ không mở lại từ cũ qua " " của mình
            proxy.insertText(" ")
        }
        proxy.insertText(word)
        openSwipeWord(word, accepted: accepted, literal: literal || shortcutKey != nil)
        if let shortcutKey, swipeOpen != nil { swipeOpen?.shortcutKey = shortcutKey }
        return committed
    }

    func replaceSwipeWord(with word: String, literal: Bool = false, accepted: Bool = true,
                          proxy: TextProxyLike) -> Bool {
        guard let open = swipeOpen, open.literal != nil || !engine.isEmpty else { return false }
        let composed = open.literal ?? engine.composed
        guard CompositionSync.canDelete(composed.count, expected: composed,
                                        context: { proxy.contextBeforeInput }) else {
            reset()
            return false
        }
        letterUndo = nil
        for _ in 0..<composed.count { proxy.deleteBackward() }
        proxy.insertText(word)
        openSwipeWord(word, accepted: accepted, literal: literal)
        return true
    }

    func restoreRevisedWord(old: String, new: String, proxy: TextProxyLike) -> Bool {
        guard let open = swipeOpen, open.literal != nil || !engine.isEmpty else { return false }
        let tail = new + " " + (open.literal ?? engine.composed)
        guard let ctx = proxy.contextBeforeInput, ctx.hasSuffix(tail) else { return false }
        letterUndo = nil
        expansionUndo = nil
        for _ in 0..<tail.count { proxy.deleteBackward() }
        proxy.insertText(old + String(tail.dropFirst(new.count)))
        engine.forgetLastCommit()            // ⌫ không mở lại "new" đã rời màn hình
        return true
    }

    private struct SwipeStroke {
        let old: String, new: String
        let engine: TelexEngine
        let open: SwipeOpen
    }
    private var swipeStroke: SwipeStroke?

    private func openSwipeWord(_ word: String, accepted: Bool, literal: Bool = false) {
        lastWasOwnBoundary = false
        swipeStroke = nil
        if literal {
            engine.reset()
            engine.forgetLastCommit()                 // ⌫ không mở lại từ trước qua từ Anh
            swipeOpen = passthrough ? nil : SwipeOpen(fresh: true, accepted: accepted, literal: word)
            return
        }
        if !passthrough, engine.seed(word),
           engine.peekCommitText(autoRestore: settings.autoRestore) == word {
            swipeOpen = SwipeOpen(fresh: true, accepted: accepted)
        } else {
            engine.reset()
            swipeOpen = nil
        }
    }

    private func letterCore(_ ch: Character, proxy: TextProxyLike) {
        let ownBoundary = lastWasOwnBoundary
        lastWasOwnBoundary = false
        if englishMode {
            letterUndo = letterUndoEnabled ? LetterUndo(engine: engine, removed: "", inserted: String(ch),
                                                        ownBoundary: ownBoundary, enWord: enWord) : nil
            enWord.append(ch)
            proxy.insertText(String(ch))
            return
        }
        let editing = editingFinishedWord
        editingFinishedWord = false
        if editing, !engine.isEmpty, !settings.vniMode, canReachBack {
            let word = engine.composed
            if ch == "d" || ch == "D", Self.strokeReEditApplies(to: word),
               strokeWord(word, proxy: proxy) { return }
            if freeMarkWord(word, key: ch, proxy: proxy) { return }
        }
        if engine.isEmpty, !ownBoundary, settings.reEditWord, canReachBack {
            if isStrokeReEdit(ch, proxy: proxy) {
                if strokeWordBeforeCaret(proxy: proxy) { return }
            } else if isReEditKey(ch) {
                if seedWordBeforeCaret(then: ch, proxy: proxy) { return }
                if freeMarkWordBeforeCaret(key: ch, proxy: proxy) { return }
            } else if isVowelReEditKey(ch) {
                if seedWordBeforeCaret(then: ch, proxy: proxy, vietnameseOnly: true) { return }
            } else if Self.isMidWordStrokeKey(ch, vni: settings.vniMode) {
                if seedWordBeforeCaret(then: ch, proxy: proxy, vietnameseOnly: true) { return }
            }
            if continueWordBeforeCaret(ch, proxy: proxy) { return }
        }
        let before = engine.composed
        defer {   // phím dấu còn biến đổi từ ⇒ vẫn đang sửa; phím nối chữ ⇒ thôi
            if editing, engine.composed != before + String(ch) { editingFinishedWord = true }
        }
        let snapshot: TelexEngine? = letterUndoEnabled ? engine : nil
        let action = engine.feed(ch)
        guard safeToApply(action, expected: before, proxy: proxy) else {
            reset()
            apply(engine.feed(ch), literal: String(ch), proxy: proxy)
            return
        }
        apply(action, literal: String(ch), proxy: proxy)
        guard let snapshot else { letterUndo = nil; return }
        switch action {
        case .replace(let bs, let insert):
            letterUndo = LetterUndo(engine: snapshot, removed: String(before.suffix(bs)),
                                    inserted: insert, ownBoundary: ownBoundary)
        case .passthrough:
            letterUndo = LetterUndo(engine: snapshot, removed: "", inserted: String(ch),
                                    ownBoundary: ownBoundary)
        case .none:
            letterUndo = LetterUndo(engine: snapshot, removed: "", inserted: "",
                                    ownBoundary: ownBoundary)
        }
    }

    func undoLastLetter(proxy: TextProxyLike) -> Bool {
        expansionUndo = nil
        guard let u = letterUndo else { return false }
        letterUndo = nil
        if let ctx = proxy.contextBeforeInput, !ctx.hasSuffix(u.inserted) { return false }
        for _ in 0..<u.inserted.count { proxy.deleteBackward() }
        if !u.removed.isEmpty { proxy.insertText(u.removed) }
        engine = u.engine
        lastWasOwnBoundary = u.ownBoundary
        swipeOpen = u.swipe
        settledCommit = u.settled
        enWord = u.enWord
        return true
    }

    @discardableResult
    func symbolBoundary(_ text: String, proxy: TextProxyLike) -> String {
        let spaced = swipeOpen?.fresh == true && SwipeSpacing.startsWord(text)
            && SwipeSpacing.spaceBefore(text, afterSwipe: true, before: proxy.contextBeforeInput)
        return boundary(spaced ? " " + text : text, proxy: proxy)
    }

    @discardableResult
    func boundary(_ text: String, proxy: TextProxyLike, expand: Bool = true) -> String {
        letterUndo = nil
        editingFinishedWord = false
        expansionUndo = nil
        expandedAtLastBoundary = false
        let literal = swipeOpen?.literal
        let wasSwipe = swipeOpen != nil
        swipeOpen = nil
        guard !proxy.isSecure, !passthrough else { if !text.isEmpty { proxy.insertText(text) }; return "" }
        defer { if text.contains("\n") { engine.resetContext() } }
        if let literal, engine.isEmpty {
            engine.noteExternalWord(literal, english: true)   // chức năng mở mạch, nội dung thì chờ từ Anh thứ hai
            if !text.isEmpty { proxy.insertText(text) }
            lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
            return literal
        }
        if emailActive { return emailBoundary(text, proxy: proxy) }
        if englishMode {
            if expand, !wasSwipe, let expanded = tryExpandShortcut(text, proxy: proxy) { return expanded }
            let word = enWord
            enWord = ""
            if !text.isEmpty { proxy.insertText(text) }
            lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
            return word
        }
        if expand, !wasSwipe, let expanded = tryExpandShortcut(text, proxy: proxy) { return expanded }
        if expand, !wasSwipe, let ac = autoCorrector, let fixed = tryAutoCorrect(ac, text, proxy: proxy) { return fixed }
        let before = engine.composed
        var action = engine.commitBoundary(autoRestore: settings.autoRestore, boundary: text.first)
        if !safeToApply(action, expected: before, proxy: proxy) {
            reset()
            action = .none
        }
        var final = before
        if case let .replace(bs, insert) = action {
            final = String(before.dropLast(bs)) + insert
        }
        apply(action, literal: "", proxy: proxy)
        if let c = engine.pendingRetroCorrection, c.flipBack { applyFlipBack(c, proxy: proxy) }
        if !text.isEmpty { proxy.insertText(text) }
        lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
        if engine.retroactiveEnglish { retroAfterBoundary(text, proxy: proxy) }
        else { for ch in text { engine.noteBoundaryCharacter(ch) } }
        return final
    }

    private func retroAfterBoundary(_ text: String, proxy: TextProxyLike) {
        for ch in text { engine.noteBoundaryCharacter(ch) }
        guard let c = engine.pendingRetroCorrection else { return }
        guard !text.contains("\n"), !proxy.hasSelection else { return }
        guard settings.retroEnglishAuto else { retroOffer = c; return }
        guard Self.retroMatches(c.expected, proxy.contextBeforeInput) else {
            TouchLog.write("retro: context lệch → không sửa")
            return
        }
        _ = engine.takeRetroCorrection()
        TouchLog.edit(bs: c.backspaces, insertLen: c.insert.count, insert: c.insert)
        for _ in 0..<c.backspaces { proxy.deleteBackward() }
        proxy.insertText(c.insert)
        expansionUndo = ExpansionUndo(typed: c.expected, expansion: c.insert, boundary: "", retro: true)
    }

    private func applyFlipBack(_ c: RetroCorrection, proxy: TextProxyLike) {
        guard !proxy.hasSelection, Self.retroMatches(c.expected, proxy.contextBeforeInput) else {
            TouchLog.write("flip-back: context lệch → không sửa")
            return
        }
        _ = engine.takeRetroCorrection()
        TouchLog.edit(bs: c.backspaces, insertLen: c.insert.count, insert: c.insert)
        for _ in 0..<c.backspaces { proxy.deleteBackward() }
        proxy.insertText(c.insert)
    }

    static func retroMatches(_ expected: String, _ ctx: String?) -> Bool {
        guard let ctx, !expected.isEmpty else { return false }
        let e = Array(expected.unicodeScalars), c = Array(ctx.unicodeScalars.suffix(e.count))
        return c == e
    }

    static func retroLabel(_ c: RetroCorrection, context: String?) -> String {
        let exp = Array(c.expected.unicodeScalars), ins = Array(c.insert.unicodeScalars)
        var suf = 0
        while suf < exp.count, suf < ins.count, exp[exp.count - 1 - suf] == ins[ins.count - 1 - suf] { suf += 1 }
        var pre: [Unicode.Scalar] = []
        if let context, retroMatches(c.expected, context) {
            pre = Array(context.unicodeScalars.dropLast(exp.count).suffix(64))
        }
        let full = pre + ins
        func inWord(_ s: Unicode.Scalar) -> Bool { CharacterSet.alphanumerics.contains(s) || s == "'" || s == "\u{2019}" }
        var start = pre.count, end = max(start, full.count - suf)
        while start > 0, inWord(full[start - 1]) { start -= 1 }
        while end < full.count, inWord(full[end]) { end += 1 }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: full[start..<end])
        let label = String(out).trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? c.insert.trimmingCharacters(in: .whitespacesAndNewlines) : label
    }

    @discardableResult
    func applyRetroOffer(proxy: TextProxyLike) -> Bool {
        guard let c = retroOffer else { return false }
        retroOffer = nil
        guard !proxy.isSecure, !passthrough, !proxy.hasSelection,
              Self.retroMatches(c.expected, proxy.contextBeforeInput) else {
            TouchLog.write("retro offer: context lệch → không sửa")
            return false
        }
        if engine.pendingRetroCorrection == c { _ = engine.takeRetroCorrection() } else { engine.resetContext() }
        TouchLog.edit(bs: c.backspaces, insertLen: c.insert.count, insert: c.insert)
        for _ in 0..<c.backspaces { proxy.deleteBackward() }
        proxy.insertText(c.insert)
        return true
    }

    @discardableResult
    func revertRetro(proxy: TextProxyLike) -> Bool {
        guard let u = expansionUndo, u.retro else { return false }
        expansionUndo = nil
        return undoExpansion(u, proxy: proxy)
    }

    @discardableResult
    func backspace(proxy: TextProxyLike) -> Bool {
        letterUndo = nil
        editingFinishedWord = false
        retroOffer = nil
        if let u = expansionUndo {
            expansionUndo = nil
            if undoExpansion(u, proxy: proxy) { return false }
        }
        lastWasOwnBoundary = false
        let open = swipeOpen
        swipeOpen = nil
        guard !proxy.isSecure, !passthrough else { proxy.deleteBackward(); return false }
        if let key = open?.shortcutKey, let lit = open?.literal, open?.fresh == true, engine.isEmpty {
            if CompositionSync.canDelete(lit.count, expected: lit, context: { proxy.contextBeforeInput }) {
                for _ in 0..<lit.count { proxy.deleteBackward() }
                proxy.insertText(key)
                swipeOpen = SwipeOpen(fresh: false, accepted: true, literal: key)
                TouchLog.write("shortcut undo (vuốt): -\(lit.count) +\(key.count)")
            } else {
                proxy.deleteBackward()
            }
            return false
        }
        if let lit = open?.literal, open?.fresh == true, engine.isEmpty {
            if CompositionSync.canDelete(lit.count, expected: lit, context: { proxy.contextBeforeInput }) {
                for _ in 0..<lit.count { proxy.deleteBackward() }
            } else {
                TouchLog.write("failsafe: swipe-word ⌫ len=\(lit.count) → ⌫ thường")
                proxy.deleteBackward()
            }
            return false
        }
        if open?.fresh == true, !engine.isEmpty {
            let composed = engine.composed
            engine.reset()
            if CompositionSync.canDelete(composed.count, expected: composed,
                                         context: { proxy.contextBeforeInput }) {
                for _ in 0..<composed.count { proxy.deleteBackward() }
            } else {
                TouchLog.write("failsafe: swipe-word ⌫ len=\(composed.count) → ⌫ thường")
                proxy.deleteBackward()
            }
            return false
        }
        if englishMode {
            if !enWord.isEmpty { enWord.removeLast() }
            proxy.deleteBackward()
            return false
        }
        guard !engine.isEmpty else {
            if emailActive { email.deletedOne() }
            if engine.canReopenLastCommit {
                if reopenLastCommit(proxy: proxy) { return true }
            } else {
                proxy.deleteBackward()
            }
            engine.resetContext()
            return false
        }
        let before = engine.composed
        let action = engine.backspace()
        guard safeToApply(action, expected: before, proxy: proxy) else {
            reset()                    // lệch → xoá thường 1 ký tự, không vẽ lại từ
            proxy.deleteBackward()
            return false
        }
        switch action {
        case .replace(let bs, let insert):
            for _ in 0..<bs { proxy.deleteBackward() }
            if !insert.isEmpty { proxy.insertText(insert) }
        case .passthrough, .none:
            proxy.deleteBackward()
        }
        return false
    }

    private var canReachBack: Bool { reachBackAllowed && !emailField }
    private var canReopen: Bool { !emailField }

    private func emailBoundary(_ text: String, proxy: TextProxyLike) -> String {
        if !email.synced { email.sync(context: proxy.contextBeforeInput) }
        lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
        guard email.needsRestore(text) else {
            let before = engine.composed, raw = engine.rawKeystrokes
            let action = engine.commitBoundary(autoRestore: settings.autoRestore)
            guard safeToApply(action, expected: before, proxy: proxy) else {
                reset()
                if !text.isEmpty { proxy.insertText(text) }
                lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
                return before
            }
            var final = before
            if case let .replace(bs, insert) = action { final = String(before.dropLast(bs)) + insert }
            apply(action, literal: "", proxy: proxy)
            if !text.isEmpty { proxy.insertText(text) }
            email.appended(shown: final, raw: raw, text: text)
            return final
        }
        let composed = engine.composed, composedRaw = engine.rawKeystrokes
        engine.reset()
        engine.forgetLastCommit()
        if let plan = email.restorePlan(composed: composed, composedRaw: composedRaw) {
            if CompositionSync.canDelete(plan.shown.count, expected: plan.shown,
                                         context: { proxy.contextBeforeInput }, threshold: 1) {
                TouchLog.write("email: restore raw -\(plan.shown.count) +\(plan.raw.count)")
                for _ in 0..<plan.shown.count { proxy.deleteBackward() }
                proxy.insertText(plan.raw)
                if !text.isEmpty { proxy.insertText(text) }
                email.restored(to: plan.raw, text: text)
                return ""
            }
            if composed != composedRaw,
               CompositionSync.canDelete(composed.count, expected: composed,
                                         context: { proxy.contextBeforeInput }, threshold: 1) {
                TouchLog.write("email: restore word only -\(composed.count) +\(composedRaw.count)")
                for _ in 0..<composed.count { proxy.deleteBackward() }
                proxy.insertText(composedRaw)
                if !text.isEmpty { proxy.insertText(text) }
                email.appended(shown: composedRaw, raw: composedRaw, text: text)
                return ""
            }
            TouchLog.write("email: context lệch → không sửa")
            if !text.isEmpty { proxy.insertText(text) }
            email.appended(shown: composed, raw: composedRaw, text: text)
            return ""
        }
        if !text.isEmpty { proxy.insertText(text) }
        email.appended(shown: composed, raw: composedRaw, text: text)
        return ""
    }

    private func tryExpandShortcut(_ text: String, proxy: TextProxyLike) -> String? {
        let table = shortcutTable
        guard settings.shortcutsEnabled, shortcutsAllowed, !table.isEmpty else { return nil }
        if !typedEmpty, ShortcutTable.triggersWord(text),
           let e = table.wordExpansion(composed: typedWord, raw: typedRaw) {
            let composed = typedWord
            let ctx = proxy.contextBeforeInput
            let glued = ShortcutTable.isGlued(word: composed, context: ctx)
            if !glued, CompositionSync.canDelete(composed.count, expected: composed, context: { ctx }) {
                return applyExpansion(typed: composed, expansion: e, boundary: text, proxy: proxy)
            }
            if !glued { return nil }
        }
        let tokenTrigger = ShortcutTable.triggersToken(text)
        if table.hasTokenKeys, tokenTrigger || ShortcutTable.triggersAlnum(text),
           let ctx = proxy.contextBeforeInput, !proxy.hasSelection,
           let m = table.tokenExpansion(context: ctx),
           tokenTrigger || ShortcutTable.isAlnumKey(m.token),
           typedEmpty || m.token.hasSuffix(typedWord) {
            return applyExpansion(typed: m.token, expansion: m.expansion, boundary: text, proxy: proxy)
        }
        return nil
    }

    private func applyExpansion(typed: String, expansion: String, boundary text: String,
                                proxy: TextProxyLike) -> String {
        engine.reset()
        enWord = ""
        engine.forgetLastCommit()                    // ⌫ không mở lại chữ tắt qua engine
        engine.noteExternalWord(english: false)
        TouchLog.edit(bs: typed.count, insertLen: expansion.count, insert: expansion)
        for _ in 0..<typed.count { proxy.deleteBackward() }
        proxy.insertText(expansion)
        proxy.insertText(text)                       // tách riêng: "\n" là phím Return của host
        lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
        expandedAtLastBoundary = true
        if !text.contains("\n") {
            expansionUndo = ExpansionUndo(typed: typed, expansion: expansion, boundary: text)
        }
        return expansion
    }

    private func tryAutoCorrect(_ ac: (String) -> String?, _ text: String, proxy: TextProxyLike) -> String? {
        guard !engine.isEmpty, AutoCorrect.triggers(text), reachBackAllowed, !proxy.hasSelection,
              let fix = ac(engine.rawKeystrokes),
              let original = autoCorrectOriginal(fix, context: proxy.contextBeforeInput) else { return nil }
        let shown = engine.composed
        engine.reset()
        engine.forgetLastCommit()
        engine.noteExternalWord(english: false)
        TouchLog.write("autocorrect: -\(shown.count) +\(fix.count)")
        for _ in 0..<shown.count { proxy.deleteBackward() }
        proxy.insertText(fix)
        proxy.insertText(text)
        lastWasOwnBoundary = text.last.map { !$0.isLetter } ?? false
        expandedAtLastBoundary = true
        expansionUndo = ExpansionUndo(typed: original, expansion: fix, boundary: text, autoCorrect: true)
        return fix
    }

    private func autoCorrectOriginal(_ fix: String, context: String?) -> String? {
        let raw = engine.rawKeystrokes, shown = engine.composed
        guard let ctx = context, !ShortcutTable.isGlued(word: shown, context: ctx),
              CompositionSync.canDelete(shown.count, expected: shown, context: { ctx }),
              AutoCorrect.caseAllows(raw, sentenceStart: AutoCorrect.isSentenceStart(String(ctx.dropLast(shown.count))))
        else { return nil }
        let original = engine.peekCommitText(autoRestore: settings.autoRestore)
        return fix == original ? nil : original
    }

    func autoCorrectPreview(_ fix: String, context: String?) -> String? {
        guard !engine.isEmpty, !englishMode, !emailActive, !passthrough, swipeOpen == nil,
              reachBackAllowed, shortcutPreview == nil else { return nil }
        return autoCorrectOriginal(fix, context: context)
    }

    func revertAutoCorrect(proxy: TextProxyLike) -> Bool {
        guard let u = expansionUndo, u.autoCorrect else { return false }
        expansionUndo = nil
        return undoExpansion(u, proxy: proxy)
    }

    private func undoExpansion(_ u: ExpansionUndo, proxy: TextProxyLike) -> Bool {
        guard !proxy.isSecure, !passthrough, !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              u.retro ? Self.retroMatches(u.expansion, ctx) : ctx.hasSuffix(u.expansion + u.boundary) else {
            TouchLog.write("shortcut undo: context lệch → ⌫ thường")
            return false
        }
        for _ in 0..<(u.expansion.count + u.boundary.count) { proxy.deleteBackward() }
        proxy.insertText(u.typed + u.boundary)
        engine.reset()
        engine.forgetLastCommit()
        swipeOpen = nil
        enWord = ""
        lastWasOwnBoundary = u.boundary.last.map { !$0.isLetter } ?? false
        TouchLog.write("shortcut undo: -\(u.expansion.count) +\(u.typed.count)")
        if u.autoCorrect { revertedAutoCorrect = u.typed }
        if u.retro {
            engine.resetContext()          // màn hình lại là chữ Việt cũ: lịch sử engine không còn khớp
            lastWasOwnBoundary = u.typed.last.map { !$0.isLetter } ?? false
            revertedRetro = true
        }
        return true
    }

    var shortcutPreview: String? {
        guard settings.shortcutsEnabled, shortcutsAllowed, !passthrough, !emailField, swipeOpen == nil,
              !typedEmpty, !shortcutTable.isEmpty else { return nil }
        return shortcutTable.wordExpansion(composed: typedWord, raw: typedRaw)
    }

    private var typedEmpty: Bool { englishMode ? enWord.isEmpty : engine.isEmpty }
    private var typedWord: String { englishMode ? enWord : engine.composed }
    private var typedRaw: String { englishMode ? enWord : engine.rawKeystrokes }

    private func reopenLastCommit(proxy: TextProxyLike) -> Bool {
        guard settings.reEditWord, canReopen, !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              let boundaryChar = ctx.last, !boundaryChar.isLetter else {
            engine.forgetLastCommit()
            proxy.deleteBackward()
            return false
        }
        guard let word = engine.reopenLastCommit() else {     // setting đổi → replay lệch
            proxy.deleteBackward()
            return false
        }
        guard CompositionSync.endsWithWord(String(ctx.dropLast()), word) else {
            engine.reset()
            TouchLog.write("reopen: context lệch → bỏ")
            proxy.deleteBackward()
            return false
        }
        proxy.deleteBackward()
        if let after = proxy.contextBeforeInput, !CompositionSync.endsWithWord(after, word) {
            engine.reset()
            TouchLog.write("reopen: context sau xoá lệch → bỏ")
            return false
        }
        editingFinishedWord = true
        return true
    }

    static func isReEditKey(_ ch: Character, vni: Bool = false) -> Bool {
        if vni {
            switch ch {
            case "1", "2", "3", "4", "5", "0", "7", "8": return true
            default: return false
            }
        }
        switch ch {
        case "s", "f", "r", "x", "j", "z", "w",
             "S", "F", "R", "X", "J", "Z", "W": return true
        default: return false
        }
    }
    private func isReEditKey(_ ch: Character) -> Bool { Self.isReEditKey(ch, vni: settings.vniMode) }

    static func isVowelReEditKey(_ ch: Character, vni: Bool = false) -> Bool {
        guard !vni else { return false }
        switch ch {
        case "a", "e", "o", "A", "E", "O": return true
        default: return false
        }
    }
    private func isVowelReEditKey(_ ch: Character) -> Bool { Self.isVowelReEditKey(ch, vni: settings.vniMode) }

    static func midWordReEditApplies(_ ch: Character, head: String, vni: Bool = false) -> Bool {
        guard let first = head.first, let last = head.last else { return false }
        if isReEditKey(ch, vni: vni) { return true }
        if vni { return ch == "6" || (ch == "9" && (first == "d" || first == "D")) }
        if ch == "d" || ch == "D" { return head == "d" || head == "D" }
        guard isVowelReEditKey(ch, vni: false) else { return false }
        let row: String
        switch ch {
        case "a", "A": row = "aàáảãạ"
        case "e", "E": row = "eèéẻẽẹ"
        default: row = "oòóỏõọ"
        }
        let lower = last.lowercased()
        return row.contains { String($0) == lower }
    }

    static func isMidWordStrokeKey(_ ch: Character, vni: Bool = false) -> Bool {
        vni ? ch == "9" : (ch == "d" || ch == "D")
    }

    private func isStrokeReEdit(_ ch: Character, proxy: TextProxyLike) -> Bool {
        guard !settings.vniMode, ch == "d" || ch == "D",
              let ctx = proxy.contextBeforeInput,
              let word = CompositionSync.trailingWord(ctx) else { return false }
        return Self.strokeReEditApplies(to: word)
    }
    static func strokeReEditApplies(to word: String) -> Bool {
        word.count >= 2 && (word.first == "d" || word.first == "D")
    }

    private func strokeWordBeforeCaret(proxy: TextProxyLike) -> Bool {
        guard !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              let word = CompositionSync.trailingWord(ctx) else { return false }
        if let after = proxy.contextAfterInput, let next = after.first, next.isLetter {
            return false                               // đang ở giữa từ
        }
        return strokeWord(word, proxy: proxy)
    }

    private func strokeWord(_ word: String, proxy: TextProxyLike) -> Bool {
        guard let first = word.first, first == "d" || first == "D" else { return false }
        let target = (first == "d" ? "đ" : "Đ") + word.dropFirst()
        let snapshot = engine
        guard engine.seed(target),
              CompositionSync.canDelete(word.count, expected: word,
                                        context: { proxy.contextBeforeInput }) else {
            engine = snapshot
            return false
        }
        TouchLog.edit(bs: word.count, insertLen: target.count, insert: target)
        for _ in 0..<word.count { proxy.deleteBackward() }
        proxy.insertText(target)
        editingFinishedWord = true
        return true
    }

    private func freeMarkWord(_ word: String, key ch: Character, proxy: TextProxyLike) -> Bool {
        guard !settings.freeMarking, !settings.vniMode, ch == "w" || ch == "W" else { return false }
        var trial = engine
        trial.freeMarking = true
        guard trial.seed(word) else { return false }
        _ = trial.feed(ch)
        let target = trial.composed
        guard target != word, target.count == word.count else { return false }
        let snapshot = engine
        guard engine.seed(target),
              CompositionSync.canDelete(word.count, expected: word,
                                        context: { proxy.contextBeforeInput }) else {
            engine = snapshot
            return false
        }
        TouchLog.edit(bs: word.count, insertLen: target.count, insert: target)
        for _ in 0..<word.count { proxy.deleteBackward() }
        proxy.insertText(target)
        editingFinishedWord = true
        return true
    }
    private func freeMarkWordBeforeCaret(key ch: Character, proxy: TextProxyLike) -> Bool {
        guard !settings.freeMarking, ch == "w" || ch == "W", !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              let word = CompositionSync.trailingWord(ctx) else { return false }
        if let after = proxy.contextAfterInput, let next = after.first, next.isLetter {
            return false                               // đang ở giữa từ
        }
        return freeMarkWord(word, key: ch, proxy: proxy)
    }

    private func seedWordBeforeCaret(then ch: Character, proxy: TextProxyLike,
                                     vietnameseOnly: Bool = false) -> Bool {
        guard !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              let word = CompositionSync.trailingWord(ctx) else { return false }
        if let after = proxy.contextAfterInput, let next = after.first, next.isLetter {
            guard Self.midWordReEditApplies(ch, head: word, vni: settings.vniMode) else { return false }
            return seedMidWord(head: word, after: after, key: ch, proxy: proxy)
        }
        guard isReEditKey(ch) || (vietnameseOnly && isVowelReEditKey(ch)) else { return false }
        guard engine.seed(word) else { return false }  // seed tự reset khi không khớp
        let action = engine.feed(ch)
        guard case .replace(let bs, let insert) = action, bs > 0,
              engine.composed != word + String(ch) else {
            engine.reset()
            return false
        }
        if vietnameseOnly {
            let out = engine.composed
            guard out.count == word.count,
                  SyllableValidator.isValidPrefix(out.lowercased(), teencode: settings.teencode) else {
                engine.reset()
                return false
            }
        }
        guard safeToApply(action, expected: word, proxy: proxy) else {
            engine.reset()
            return false
        }
        TouchLog.edit(bs: bs, insertLen: insert.count, insert: insert)
        for _ in 0..<bs { proxy.deleteBackward() }
        if !insert.isEmpty { proxy.insertText(insert) }
        editingFinishedWord = true
        return true
    }

    private func seedMidWord(head: String, after: String, key ch: Character, proxy: TextProxyLike) -> Bool {
        guard let tail = CompositionSync.leadingWord(after) else { return false }
        let word = head + tail
        guard word.count <= 12,
              SyllableValidator.isValidPrefix(word.lowercased(), teencode: settings.teencode) else { return false }
        let target: String
        if Self.isMidWordStrokeKey(ch, vni: settings.vniMode) {
            guard let first = word.first, first == "d" || first == "D" else { return false }
            target = (first == "d" ? "đ" : "Đ") + word.dropFirst()
        } else {
            var trial = engine
            trial.freeMarking = true
            guard trial.seed(word) else { return false }
            _ = trial.feed(ch)
            target = trial.composed
        }
        guard target != word, target.count == word.count,
              SyllableValidator.isValidSyllable(target, teencode: settings.teencode) else { return false }
        let snapshot = engine
        guard engine.seed(target), proxy.moveCaret(by: tail.utf16.count) else {
            engine = snapshot
            return false
        }
        TouchLog.edit(bs: word.count, insertLen: target.count, insert: target)
        for _ in 0..<word.count { proxy.deleteBackward() }
        proxy.insertText(target)
        editingFinishedWord = true
        return true
    }

    private func continueWordBeforeCaret(_ ch: Character, proxy: TextProxyLike) -> Bool {
        guard ch.isLetter, !proxy.hasSelection,
              let ctx = proxy.contextBeforeInput,
              let word = CompositionSync.trailingWord(ctx) else { return false }
        if let after = proxy.contextAfterInput, let next = after.first, next.isLetter {
            return false                               // đang ở giữa từ
        }
        let snapshot = engine
        guard engine.seed(word) else { engine = snapshot; return false }
        let action = engine.feed(ch)
        guard engine.composed == word + String(ch),
              safeToApply(action, expected: word, proxy: proxy) else {
            engine = snapshot
            return false
        }
        apply(action, literal: String(ch), proxy: proxy)
        continued = (ctx, word)
        if case .replace(let bs, let insert) = action {
            letterUndo = LetterUndo(engine: snapshot, removed: String(word.suffix(bs)),
                                    inserted: insert, ownBoundary: false)
        } else {
            letterUndo = LetterUndo(engine: snapshot, removed: "", inserted: String(ch), ownBoundary: false)
        }
        return true
    }

    func forgetLastCommit() { engine.forgetLastCommit(); lastWasOwnBoundary = false; expansionUndo = nil }

    func reset() {
        engine.reset(); engine.resetContext(); lastWasOwnBoundary = false; letterUndo = nil
        editingFinishedWord = false
        swipeOpen = nil; expansionUndo = nil; enWord = ""
        email.invalidate()
    }

    var isComposing: Bool { !engine.isEmpty || swipeOpen?.literal != nil || !enWord.isEmpty }

    var composedWord: String { swipeOpen?.literal ?? (englishMode ? enWord : engine.composed) }
    var rawWord: String { swipeOpen?.literal ?? (englishMode ? enWord : engine.rawKeystrokes) }
    var isLiteralSwipeWordOpen: Bool { swipeOpen?.literal != nil }
    var autoFixAdjacent: Bool { settings.autoFixAdjacent }
    let adjacentFixCache = AdjacentKeyFixer.Cache()

    func composeTrial(_ raw: String) -> String {
        var e = TelexEngine()
        e.freeMarking = settings.freeMarking
        e.simpleTelex = settings.simpleTelex
        e.liveSpellCheck = settings.liveSpellCheck
        e.eagerEnglishRestore = settings.autoRestore
        e.quickTelex = settings.quickTelex
        e.consonantShorthand = settings.consonantShorthand
        e.modernTone = settings.modernTone
        e.teencode = settings.teencode
        e.autoCircumflex = settings.autoCircumflex
        e.vniMode = settings.vniMode
        for ch in raw { _ = e.feed(ch) }
        return e.composed
    }

    var predictedCommit: String {
        swipeOpen?.literal ?? (englishMode ? enWord : engine.peekCommitText(autoRestore: settings.autoRestore))
    }

    private func safeToApply(_ action: TelexAction, expected: String, proxy: TextProxyLike) -> Bool {
        guard case .replace(let bs, _) = action, bs > 0 else { return true }
        let ok = CompositionSync.canDelete(bs, expected: expected,
                                           context: { proxy.contextBeforeInput })
        if !ok { TouchLog.write("failsafe: bs=\(bs) expectedLen=\(expected.count) → reset") }
        return ok
    }

    private func apply(_ action: TelexAction, literal: String, proxy: TextProxyLike) {
        switch action {
        case .replace(let bs, let insert):
            TouchLog.edit(bs: bs, insertLen: insert.count, insert: insert)
            for _ in 0..<bs { proxy.deleteBackward() }
            if !insert.isEmpty { proxy.insertText(insert) }
        case .passthrough:
            TouchLog.edit(bs: 0, insertLen: literal.count, insert: literal)
            if !literal.isEmpty { proxy.insertText(literal) }
        case .none:
            break
        }
    }
}

enum EngineWarmUp {
    static let samples = ["tieengs", "dduowcj", "this", "nghieeng", "vieetj"]

    @discardableResult
    static func run(_ settings: KeyboardSettings) -> [String] {
        var e = EngineBridge.configuredEngine(settings)
        return samples.map { raw in
            for ch in raw { _ = e.feed(ch) }
            _ = e.peekCommitText(autoRestore: settings.autoRestore)
            let before = e.composed
            var final = before
            if case let .replace(bs, insert) = e.commitBoundary(autoRestore: settings.autoRestore, boundary: " ") {
                final = String(before.dropLast(bs)) + insert
            }
            e.noteBoundaryCharacter(" ")
            _ = e.takeRetroCorrection()
            return final
        }
    }

    private static let lock = NSLock()
    private static var requested = false
    #if DEBUG
    static var debugRuns = 0
    static func debugReset() { lock.lock(); requested = false; lock.unlock() }
    #endif

    static func runOnceInBackground(_ settings: KeyboardSettings) {
        lock.lock()
        let go = !requested
        requested = true
        #if DEBUG
        if go { debugRuns += 1 }
        #endif
        lock.unlock()
        guard go else { return }
        DispatchQueue.global(qos: .userInitiated).async { run(settings) }
    }
}

final class SystemTextReplacementLoader {
    let cache: SupplementaryLexiconCache
    private(set) var entries: [String: String]?

    init(cache: SupplementaryLexiconCache) { self.cache = cache }

    static func wanted(_ s: KeyboardSettings) -> Bool { s.shortcutsEnabled && s.useSystemTextReplacement }

    @discardableResult
    func load(settings: KeyboardSettings, bridge: @escaping () -> EngineBridge?,
              loaded: @escaping ([String: String]) -> Void = { _ in }) -> Bool {
        guard Self.wanted(settings) else { return false }
        if let entries { bridge()?.setSystemReplacements(entries); return true }
        cache.get { [weak self] pairs in
            guard let self else { return }
            let first = self.entries == nil
            let e = self.entries ?? SystemTextReplacement.entries(from: pairs)
            self.entries = e
            bridge()?.setSystemReplacements(e)
            if first { loaded(e) }
        }
        return true
    }
}
