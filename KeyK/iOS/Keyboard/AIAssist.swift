import UIKit

@MainActor
final class AIAssist {
    struct Host {
        let proxy: () -> UITextDocumentProxy
        let keyboard: () -> KeyboardView?
        let edit: (() -> Void) -> Void
        let refresh: () -> Void
        let redraw: () -> Void
    }

    private static let proofreadToken = AITokens.proofread
    private static let busyToken = AITokens.busy
    private static let undoToken = AITokens.undo
    private static let noticeToken = AITokens.notice

    private let host: Host
    init(host: Host) { self.host = host }

    private var status: AIModelState?
    private var prewarmed = false
    private var task: Task<Void, Never>?
    private var notice: String?
    private enum Undo {
        case selection(TextTools.Undo)
        case field(original: String, result: String)
    }
    private var undo: Undo?
    private var panel: AIProofreadPanel?
    private var pending: (original: String, corrected: String, field: Bool)?
    private var lastFieldOriginal: String?
    private var lastFieldResult: String?
    private var fieldBusy = false
    private var fieldCancelled = false
    static let typingPause: CFTimeInterval = 0.8
    private var lastKeyAt: CFTimeInterval = 0
    private var pauseRefresh: DispatchWorkItem?
    private var alts: (key: String, word: String, items: [String])?
    private var altsKeyInFlight: String?
    private var altsDebounce: DispatchWorkItem?

    private struct Proxy: TextProxyLike {
        let p: UITextDocumentProxy
        func insertText(_ text: String) { p.insertText(text) }
        func deleteBackward() { p.deleteBackward() }
        var isSecure: Bool { vtSafe(false) { (p as UITextInputTraits).isSecureTextEntry == true } }
        var contextBeforeInput: String? { p.documentContextBeforeInput }
        var contextAfterInput: String? { p.documentContextAfterInput }
        var hasSelection: Bool { selected?.isEmpty == false }
        var selected: String? {
            if #available(iOS 16.0, *) { return vtSafe(nil) { p.selectedText } }
            return nil
        }
    }
    private var proxy: Proxy { Proxy(p: host.proxy()) }

    func decorate(_ set: inout KeyboardView.SuggestionSet) {
        if let n = notice { lead(&set, n, Self.noticeToken); return }
        if undo != nil { lead(&set, L("\u{21A9}\u{FE0E} Hoàn tác"), Self.undoToken); return }
        if task != nil || fieldBusy { lead(&set, L("✨ Đang sửa…"), Self.busyToken); return }
        let sel = proxy.selected
        let mode = AIText.mode(selected: sel)
        guard mode != .none else {
            altsDebounce?.cancel()
            if (sel ?? "").isEmpty, fieldCandidate(scheduleIfTyping: true) != nil,
               ensureStatus() == .available {
                prewarmOnce()
                lead(&set, L("✨ Sửa lỗi"), Self.proofreadToken)
            }
            return
        }
        guard ensureStatus() == .available else { return }
        prewarmOnce()
        switch mode {
        case .proofread:
            lead(&set, L("✨ Sửa lỗi"), Self.proofreadToken)
        case .alternatives(let word):
            let key = altsKey(word)
            if let a = alts, a.key == key {
                if !a.items.isEmpty {
                    set.nextWords = a.items; set.literal = nil; set.word = nil; set.word2 = nil
                    set.moreWords = []; set.emojis = []; set.paste = false; set.clipChips = []
                }
            } else {
                if altsKeyInFlight == key { lead(&set, "✨ …", Self.busyToken) }
                scheduleAlternatives(word: word, key: key)
            }
        case .none: break
        }
    }

    private func lead(_ set: inout KeyboardView.SuggestionSet, _ label: String, _ token: String) {
        set.actionLabel = label; set.actionPayload = token
        set.literal = nil; set.paste = false; set.clipChips = []
    }

    func handleTap(_ item: String) -> Bool {
        switch item {
        case Self.proofreadToken: startProofread(); return true
        case Self.busyToken: cancelRunning(); fieldCancelled = true; host.redraw(); return true
        case Self.undoToken: doUndo(); return true
        case Self.noticeToken: notice = nil; host.redraw(); return true
        default: break
        }
        if let a = alts, a.items.contains(item), case .alternatives(let w) = AIText.mode(selected: proxy.selected),
           w == a.word {
            replaceWord(a.word, with: item)
            return true
        }
        return false
    }

