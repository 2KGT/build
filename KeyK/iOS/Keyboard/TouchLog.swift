import Foundation
import os.log
import QuartzCore
import UIKit

struct TouchLogName: ExpressibleByStringLiteral, Equatable {
    private let base: StaticString
    private let index: Int?

    init(_ base: StaticString, _ index: Int? = nil) {
        self.base = base
        self.index = index
    }
    init(stringLiteral value: StaticString) { self.init(value) }

    var text: String { index.map { "\(base)\($0)" } ?? "\(base)" }
    static func == (a: TouchLogName, b: TouchLogName) -> Bool { a.text == b.text }
}

@MainActor
protocol TouchLogNaming: AnyObject {
    func touchLogName(for view: UIView) -> TouchLogName?
}

enum TouchLog {
    nonisolated(unsafe) static var enabled = false
    private static let log = OSLog(subsystem: "com.vstar.keyk.keyboard", category: "touch")
    nonisolated(unsafe) private static var seq = 0

    #if DEBUG
    static let recordsCharacters = true
    #else
    static let recordsCharacters = false
    #endif

    static func loadSetting() {
        enabled = UserDefaultsProvider.shared?.bool(forKey: "debugTouchLog") ?? false
    }

    static let fileName = "touchlog.txt"
    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppFlavor.appGroup)?
            .appendingPathComponent(fileName)
    }
    private static let queue = DispatchQueue(label: "com.vstar.keyk.touchlog", qos: .utility)
    private static let stampFormat: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()
    static let capBytes = 256_000
    static let keepBytes = 128_000

    nonisolated(unsafe) private static var qHeader: [String] = []
    nonisolated(unsafe) private static var qHeaderWritten = false
    nonisolated(unsafe) private static var qCollapse = TouchLogFormat.Collapser()

    static func write(_ line: @autoclosure () -> String) {
        guard enabled, let url = fileURL else { return }
        let stamp = stampFormat.string(from: Date()), text = line()
        queue.async { append(url, stamp: stamp, text) }
    }

    private static func append(_ url: URL, stamp: String, _ text: String) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
            qHeaderWritten = false
            qCollapse = TouchLogFormat.Collapser()
        }
        guard let h = try? FileHandle(forWritingTo: url) else { return }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        if size > UInt64(capBytes), let data = try? Data(contentsOf: url) {
            let kept = TouchLogFormat.trimmed(data, keep: keepBytes, header: qHeader)
            try? h.truncate(atOffset: 0)
            try? h.write(contentsOf: kept)
            qCollapse = TouchLogFormat.Collapser()
            qHeaderWritten = !qHeader.isEmpty   // trimmed() đã đặt header lên đầu
        }
        var out: [String] = []
        if !qHeaderWritten, !qHeader.isEmpty {
            out += qCollapse.flush() + qHeader
            qHeaderWritten = true
        }
        out += qCollapse.push(text).map { $0.hasPrefix(" ") ? $0 : stamp + " " + $0 }
        guard !out.isEmpty else { return }
        try? h.write(contentsOf: Data((out.joined(separator: "\n") + "\n").utf8))
    }

    static func touchBegan(active: Int, batch: Int, touchTimestamp: TimeInterval, hit: Bool, y: Double,
                           key: String? = nil) {
        guard enabled else { return }
        seq += 1
        let lagMs = (CACurrentMediaTime() - touchTimestamp) * 1000
        let where_ = hit ? "hit" : String(format: "MISS y=%.0f", y)
        os_log("VTKB touch #%d BEGAN batch=%d active=%d lag=%.1fms %{public}@",
               log: log, type: .default, seq, batch, active, lagMs, where_)
        write(String(format: "#%d BEGAN batch=%d active=%d lag=%.1fms ", seq, batch, active, lagMs) + where_
              + (recordsCharacters ? (key.map { " [\($0)]" } ?? "") : ""))
    }

    static func buttonDown(_ name: TouchLogName, touchTimestamp: TimeInterval?) {
        guard enabled else { return }
        let lag = touchTimestamp.map { String(format: "%.1fms", (CACurrentMediaTime() - $0) * 1000) } ?? "?"
        os_log("VTKB touch %{public}@ DOWN lag=%{public}@", log: log, type: .default, name.text, lag)
        write("\(name.text) DOWN lag=\(lag)")
    }

    nonisolated(unsafe) private static var lastHitStamp: TimeInterval = -1
    @MainActor
    static func hitTest(view: UIView?, router: UIView, y: Double, stamp: TimeInterval) {
        guard enabled, stamp != lastHitStamp else { return }
        lastHitStamp = stamp
        let plain = String(format: "HIT %@ y=%.0f",
                           TouchLogFormat.hitTarget(view, router: router, recordsCharacters: false), y)
        os_log("VTKB touch %{public}@", log: log, type: .default, plain)
        write(recordsCharacters
              ? String(format: "HIT %@ y=%.0f",
                       TouchLogFormat.hitTarget(view, router: router, recordsCharacters: true), y)
              : plain)
    }

    static func touchEnded(cancelled: Bool, routed: Bool) {
        guard enabled else { return }
        os_log("VTKB touch %{public}@ routed=%d", log: log, type: .default,
               cancelled ? "CANCELLED" : "ended", routed ? 1 : 0)
        write("\(cancelled ? "CANCELLED" : "ended") routed=\(routed ? 1 : 0)")
    }

    static func key(kind: String, composing: Bool, lagMs: Double, char: String? = nil) {
        guard enabled else { return }
        os_log("VTKB touch key=%{public}@ composing=%d handle=%.2fms", log: log, type: .default,
               kind, composing ? 1 : 0, lagMs)
        write(String(format: "key %@ comp=%d %.2fms", kind, composing ? 1 : 0, lagMs)
              + (recordsCharacters ? (char.map { " [\($0)]" } ?? "") : ""))
    }

    static func edit(bs: Int, insertLen: Int, insert: String? = nil) {
        guard enabled else { return }
        os_log("VTKB touch edit bs=%d ins=%d", log: log, type: .default, bs, insertLen)
        write("edit bs=\(bs) ins=\(insertLen)"
              + (recordsCharacters ? (insert.map { " [\($0)]" } ?? "") : ""))
    }

    static func host(_ event: String, applyingEdit: Bool, composing: Bool) {
        guard enabled else { return }
        os_log("VTKB touch host %{public}@ applyingEdit=%d composing=%d", log: log, type: .default,
               event, applyingEdit ? 1 : 0, composing ? 1 : 0)
        write("host \(event) edit=\(applyingEdit ? 1 : 0) comp=\(composing ? 1 : 0)")
    }

    static func session(header: @autoclosure () -> [String], fullAccess: Bool, traits: String = "") {
        guard enabled, let url = fileURL else { return }
        let lines = header(), stamp = stampFormat.string(from: Date())
        let appear = "=== appear fa=\(fullAccess ? 1 : 0)" + (traits.isEmpty ? "" : " " + traits)
        queue.async {
            if lines != qHeader { qHeader = lines; qHeaderWritten = false }
            append(url, stamp: stamp, appear)
        }
    }

    static func traits(_ desc: String) {
        guard enabled else { return }
        write("traits " + desc)
    }

    static func sync(_ event: String, ctxLen: Int, suffix: Bool, composingLen: Int) {
        guard enabled else { return }
        os_log("VTKB touch sync %{public}@ ctxLen=%d suffix=%d comp=%d", log: log, type: .default,
               event, ctxLen, suffix ? 1 : 0, composingLen)
        write("sync \(event) ctx=\(ctxLen) sfx=\(suffix ? 1 : 0) comp=\(composingLen)")
    }
}

