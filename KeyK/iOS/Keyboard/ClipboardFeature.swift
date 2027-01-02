import Foundation

protocol PasteboardSource: AnyObject {
    var changeCount: Int { get }
    var hasStrings: Bool { get }
    var string: String? { get }
    var types: [String] { get }
}

final class ClipboardFeature {
    static let historyKey = "clipboardHistory"   // mặc định TẮT
    static let incognitoKey = "incognitoMode"    // mặc định TẮT
    static let ttlKey = ClipboardTTL.key         // "1h" (mặc định) / "24h" / "7d"
    static let autoSaveKey = "clipboardAutoSave"

    private(set) var historyEnabled = false
    private(set) var incognito = false
    private(set) var autoSave = false
    private(set) var history: ClipboardHistory?
    private let fileURL: URL?

    private(set) var known: (change: Int, text: String)?

    var pinLimit: () -> Int? = { PlusGate.pinnedClipLimit }
    var chipsUnlocked: () -> Bool = { PlusGate.isUnlocked(.advancedClipboard) }

    init(fileURL: URL? = ClipboardHistory.defaultFileURL) {
        self.fileURL = fileURL
    }

    func load(historyEnabled h: Bool, incognito i: Bool, ttl: ClipboardTTL = .default, autoSave a: Bool = false) {
        historyEnabled = h
        incognito = i
        autoSave = a
        if h {
            if history == nil { history = ClipboardHistory(fileURL: fileURL, ttl: ttl.seconds) }
            history?.ttl = ttl.seconds
        } else {
            if history != nil || fileURL.map({ FileManager.default.fileExists(atPath: $0.path) }) == true {
                ClipboardHistory.wipe(at: fileURL)
            }
            history = nil
        }
        if i { known = nil }
    }

    func load(from defaults: UserDefaults?) {
        load(historyEnabled: defaults?.bool(forKey: Self.historyKey) ?? false,
             incognito: defaults?.bool(forKey: Self.incognitoKey) ?? false,
             ttl: ClipboardTTL.parse(defaults?.string(forKey: Self.ttlKey)),
             autoSave: defaults?.bool(forKey: Self.autoSaveKey) ?? false)
    }

    func canRecord(secureField: Bool, concealed: Bool) -> Bool {
        historyEnabled && !incognito && !secureField && !concealed
    }

    func shouldAutoRead(fullAccess: Bool, noPrompt: Bool, secureField: Bool, concealed: Bool) -> Bool {
        autoSave && fullAccess && noPrompt && canRecord(secureField: secureField, concealed: concealed)
    }

    func captured(_ text: String, change: Int, now: TimeInterval, secureField: Bool, concealed: Bool) {
        guard canRecord(secureField: secureField, concealed: concealed) else { return }
        known = (change, text)
        if let h = history, h.add(text, now: now) { h.prune(now: now); h.save() }
    }

    func chipSource(currentChange: Int, usedChange: Int) -> String? {
        guard !incognito, chipsUnlocked(), let k = known, k.change == currentChange, k.change != usedChange else { return nil }
        return k.text
    }

    func chips(currentChange: Int, usedChange: Int) -> [ClipChip] {
        guard !incognito, chipsUnlocked(), let k = known, k.change == currentChange, k.change != usedChange else { return [] }
        return ClipDetect.detect(k.text)
    }

    func items(now: TimeInterval) -> [ClipItem] {
        guard let h = history else { return [] }
        let changed = h.prune(now: now)
        if changed { h.save() }
        return h.items(now: now)
    }

    @discardableResult
    func togglePin(_ text: String) -> Bool {
        guard let h = history else { return false }
        let ok = h.togglePin(text, limit: pinLimit())
        if ok { h.save() }
        return ok
    }
    func remove(_ text: String) { history?.remove(text); history?.save() }
    func clearUnpinned() { history?.clearUnpinned(); history?.save() }
}