    func keyPressed() {
        lastKeyAt = CACurrentMediaTime()
        notice = nil
        undo = nil
        if fieldBusy { fieldCancelled = true }
        if panel != nil { closePanel() }
    }

    func close() {
        cancelRunning()
        fieldCancelled = true
        altsDebounce?.cancel(); altsDebounce = nil
        pauseRefresh?.cancel(); pauseRefresh = nil
        lastFieldOriginal = nil; lastFieldResult = nil
        closePanel()
        notice = nil; undo = nil; alts = nil; altsKeyInFlight = nil
        status = nil; prewarmed = false
    }

    private func ensureStatus() -> AIModelState {
        if let s = status { return s }
        let before = AIMemory.footprintMB()
        let s = AIAssistLoader.status()   // lần đầu: dlopen VTIntelligence
        status = s
        TouchLog.write("ai: status=\(s) mem \(AIMemory.describe(before)) → \(AIMemory.describe(AIMemory.footprintMB())) (dlopen)")
        return s
    }

    private func prewarmOnce() {
        guard !prewarmed else { return }
        prewarmed = true
        AIAssistLoader.prewarm(instructions: AIText.proofreadInstructions)
    }

    private func cancelRunning() {
        task?.cancel(); task = nil
    }

    private func fieldCandidate(scheduleIfTyping: Bool) -> String? {
        let since = CACurrentMediaTime() - lastKeyAt
        if since < Self.typingPause {
            if scheduleIfTyping {
                pauseRefresh?.cancel()
                let item = DispatchWorkItem { [weak self] in self?.host.redraw() }
                pauseRefresh = item
                DispatchQueue.main.asyncAfter(deadline: .now() + (Self.typingPause - since) + 0.02, execute: item)
            }
            return nil
        }
        let px = proxy
        guard let full = AIField.eligible(before: px.contextBeforeInput, after: px.contextAfterInput) else { return nil }
        if let o = lastFieldOriginal, AIField.same(o, full) { return nil }
        if let r = lastFieldResult, AIField.same(r, full) { return nil }
        return full
    }

    private func startProofread() {
        let text: String, field: Bool
        if case .proofread(let t) = AIText.mode(selected: proxy.selected) {
            text = t; field = false
        } else if (proxy.selected ?? "").isEmpty, let full = fieldCandidate(scheduleIfTyping: false) {
            text = full; field = true
            lastFieldOriginal = full   // không mời lại cùng nội dung (kể cả khi không thấy lỗi)
        } else { host.redraw(); return }
        guard ensureStatus() == .available else { host.redraw(); return }
        cancelRunning()
        let before = AIMemory.footprintMB()
        let t0 = CACurrentMediaTime()
        task = Task { @MainActor [weak self] in
            let r = await AIAssistLoader.run(kind: 0, instructions: AIText.proofreadInstructions,
                                             prompt: AIText.proofreadPrompt(text))
            guard let self, !Task.isCancelled else { return }
            self.task = nil
            TouchLog.write(String(format: "ai: proofread %.0fms chars=%d mem %@ → %@", (CACurrentMediaTime() - t0) * 1000,
                                  text.count, AIMemory.describe(before), AIMemory.describe(AIMemory.footprintMB())))
            switch r {
            case .success(let out):
                guard let fixed = AIText.assembleProofread(original: text, output: out) else {
                    TouchLog.write("ai: proofread output rejected (len \(text.count) → \(out.count))")
                    self.notice = AIFailure.rejected.message
                    self.host.redraw(); return
                }
                let px = self.proxy
                let still = field ? (px.selected ?? "").isEmpty
                    && AIField.matches(before: px.contextBeforeInput, after: px.contextAfterInput, expected: text)
                    : px.selected == text
                guard still else { self.host.redraw(); return }
                self.showPanel(original: text, corrected: fixed, field: field)
            case .failure(.unavailable):
                self.status = .notReady
            case .failure(let f):
                self.notice = f.message
            }
            self.host.redraw()
        }
        host.redraw()
    }

