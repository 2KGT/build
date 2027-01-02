import Foundation

enum LunarDate {
    struct Lunar: Equatable {
        let day: Int, month: Int, year: Int, leap: Bool
    }

    static let timeZone = 7.0

    static func lunar(_ dd: Int, _ mm: Int, _ yy: Int, tz: Double = timeZone) -> Lunar {
        let l = LunarCalendar.lunar(day: dd, month: mm, year: yy, timeZone: tz)
        return Lunar(day: l.day, month: l.month, year: l.year, leap: l.leap)
    }

    static func yearName(_ lunarYear: Int) -> String { LunarCalendar.yearName(lunarYear) }

    static func label(_ l: Lunar) -> String {
        "\(l.day)/\(l.month)\(l.leap ? " nhuận" : "") năm \(yearName(l.year))"
    }

    static func mayTrigger(_ lastWord: String?) -> Bool {
        guard let w = lastWord, w.count <= 4 else { return false }
        switch w.lowercased() {
        case "lịch", "âm", "âl", "tết": return true
        default: return false
        }
    }

    static func triggerTail(before: String) -> String? {
        var s = Substring(before)
        if s.last == " " { s = s.dropLast() }
        guard !s.isEmpty else { return nil }
        let i1 = s.lastIndex(where: { $0.isWhitespace })
        let t1 = i1.map { s[s.index(after: $0)...] } ?? s
        guard t1.count <= 4 else { return nil }
        let w1 = t1.lowercased()
        var start = t1.startIndex
        if w1 == "âl" || w1 == "tết" {
        } else if w1 == "lịch" || w1 == "âm", let i1, s[i1] == " " {
            let head = s[..<i1]
            let i0 = head.lastIndex(where: { $0.isWhitespace })
            let t0 = i0.map { head[head.index(after: $0)...] } ?? head
            let w0 = t0.lowercased()
            guard (w1 == "lịch" && w0 == "âm") || (w1 == "âm" && w0 == "ngày") else { return nil }
            start = t0.startIndex
        } else {
            return nil
        }
        return String(before[start...])
    }

    static func chip(before: String, today: (y: Int, m: Int, d: Int)) -> NumberChip? {
        guard let tail = triggerTail(before: before) else { return nil }
        let word = tail.hasSuffix(" ") ? String(tail.dropLast()) : tail
        if word.lowercased() == "tết" {
            let date = LunarCalendar.nextTetText(day: today.d, month: today.m, year: today.y)
            return NumberChip(display: date, replace: tail, insert: word + " " + date + " ")
        }
        let text = cachedLabel(today)
        return NumberChip(display: text, replace: tail, insert: text + " ")
    }

    static func chip(before: String, now: Date = Date()) -> NumberChip? {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: now)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        return chip(before: before, today: (y, m, d))
    }

    private static var cache: (key: Int, text: String)?

    private static func cachedLabel(_ t: (y: Int, m: Int, d: Int)) -> String {
        let key = t.y * 10_000 + t.m * 100 + t.d
        if let c = cache, c.key == key { return c.text }
        let text = label(lunar(t.d, t.m, t.y))
        cache = (key, text)
        return text
    }
}
