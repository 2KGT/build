import Foundation

enum TemplateSend {
    static let key = "templatesSendLabel"

    static func text(label: String, text: String, sendLabel: Bool) -> String {
        guard sendLabel, !text.hasPrefix("https://") else { return text }
        let l = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return isEmojiLabel(l) ? l + " " + text : text
    }

    static func isEmojiLabel(_ label: String) -> Bool {
        let u = Array(label.unicodeScalars)
        var bases = 0
        for (i, s) in u.enumerated() {
            let cp = s.value
            if isPictograph(cp) { bases += 1; continue }
            switch cp {
            case 0x200D, 0xFE0F, 0x20, 0xE0020...0xE007F: continue
            case 0x20E3: continue                      // đã tính ở chữ số đứng trước; đứng lẻ ⇒ bases vẫn 0
            case 0x30...0x39, 0x23, 0x2A:              // phím số: chỉ tính khi theo sau là (FE0F) 20E3
                let next: UInt32 = i + 1 < u.count ? u[i + 1].value : 0
                let next2: UInt32 = i + 2 < u.count ? u[i + 2].value : 0
                guard next == 0x20E3 || (next == 0xFE0F && next2 == 0x20E3) else { return false }
                bases += 1
            default: return false
            }
        }
        return bases > 0
    }

    static func isPictograph(_ cp: UInt32) -> Bool {
        switch cp {
        case 0x1F000...0x1FAFF, 0x2600...0x27BF, 0x2B00...0x2BFF, 0x2300...0x23FF, 0x25A0...0x25FF,
             0x2194...0x2199, 0x21A9, 0x21AA, 0x2934, 0x2935: return true
        default: return false
        }
    }
}

enum DynamicSnippets {
    static let builtins: [(label: String, text: String)] = []

    static let migrationKey = "dynamicSnippetsMigrated1"
    static let storeKey = "userTemplates"

    static func migrated(_ raw: [[String: String]]?, alreadyRan: Bool) -> [[String: String]]? {
        guard !alreadyRan, var list = raw else { return nil }
        let have = Set(list.compactMap { $0["text"]?.trimmingCharacters(in: .whitespacesAndNewlines) })
        var changed = false
        for b in builtins where !have.contains(b.text) {
            list.append(["label": b.label, "text": b.text])
            changed = true
        }
        return changed ? list : nil
    }

    static func migrateIfNeeded(_ d: UserDefaults?) {
        guard let d, !d.bool(forKey: migrationKey) else { return }
        let raw = d.array(forKey: storeKey) as? [[String: String]]
        if d.object(forKey: storeKey) != nil, raw == nil {
            return
        }
        if let next = migrated(raw, alreadyRan: false) { d.set(next, forKey: storeKey) }
        d.set(true, forKey: migrationKey)
    }

    static let fetchTimeout: TimeInterval = 4
    static let maxBytes = 1000

    static func body(data: Data?, statusCode: Int?) -> String? {
        guard let data, statusCode == 200 else { return nil }
        var bytes = [UInt8](data.prefix(maxBytes))
        if data.count > maxBytes { bytes = trimToUTF8Boundary(bytes) }
        guard let s = String(bytes: bytes, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func body(data: Data?, statusCode: Int?, contentType: String?) -> String? {
        guard isInsertable(contentType: contentType) else { return nil }
        return body(data: data, statusCode: statusCode)
    }

    static func isInsertable(contentType: String?) -> Bool {
        guard let type = mediaType(contentType) else { return false }
        return type == "text/plain" || type == "text/json" || type == "application/json"
    }

    static func mediaType(_ contentType: String?) -> String? {
        guard let raw = contentType?.split(separator: ";", omittingEmptySubsequences: false).first else { return nil }
        let type = raw.trimmingCharacters(in: .whitespaces).lowercased()
        return type.isEmpty ? nil : type
    }

    static func trimToUTF8Boundary(_ b: [UInt8]) -> [UInt8] {
        var i = b.count
        var cont = 0
        while i > 0, cont < 3, b[i - 1] & 0xC0 == 0x80 { i -= 1; cont += 1 }
        guard i > 0 else { return b }
        let lead = b[i - 1]
        let need: Int
        if lead & 0x80 == 0 { return b }               // ASCII cuối: đủ
        else if lead & 0xE0 == 0xC0 { need = 1 }
        else if lead & 0xF0 == 0xE0 { need = 2 }
        else if lead & 0xF8 == 0xF0 { need = 3 }
        else { return b }
        return cont >= need ? b : Array(b[..<(i - 1)])
    }
}

enum DynamicInsert: Equatable {
    case text(String)
    case url(remember: Bool)
}

struct DynamicFetch {
    enum Event: Equatable {
        case headers(status: Int?, contentType: String?)
        case bytes(Int)
        case finished
        case failed
        case deadline
    }

    enum Outcome: Equatable {
        case body
        case url(remember: Bool)
    }

    enum Step: Equatable {
        case proceed
        case done(Outcome, cancel: Bool)
        case ignored
    }

    let limit: Int
    private(set) var received = 0
    private(set) var accepted = false
    private(set) var decided = false

    init(limit: Int = DynamicSnippets.maxBytes + 1) { self.limit = limit }

    var room: Int { accepted && !decided ? limit - received : 0 }

    mutating func handle(_ event: Event) -> Step {
        guard !decided else { return .ignored }
        switch event {
        case let .headers(status, contentType):
            guard !accepted, status == 200 else { return finish(.url(remember: false), cancel: true) }
            guard DynamicSnippets.isInsertable(contentType: contentType) else {
                return finish(.url(remember: DynamicSnippets.mediaType(contentType) != nil), cancel: true)
            }
            accepted = true
            return .proceed
        case let .bytes(n):
            guard accepted else { return finish(.url(remember: false), cancel: true) }
            received += min(max(n, 0), limit - received)
            return received >= limit ? finish(.body, cancel: true) : .proceed
        case .finished:
            return finish(accepted ? .body : .url(remember: false), cancel: false)
        case .failed:
            return finish(.url(remember: false), cancel: false)
        case .deadline:
            return finish(.url(remember: false), cancel: true)
        }
    }

    private mutating func finish(_ outcome: Outcome, cancel: Bool) -> Step {
        decided = true
        return .done(outcome, cancel: cancel)
    }
}

extension DynamicSnippets {
    static func insert(_ outcome: DynamicFetch.Outcome, data: Data) -> DynamicInsert {
        switch outcome {
        case let .url(remember): return .url(remember: remember)
        case .body: return body(data: data, statusCode: 200).map(DynamicInsert.text) ?? .url(remember: false)
        }
    }
}

struct DynamicLinkMemory {
    static let capacity = 32
    private(set) var links: [String] = []

    func contains(_ url: String) -> Bool { links.contains(url) }

    mutating func note(_ url: String, _ result: DynamicInsert) {
        guard result == .url(remember: true), !links.contains(url) else { return }
        if links.count >= Self.capacity { links.removeFirst(links.count - Self.capacity + 1) }
        links.append(url)
    }
}