    private func showPanel(original: String, corrected: String, field: Bool) {
        guard let kb = host.keyboard() else { return }
        closePanel()
        pending = (original, corrected, field)
        let changed = corrected == original ? 0 : max(1, WordDiff.changedWordCount(original: original, corrected: corrected))
        let p = AIProofreadPanel()
        p.configure(segments: WordDiff.diff(original: original, corrected: corrected), changed: changed,
                    dark: kb.isDarkAppearance)
        p.onApply = { [weak self] in self?.applyPending() }
        p.onCancel = { [weak self] in self?.closePanel(); self?.host.redraw() }
        p.frame = kb.keyAreaFrame   // KeyboardView.layoutOverlayPanel bám vùng phím mỗi lượt layout
        kb.addSubview(p)
        kb.overlayPanel = p
        panel = p
        kb.setNeedsLayout()
    }

    private func closePanel() {
        pending = nil
        guard let p = panel else { return }
        p.removeFromSuperview()
        panel = nil
        if let kb = host.keyboard() {
            if kb.overlayPanel === p { kb.overlayPanel = nil }
            kb.setNeedsLayout()
        }
    }

    private func applyPending() {
        guard let (original, corrected, field) = pending else { closePanel(); return }
        closePanel()
        if field {
            Task { @MainActor [weak self] in
                guard let self, await self.replaceField(original: original, with: corrected) else { return }
                self.undo = .field(original: original, result: corrected)
                self.lastFieldResult = corrected
                KeyboardView.clickModifier()
                self.host.refresh()
            }
        } else {
            replaceSelection(original: original, with: corrected)
        }
    }

