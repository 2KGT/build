import Foundation

enum AITokens {
    static let proofread = "\u{E000}aiProofread"
    static let busy = "\u{E000}aiBusy"
    static let undo = "\u{E000}aiUndo"
    static let notice = "\u{E000}aiNotice"
    static let lead: Set<String> = [proofread, busy, undo, notice]
}

enum AIMode: Equatable {
    case none
    case proofread(String)
    case alternatives(String)
}

enum AIText {
    static let maxProofreadChars = 1000
    static let maxWordChars = 32
    static let contextChars = 160
    static let timeout: TimeInterval = 10
    static let listSeparator: Character = "\u{1E}"

    static func isSpace(_ c: Character) -> Bool { c.isWhitespace }

    static func words(_ s: String) -> [Substring] {
        s.split(whereSeparator: { $0.isWhitespace }).filter { $0.contains(where: \.isLetter) }
    }

    static func mode(selected: String?) -> AIMode {
        guard let sel = selected, sel.contains(where: \.isLetter) else { return .none }
        let w = words(sel)
        if w.count >= 2 {
            return sel.count <= maxProofreadChars ? .proofread(sel) : .none
        }
        let core = sel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard w.count == 1, !core.contains(where: \.isWhitespace), core.count <= maxWordChars else { return .none }
        let letters = core.filter(\.isLetter).count
        guard letters * 2 >= core.count else { return .none }
        return .alternatives(stripEdgePunctuation(core))
    }

    static func stripEdgePunctuation(_ s: String) -> String {
        var t = Substring(s)
        while let f = t.first, !f.isLetter, !f.isNumber { t = t.dropFirst() }
        while let l = t.last, !l.isLetter, !l.isNumber { t = t.dropLast() }
        return t.isEmpty ? s : String(t)
    }

    static let proofreadInstructions = """
    You are a careful proofreader for text typed on a phone keyboard. The text is usually \
    Vietnamese, often mixed with English. Fix: spelling mistakes and typos; Vietnamese words \
    typed without tone marks or with wrong tone marks (choose the marks that fit the sentence: \
    "ban oi" → "bạn ơi", "khong" → "không"); and clear grammar mistakes in either language \
    ("I has" → "I have"). Keep the meaning, wording, tone and mix of languages: do not \
    translate, do not rephrase, do not add or remove sentences, do not explain. Keep chat slang \
    and abbreviations (ko, dc, ok), names, URLs, numbers, emoji, punctuation style, \
    capitalization of correct words and line breaks. If there are no mistakes, return the text \
    unchanged.
    Example: "toi dang o nha, ban co ranh ko" → "tôi đang ở nhà, bạn có rảnh ko"
    Example: "She go to school yesterday" → "She went to school yesterday"
    """

    static func proofreadPrompt(_ text: String) -> String {
        proofreadPrompt(lines: TranslateText.linePlan(text).cores)
    }

    static func proofreadPrompt(lines: [String]) -> String {
        let n = lines.count
        var out = n == 1 ? "Proofread this line. Return exactly 1 corrected line.\n"
            : "Proofread each of these \(n) lines separately. Return exactly \(n) corrected lines, in the same order.\n"
        for (i, l) in lines.enumerated() { out += "\nLine \(i + 1): \(l)" }
        return out
    }

