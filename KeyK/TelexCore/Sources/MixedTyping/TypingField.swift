import TelexCore

public enum TypingEvent: Equatable, Sendable {
    case key(Character)         // chữ, số, dấu câu, dấu cách
    case backspace, enter
    case left(Int), right(Int)  // mũi tên, n lần
    case click(fromEnd: Int)    // bấm chuột, tính từ CUỐI văn bản (bớt phím phía trước vẫn đúng chỗ)
    case toggle                 // Việt ⇄ Anh

    public static func text(_ events: [TypingEvent]) -> String {
        events.map { e in
            switch e {
            case let .key(c): return String(c)
            case .backspace: return "{bs}"
            case .enter: return "{enter}"
            case let .left(n): return "{left \(n)}"
            case let .right(n): return "{right \(n)}"
            case let .click(n): return "{click \(n)}"
            case .toggle: return "{toggle}"
            }
        }.joined()
    }

    public static func parse(_ s: String) -> [TypingEvent]? {
        var out: [TypingEvent] = [], rest = Substring(s)
        while let c = rest.first {
            guard c == "{" else { out.append(.key(c)); rest.removeFirst(); continue }
            guard let close = rest.firstIndex(of: "}") else { return nil }
            let f = rest[rest.index(after: rest.startIndex)..<close].split(separator: " ")
            let n = f.count > 1 ? Int(f[1]) : nil
            switch (f.first, n) {
            case ("bs", _): out.append(.backspace)
            case ("enter", _): out.append(.enter)
            case ("toggle", _): out.append(.toggle)
            case let ("left", n?): out.append(.left(n))
            case let ("right", n?): out.append(.right(n))
            case let ("click", n?): out.append(.click(fromEnd: n))
            default: return nil
            }
            rest = rest[rest.index(after: close)...]
        }
        return out
    }
}

public struct TypingField {
    public enum Rule: String, Sendable {
        case screenMismatch = "màn hình khác engine"
        case overDelete = "xoá quá từ đang gõ"
        case outsideChanged = "chữ ngoài từ đang gõ bị đổi"
        case stalePosition = "sửa theo vị trí cũ"
        case commitText = "chốt ra chữ lạ"
        case retroText = "sửa ngược ra chữ lạ"
        case staleContext = "ngữ cảnh của vị trí cũ"
        case commitPaths = "commitText khác commitBoundary"
    }

    public struct Violation: Sendable {
        public let rule: Rule
        public let detail: String
        public let before: String   // màn hình, con trỏ là "|"
        public let after: String
    }

    struct Committed { let raw: String, composed: String, shown: String }

    private struct Undo { let previous: [Character], current: [Character], restore: Bool }
    private enum Stray { case idle, boundary, typing(keys: Int), deleting, ready }

    public private(set) var engine: TelexEngine
    public private(set) var text: [Character] = []
    public private(set) var caret = 0
    public private(set) var vietnamese = true
    public private(set) var violation: Violation?
    public private(set) var staleContext: Violation?
    private(set) var forgets = 0
    public private(set) var restores = 0, retros = 0, undos = 0, reopens = 0, reEdits = 0

    var idealBackspace = false
    private var beforeWord: TelexEngine?
    private var lastCommit: (engine: TelexEngine, beforeWord: TelexEngine?)?

    private let cfg: SimConfig
    private let category: String
    private var wordStart = 0       // đầu từ đang gõ (khi engine không rỗng)
    private var floor = 0           // chữ trước đây có từ trước lần con trỏ nhảy / đổi chế độ gần nhất
    private var undo: Undo?
    private var leftFrom: [Character]?
    private var stray = Stray.idle
    private(set) var committed: [Committed] = []

    public init(_ cfg: SimConfig, category: String = "") {
        self.cfg = cfg
        self.category = category
        engine = cfg.engine(category: category)
    }

    public var string: String { String(text) }
    public var stringWithCaret: String { String(text[..<caret]) + "|" + String(text[caret...]) }
    public var composing: Bool { !engine.isEmpty }

