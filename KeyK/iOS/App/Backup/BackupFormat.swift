import Foundation

enum BackupSettingKind: Equatable {
    case bool(Bool), int(Int, ClosedRange<Int>)
    case string(String, [String])
    case buddyName
    case styleMap
    case themeMap
    case stringList(maxItems: Int, maxLength: Int)
}

enum BackupSettings {
    struct Spec { let key: String; let kind: BackupSettingKind }
    static let all: [Spec] = [
        Spec(key: "simpleTelex", kind: .bool(true)),
        Spec(key: "freeMarking", kind: .bool(true)),
        Spec(key: "quickTelex", kind: .bool(false)),
        Spec(key: "consonantShorthand", kind: .bool(false)),
        Spec(key: "modernTone", kind: .bool(false)),
        Spec(key: "contextualEnglish", kind: .bool(true)),
        Spec(key: "retroactiveEnglish", kind: .bool(false)),
        Spec(key: "englishByFrequency", kind: .bool(false)),
        Spec(key: "reEditWords", kind: .bool(true)),
        Spec(key: "autoFixAdjacent", kind: .bool(true)),
        Spec(key: "teencode", kind: .bool(false)),
        Spec(key: "autoCircumflex", kind: .bool(false)),   // "Tự thêm dấu mũ" (issue #166)
        Spec(key: "autoRestore", kind: .bool(true)),
        Spec(key: "liveSpellCheck", kind: .bool(true)),
        Spec(key: "swipeTyping", kind: .bool(false)),
        Spec(key: "swipeEnglish", kind: .bool(true)),
        Spec(key: "hardwareTelex", kind: .bool(true)),   // chỉ Android dùng
        Spec(key: "showSuggestions", kind: .bool(true)),
        Spec(key: "filterSensitive", kind: .bool(true)),
        Spec(key: "templatesEnabled", kind: .bool(true)),
        Spec(key: "templatesAsList", kind: .bool(false)),
        Spec(key: "templatesSendLabel", kind: .bool(false)),   // "Gửi kèm biểu tượng" — cùng khoá Android (#231)
        Spec(key: "showSpaceLogo", kind: .bool(true)),
        Spec(key: "hapticFeedback", kind: .bool(false)),
        Spec(key: "hapticStrength", kind: .int(KeyHaptics.defaultPercent, 10...100)),
        Spec(key: "keySound", kind: .bool(false)),
        Spec(key: "keySoundVolume", kind: .int(50, 0...100)),
        Spec(key: "keySoundStyle", kind: .string(KeySoundStyle.defaultStyle.rawValue, KeySoundStyle.allCases.map(\.rawValue))),
        Spec(key: "numberRow", kind: .bool(false)),
        Spec(key: "numberRowFullHeight", kind: .bool(false)),   // chỉ iOS dùng
        Spec(key: "spaceSideKey", kind: .string("comma", ["comma", "period", "both", "at", "off"])),   // "Phím cạnh dấu cách" (SpaceSideKey)
        Spec(key: "symbolReturn", kind: .string("auto", ["auto", "always", "off"])),   // "Về bàn chữ sau ký hiệu" (SymbolReturn)
        Spec(key: "emojiKeyPlacement", kind: .string("bottom", ["bottom", "top", "hidden", "translate"])),   // "Nút emoji" (EmojiKeyPlacement)
        Spec(key: "largeKeys", kind: .bool(false)),   // "Phím to" (LargeKeys) — chỉ iOS dùng
        Spec(key: "clipboardTTL", kind: .string("1h", ["1h", "24h", "7d"])),
        Spec(key: "rowHeightAdjust", kind: .int(0, -10...10)),
        Spec(key: "keyboardRaise", kind: .int(0, 0...48)),   // "Nâng bàn phím" (cùng khoá Android)
        Spec(key: SuggestionBarHeight.key, kind: .string(SuggestionBarHeight.defaultValue.rawValue,
                                                        SuggestionBarHeight.allCases.map(\.rawValue))),
        Spec(key: SuggestionInk.key, kind: .string(SuggestionInk.defaultValue.rawValue,
                                                  SuggestionInk.allCases.map(\.rawValue))),
        Spec(key: "shortcutsEnabled", kind: .bool(true)),
        Spec(key: "shortcutsInAddressBar", kind: .bool(false)),   // "Gõ tắt ở thanh địa chỉ" — cùng khoá Android
        Spec(key: "addTonesChip", kind: .bool(false)),
        Spec(key: "numberChips", kind: .bool(true)),
        Spec(key: "phraseSuggestions", kind: .bool(true)),   // "Gợi ý cả cụm từ" — cùng khoá Android
        Spec(key: "properNameSuggestions", kind: .bool(true)),   // "Gợi ý tên riêng" — cùng khoá Android
        Spec(key: "rawKeysSuggestion", kind: .bool(true)),   // "Gợi ý chữ gõ thô" — cùng khoá Android
        Spec(key: "mathResults", kind: .bool(true)),
        Spec(key: "textToolsEnabled", kind: .bool(true)),   // công tắc Công cụ văn bản (Plus)
        Spec(key: "aiProofread", kind: .bool(false)),   // "Sửa lỗi bằng Apple Intelligence" (Plus, chỉ iOS)
        Spec(key: "suggestInNoSuggestFields", kind: .bool(true)),
        Spec(key: "emojiSuggest", kind: .bool(true)),    // cùng khoá Android (từ 20/12/2026)
        Spec(key: SuggestionCount.key, kind: .int(SuggestionCount.auto, SuggestionCount.range)),
        Spec(key: KeyboardDismissButton.key, kind: .bool(false)),   // "Nút ẩn bàn phím" — cùng khoá Android
        Spec(key: KeepToolStrip.key, kind: .bool(false)),   // "Giữ thanh công cụ" (#201) — cùng khoá Android
        Spec(key: SwipeDownDismiss.key, kind: .bool(false)),   // "Vuốt xuống để ẩn bàn phím" — cùng khoá Android
        Spec(key: "pasteButton", kind: .bool(true)),     // chỉ iOS dùng
        Spec(key: "smartTouch", kind: .bool(true)),
        Spec(key: "autoCorrect", kind: .bool(true)),
        Spec(key: "autoCapitalize", kind: .bool(true)),
        Spec(key: "spaceSwipeLanguage", kind: .bool(false)),
        Spec(key: TrackpadSpeed.key, kind: .string(TrackpadSpeed.defaultValue.rawValue, TrackpadSpeed.allCases.map(\.rawValue))),
        Spec(key: "swipeKeyCommands", kind: .bool(false)),   // "Vuốt phím để sao chép/dán"
        Spec(key: "longPressNumbers", kind: .bool(true)),
        Spec(key: "longPressSymbols", kind: .bool(false)),
        Spec(key: "holdShiftSymbols", kind: .bool(true)),
        Spec(key: "flickDownAlternates", kind: .bool(false)),
        Spec(key: "autoSpaceAfterPunct", kind: .bool(false)),
        Spec(key: DoubleSpacePeriod.key, kind: .bool(true)),   // "Bấm cách 2 lần ra dấu chấm" — cùng khoá Android
        Spec(key: "keyboardTransparency", kind: .int(0, 0...100)),
        Spec(key: "keyLabelTransparency", kind: .int(0, 0...100)),
        Spec(key: KeyEffect.key, kind: .string(KeyEffect.defaultValue.rawValue, KeyEffect.allCases.map(\.rawValue))),
        Spec(key: BuddyCharacter.key, kind: .string(BuddyCharacter.defaultValue.rawValue, BuddyCharacter.allCases.map(\.rawValue))),
        Spec(key: BuddyBirthday.monthKey, kind: .int(0, 0...12)),
        Spec(key: BuddyBirthday.dayKey, kind: .int(0, 0...31)),
        Spec(key: BuddyName.key(.girl), kind: .buddyName),
        Spec(key: BuddyName.key(.boy), kind: .buddyName),
        Spec(key: BuddyName.key(.cat), kind: .buddyName),
        Spec(key: BuddyName.key(.chick), kind: .buddyName),
        Spec(key: BuddyName.key(.shiba), kind: .buddyName),
        Spec(key: BuddyName.key(.koi), kind: .buddyName),
        Spec(key: BuddyName.key(.panda), kind: .buddyName),
        Spec(key: BuddyName.key(.pig), kind: .buddyName),
        Spec(key: BuddyName.key(.dragon), kind: .buddyName),
        Spec(key: BuddyName.key(.eagle), kind: .buddyName),
        Spec(key: BuddyName.key(.robot), kind: .buddyName),
        Spec(key: BuddyStyle.key(.girl), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.boy), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.cat), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.chick), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.shiba), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.koi), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.panda), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.pig), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.dragon), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.eagle), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyStyle.key(.robot), kind: .string(BuddyStyle.defaultValue.rawValue, BuddyStyle.allCases.map(\.rawValue))),
        Spec(key: BuddyPlacement.sizeKey, kind: .int(BuddyPlacement.defaultSize, BuddyPlacement.sizeRange)),
        Spec(key: BuddyPlacement.padRightKey, kind: .int(0, BuddyPlacement.padRange)),
        Spec(key: BuddyPlacement.padTopKey, kind: .int(0, BuddyPlacement.padRange)),
        Spec(key: SwipeTrailStyle.key, kind: .string(SwipeTrailStyle.defaultValue.rawValue, SwipeTrailStyle.allCases.map(\.rawValue))),
        Spec(key: SwipeSoundStyle.key, kind: .string(SwipeSoundStyle.defaultValue.rawValue, SwipeSoundStyle.allCases.map(\.rawValue))),
        Spec(key: KeyStyleStore.key, kind: .styleMap),
        Spec(key: CustomThemeStore.key, kind: .themeMap),
        Spec(key: "systemBackdropOled", kind: .bool(false)),
        Spec(key: "systemBackdropContrast", kind: .bool(false)),
        Spec(key: "systemBackdropPeach", kind: .bool(false)),
        Spec(key: "systemBackdropMint", kind: .bool(false)),
        Spec(key: "systemBackdropSky", kind: .bool(false)),
        Spec(key: "systemBackdropLavender", kind: .bool(false)),
        Spec(key: "systemBackdropBlackHeart", kind: .bool(false)),
        Spec(key: "systemBackdropGreenFloral", kind: .bool(false)),
        Spec(key: "systemBackdropSage", kind: .bool(false)),
        Spec(key: "systemBackdropNeon", kind: .bool(false)),
        Spec(key: "systemBackdropPink", kind: .bool(false)),
        Spec(key: "systemBackdropTet", kind: .bool(false)),
        Spec(key: "systemBackdropTetMai", kind: .bool(false)),
        Spec(key: "systemBackdropXmas", kind: .bool(false)),
        Spec(key: "systemBackdropXmasSnow", kind: .bool(false)),
        Spec(key: "systemBackdropPiano", kind: .bool(false)),
        Spec(key: "systemBackdropSen", kind: .bool(false)),
        Spec(key: "systemBackdropTypewriter", kind: .bool(false)),
        Spec(key: "systemBackdropRgb", kind: .bool(false)),
        Spec(key: "systemBackdropSpace", kind: .bool(false)),
        Spec(key: "systemBackdropTrungthu", kind: .bool(false)),
        Spec(key: "systemBackdropValentine", kind: .bool(false)),
        Spec(key: "systemBackdropHalloween", kind: .bool(false)),
        Spec(key: "systemBackdropGuitar", kind: .bool(false)),
        Spec(key: "systemBackdropMole", kind: .bool(false)),
        Spec(key: "systemBackdropNeutral", kind: .bool(false)),
        Spec(key: "systemBackdropPixel", kind: .bool(false)),
        Spec(key: "systemBackdropSea", kind: .bool(false)),
        Spec(key: "systemBackdropTimeOfDay", kind: .bool(false)),
        Spec(key: "systemBackdropAi", kind: .bool(false)),
        Spec(key: "systemBackdropNightclub", kind: .bool(false)),
        Spec(key: "systemBackdropTrippy", kind: .bool(false)),
        Spec(key: "systemBackdropDrift", kind: .bool(false)),
        Spec(key: "systemBackdropMo", kind: .bool(false)),
        Spec(key: "systemBackdropStainedGlass", kind: .bool(false)),
        Spec(key: "systemBackdropRainyNight", kind: .bool(false)),
        Spec(key: "systemBackdropGym", kind: .bool(false)),
        Spec(key: "systemBackdropZodiac", kind: .bool(false)),
        Spec(key: ZodiacSign.key, kind: .string(ZodiacSign.defaultValue.rawValue, ZodiacSign.allCases.map(\.rawValue))),
        Spec(key: "systemBackdropPride", kind: .bool(false)),
        Spec(key: PrideFlag.key, kind: .string(PrideFlag.defaultValue.rawValue, PrideFlag.allCases.map(\.rawValue))),
        Spec(key: "systemBackdropFootball", kind: .bool(false)),
        Spec(key: "systemBackdropAquarium", kind: .bool(false)),
        Spec(key: "systemBackdropCafe", kind: .bool(false)),
        Spec(key: "systemBackdropIphone", kind: .bool(false)),
        Spec(key: "uiLanguage", kind: .string("vi", ["vi", "en"])),
        Spec(key: TranslatePrefs.targetKey, kind: .string(TranslatePrefs.defaultTarget, TranslatePrefs.knownTargets)),
        Spec(key: TranslatePrefs.extraKey, kind: .stringList(maxItems: TranslatePrefs.maxExtras, maxLength: 12)),
        Spec(key: CustomSymbols.key, kind: .stringList(maxItems: CustomSymbols.maxItems, maxLength: CustomSymbols.maxLength)),
    ]
    static let importOnly: [Spec] = [
        Spec(key: KeyStyle.labelColorKey, kind: .int(-1, -1...0xFFFFFF)),
        Spec(key: KeyStyle.fillColorKey, kind: .int(-1, -1...0xFFFFFF)),
        Spec(key: KeyStyle.cornerKey, kind: .int(-1, -1...100)),
        Spec(key: KeyStyle.fontScaleKey, kind: .int(0, 0...150)),
        Spec(key: KeyStyle.fontKey, kind: .string(KeyLabelFont.standard.rawValue, KeyLabelFont.allCases.map(\.rawValue))),
        Spec(key: KeyStyle.weightKey, kind: .string(KeyLabelWeight.regular.rawValue, KeyLabelWeight.allCases.map(\.rawValue))),
    ]
    static let byKey: [String: Spec] = Dictionary(uniqueKeysWithValues: (all + importOnly).map { ($0.key, $0) })

    static func migrateLegacyStyle(_ s: [String: SettingValue], theme: String?,
                                   styles: [String: KeyStyle]) -> [String: SettingValue] {
        let legacyKeys = importOnly.map(\.key)
        guard legacyKeys.contains(where: { s[$0] != nil }) else { return s }
        var out = s
        for k in legacyKeys { out[k] = nil }
        guard s[KeyStyleStore.key] == nil else { return out }
        func int(_ k: String) -> Int? { if case .int(let i)? = s[k] { return i }; return nil }
        func str(_ k: String) -> String? { if case .string(let t)? = s[k] { return t }; return nil }
        var legacy = KeyStyle()
        legacy.labelColor = KeyStyle.parseColor(int(KeyStyle.labelColorKey))
        legacy.fillColor = KeyStyle.parseColor(int(KeyStyle.fillColorKey))
        legacy.corner = KeyStyle.parseCorner(int(KeyStyle.cornerKey))
        legacy.fontScale = KeyStyle.parseFontScale(int(KeyStyle.fontScaleKey))
        legacy.font = str(KeyStyle.fontKey).flatMap(KeyLabelFont.init(rawValue:)) ?? .standard
        legacy.weight = str(KeyStyle.weightKey).flatMap(KeyLabelWeight.init(rawValue:)) ?? .regular
        guard !legacy.isDefault else { return out }
        let m = KeyStyleStore.migrate(theme: theme, styles: styles, legacy: legacy)
        out[KeyStyleStore.key] = .string(KeyStyleStore.serialize(m.styles))
        return out
    }
}