enum TouchLogFormat {
    struct Context: Equatable {
        var version = "?", build = "?"
        var os = "?"            // "iOS 26.1"
        var device = "?"        // mã máy "iPhone17,3" (không phải tên người dùng đặt cho máy)
        var idiom = "?"         // phone / pad
        var install = "?"       // appstore / testflight / dev
        var locale = "?"        // Locale.current.identifier
        var keyboards: [String] = []   // ngôn ngữ các bàn phím đang bật
        var fullAccess = false
        var uiLanguage = "?"
    }

    struct Appearance: Equatable {
        var theme = "system", effect = "none", buddy = "none", oneHand = "off"
        var wallpaper = false
    }

    static func header(_ c: Context, settings s: KeyboardSettings, appearance a: Appearance) -> [String] {
        func b(_ v: Bool) -> String { v ? "1" : "0" }
        let method = s.vniMode ? "vni" : (s.simpleTelex ? "telex-simple" : "telex")
        return [
            "=== KeyK iOS \(c.version) (\(c.build)) keyboard debug log",
            "device: \(c.device) \(c.idiom) · \(c.os) · install \(c.install)",
            "locale: \(c.locale) · ui \(c.uiLanguage) · keyboards: "
                + (c.keyboards.isEmpty ? "?" : c.keyboards.joined(separator: ",")),
            "access: fullAccess=\(b(c.fullAccess))",
            "typing: method=\(method) free=\(b(s.freeMarking)) modern=\(b(s.modernTone)) quick=\(b(s.quickTelex)) shorthand=\(b(s.consonantShorthand))"
                + " spell=\(b(s.liveSpellCheck)) restore=\(b(s.autoRestore)) teen=\(b(s.teencode)) hat=\(b(s.autoCircumflex))"
                + " ctxEn=\(b(s.contextualEnglish)) retroEn=\(b(s.retroEnglishAuto)) freqEn=\(b(s.englishByFrequency))"
                + " reEdit=\(b(s.reEditWord)) adjFix=\(b(s.autoFixAdjacent)) autoCorrect=\(b(s.autoCorrect))"
                + " caps=\(b(s.autoCapitalize)) spaceAfterPunct=\(b(s.autoSpaceAfterPunct)) dblSpace=\(b(s.doubleSpacePeriod))",
            "suggest: on=\(b(s.showSuggestions)) count=\(s.suggestionCount) filter=\(b(s.filterSensitive))"
                + " noSuggestFields=\(b(s.suggestInNoSuggestFields)) emoji=\(b(s.emojiSuggest)) paste=\(b(s.pasteButton))"
                + " numbers=\(b(s.numberChips)) math=\(b(s.mathResults)) addTones=\(b(s.addTonesChip))"
                + " phrases=\(b(s.phraseSuggestions)) names=\(b(s.properNameSuggestions)) raw=\(b(s.rawKeysSuggestion))"
                + " tools=\(b(s.textToolsEnabled)) ai=\(b(s.aiProofread))",
            "input: swipe=\(b(s.swipeTyping)) swipeEn=\(b(s.swipeEnglish)) futo=\(b(s.swipeFuto))"
                + " smartTouch=\(b(s.smartTouch)) spaceLang=\(b(s.spaceSwipeLanguage)) keyCmds=\(b(s.swipeKeyCommands))"
                + " trackpad=\(s.trackpadSpeed.rawValue) holdShift=\(b(s.holdShiftSymbols)) flickDown=\(b(s.flickDownAlternates))"
                + " lpNumbers=\(b(s.longPressNumbers)) lpSymbols=\(b(s.longPressSymbols))",
            "ui: theme=\(a.theme) effect=\(a.effect) wallpaper=\(b(a.wallpaper)) buddy=\(a.buddy) oneHand=\(a.oneHand)"
                + " haptic=\(b(s.hapticFeedback)):\(s.hapticStrength) sound=\(b(s.keySound)):\(s.keySoundStyle):\(s.keySoundVolume)",
            "shortcuts: \(s.shortcutsEnabled ? "on" : "off"):\(s.shortcuts.entries.count)\(s.shortcutsInAddressBar ? "+url" : "")"
                + " systemReplacement=\(b(s.useSystemTextReplacement)) templatesIcon=\(b(s.templatesSendLabel))",
        ]
    }