    public mutating func apply(_ event: TypingEvent) {
        guard violation == nil else { return }
        let before = text, caretBefore = caret
        editFloor = caret
        switch event {
        case let .key(c):
            if !vietnamese { insert(c) }
            else if isWordKey(c) { letter(c) }
            else { boundary(c) }
        case .backspace: vietnamese ? backspace() : deleteNative()
        case .enter: enter()
        case let .left(n): navigate(to: max(0, caret - n))
        case let .right(n): navigate(to: min(text.count, caret + n))
        case let .click(n):
            if vietnamese { engine.reset(); engine.resetContext() }
            jump(to: max(0, text.count - n))
        case .toggle:
            if vietnamese { commit(nil, lineEnd: true); engine.forgetLastCommit() } else { engine.reset(); engine.resetContext() }
            vietnamese.toggle()
            jump(to: caret)
        }
        let tail = before.count - caretBefore
        if violation == nil, !(text.count >= tail && text[(text.count - tail)...] == before[caretBefore...]
                               && text.count >= editFloor && text[..<editFloor] == before[..<editFloor]) {
            fail(.outsideChanged, "vùng được phép: từ ký tự \(editFloor) tới con trỏ")
        }
        let shownBefore = { String(before[..<caretBefore]) + "|" + String(before[caretBefore...]) }
        if let v = violation {
            violation = Violation(rule: v.rule, detail: v.detail, before: shownBefore(), after: stringWithCaret)
        }
        if let v = staleContext, v.before.isEmpty {
            staleContext = Violation(rule: v.rule, detail: v.detail, before: shownBefore(), after: stringWithCaret)
        }
    }

    public mutating func apply(_ events: [TypingEvent]) { for e in events { apply(e) } }

    private var editFloor = 0

    private mutating func fail(_ rule: Rule, _ detail: String) {
        if violation == nil { violation = Violation(rule: rule, detail: detail, before: "", after: "") }
    }

    private func isWordKey(_ c: Character) -> Bool {
        guard c.isASCII else { return false }
        return c.isLetter || (cfg.vniMode && c.isNumber)
    }

    private mutating func insert(_ c: Character) { text.insert(c, at: caret); caret += 1 }

    private mutating func deleteNative() {
        guard caret > 0 else { return }
        caret -= 1
        text.remove(at: caret)
        editFloor = min(editFloor, caret)
        floor = min(floor, caret)
    }

    private mutating func replace(_ n: Int, _ s: [Character]) {
        text.replaceSubrange((caret - n)..<caret, with: s)
        caret += s.count - n
    }

    private func endsWith(_ s: [Character], at end: Int) -> Bool {
        end >= s.count && text[(end - s.count)..<end].elementsEqual(s)
    }

    private mutating func applyEngine(_ a: TelexAction, typed: Character?) {
        editFloor = min(editFloor, wordStart)
        switch a {
        case .none: break
        case .passthrough:
            if let typed { insert(typed) } else { deleteNative() }
        case let .replace(bs, s):
            guard bs <= caret - wordStart else {
                return fail(.overDelete, "engine xoá \(bs) ký tự, từ đang gõ có \(caret - wordStart)")
            }
            replace(bs, Array(s))
        }
        if !engine.isOverflowed, !text[wordStart..<caret].elementsEqual(engine.composed) {
            fail(.screenMismatch, "engine giữ \"\(engine.composed)\", màn hình \"\(String(text[wordStart..<caret]))\"")
        }
    }

    private mutating func letter(_ c: Character) {
        undo = nil
        let was = stray
        stray = .idle
        let starting = engine.isEmpty
        if starting {
            beforeWord = idealBackspace ? engine : nil
            wordStart = caret
            reEdit(c)
        }
        let reEdited = starting && !engine.isEmpty
        applyEngine(engine.feed(c), typed: c)
        switch was {
        case .boundary where starting && !reEdited: stray = .typing(keys: 1)
        case let .typing(n) where !starting && n < 8: stray = .typing(keys: n + 1)
        default: break
        }
    }

    private mutating func reEdit(_ c: Character) {
        let k = Character(c.lowercased())
        let tone = cfg.vniMode ? c.isNumber : "sfrxjzw".contains(k)
        let vowel = !cfg.vniMode && "aeo".contains(k) && !engine.canReopenLastCommit
        guard tone || vowel else { return }
        var start = caret
        while start > 0, text[start - 1].isLetter { start -= 1 }
        guard start < caret, caret - start <= 12 else { return }
        let word = String(text[start..<caret])
        if vowel {
            var seeded = engine
            guard seeded.seed(word) else { return }
            var trial = seeded
            _ = trial.feed(c)
            let out = trial.composed
            guard out.count == word.count, out != word,
                  SyllableValidator.isValidPrefix(out.lowercased(), teencode: engine.teencode) else { return }
            engine = seeded
        } else {
            guard engine.seed(word) else { return }
        }
        wordStart = start
        floor = min(floor, start)       // người gõ vừa chọn sửa từ này
        reEdits += 1
    }