enum SettingValue: Equatable {
    case bool(Bool), int(Int), string(String)

    var syncString: String {
        switch self {
        case .bool(let b): return b ? "true" : "false"
        case .int(let i): return String(i)
        case .string(let s): return s
        }
    }
    static func fromSyncString(_ s: String, key: String) -> SettingValue? {
        guard let spec = BackupSettings.byKey[key] else { return nil }
        switch spec.kind {
        case .bool: return s == "true" ? .bool(true) : s == "false" ? .bool(false) : nil
        case .int(_, let r): return Int(s).map { .int(min(max($0, r.lowerBound), r.upperBound)) }
        case .string(_, let allowed): return allowed.contains(s) ? .string(s) : nil
        case .buddyName: return .string(BuddyName.clean(s))
        case .styleMap: return KeyStyleStore.normalize(s).map(SettingValue.string)
        case .themeMap: return CustomThemeStore.normalize(s).map(SettingValue.string)
        case .stringList(let n, let len):
            return StringListPref.normalize(s, maxItems: n, maxLength: len).map(SettingValue.string)
        }
    }
}

struct BackupTemplate: Equatable { var label: String; var text: String }

struct LearnedWords: Equatable {
    var uni: [String: Int] = [:]
    var bi: [String: [String: Int]] = [:]
    var tri: [String: [String: Int]] = [:]
    var manual: [String] = []
    var isEmpty: Bool { uni.isEmpty && bi.isEmpty && tri.isEmpty && manual.isEmpty }

