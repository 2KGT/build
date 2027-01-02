import Foundation

enum QuickTemplate {
    static let maxChars = 2000

    static func source(selection: String?, clip: () -> String?) -> String? {
        func ok(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !t.isEmpty, t.count <= maxChars else { return nil }
            return t
        }
        return ok(selection) ?? ok(clip())
    }

    static func newestClip(_ items: [(text: String, at: TimeInterval, sensitive: Bool)]) -> String? {
        items.filter { !$0.sensitive }.max { $0.at < $1.at }?.text
    }

    static func clipSource(text: String, sensitive: Bool) -> String? {
        sensitive ? nil : source(selection: text) { nil }
    }

    static func add(_ current: [[String: String]], source: String?) -> (list: [[String: String]]?, message: String) {
        guard let s = source?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            return (nil, L("Chọn chữ hoặc copy trước để thêm mẫu câu"))
        }
        if let i = current.firstIndex(where: { $0["text"]?.trimmingCharacters(in: .whitespacesAndNewlines) == s }) {
            return (nil, L("Mẫu câu đã có (dòng %@)", i + 1))
        }
        return (current + [["label": "", "text": s]], L("Đã thêm mẫu câu"))
    }

    static func current(stored: [[String: String]]?, defaults: [(label: String, text: String)]) -> [[String: String]] {
        stored ?? defaults.map { ["label": $0.label, "text": $0.text] }
    }
}