    private mutating func backspace() {
        let was = stray, lastEdit = undo
        stray = .idle
        undo = nil
        if !engine.isEmpty {
            applyEngine(engine.backspace(), typed: nil)
            if engine.isEmpty, let saved = beforeWord { engine = saved }
            switch was {
            case .typing, .deleting: stray = engine.isEmpty ? .ready : .deleting
            default: break
            }
            return
        }
        if let u = lastEdit {
            guard endsWith(u.current, at: caret) else {
                return fail(.stalePosition, "hoàn tác \"\(String(u.current))\" không còn trước con trỏ")
            }
            editFloor = min(editFloor, caret - u.current.count)
            replace(u.current.count, u.previous)
            forgets += 1
            if u.restore { engine.restoreUndoApplied() } else { engine.reset() }
            undos += 1
            return
        }
        var word: String?
        if engine.canReopenLastCommit {
            word = engine.reopenLastCommit()
        } else if case .ready = was, engine.canReopenParkedCommit {
            word = engine.reopenParkedCommit()
        }
        guard let word else { engine.resetContext(); forgets += 1; deleteNative(); return }
        let w = Array(word)
        guard caret > 0, endsWith(w, at: caret - 1), caret - 1 - w.count >= floor else {
            return fail(.stalePosition, "⌫ mở lại \"\(word)\" không nằm trước con trỏ")
        }
        deleteNative()
        wordStart = caret - w.count
        if let saved = lastCommit {
            engine = saved.engine
            engine.forgetLastCommit()
            beforeWord = saved.beforeWord
            beforeWord?.forgetLastCommit()
            if wordStart > 0, "_0123456789".contains(text[wordStart - 1]) {
                beforeWord?.noteBoundaryCharacter(text[wordStart - 1])
            }
        }
        reopens += 1
    }

    private mutating func commit(_ ch: Character?, lineEnd: Bool = false) {
        undo = nil
        stray = .idle
        guard !engine.isEmpty else { engine.reset(); return }
        let restoreAllowed = cfg.autoRestore && !(ch.map { "[]{}()".contains($0) } ?? false)
        let overflowed = engine.isOverflowed
        let composed = engine.composed, raw = engine.rawKeystrokes
        lastCommit = idealBackspace ? (engine, beforeWord) : nil
        var other = engine
        let otherText = other.commitText(autoRestore: restoreAllowed, boundary: ch)
        let action = engine.commitBoundary(autoRestore: restoreAllowed, boundary: ch)
        editFloor = min(editFloor, wordStart)
        if case let .replace(bs, s) = action {
            guard bs <= caret - wordStart else {
                return fail(.overDelete, "chốt từ xoá \(bs) ký tự, từ có \(caret - wordStart)")
            }
            replace(bs, Array(s))
        }
        if !overflowed {
            let shown = String(text[wordStart..<caret])
            if shown != otherText { fail(.commitPaths, "commitText \"\(otherText)\", màn hình \"\(shown)\"") }
            if shown != composed, shown != raw, !isElongation(shown, of: composed) {
                fail(.commitText, "\"\(composed)\" (phím \"\(raw)\") thành \"\(shown)\"")
            }
            if shown != composed { restores += 1 }
            if leftFrom != nil { checkFreshContext(raw: raw, shown: shown, restoreAllowed, ch) }
            committed.append(Committed(raw: raw, composed: composed, shown: shown))
        }
        guard let c = engine.pendingRetroCorrection else { return }
        let old = Array(c.expected), new = Array(c.insert)
        guard endsWith(old, at: caret), caret - old.count >= floor, c.backspaces == old.count else {
            return fail(.stalePosition, "sửa ngược \"\(c.expected)\" không còn trước con trỏ")
        }
        checkRetroWords(old, new, flipBack: c.flipBack)
        guard c.flipBack || (cfg.retroApply && !lineEnd) else { return }
        _ = engine.takeRetroCorrection()
        editFloor = min(editFloor, caret - old.count)
        replace(old.count, new)
        retros += 1
        if let ch { undo = Undo(previous: old + [ch], current: new + [ch], restore: false) }
    }

