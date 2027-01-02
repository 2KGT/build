import Foundation

enum CompositionSync {

    enum Verdict: Equatable {
        case keep
        case reset
        case unknown
    }

    static func verdict(context: String?, composed: String, selectedText: String? = nil) -> Verdict {
        guard !composed.isEmpty else { return .reset }
        if let sel = selectedText, !sel.isEmpty { return .reset }
        guard let ctx = context else { return .unknown }
        return ctx.hasSuffix(composed) ? .keep : .reset
    }

    static func keepsUndo(context: String?, result: String, selectedText: String? = nil) -> Bool {
        if let sel = selectedText, !sel.isEmpty { return false }
        guard let ctx = context, !result.isEmpty else { return false }
        return ctx.unicodeScalars.reversed().starts(with: result.unicodeScalars.reversed())
    }

    static let verifyThreshold = 2

    static func canDelete(_ bs: Int, expected: String, context: () -> String?,
                          threshold: Int = verifyThreshold) -> Bool {
        guard bs > 0 else { return true }
        if bs > expected.count { return false }
        guard bs >= threshold else { return true }
        guard let ctx = context() else { return true }
        return ctx.hasSuffix(expected)
    }

    @discardableResult
    static func clearBefore(context: () -> String?, deleteBackward: () -> Void,
                            maxChars: Int = 20_000) -> Int {
        var sent = 0
        var last: String?
        while let before = context(), !before.isEmpty, sent < maxChars {
            guard before != last else { break }   // lượt trước không có tác dụng
            last = before
            let n = before.count
            for _ in 0..<n { deleteBackward() }
            sent += n
        }
        return sent
    }

    @discardableResult
    static func moveToEnd(contextAfter: () -> String?, adjust: (Int) -> Void,
                          maxChars: Int = 20_000) -> Int {
        var moved = 0
        var last: String?
        while let after = contextAfter(), !after.isEmpty, moved < maxChars {
            guard after != last else { break }
            last = after
            let n = after.count
            adjust(n)
            moved += n
        }
        return moved
    }

    static func endsWithWord(_ context: String, _ word: String) -> Bool {
        let c = Array(context.unicodeScalars), w = Array(word.unicodeScalars)
        guard !w.isEmpty, c.count >= w.count, Array(c.suffix(w.count)) == w else { return false }
        guard c.count > w.count else { return true }
        return !Character(c[c.count - w.count - 1]).isLetter
    }

    static func leadingWord(_ after: String) -> String? {
        var end = after.startIndex
        var n = 0
        while end < after.endIndex, after[end].isLetter {
            end = after.index(after: end)
            n += 1
            if n > 12 { return nil }
        }
        guard n > 0 else { return nil }
        if end < after.endIndex {
            let next = after[end]
            if next.isNumber { return nil }
            if "@._-/\\#&=+%~:".contains(next) {
                let k = after.index(after: end)
                if k < after.endIndex, after[k].isLetter || after[k].isNumber { return nil }
            }
        }
        let word = String(after[..<end])
        guard word.unicodeScalars.elementsEqual(
            word.precomposedStringWithCanonicalMapping.unicodeScalars) else { return nil }
        return word
    }

    static func trailingWord(_ context: String) -> String? {
        var start = context.endIndex
        while start > context.startIndex {
            let prev = context.index(before: start)
            guard context[prev].isLetter else { break }
            start = prev
        }
        guard start < context.endIndex else { return nil }
        let word = String(context[start...])
        guard word.unicodeScalars.elementsEqual(
            word.precomposedStringWithCanonicalMapping.unicodeScalars) else { return nil }
        return word
    }

    static func contextBefore(_ before: String, word: String) -> (String?, String?) {
        guard !word.isEmpty, before.hasSuffix(word) else { return (nil, nil) }
        let head = String(before.dropLast(word.count))
        guard let p1 = wordBeforeSpace(head) else { return (nil, nil) }
        return (p1, wordBeforeSpace(String(head.dropLast(p1.count + 1))))
    }

