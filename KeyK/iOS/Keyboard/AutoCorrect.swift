#if canImport(UIKit)
import UIKit
#endif
import Foundation
import TelexCore

enum AutoCorrect {
    struct Params: Equatable {
        let minLen: Int
        let minFreq: Int
        let margin: Int
        let minEv: Float
    }

    static let defaults = Params(minLen: 3, minFreq: 175, margin: 30, minEv: 0.1)

    struct Touch: Equatable {
        let dx: Float
        let dy: Float
    }

    static func evidence(_ t: Touch, from: Character, to: Character) -> Float {
        guard let a = AdjacentKeyFixer.keyPosition(from), let b = AdjacentKeyFixer.keyPosition(to) else { return 0 }
        let dc = Float(b.x - a.x), dr = Float(b.row - a.row)
        return (t.dx * dc + t.dy * dr) / (dc * dc + dr * dr)
    }

    static func triggers(_ boundary: String) -> Bool {
        guard let c = boundary.first else { return false }
        return c == " " || c == "\u{00A0}" || ",;!?)".contains(c)
    }

    static func isSentenceStart(_ before: String) -> Bool {
        var t = Substring(before)
        while let l = t.last, l == " " || l == "\u{00A0}" || l == "\t" { t = t.dropLast() }
        guard let l = t.last else { return true }
        return ".!?\n…".contains(l)
    }

    static func caseAllows(_ raw: String, sentenceStart: Bool) -> Bool {
        let upper = raw.filter(\.isUppercase).count
        if upper == 0 { return true }
        return upper == 1 && raw.first?.isUppercase == true && sentenceStart
    }

    #if canImport(UIKit)   // macOS (App target, CaretSuggestions.swift) không có FieldTraits
    static func fieldAllows(_ f: FieldTraits) -> Bool {
        guard !f.secure, !f.passthrough, f.allowsSuggestions, f.inputKind == .normal,
              f.keyboardType != .webSearch else { return false }
        if let c = f.contentType, nameTypes.contains(c) { return false }
        return true
    }
    private static let nameTypes: Set<UITextContentType> = [
        .name, .givenName, .middleName, .familyName, .namePrefix, .nameSuffix, .nickname,
        .organizationName, .username, .emailAddress, .URL, .telephoneNumber,
    ]
    #endif

    static func isEnglish(_ w: String) -> Bool {
        SwipeEnglish.contains(w) || EnglishContextLookup.opensEnglishRun(w)
    }

    final class Rejected {
        private var order: [String] = []
        private var set: Set<String> = []
        private let cap: Int
        init(cap: Int = 300) { self.cap = cap }
        func contains(_ w: String) -> Bool { set.contains(w.lowercased()) }
        @discardableResult
        func add(_ w: String) -> Bool {
            let k = w.lowercased()
            guard !k.isEmpty, set.insert(k).inserted else { return false }
            order.append(k)
            while order.count > cap { set.remove(order.removeFirst()) }
            return true
        }
        var count: Int { order.count }
        func encode() -> String { order.joined(separator: "\n") }
        static func decode(_ s: String?, cap: Int = 300) -> Rejected {
            let r = Rejected(cap: cap)
            for line in (s ?? "").split(separator: "\n") {
                let t = line.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { r.add(t) }
            }
            return r
        }
    }

    static func pick(lower: String, cands: [AdjacentKeyFixer.Candidate], touches: [Touch],
                     p: Params = defaults) -> AdjacentKeyFixer.Candidate? {
        let chars = Array(lower)
        var slips: [String: AdjacentKeyFixer.Candidate] = [:]     // theo từ (cùng từ ⇒ cùng tần suất)
        var repeats: [String: AdjacentKeyFixer.Candidate] = [:]
        for c in cands {
            guard c.pos < touches.count, c.pos < chars.count else { continue }
            if c.deletion { if repeats[c.word] == nil { repeats[c.word] = c }; continue }
            guard evidence(touches[c.pos], from: chars[c.pos], to: c.key) >= p.minEv else { continue }   // chạm không nghiêng về phím này
            if slips[c.word] == nil { slips[c.word] = c }
        }
        return confident(Array((slips.isEmpty ? repeats : slips).values), p: p)
    }

    private static func confident(_ cands: [AdjacentKeyFixer.Candidate], p: Params) -> AdjacentKeyFixer.Candidate? {
        let sorted = cands.sorted { $0.freq != $1.freq ? $0.freq > $1.freq : $0.word < $1.word }
        guard let top = sorted.first, top.freq >= p.minFreq else { return nil }
        if sorted.count > 1, top.freq - sorted[1].freq < p.margin { return nil }
        return top
    }

    static func repeatCandidates(_ lower: String, compose: (String) -> String,
                                 frequency: (String) -> Int?) -> [AdjacentKeyFixer.Candidate] {
        let c0 = Array(lower)
        let current = compose(lower)
        var out: [AdjacentKeyFixer.Candidate] = []
        for i in c0.indices.dropFirst() where c0[i] == c0[i - 1] && !telexDoubles.contains(c0[i]) {
            var c = c0; c.remove(at: i)
            let w = compose(String(c))
            guard w != current, let f = frequency(w) else { continue }
            out.append(.init(word: w, freq: f, pos: i, key: c0[i], deletion: true))
        }
        return out
    }
    private static let telexDoubles = Set("aeodwsfrxjz")

    struct Plan {
        let raw: String
        let lower: String
        let current: String
        let cands: [AdjacentKeyFixer.Candidate]
    }

    static func plan(raw: String, compose: (String) -> String, frequency: (String) -> Int?,
                     hasCompletion: (String) -> Bool, p: Params = defaults) -> Plan? {
        guard (p.minLen...10).contains(raw.count), raw.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        let lower = raw.lowercased()
        let current = compose(lower)
        if frequency(current) != nil || hasCompletion(current) { return nil }
        let cands = AdjacentKeyFixer.oneEditCandidates(lower, compose: compose, frequency: frequency,
                                                       hasCompletion: hasCompletion)
            + repeatCandidates(lower, compose: compose, frequency: frequency)
        return Plan(raw: raw, lower: lower, current: current, cands: cands)
    }

    static func decide(_ plan: Plan, touches: [Touch], isKnown: (String) -> Bool,
                       p: Params = defaults) -> String? {
        guard touches.count == plan.raw.count else { return nil }
        if isKnown(plan.lower) { return nil }
        if plan.current != plan.lower, isKnown(plan.current.lowercased()) { return nil }
        guard let best = pick(lower: plan.lower, cands: plan.cands, touches: touches, p: p) else { return nil }
        if plan.raw.first?.isUppercase == true, let f = best.word.first {
            return f.uppercased() + best.word.dropFirst()
        }
        return best.word
    }

    static func correction(raw: String, touches: [Touch],
                           compose: (String) -> String,
                           frequency: (String) -> Int?,
                           hasCompletion: (String) -> Bool,
                           isKnown: (String) -> Bool,
                           p: Params = defaults) -> String? {
        guard touches.count == raw.count,
              let plan = plan(raw: raw, compose: compose, frequency: frequency, hasCompletion: hasCompletion, p: p)
        else { return nil }
        return decide(plan, touches: touches, isKnown: isKnown, p: p)
    }
}