    static func liveHeader(settings: KeyboardSettings, fullAccess: Bool) -> [String] {
        var c = Context()
        let info = Bundle.main.infoDictionary ?? [:]
        c.version = info["CFBundleShortVersionString"] as? String ?? "?"
        c.build = info["CFBundleVersion"] as? String ?? "?"
        c.os = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        c.device = machineIdentifier()
        c.idiom = UIDevice.current.userInterfaceIdiom == .pad ? "pad" : "phone"
        #if DEBUG
        c.install = "dev"
        #else
        c.install = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? "testflight" : "appstore"
        #endif
        c.locale = Locale.current.identifier
        c.keyboards = UITextInputMode.activeInputModes.compactMap { $0.primaryLanguage }
        c.fullAccess = fullAccess
        c.uiLanguage = L10n.lang
        let d = UserDefaultsProvider.shared
        var a = Appearance()
        let custom = d?.string(forKey: CustomThemeStore.activeKey).map { !$0.isEmpty } ?? false
        a.theme = custom ? "custom" : (d?.string(forKey: ThemeSettings.themeKey) ?? "system")
        a.effect = KeyEffect.load(d).rawValue
        a.wallpaper = d?.bool(forKey: ThemeSettings.wallpaperKey) ?? false
        a.buddy = d?.string(forKey: BuddyCharacter.key) ?? BuddyCharacter.defaultValue.rawValue
        a.oneHand = UserDefaults.standard.string(forKey: OneHand.key) ?? d?.string(forKey: OneHand.key) ?? "off"
        return header(c, settings: settings, appearance: a)
    }

