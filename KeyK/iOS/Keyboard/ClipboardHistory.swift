import Foundation

enum ClipboardTTL: String, CaseIterable {
    case hour1 = "1h", hours24 = "24h", days7 = "7d"

    static let key = "clipboardTTL"
    static let `default`: ClipboardTTL = .hour1
    static var ids: [String] { allCases.map(\.rawValue) }

    static func parse(_ raw: String?) -> ClipboardTTL { raw.flatMap(ClipboardTTL.init(rawValue:)) ?? .default }

    var seconds: TimeInterval {
        switch self {
        case .hour1: return 3600
        case .hours24: return 24 * 3600
        case .days7: return 7 * 24 * 3600
        }
    }
}

struct ClipItem: Codable, Equatable {
    var text: String
    var at: TimeInterval          // giây (timeIntervalSince1970)
    var pinned: Bool
    var sensitive: Bool
}

enum ClipTime {
    static func label(at: TimeInterval, now: TimeInterval, tz: TimeZone = .current) -> String {
        let ago = now - at
        if ago < 60 { return L("Vừa xong") }
        if ago < 3600 { return L("%@ phút trước", Int(ago / 60)) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let d = Date(timeIntervalSince1970: at), n = Date(timeIntervalSince1970: now)
        let c = cal.dateComponents([.month, .day, .hour, .minute], from: d)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        if cal.isDate(d, inSameDayAs: n) { return L("%@ giờ trước", Int(ago / 3600)) }
        if let y = cal.date(byAdding: .day, value: -1, to: n), cal.isDate(d, inSameDayAs: y) { return L("Hôm qua %@", hm) }
        return String(format: "%02d/%02d ", c.day ?? 0, c.month ?? 0) + hm
    }
}

final class ClipboardHistory {
    let maxItems: Int
    var ttl: TimeInterval
    let sensitiveTTL: TimeInterval
    static let maxTextLength = 10_000
    static let defaultMaxItems = 100
    static let defaultMaxTotalChars = 200_000
    let maxTotalChars: Int
    static let freshWindow: TimeInterval = 180

    private(set) lazy var raw: [ClipItem] = { loadedFlag = true; return Self.read(fileURL) }()
    private let fileURL: URL?

    init(fileURL: URL?, maxItems: Int = ClipboardHistory.defaultMaxItems, ttl: TimeInterval = 3600,
         sensitiveTTL: TimeInterval = 120, maxTotalChars: Int = ClipboardHistory.defaultMaxTotalChars) {
        self.fileURL = fileURL
        self.maxItems = maxItems
        self.maxTotalChars = maxTotalChars
        self.ttl = ttl
        self.sensitiveTTL = sensitiveTTL
    }

    #if DEBUG
    var debugLoaded: Bool { loadedFlag }
    #endif
    private var loadedFlag = false
    private static func read(_ url: URL?) -> [ClipItem] {
        guard let u = url, let data = try? Data(contentsOf: u),
              let items = try? JSONDecoder().decode([ClipItem].self, from: data) else { return [] }
        return items
    }

    static var defaultFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("clipboard-history.json")
    }

    @discardableResult
    func add(_ text: String, now: TimeInterval, sensitive: Bool? = nil) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.count <= Self.maxTextLength else { return false }
        let s = sensitive ?? ClipSensitivity.looksSecret(text)
        var pinned = false
        if let i = raw.firstIndex(where: { $0.text == text }) {
            pinned = raw[i].pinned
            raw.remove(at: i)
        }
        raw.insert(ClipItem(text: text, at: now, pinned: pinned, sensitive: s && !pinned), at: 0)
        while raw.count > maxItems, let i = raw.lastIndex(where: { !$0.pinned }) {
            raw.remove(at: i)
        }
        var total = totalChars
        while total > maxTotalChars, let i = raw.lastIndex(where: { !$0.pinned }), i > 0 {
            total -= raw[i].text.utf16.count
            raw.remove(at: i)
        }
        return true
    }

    var totalChars: Int { raw.reduce(0) { $0 + $1.text.utf16.count } }

    @discardableResult
    func prune(now: TimeInterval) -> Bool {
        let before = raw.count
        raw.removeAll { !$0.pinned && now - $0.at > ($0.sensitive ? sensitiveTTL : ttl) }
        return raw.count != before
    }

    func items(now: TimeInterval) -> [ClipItem] {
        prune(now: now)
        return raw.filter(\.pinned) + raw.filter { !$0.pinned }
    }

    @discardableResult
    func togglePin(_ text: String, limit: Int? = nil) -> Bool {
        guard let i = raw.firstIndex(where: { $0.text == text }) else { return false }
        if !raw[i].pinned, let l = limit, pinnedCount >= l { return false }
        raw[i].pinned.toggle()
        if raw[i].pinned { raw[i].sensitive = false }   // user chủ động giữ
        return true
    }

    var pinnedCount: Int { raw.filter(\.pinned).count }

    func remove(_ text: String) { raw.removeAll { $0.text == text } }

    func clearUnpinned() { raw.removeAll { !$0.pinned } }

    func removeAll() { raw.removeAll() }

    func latestFresh(now: TimeInterval, window: TimeInterval = ClipboardHistory.freshWindow) -> ClipItem? {
        guard let first = raw.max(by: { $0.at < $1.at }), now - first.at <= window else { return nil }
        return first
    }

    func save() {
        guard let u = fileURL else { return }
        if raw.isEmpty { try? FileManager.default.removeItem(at: u); return }
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(raw) {
            try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    static func wipe(at url: URL?) {
        if let u = url { try? FileManager.default.removeItem(at: u) }
    }
}