    private mutating func checkFreshContext(raw: String, shown: String, _ autoRestore: Bool, _ ch: Character?) {
        defer { leftFrom = nil }
        guard staleContext == nil, let left = leftFrom, !text[..<wordStart].elementsEqual(left) else { return }
        var afterVietnamese = cfg
        afterVietnamese.englishByFrequency = false
        let allowed = [cfg, afterVietnamese].map { c in
            var fresh = c.engine(category: category)
            for c in raw { _ = fresh.feed(c) }
            return fresh.commitText(autoRestore: autoRestore, boundary: ch)
        }
        if !allowed.contains(shown) {
            staleContext = Violation(rule: .staleContext,
                                     detail: "\"\(raw)\" chốt thành \"\(shown)\", không có từ trước thì là \"\(allowed[0])\"",
                                     before: "", after: stringWithCaret)
        }
    }

    private func isElongation(_ shown: String, of composed: String) -> Bool {
        engine.teencode && shown.count == composed.count + 1 && "aA".contains(shown.last!)
            && shown.dropLast(2) == composed.dropLast()
    }

    private mutating func checkRetroWords(_ old: [Character], _ new: [Character], flipBack: Bool) {
        var from = caret - old.count
        while from > 0, text[from - 1].isLetter { from -= 1 }
        let head = Array(text[from..<(caret - old.count)])
        let a = MixedCorpus.tokenize(String(head + old)), b = MixedCorpus.tokenize(String(head + new))
        guard a.words.count == b.words.count, a.gaps == b.gaps else {
            return fail(.retroText, "\"\(String(head + old))\" → \"\(String(head + new))\" đổi số từ hoặc dấu cách")
        }
        for (i, (x, y)) in zip(a.words, b.words).enumerated() where x != y {
            let ok = committed.contains { w in
                let (from, to) = flipBack ? (w.raw, w.composed) : (w.shown, w.raw)
                return x == from && y == to
                    || i == 0 && x.hasSuffix(from) && y.hasSuffix(to) && x.dropLast(from.count) == y.dropLast(to.count)
            }
            if !ok { fail(.retroText, "\"\(x)\" → \"\(y)\" không phải hai dạng của một từ đã gõ") }
        }
    }

    private mutating func boundary(_ c: Character) {
        commit(c)
        guard violation == nil else { return }
        engine.noteBoundaryCharacter(c)
        if let u = engine.takeRestoreUndo(), undo == nil {
            undo = Undo(previous: Array(u.vietnamese) + [c], current: Array(u.restored) + [c], restore: true)
        }
        insert(c)
        if undo == nil, engine.canReopenLastCommit { stray = .boundary }
    }

    private mutating func enter() {
        if vietnamese {
            commit(nil, lineEnd: true)
            engine.forgetLastCommit()
            engine.resetContext()
        }
        insert("\n")
        floor = caret
        leftFrom = nil      // resetContext: đã là ô mới
    }

    private mutating func navigate(to target: Int) {
        let from = caret
        if vietnamese { commit(nil); engine.forgetLastCommit(); engine.resetContext() }
        jump(to: min(text.count, max(0, caret + target - from)))
    }

    @discardableResult
    mutating func detour(_ events: [TypingEvent], ideal: Bool) -> Bool {
        var f = self
        f.idealBackspace = ideal
        f.apply(events)
        guard f.text == text, f.caret == caret, f.violation == nil else { return false }
        f.idealBackspace = idealBackspace
        self = f
        return true
    }

    mutating func forgetPhrase() { engine.forgetLastCommit() }

    func forgetting() -> TypingField {
        var f = self
        f.engine.reset()
        f.engine.resetContext()
        f.jump(to: caret)
        for c in engine.rawKeystrokes { _ = f.engine.feed(c) }
        f.wordStart = caret - f.engine.composed.count
        return f
    }

    private mutating func jump(to position: Int) {
        forgets += 1
        if leftFrom == nil { leftFrom = Array(text[..<caret]) }
        caret = position
        floor = position
        undo = nil
        stray = .idle
    }
}