    func merged(with o: LearnedWords) -> LearnedWords {
        func m1(_ a: [String: Int], _ b: [String: Int]) -> [String: Int] {
            a.merging(b) { max($0, $1) }
        }
        func m2(_ a: [String: [String: Int]], _ b: [String: [String: Int]]) -> [String: [String: Int]] {
            a.merging(b) { m1($0, $1) }
        }
        var seen = Set<String>(), man: [String] = []
        for w in manual + o.manual where seen.insert(w.lowercased()).inserted { man.append(w) }
        return LearnedWords(uni: m1(uni, o.uni), bi: m2(bi, o.bi), tri: m2(tri, o.tri), manual: man)
    }
}

struct BackupPayload: Equatable {
    var createdAt: Date?
    var platform: String?
    var settings: [String: SettingValue]?
    var shortcuts: [String: String]?
    var templates: [BackupTemplate]?
    var learnedWords: LearnedWords?
    var shortcutsAdded: [String: Int64]?
}

enum BackupError: Error, Equatable {
    case notJSON, notBackup, tooNew(Int)

    var message: String {
        switch self {
        case .notJSON: return L("File không phải JSON hợp lệ.")
        case .notBackup: return L("Không phải file sao lưu KeyK.")
        case .tooNew(let v): return L("File sao lưu từ phiên bản mới hơn (định dạng %@) — hãy cập nhật KeyK.", v)
        }
    }
}