    private func waitFor(timeout: TimeInterval = 0.6, _ cond: () -> Bool) async -> Bool {
        let end = CACurrentMediaTime() + timeout
        while CACurrentMediaTime() < end {
            if cond() { return true }
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
        return cond()
    }

    private func readField() -> (before: String?, after: String?) {
        let p = host.proxy()
        return (p.documentContextBeforeInput, p.documentContextAfterInput)
    }

    private func captureField(expected: String) async -> Bool {
        let p = host.proxy()
        var c = readField()
        guard AIField.matches(before: c.before, after: c.after, expected: expected) else { return false }
        if let a = c.after, !a.isEmpty {
            host.edit { p.adjustTextPosition(byCharacterOffset: AIField.caretOffset(a)) }
            guard await waitFor({ c = readField(); return AIField.atEnd(before: c.before, after: c.after, expected: expected) })
            else { return false }
        }
        guard !fieldCancelled else { return false }
        host.edit { p.adjustTextPosition(byCharacterOffset: -AIField.caretOffset(expected)) }
        let startOK = await waitFor { c = readField(); return AIField.atStart(before: c.before, after: c.after, expected: expected) }
        host.edit { p.adjustTextPosition(byCharacterOffset: AIField.caretOffset(expected)) }
        let endOK = await waitFor { c = readField(); return AIField.atEnd(before: c.before, after: c.after, expected: expected) }
        return startOK && endOK && !fieldCancelled
    }

    private func replaceField(original: String, with result: String) async -> Bool {
        guard !fieldBusy else { return false }
        fieldBusy = true; fieldCancelled = false
        host.refresh()
        defer { fieldBusy = false; host.refresh() }
        guard await captureField(expected: original) else {
            TouchLog.write("failsafe: ai field not fully known / changed → skip")
            return false
        }
        let p = host.proxy()
        host.edit {
            for _ in 0..<AIField.deleteCount(original) { p.deleteBackward() }
            p.insertText(result)
        }
        let ok = await waitFor(timeout: 1.0) { let c = readField(); return AIField.atEnd(before: c.before, after: c.after, expected: result) }
        if !ok { TouchLog.write("ai: field replace verify mismatch (len \(original.count) → \(result.count))") }
        return ok
    }

    private func replaceSelection(original: String, with result: String) {
        var outcome: TextToolRunner.Outcome = .unchanged
        host.edit {
            let px = proxy
            outcome = TextToolRunner.replace(TextTools.Source(text: original, isSelection: true), with: result,
                                             proxy: px, strict: true, currentSelection: px.selected)
        }
        switch outcome {
        case .applied(let u):
            undo = .selection(u)
            KeyboardView.clickModifier()
        case .failsafe:
            TouchLog.write("failsafe: ai selection changed → skip")
            notice = L("✨ Vùng chọn đã đổi — chọn lại")
        case .unchanged, .noSource: break
        }
        host.refresh()
    }

    private func doUndo() {
        guard let u = undo else { host.redraw(); return }
        undo = nil
        switch u {
        case .selection(let t):
            var ok = false
            host.edit { ok = TextToolRunner.undo(t, proxy: proxy) }
            if !ok { TouchLog.write("failsafe: ai undo context moved → skip") }
            else { KeyboardView.clickModifier() }
            host.refresh()
        case .field(let original, let result):
            Task { @MainActor [weak self] in
                guard let self else { return }
                if await self.replaceField(original: result, with: original) {
                    self.lastFieldResult = nil   // ô về bản gốc = lastFieldOriginal ⇒ không mời lại
                    KeyboardView.clickModifier()
                }
            }
        }
    }

    private func altsKey(_ word: String) -> String {
        word + "\u{1F}" + AIText.clipBefore(proxy.contextBeforeInput, limit: 40)
    }

    private func scheduleAlternatives(word: String, key: String) {
        guard altsKeyInFlight != key else { return }
        altsDebounce?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.fetchAlternatives(word: word, key: key) }
        altsDebounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func fetchAlternatives(word: String, key: String) {
        guard case .alternatives(let w) = AIText.mode(selected: proxy.selected), w == word,
              altsKey(word) == key else { return }
        altsKeyInFlight = key
        let prompt = AIText.alternativesPrompt(word: word, before: proxy.contextBeforeInput,
                                               after: proxy.contextAfterInput)
        let before = AIMemory.footprintMB()
        let t0 = CACurrentMediaTime()
        host.redraw()
        Task { @MainActor [weak self] in
            let r = await AIAssistLoader.run(kind: 1, instructions: AIText.alternativesInstructions, prompt: prompt)
            guard let self, self.altsKeyInFlight == key else { return }
            self.altsKeyInFlight = nil
            TouchLog.write(String(format: "ai: alternatives %.0fms mem %@ → %@", (CACurrentMediaTime() - t0) * 1000,
                                  AIMemory.describe(before), AIMemory.describe(AIMemory.footprintMB())))
            let items: [String]
            switch r {
            case .success(let s): items = AIText.validateAlternatives(word: word, outputs: AIText.splitList(s))
            case .failure(let f):
                items = []; TouchLog.write("ai: alternatives failed \(f)")
                if f == .unavailable { self.status = .notReady }
            }
            self.alts = (key, word, items)   // rỗng cũng nhớ ⇒ không hỏi lại cùng từ
            self.host.redraw()
        }
    }

    private var clipAddr: (change: Int, value: String?)?
    private var clipAddrInFlight: Int?

    func clipAddress(text: String, change: Int) -> String? {
        if let c = clipAddr, c.change == change { return c.value }
        guard clipAddrInFlight != change, ensureStatus() == .available else { return nil }
        clipAddrInFlight = change
        let t0 = CACurrentMediaTime()
        Task { @MainActor [weak self] in
            let r = await AIAssistLoader.run(kind: 2, instructions: AIAddress.instructions,
                                             prompt: AIAddress.prompt(text))
            guard let self, self.clipAddrInFlight == change else { return }
            self.clipAddrInFlight = nil
            var value: String?
            switch r {
            case .success(let s): value = AIAddress.validate(s, source: text)
            case .failure(let f):
                TouchLog.write("ai: address failed \(f)")
                if f == .unavailable { self.status = .notReady }
            }
            TouchLog.write(String(format: "ai: address %.0fms found=%d", (CACurrentMediaTime() - t0) * 1000, value == nil ? 0 : 1))
            self.clipAddr = (change, value)
            if value != nil { self.host.redraw() }
        }
        return nil
    }

    private func replaceWord(_ word: String, with alt: String) {
        guard let sel = proxy.selected, let result = AIText.replaceWord(in: sel, word: word, with: alt) else { return }
        alts = nil
        replaceSelection(original: sel, with: result)
    }
}