    static func machineIdentifier() -> String {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim + "-sim" }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    @MainActor
    static func hitTarget(_ view: UIView?, router: UIView, recordsCharacters: Bool) -> String {
        guard let view else { return "nil" }
        if view === router { return "router" }
        let name = declaredName(of: view, upTo: router)
        let control = view is UIControl
        let kind = String(describing: type(of: view))
        guard control || name != nil else { return kind }
        var inner = name?.text ?? "?" + kind
        if recordsCharacters, let label = view.accessibilityLabel ?? (view as? UIButton)?.currentTitle,
           !label.isEmpty {
            inner += " " + label
        }
        return (control ? "button[" : "view[") + inner + "]"
    }

    @MainActor
    static func declaredName(of view: UIView, upTo root: UIView) -> TouchLogName? {
        var current: UIView? = view
        while let c = current {
            if let name = (c as? TouchLogNaming)?.touchLogName(for: view) { return name }
            if c === root { return nil }
            current = c.superview
        }
        return nil
    }

    struct Collapser {
        private var last: String?
        private var repeats = 0

        mutating func push(_ line: String) -> [String] {
            if line == last { repeats += 1; return [] }
            let out = flush() + [line]
            last = line
            return out
        }

        mutating func flush() -> [String] {
            guard repeats > 0 else { return [] }
            defer { repeats = 0; last = nil }
            return ["  ×\(repeats + 1)"]
        }
    }

    static func trimmed(_ data: Data, keep: Int, header: [String]) -> Data {
        var tail = data.count > keep ? data.suffix(keep) : data[...]
        if data.count > keep, let nl = tail.firstIndex(of: UInt8(ascii: "\n")) {
            tail = tail[tail.index(after: nl)...]
        }
        var out = Data()
        if !header.isEmpty { out.append(Data((header.joined(separator: "\n") + "\n").utf8)) }
        out.append(Data("… (older lines trimmed)\n".utf8))
        out.append(contentsOf: tail)
        return out
    }
}

enum ShowTraceFormat {
    static func ms(_ dt: TimeInterval) -> Int { Int((dt * 1000).rounded()) }

    static func viewDidLoad(processFirst: Bool, sinceProcess: TimeInterval, controllers: Int) -> String {
        "life load ctl#\(controllers)" + (processFirst ? " cold-process" : " sinceProc=\(ms(sinceProcess))ms")
    }

    static func configure(reason: String, processShow: Int, controllerShow: Int, reinstalled: Bool,
                          sinceLoad: TimeInterval, viewHeight: CGFloat) -> String {
        "life \(reason) show#\(processShow) ctlShow#\(controllerShow) reinstall=\(reinstalled ? 1 : 0)"
            + " sinceLoad=\(ms(sinceLoad))ms view=\(viewHeight)"
    }

    static func didAppear(sinceWillAppear: TimeInterval?, viewHeight: CGFloat) -> String {
        "life didAppear view=\(viewHeight)" + (sinceWillAppear.map { " +\(ms($0))ms" } ?? " (no willAppear)")
    }

    static func animFlags(view: Bool, superview: Bool, window: Bool) -> String {
        "anim=v\(view ? 1 : 0)/s\(superview ? 1 : 0)/w\(window ? 1 : 0)"
    }
}

struct RemeasureFollowUp {
    private var at: TimeInterval?
    private var from: CGFloat = 0

    mutating func arm(now: TimeInterval, viewHeight: CGFloat) { at = now; from = viewHeight }
    mutating func reset() { at = nil }

    mutating func observe(now: TimeInterval, viewHeight: CGFloat) -> String? {
        guard let t = at, abs(viewHeight - from) >= 0.5 else { return nil }
        at = nil
        return "oversize followup view=\(from)→\(viewHeight) +\(ShowTraceFormat.ms(now - t))ms"
    }
}
