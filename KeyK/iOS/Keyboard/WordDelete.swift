import CoreGraphics

enum WordDelete {

    static func isEmoji(_ c: Character) -> Bool {
        guard let s = c.unicodeScalars.first else { return false }
        return s.properties.isEmojiPresentation
            || (s.properties.isEmoji && (c.unicodeScalars.count > 1 || s.value > 0x238C))
    }

    static func isSeparator(_ c: Character) -> Bool {
        if isEmoji(c) { return false }
        return c.isWhitespace || c.isPunctuation || c.isSymbol
    }

    private static func isJoiner(_ c: Character) -> Bool {
        c == "'" || c == "\u{2019}" || c == "-"
    }

    static func unitLength(_ chars: [Character], end: Int) -> Int {
        var i = end
        while i > 0, isSeparator(chars[i - 1]) { i -= 1 }   // trắng + dấu câu đuôi
        if i > 0 {
            if isEmoji(chars[i - 1]) {
                while i > 0, isEmoji(chars[i - 1]) { i -= 1 }
            } else {
                while i > 0 {
                    let c = chars[i - 1]
                    if !isSeparator(c) && !isEmoji(c) { i -= 1; continue }
                    if isJoiner(c), i >= 2, i < end, !isSeparator(chars[i - 2]),
                       !isEmoji(chars[i - 2]) {
                        i -= 1; continue
                    }
                    break
                }
            }
        }
        return end - i
    }

    static func charsToDelete(context: String, words: Int) -> Int {
        let chars = Array(context)
        var end = chars.count
        var n = 0
        while n < words, end > 0 {
            end -= unitLength(chars, end: end)
            n += 1
        }
        return chars.count - end
    }

    static func charsToDelete(context: String, composed: String, words: Int) -> Int {
        guard words > 0 else { return 0 }
        guard !composed.isEmpty, context.hasSuffix(composed) else {
            return charsToDelete(context: context, words: words)
        }
        let head = String(context.dropLast(composed.count))
        return composed.count + charsToDelete(context: head, words: words - 1)
    }

    static func availableWords(context: String, limit: Int = 50) -> Int {
        let chars = Array(context)
        var end = chars.count
        var n = 0
        while n < limit, end > 0 {
            end -= unitLength(chars, end: end)
            n += 1
        }
        return n
    }

    static let swipeActivation: CGFloat = 16

    static func swipeStep(letterKeyWidth w: CGFloat?) -> CGFloat {
        guard let w, w > 0 else { return 32 }
        return min(max(w, 24), 56)
    }

    static func words(dragLeft: CGFloat, step: CGFloat, max maxWords: Int,
                      activation: CGFloat = swipeActivation) -> Int {
        guard dragLeft >= activation, maxWords > 0, step > 0 else { return 0 }
        let n = 1 + Int(((dragLeft - activation) / step).rounded(.down))
        return min(n, maxWords)
    }

    struct Plan: Equatable {
        var deleteNow: Int
        var reinsert: String
        var removed: String
        var remaining: String
    }

    static func plan(snapshot: String?, composed: String, current: String?,
                     words: Int) -> Plan? {
        guard let snap = snapshot, let cur = current else { return nil }
        if !composed.isEmpty, !snap.hasSuffix(composed) { return nil }
        let base: String, already: Int
        let snapChars = Array(snap), curChars = Array(cur)
        if curChars.count <= snapChars.count, Array(snapChars.prefix(curChars.count)) == curChars {
            base = snap; already = snapChars.count - curChars.count
        } else {
            base = cur; already = 0
        }
        let baseChars = Array(base)
        let baseComposed = base == snap ? composed : ""
        let total = charsToDelete(context: base, composed: baseComposed, words: words)
        let remaining = String(baseChars.prefix(baseChars.count - total))
        let removed = String(baseChars.suffix(total))
        if total >= already {
            return Plan(deleteNow: total - already, reinsert: "", removed: removed,
                        remaining: remaining)
        }
        let reinsert = String(baseChars[(baseChars.count - already)..<(baseChars.count - total)])
        return Plan(deleteNow: 0, reinsert: reinsert, removed: removed, remaining: remaining)
    }

    static func canRestore(context: String?, tail: String) -> Bool {
        guard let ctx = context else { return true }
        return tail.isEmpty ? true : ctx.hasSuffix(tail)
    }

    static func restoreTail(_ remaining: String) -> String {
        String(remaining.suffix(16))
    }
}

enum BackspaceHold {
    static let delay: Double = 0.4
    static let interval: Double = 0.09
    static let doubleAfter: Double = 1.6
    static let wordAfter: Double = 3.0
    static let wordEveryTicks = 2
    static let nominalWordChars = 4

    enum Step: Equatable {
        case none
        case chars(Int)
        case word
    }

    static func step(held: Double, wordTick: Int, wordsAllowed: Bool) -> Step {
        if wordsAllowed, held > wordAfter { return wordTick % wordEveryTicks == 0 ? .word : .none }
        return .chars(held > doubleAfter ? 2 : 1)
    }

    static func inWordStage(held: Double, wordsAllowed: Bool) -> Bool { wordsAllowed && held > wordAfter }
}
