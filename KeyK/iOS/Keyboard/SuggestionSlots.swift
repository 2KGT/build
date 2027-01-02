import Foundation

struct BarChip: Equatable {
    let label: String
    let payload: String
    var highlight = false
}

enum BarLayout: Equatable {
    case pill(BarChip)
    case chips([BarChip])
    case pasteCard
    case slots([BarChip?], emojis: [String])
}

enum SuggestionSlots {
    static func maxEmojis(count: Int) -> Int { count <= 3 ? 3 : 2 }

    static func nextOrder(count: Int, bestInMiddle: Bool) -> [Int] {
        guard bestInMiddle, count > 1 else { return Array(0..<max(count, 0)) }
        let c = (count - 1) / 2
        var order = [c]
        var d = 1
        while order.count < count {
            if c - d >= 0 { order.append(c - d) }
            if c + d < count { order.append(c + d) }
            d += 1
        }
        return order
    }

    static func phraseHead(_ text: String, fits: Bool) -> String {
        guard !fits, let sp = text.firstIndex(of: " "), sp > text.startIndex else { return text }
        return String(text[..<sp])
    }

    static func fitsShrunk(natural: CGFloat, width: CGFloat, minScale: CGFloat = 0.7) -> Bool {
        natural * minScale <= width
    }

    static func primaryIndex(count: Int, nextWords: Bool, bestInMiddle: Bool, firstSlotTaken: Bool = true) -> Int {
        guard count > 1 else { return 0 }
        if nextWords && bestInMiddle { return (count - 1) / 2 }
        return !nextWords && !firstSlotTaken ? 0 : 1
    }

    static func literalSlot(composed: String, raw: String, predicted: String, rawKeys: Bool) -> String? {
        if predicted != composed { return composed }
        return rawKeys ? raw : nil
    }

    static func arrange(_ set: KeyboardView.SuggestionSet, undoAsPill: Bool = false,
                        bestInMiddle: Bool = false, pasteLabel: String = "Dán",
                        count: Int = SuggestionCount.autoSlots) -> BarLayout {
        let n = min(max(count, 1), SuggestionCount.max)
        var action: BarChip?
        if let l = set.actionLabel, let p = set.actionPayload { action = BarChip(label: l, payload: p) }
        var undo: BarChip?
        if let r = set.restoreLabel {
            undo = BarChip(label: r, payload: set.restorePayload ?? KeyboardView.restoreToken)
        } else if let a = action, a.payload == KeyboardView.undoTonesToken {
            undo = a
        }
        if let u = undo, undoAsPill { return .pill(u) }
        if undo == nil, !set.clipChips.isEmpty {
            var chips = set.clipChips.prefix(2).map { BarChip(label: $0.display, payload: $0.insert) }
            if set.paste, chips.count < 3 { chips.append(BarChip(label: pasteLabel, payload: KeyboardView.pasteToken)) }
            return .chips(chips)
        }
        if undo == nil, set.paste { return .pasteCard }
        var slots = [BarChip?](repeating: nil, count: n)
        let emojis = set.nextWords.isEmpty && n >= 3 ? Array(set.emojis.prefix(maxEmojis(count: n))) : []
        if !set.nextWords.isEmpty {
            for (i, w) in zip(nextOrder(count: n, bestInMiddle: bestInMiddle), set.nextWords) {
                slots[i] = BarChip(label: w, payload: w)
            }
        } else if n == 1 {
            if let w = set.word { slots[0] = BarChip(label: w, payload: w, highlight: set.correction) }
            else if let l = set.literal { slots[0] = BarChip(label: l, payload: l) }
        } else {
            if let l = set.literal {
                slots[0] = BarChip(label: "\u{201C}\(l)\u{201D}",
                                   payload: set.correction ? KeyboardView.keepTypedPrefix + l : l)
            }
            let first = set.literal == nil ? 0 : 1
            let words: [String?] = [set.word, set.word2] + set.moreWords.map { $0 }
            let room = n - first - (emojis.isEmpty ? 0 : 1)
            for (i, w) in words.prefix(room).enumerated() {
                slots[first + i] = w.map { BarChip(label: $0, payload: $0, highlight: i == 0 && set.correction) }
            }
        }
        let lead = undo ?? action.flatMap {
            [KeyboardView.addTonesToken, KeyboardView.undoReviseToken,
             KeyboardView.undoAutoCorrectToken, KeyboardView.retroOfferToken,
             KeyboardView.undoRetroToken, KeyboardView.translateNoticeToken].contains($0.payload)
                || AITokens.lead.contains($0.payload) ? $0 : nil
        }
        if let lead {
            let words = set.nextWords.isEmpty ? slots.compactMap { $0 }
                : set.nextWords.prefix(n).map { BarChip(label: $0, payload: $0) }
            slots = [lead] + (0..<(n - 1)).map { $0 < words.count ? words[$0] : nil }
        }
        if let n2 = set.number {
            insert(&slots, BarChip(label: n2, payload: KeyboardView.numberToken), at: min(1, n - 1))
        }
        if let m = set.math {
            insert(&slots, BarChip(label: m, payload: KeyboardView.mathToken), at: 0)
        }
        if !emojis.isEmpty { slots[n - 1] = nil }
        return .slots(slots, emojis: emojis)
    }

    private static func insert(_ slots: inout [BarChip?], _ chip: BarChip, at i: Int) {
        slots.insert(chip, at: i)
        slots.removeLast()
    }
}
