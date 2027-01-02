import Foundation

enum TextToolRunner {
    enum Outcome: Equatable {
        case applied(TextTools.Undo)
        case unchanged
        case noSource
        case failsafe
    }

    static func apply(_ tool: TextTool, proxy: TextProxyLike, selectedText: String?) -> Outcome {
        guard let src = TextTools.source(selected: selectedText, before: proxy.contextBeforeInput) else {
            return .noSource
        }
        return replace(src, with: TextTools.apply(tool, src.text), proxy: proxy)
    }

    static func addTones(proxy: TextProxyLike, selectedText: String?, personal: AddTones.Personal?) -> Outcome {
        guard let src = addTonesSource(selected: selectedText, before: proxy.contextBeforeInput) else { return .noSource }
        return replace(src, with: AddTones.restore(src.text, personal: personal).text, proxy: proxy)
    }

    static func addTonesSource(selected: String?, before: String?) -> TextTools.Source? {
        if let sel = selected, sel.contains(where: \.isLetter) { return TextTools.Source(text: sel, isSelection: true) }
        guard let b = before, !b.isEmpty else { return nil }
        let seg = AddTones.segment(b)
        return seg.contains(where: \.isLetter) ? TextTools.Source(text: seg, isSelection: false) : nil
    }

    static func replace(_ src: TextTools.Source, with result: String, proxy: TextProxyLike,
                        strict: Bool = false, currentSelection: String? = nil) -> Outcome {
        guard result != src.text else { return .unchanged }
        if src.isSelection {
            if strict, currentSelection.map({ $0.unicodeScalars.elementsEqual(src.text.unicodeScalars) }) != true {
                return .failsafe
            }
            proxy.insertText(result)               // insertText thay vùng chọn
        } else {
            guard TextTools.isNFC(src.text) else { return .failsafe }
            if strict {
                guard currentSelection?.isEmpty ?? true,
                      let ctx = proxy.contextBeforeInput,
                      ctx.unicodeScalars.reversed().starts(with: src.text.unicodeScalars.reversed()) else {
                    return .failsafe
                }
            } else {
                guard CompositionSync.canDelete(src.text.count, expected: src.text,
                                                context: { proxy.contextBeforeInput }) else {
                    return .failsafe
                }
            }
            for _ in 0..<src.text.count { proxy.deleteBackward() }
            proxy.insertText(result)
        }
        return .applied(TextTools.Undo(original: src.text, result: result))
    }

    static func undo(_ u: TextTools.Undo, proxy: TextProxyLike) -> Bool {
        guard let ctx = proxy.contextBeforeInput,
              ctx.unicodeScalars.reversed().starts(with: u.result.unicodeScalars.reversed()) else {
            return false
        }
        for _ in 0..<u.result.count { proxy.deleteBackward() }
        proxy.insertText(u.original)
        return true
    }
}