enum BackupCodec {
    static let format = "keyk-backup"
    static let version = 1
    static let maxBytes = 8 * 1024 * 1024

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()

    static func encode(_ p: BackupPayload) -> Data {
        var root: [String: Any] = [
            "format": format, "version": version, "minReaderVersion": 1,
        ]
        if let d = p.createdAt { root["createdAt"] = iso.string(from: d) }
        if let pl = p.platform { root["platform"] = pl }
        if let s = p.settings {
            var o: [String: Any] = [:]
            for (k, v) in s {
                switch v { case .bool(let b): o[k] = b; case .int(let i): o[k] = i; case .string(let t): o[k] = t }
            }
            root["settings"] = o
        }
        if let sc = p.shortcuts { root["shortcuts"] = sc }
        if let t = p.shortcutsAdded, !t.isEmpty { root["shortcutsAdded"] = t.mapValues { NSNumber(value: $0) } }
        if let t = p.templates { root["templates"] = t.map { ["label": $0.label, "text": $0.text] } }
        if let lw = p.learnedWords {
            var o: [String: Any] = ["uni": lw.uni, "bi": lw.bi, "tri": lw.tri]
            if !lw.manual.isEmpty { o["manual"] = lw.manual }
            root["learnedWords"] = o
        }
        let data = (try? JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return data + Data("\n".utf8)
    }

    static func decode(_ data: Data) throws -> BackupPayload {
        guard data.count <= maxBytes else { throw BackupError.notBackup }
        var d = data
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = d.dropFirst(3) }   // BOM
        guard let obj = try? JSONSerialization.jsonObject(with: d),
              let root = obj as? [String: Any] else { throw BackupError.notJSON }
        guard root["format"] as? String == format else { throw BackupError.notBackup }
        if let min = intValue(root["minReaderVersion"]), min > version {
            throw BackupError.tooNew(intValue(root["version"]) ?? min)
        }
        var p = BackupPayload()
        p.createdAt = (root["createdAt"] as? String).flatMap { iso.date(from: $0) }
        p.platform = root["platform"] as? String
        if let s = root["settings"] as? [String: Any] {
            var out: [String: SettingValue] = [:]
            for (k, raw) in s {
                guard let spec = BackupSettings.byKey[k] else { continue }   // key lạ: bỏ
                switch spec.kind {
                case .bool:
                    if let b = boolValue(raw) { out[k] = .bool(b) }
                case .int(_, let r):
                    if let i = intValue(raw) { out[k] = .int(min(max(i, r.lowerBound), r.upperBound)) }
                case .string(_, let allowed):
                    if let t = raw as? String, allowed.contains(t) { out[k] = .string(t) }
                case .buddyName:
                    if let t = raw as? String { out[k] = .string(BuddyName.clean(t)) }
                case .styleMap:
                    if let t = raw as? String, let n = KeyStyleStore.normalize(t) { out[k] = .string(n) }
                case .themeMap:
                    if let t = raw as? String, let n = CustomThemeStore.normalize(t) { out[k] = .string(n) }
                case .stringList(let n, let len):
                    if let t = raw as? String, let v = StringListPref.normalize(t, maxItems: n, maxLength: len) {
                        out[k] = .string(v)
                    }
                }
            }
            p.settings = out
        }
        if let sc = root["shortcuts"] as? [String: Any] {
            var out: [String: String] = [:]
            for (k, v) in sc {
                let key = k.trimmingCharacters(in: .whitespaces)
                if !key.isEmpty, let s = v as? String, !s.isEmpty { out[key] = s }
            }
            p.shortcuts = out
        }
        if let o = root["shortcutsAdded"] as? [String: Any] {
            var out: [String: Int64] = [:]
            for (k, raw) in o { if let n = intValue(raw), n > 0, !k.isEmpty { out[k] = Int64(n) } }
            p.shortcutsAdded = out
        }
        if let arr = root["templates"] as? [Any] {
            var out: [BackupTemplate] = []
            for e in arr {
                guard let o = e as? [String: Any], let t = o["text"] as? String, !t.isEmpty,
                      !out.contains(where: { $0.text == t }) else { continue }
                out.append(BackupTemplate(label: o["label"] as? String ?? "", text: t))
            }
            p.templates = out
        }
        if let lw = root["learnedWords"] as? [String: Any] {
            p.learnedWords = LearnedWords(uni: counts(lw["uni"]), bi: nested(lw["bi"]), tri: nested(lw["tri"]),
                                          manual: (lw["manual"] as? [Any] ?? []).compactMap {
                                              ($0 as? String).flatMap(UserLangModel.normalizeManual)
                                          })
        }
        return p
    }

