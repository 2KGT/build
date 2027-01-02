import Foundation

struct TemplateItem: Equatable, Identifiable {
    var label: String
    var text: String
    var id: String { label + "\u{1}" + text }
}

enum TemplateEdit {
    enum Rejection: Equatable {
        case emptyText
        case duplicate(index: Int)
    }

    enum Outcome: Equatable {
        case ok([TemplateItem])
        case rejected(Rejection)
    }

    static func clean(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func duplicateIndex(of text: String, in items: [TemplateItem], excluding: Int? = nil) -> Int? {
        items.indices.first { $0 != excluding && items[$0].text == text }
    }

    static func add(_ items: [TemplateItem], label: String, text: String) -> Outcome {
        let t = clean(text), l = clean(label)
        guard !t.isEmpty else { return .rejected(.emptyText) }
        if let i = duplicateIndex(of: t, in: items) { return .rejected(.duplicate(index: i)) }
        return .ok(items + [TemplateItem(label: l, text: t)])
    }

    static func update(_ items: [TemplateItem], at index: Int, label: String, text: String) -> Outcome {
        let t = clean(text), l = clean(label)
        guard items.indices.contains(index) else { return .ok(items) }
        guard !t.isEmpty else { return .rejected(.emptyText) }
        if let i = duplicateIndex(of: t, in: items, excluding: index) { return .rejected(.duplicate(index: i)) }
        var out = items
        out[index] = TemplateItem(label: l, text: t)
        return .ok(out)
    }

    static func message(_ r: Rejection, items: [TemplateItem]) -> String {
        switch r {
        case .emptyText:
            return L("Chưa có nội dung mẫu câu — nhập câu vào ô bên phải label.")
        case .duplicate(let i):
            let lbl = items.indices.contains(i) && !items[i].label.isEmpty ? " (\(items[i].label))" : ""
            return L("Không thêm: mẫu câu này đã có ở dòng %@%@.", i + 1, lbl)
        }
    }
}

extension TemplateEdit {
    static func parseYAML(_ text: String) -> [TemplateItem] {
        text.split(separator: "\n").compactMap { line in
            var s = line.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty, !s.hasPrefix("#"), s.hasPrefix("- ") else { return nil }
            s = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") {
                s = String(s.dropFirst().dropLast())
                    .replacingOccurrences(of: "\\\"", with: "\"")
            }
            guard !s.isEmpty else { return nil }
            if let r = s.range(of: " | ") {
                let label = String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                let body = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                return body.isEmpty ? nil : TemplateItem(label: label, text: body)
            }
            return TemplateItem(label: "", text: s)
        }
    }

    static func exportYAML(_ items: [TemplateItem]) -> String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\"", with: "\\\"") }
        return "# KeyK — mẫu câu (\(items.count))\n"
            + items.map {
                $0.label.isEmpty ? "- \"\(esc($0.text))\""
                                 : "- \"\(esc($0.label)) | \(esc($0.text))\""
            }.joined(separator: "\n") + "\n"
    }
}

extension TemplateEdit {
    static func removing(_ items: [TemplateItem], selected: Set<String>) -> [TemplateItem] {
        selected.isEmpty ? items : items.filter { !selected.contains($0.id) }
    }

    static func moved(_ items: [TemplateItem], from: Int, to: Int) -> [TemplateItem] {
        guard items.indices.contains(from) else { return items }
        let dest = min(max(to, 0), items.count - 1)
        guard dest != from else { return items }
        var out = items
        out.insert(out.remove(at: from), at: dest)
        return out
    }

    static func moved(_ items: [TemplateItem], fromOffsets: IndexSet, toOffset: Int) -> [TemplateItem] {
        let moving = fromOffsets.filter { items.indices.contains($0) }
        guard !moving.isEmpty else { return items }
        let dest = min(max(toOffset, 0), items.count)
        let before = moving.filter { $0 < dest }.count
        var rest = items.indices.filter { !fromOffsets.contains($0) }.map { items[$0] }
        rest.insert(contentsOf: moving.map { items[$0] }, at: dest - before)
        return rest
    }

    static func movedToTop(_ items: [TemplateItem], selected: Set<String>) -> [TemplateItem] {
        guard !selected.isEmpty else { return items }
        return items.filter { selected.contains($0.id) } + items.filter { !selected.contains($0.id) }
    }

    static func toggleAll(_ items: [TemplateItem], selected: Set<String>) -> Set<String> {
        let all = Set(items.map(\.id))
        return !items.isEmpty && all.isSubset(of: selected) ? [] : all
    }

    static func pruned(_ items: [TemplateItem], selected: Set<String>) -> Set<String> {
        selected.intersection(items.map(\.id))
    }
}