    static func contextAtCaret(_ before: String) -> (String?, String?) {
        let head = before.hasSuffix(" ") ? before : before + " "
        guard let p1 = wordBeforeSpace(head) else { return (nil, nil) }
        return (p1, wordBeforeSpace(String(head.dropLast(p1.count + 1))))
    }

    private static func wordBeforeSpace(_ s: String) -> String? {
        guard s.count >= 2, s.last == " " else { return nil }
        let t = String(s.dropLast())
        guard let w = trailingWord(t), w.count <= 12 else { return nil }
        if let c = t.dropLast(w.count).last, c.isNumber || "@._-/\\#&=+%~:".contains(c) { return nil }
        return w
    }

    static func diagnostic(context: String?, composed: String) -> (len: Int, suffix: Bool) {
        guard let ctx = context else { return (-1, false) }
        return (ctx.count, !composed.isEmpty && ctx.hasSuffix(composed))
    }
}

struct HostMirror {
    static let capacity = 32
    static let window: Double = 1.0
    static let tail = 48
    static let cap = 512

    private(set) var belief: String?
    private var unknownHost = false
    private var snaps: [(text: String, emptied: Bool)] = []
    private var lastEdit = -Double.infinity
    private(set) var lagging = false

    func recentEdit(now: Double) -> Bool { now - lastEdit <= Self.window }

    func override(now: Double) -> String? {
        guard lagging, recentEdit(now: now) else { return nil }
        return belief
    }

    mutating func invalidate() {
        belief = nil; unknownHost = false; snaps.removeAll(); lagging = false
    }

    mutating func willEdit(read: () -> String?) {
        guard belief == nil, !unknownHost else { return }
        if let ctx = read() { adopt(ctx) } else { unknownHost = true }
    }

    mutating func inserted(_ text: String, now: Double) {
        lastEdit = now
        guard var b = belief else { return }
        b += text
        if b.count > Self.cap { b = String(b.suffix(Self.cap)) }
        belief = b
        snap(b)
    }

    mutating func deletedBackward(now: Double) {
        lastEdit = now
        guard var b = belief else { return }
        guard !b.isEmpty else { belief = nil; snaps.removeAll(); lagging = false; return }
        b.removeLast()
        belief = b
        snap(b, emptied: b.isEmpty)
    }

    mutating func hostReported(_ ctx: String?, now: Double) -> String? {
        unknownHost = false
        guard let ctx else { belief = nil; snaps.removeAll(); lagging = false; return nil }
        guard let b = belief else { adopt(ctx); return ctx }
        if recentEdit(now: now) {
            if let i = snaps.firstIndex(where: { Self.matches(ctx, $0.text) || ($0.emptied && ctx.isEmpty) }) {
                if i == snaps.count - 1 { adopt(ctx); return ctx }        // đã đuổi kịp
                snaps.removeFirst(i)                                      // host đã qua các ảnh cũ hơn
                lagging = true
                return b
            }
            belief = nil; snaps.removeAll(); lagging = false
            return ctx
        }
        adopt(ctx)                                                        // thay đổi thật
        return ctx
    }

    private mutating func adopt(_ ctx: String) {
        let c = ctx.count > Self.cap ? String(ctx.suffix(Self.cap)) : ctx
        belief = c
        snaps = [(c, false)]
        lagging = false
    }

    private mutating func snap(_ b: String, emptied: Bool = false) {
        if snaps.last?.text == b { return }
        snaps.append((b, emptied))
        if snaps.count > Self.capacity { snaps.removeFirst() }
    }

    static func matches(_ ctx: String, _ snap: String) -> Bool {
        if snap.isEmpty { return false }                         // ô trống: host xoá ô là thay đổi thật
        if ctx == snap { return true }
        let n = min(tail, snap.count)
        if ctx.count >= n { return n >= 8 && ctx.hasSuffix(String(snap.suffix(n))) }
        return ctx.count >= 8 && snap.hasSuffix(ctx)
    }
}
