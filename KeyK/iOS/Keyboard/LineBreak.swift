import Foundation

enum LineBreak {
    static let maxCarry = 8

    enum Plan: Equatable {
        case plain
        case carry(String)
    }

    static func plan(context: String?, hasSelection: Bool, justInserted: String? = nil) -> Plan {
        guard !hasSelection, let ctx = context, !ctx.isEmpty else { return .plain }
        if let j = justInserted, !j.isEmpty, !ctx.hasSuffix(j) { return .plain }
        var carry: [Character] = []
        for ch in ctx.reversed() {
            guard carry.count < maxCarry, isSafe(ch) else { return .plain }
            carry.append(ch)
            if !isBlank(ch) { return .carry(String(carry.reversed())) }
        }
        return .plain                        // toàn khoảng trắng: không có chữ để "kèm"
    }

    static func isSafe(_ ch: Character) -> Bool {
        let scalars = ch.unicodeScalars
        guard scalars.count == 1, let s = scalars.first else { return false }
        guard s.value <= 0xFFFF else { return false }               // ngoài BMP: cặp surrogate
        if s.value == 0x200D || s.value == 0x200C { return false }  // ZWJ / ZWNJ
        if (0xFE00...0xFE0F).contains(s.value) { return false }     // bộ chọn biến thể
        if isBlank(ch) { return true }
        switch s.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark, .control,
             .surrogate, .privateUse, .unassigned, .format,
             .lineSeparator, .paragraphSeparator:
            return false
        default:
            return true
        }
    }

    static func isBlank(_ ch: Character) -> Bool { ch == " " || ch == "\t" || ch == "\n" || ch == "\u{00A0}" }

    @discardableResult
    static func insert(proxy: TextProxyLike, justInserted: String? = nil) -> Plan {
        let p = plan(context: proxy.hasSelection ? nil : proxy.contextBeforeInput,
                     hasSelection: proxy.hasSelection, justInserted: justInserted)
        switch p {
        case .plain:
            proxy.insertText("\n")
        case .carry(let s):
            for _ in 0..<s.count { proxy.deleteBackward() }
            proxy.insertText(s + "\n")
        }
        return p
    }
}