    static func stripLinePrefix(_ s: String) -> String {
        guard let r = s.range(of: #"^\s*Line \d+\s*:\s?"#, options: .regularExpression) else { return s }
        return String(s[r.upperBound...])
    }

    static func assembleProofread(original: String, output: String) -> String? {
        let plan = TranslateText.linePlan(original)
        guard !plan.cores.isEmpty else { return nil }
        let parts = output.split(separator: listSeparator, omittingEmptySubsequences: false)
            .flatMap { $0.split(whereSeparator: \.isNewline) }
            .map { stripLinePrefix(String($0)).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard parts.count == plan.indices.count else { return nil }
        let fixed = parts.map { stripWrappingQuotes($0, unless: "") }
        guard let joined = TranslateText.assemble(lines: plan.lines, breaks: plan.breaks,
                                                  indices: plan.indices, translated: fixed) else { return nil }
        return validateProofread(original: original, output: joined)
    }

    static let alternativesInstructions = """
    You suggest replacements for one word the user selected in a sentence typed on a phone \
    keyboard (usually Vietnamese, sometimes English). Give up to 3 alternatives that could \
    replace the selected word in THIS sentence with the same meaning: synonyms of the same \
    word type, or the correct spelling / correct Vietnamese tone marks if the word is a typo. \
    Answer in the language of the selected word (never translate it): a Vietnamese word gets \
    Vietnamese alternatives, an English word gets English alternatives. Each alternative is one word or a short phrase of at \
    most 3 words, and must read naturally when put in place of the selected word. Never return \
    the selected word itself. No explanations.
    Example: "Món này ⟦ngon⟧ lắm" → "tuyệt", "hấp dẫn", "ngon miệng"
    Example: "Phòng này ⟦rộng⟧ quá" → "thoáng", "rộng rãi", "to"
    Example: "Gửi mình bản ⟦draft⟧ nhé" → "version", "copy", "outline"
    """

    static func clipBefore(_ s: String?, limit: Int = contextChars) -> String {
        guard var s = s, !s.isEmpty else { return "" }
        if let nl = s.lastIndex(where: \.isNewline) { s = String(s[s.index(after: nl)...]) }
        guard s.count > limit else { return s }
        var t = Substring(s.suffix(limit))
        if let sp = t.firstIndex(where: \.isWhitespace) { t = t[t.index(after: sp)...] }
        return String(t)
    }

    static func clipAfter(_ s: String?, limit: Int = contextChars) -> String {
        guard var s = s, !s.isEmpty else { return "" }
        if let nl = s.firstIndex(where: \.isNewline) { s = String(s[..<nl]) }
        guard s.count > limit else { return s }
        var t = Substring(s.prefix(limit))
        if let sp = t.lastIndex(where: \.isWhitespace) { t = t[..<sp] }
        return String(t)
    }

    static func alternativesPrompt(word: String, before: String?, after: String?) -> String {
        let b = clipBefore(before), a = clipAfter(after)
        return "Sentence (the selected word is between ⟦ and ⟧):\n\(b)⟦\(word)⟧\(a)\n\nSelected word: \(word)\n"
            + languageHint(word, context: b + a)
    }

    static func languageHint(_ word: String, context: String = "") -> String {
        func accented(_ s: String) -> Bool {
            s.precomposedStringWithCanonicalMapping.unicodeScalars.contains { $0.value >= 0xC0 && $0.properties.isAlphabetic }
        }
        if accented(word) { return "The selected word is Vietnamese: answer with Vietnamese words only." }
        if !context.isEmpty, !accented(context), context.contains(where: \.isLetter) {
            return "The sentence is English: answer with English words only."
        }
        return "If the selected word is English, answer in English. If it is Vietnamese typed without tone marks, answer in Vietnamese with correct tone marks."
    }

    static func isEmojiScalar(_ u: Unicode.Scalar) -> Bool {
        u.properties.isEmojiPresentation || (u.properties.isEmoji && u.value >= 0x2100 && u.value != 0x200D)
    }

    static func emojiSignature(_ s: String) -> [UInt32] {
        s.unicodeScalars.filter(isEmojiScalar).map(\.value).sorted()
    }

    static func newlineCount(_ s: String) -> Int { s.filter(\.isNewline).count }

    static func validateProofread(original: String, output: String) -> String? {
        let o = TranslateText.splitWhitespace(original)
        var out = output.trimmingCharacters(in: .whitespacesAndNewlines)
        out = stripWrappingQuotes(out, unless: o.core)
        guard !out.isEmpty, !o.core.isEmpty else { return nil }
        let a = o.core.count, b = out.count
        guard Double(b) >= Double(a) * 0.7 - 3, Double(b) <= Double(a) * 1.4 + 6 else { return nil }
        let wa = words(o.core).count, wb = words(out).count
        guard Double(wb) >= Double(wa) * 0.6 - 1, Double(wb) <= Double(wa) * 1.5 + 2 else { return nil }
        guard newlineCount(out) == newlineCount(o.core) else { return nil }
        guard emojiSignature(out) == emojiSignature(o.core) else { return nil }
        let fixed = o.lead + out.precomposedStringWithCanonicalMapping + o.trail
        return fixed == original ? original : fixed
    }

    static func stripWrappingQuotes(_ s: String, unless original: String) -> String {
        let pairs: [(Character, Character)] = [("\"", "\""), ("\u{201C}", "\u{201D}"), ("«", "»"), ("'", "'")]
        for (l, r) in pairs where s.count >= 2 && s.first == l && s.last == r {
            if original.first == l && original.last == r { return s }
            return String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    static func validateAlternatives(word: String, outputs: [String], limit: Int = 3) -> [String] {
        let key = { (s: String) in s.precomposedStringWithCanonicalMapping.lowercased() }
        var seen: Set<String> = [key(word)]
        var out: [String] = []
        let letters = word.filter(\.isLetter)
        let allCaps = letters.count >= 2 && letters.allSatisfy(\.isUppercase)
        let cap = letters.first?.isUppercase == true
        for raw in outputs {
            var s = stripEdgePunctuation(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            s = stripWrappingQuotes(s, unless: "")
            guard !s.isEmpty, s.count <= 40, !s.contains(where: \.isNewline),
                  s.contains(where: \.isLetter),
                  s.split(whereSeparator: \.isWhitespace).count <= 3 else { continue }
            if allCaps { s = s.uppercased() }
            else if cap, let f = s.first, f.isLowercase { s = f.uppercased() + s.dropFirst() }
            s = s.precomposedStringWithCanonicalMapping
            guard seen.insert(key(s)).inserted else { continue }
            out.append(s)
            if out.count == limit { break }
        }
        return out
    }

    static func replaceWord(in selection: String, word: String, with alt: String) -> String? {
        guard let r = selection.range(of: word) else { return nil }
        return selection.replacingCharacters(in: r, with: alt)
    }

    static func splitList(_ s: String) -> [String] {
        s.split(separator: listSeparator, omittingEmptySubsequences: true).map(String.init)
    }
}

enum AIField {
    static let maxChars = 500

    static func eligible(before: String?, after: String?) -> String? {
        let full = (before ?? "") + (after ?? "")
        guard full.count <= maxChars, AIText.words(full).count >= 2 else { return nil }
        return full
    }

    static func same(_ a: String, _ b: String) -> Bool { a.unicodeScalars.elementsEqual(b.unicodeScalars) }

    static func matches(before: String?, after: String?, expected: String) -> Bool {
        same((before ?? "") + (after ?? ""), expected)
    }

    static func atEnd(before: String?, after: String?, expected: String) -> Bool {
        (after ?? "").isEmpty && same(before ?? "", expected)
    }

    static func atStart(before: String?, after: String?, expected: String) -> Bool {
        (before ?? "").isEmpty && same(after ?? "", expected)
    }

    static func deleteCount(_ text: String) -> Int { text.unicodeScalars.count }

    static func caretOffset(_ s: String) -> Int { s.utf16.count }
}

struct WordDiffSegment: Equatable {
    let text: String
    let changed: Bool
}

enum WordDiff {
    static func tokenize(_ s: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var curSpace: Bool?
        for c in s {
            let sp = c.isWhitespace
            if curSpace != nil, curSpace != sp { out.append(cur); cur = "" }
            cur.append(c); curSpace = sp
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    static func diff(original: String, corrected: String) -> [WordDiffSegment] {
        let a = tokenize(original).filter { !$0.allSatisfy(\.isWhitespace) }
        let tb = tokenize(corrected)
        let bIdx = tb.indices.filter { !tb[$0].allSatisfy(\.isWhitespace) }
        let b = bIdx.map { tb[$0] }
        let n = a.count, m = b.count
        var dp = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }
        var keep = Set<Int>()   // chỉ số trong b thuộc LCS
        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] { keep.insert(j); i += 1; j += 1 }
            else if dp[i + 1][j] >= dp[i][j + 1] { i += 1 }
            else { j += 1 }
        }
        var changedAt = Set<Int>()   // chỉ số token trong tb
        for (k, t) in bIdx.enumerated() where !keep.contains(k) { changedAt.insert(t) }
        var segs: [WordDiffSegment] = []
        for (k, tok) in tb.enumerated() {
            let ch = changedAt.contains(k)
            if let last = segs.last, last.changed == ch {
                segs[segs.count - 1] = WordDiffSegment(text: last.text + tok, changed: ch)
            } else {
                segs.append(WordDiffSegment(text: tok, changed: ch))
            }
        }
        return segs
    }

    static func changedWordCount(original: String, corrected: String) -> Int {
        diff(original: original, corrected: corrected).filter(\.changed)
            .map { max(1, AIText.words($0.text).count) }.reduce(0, +)
    }
}

enum AIFailure: Error, Equatable {
    case unavailable, guardrail, tooLong, unsupportedLanguage, timeout, failed
    case rejected

    init?(engineCode: Int32) {
        switch engineCode {
        case 0: return nil
        case 1: self = .unavailable
        case 2: self = .guardrail
        case 3: self = .tooLong
        case 4: self = .unsupportedLanguage
        case 5: self = .timeout
        default: self = .failed
        }
    }

    var message: String {
        switch self {
        case .unavailable: return L("✨ Apple Intelligence chưa sẵn sàng")
        case .guardrail: return L("✨ Không sửa được đoạn này")
        case .tooLong: return L("✨ Đoạn quá dài")
        case .unsupportedLanguage: return L("✨ Chưa hỗ trợ ngôn ngữ này")
        case .timeout: return L("✨ Quá lâu — thử lại sau")
        case .failed, .rejected: return L("✨ Không sửa được")
        }
    }
}

enum AITimeout {
    final class OneShot<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var cont: CheckedContinuation<T, Never>?
        private var pending: T??
        func attach(_ c: CheckedContinuation<T, Never>) {
            lock.lock()
            if let p = pending { lock.unlock(); c.resume(returning: p!); return }
            cont = c
            lock.unlock()
        }
        @discardableResult
        func resume(_ v: T) -> Bool {
            lock.lock()
            if pending != nil { lock.unlock(); return false }
            pending = .some(v)
            let c = cont; cont = nil
            lock.unlock()
            c?.resume(returning: v)
            return true
        }
    }

    static func race<T: Sendable>(seconds: TimeInterval,
                                  _ op: @escaping @Sendable () async -> T) async -> T? {
        let box = OneShot<T?>()
        let work = Task { box.resume(await op()) }
        let timer = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
            if !Task.isCancelled, box.resume(nil) { work.cancel() }
        }
        let r = await withCheckedContinuation { box.attach($0) }
        timer.cancel()
        return r
    }
}

enum AIAddress {
    static let instructions = """
    You extract the postal address from text the user copied on a phone, usually Vietnamese \
    shipping details (name, phone number, address, notes). Return the address exactly as written \
    in the text: same words, tone marks and abbreviations, in the same order. Leave out person \
    names, phone numbers, prices and notes. If the text contains no address, return an empty string.
    """

    static func prompt(_ text: String) -> String {
        "Copied text:\n" + String(text.prefix(ClipDetect.maxLength))
    }

    static func validate(_ output: String, source: String) -> String? {
        let out = output.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:-"))
        guard !out.isEmpty, out.count <= AddressDetect.maxOutput, out.filter(\.isLetter).count >= 4 else { return nil }
        let src = Set(tokens(source))
        let toks = tokens(out)
        guard toks.count >= 2, toks.allSatisfy(src.contains) else { return nil }
        let c = Array(out)
        let hasPhone = ClipDetect.runs(c, seps: [" ", ".", "-"], allowPlus: true)
            .contains { ClipDetect.bounded(c, $0) && ClipDetect.phonePrefix($0) != nil }
        return hasPhone ? nil : out
    }

    static func tokens(_ s: String) -> [String] {
        let f = ClipDetect.fold(Array(s.precomposedStringWithCanonicalMapping))
        var out: [String] = [], cur = ""
        for ch in f {
            if ch.isLetter || ch.isASCIIDigit { cur.append(ch) } else if !cur.isEmpty { out.append(cur); cur = "" }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

enum AITranslate {
    static let maxChars = 1000
    static let timeout: TimeInterval = 8

    static let instructions = """
    You translate text the user typed on a phone keyboard. Write it the way a native speaker would \
    say it, keeping the meaning, tone, names, numbers, emoji and line breaks. Reply with the translation only.
    """

    static func englishName(_ code: String) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }

    static func prompt(_ text: String, source: String, target: String) -> String {
        "Translate the text below from \(englishName(source)) to \(englishName(target)).\n\nText:\n" + text
    }

    static func validate(_ output: String, source: String, target: String) -> String? {
        var out = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let src = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if let nl = out.firstIndex(of: "\n") {
            let first = out[..<nl]
            if first.hasSuffix(":"), first.count < 60 {
                out = String(out[out.index(after: nl)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let quotes: Set<Character> = ["\"", "“", "”", "'"]
        if out.count >= 2, let f = out.first, let l = out.last, quotes.contains(f), quotes.contains(l),
           let s0 = src.first, !quotes.contains(s0) {
            out = String(out.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !out.isEmpty else { return nil }
        let n = src.count
        if out.count > n * 3 + 20 || out.count * 3 + 10 < n { return nil }
        let srcLines = src.split(separator: "\n", omittingEmptySubsequences: false).count
        if srcLines > 1, out.split(separator: "\n", omittingEmptySubsequences: false).count != srcLines { return nil }
        let t = TranslatePrefs.base(target)
        let ok: Bool
        if t == TranslatePrefs.vietnamese {
            ok = TranslateText.looksVietnamese(out, target: "en") || !out.contains(where: \.isLetter)
        } else if TranslateText.scripts(of: t).contains(.latin) || TranslateText.scripts(of: t).isEmpty {
            ok = !TranslateText.looksVietnamese(out, target: "")
        } else {
            ok = TranslateText.inTargetScript(out, target: t)
        }
        return ok ? out : nil
    }
}