    private static func isBool(_ n: NSNumber) -> Bool { CFGetTypeID(n) == CFBooleanGetTypeID() }
    private static func boolValue(_ v: Any?) -> Bool? {
        guard let n = v as? NSNumber, isBool(n) else { return nil }
        return n.boolValue
    }
    private static func intValue(_ v: Any?) -> Int? {
        guard let n = v as? NSNumber, !isBool(n) else { return nil }
        let d = n.doubleValue
        guard d.isFinite, d == d.rounded(), abs(d) < 1e15 else { return nil }
        return n.intValue
    }
    private static func counts(_ v: Any?) -> [String: Int] {
        guard let o = v as? [String: Any] else { return [:] }
        var out: [String: Int] = [:]
        for (k, raw) in o { if let c = intValue(raw), c > 0, !k.isEmpty { out[k] = c } }
        return out
    }
    private static func nested(_ v: Any?) -> [String: [String: Int]] {
        guard let o = v as? [String: Any] else { return [:] }
        var out: [String: [String: Int]] = [:]
        for (k, raw) in o { let c = counts(raw); if !c.isEmpty { out[k] = c } }
        return out
    }
}

enum BackupMerge {
    static func shortcuts(current: [String: String], imported: [String: String]) -> [String: String] {
        current.merging(imported) { _, new in new }
    }
    static func templates(current: [BackupTemplate], imported: [BackupTemplate]) -> [BackupTemplate] {
        var out = current
        for t in imported where !out.contains(where: { $0.text == t.text }) { out.append(t) }
        return out
    }

    static func summary(_ p: BackupPayload, templatesAdded: Int, shortcutsChanged: Int) -> String {
        var parts: [String] = []
        if let s = p.settings, !s.isEmpty { parts.append(L("%@ cài đặt", s.count)) }
        if p.shortcuts != nil { parts.append(L("%@ gõ tắt", shortcutsChanged)) }
        if p.templates != nil { parts.append(L("%@ mẫu câu mới", templatesAdded)) }
        if let lw = p.learnedWords, !lw.isEmpty { parts.append(L("%@ từ đã học", lw.uni.count)) }
        return parts.isEmpty ? L("File không có dữ liệu để nhập.") : L("Đã nhập %@.", parts.joined(separator: ", "))
    }
}
