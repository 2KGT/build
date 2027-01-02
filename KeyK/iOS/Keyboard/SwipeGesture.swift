import CoreGraphics
import Foundation

struct GestureClassifier {
    enum Decision: Equatable { case undecided, tap, swipe }

    struct Params: Equatable {
        var minDistanceKeys: CGFloat = 1.0
        var minSpeed: CGFloat = 0.1
        var tapLock: TimeInterval = 0.5
        var recentWindow: TimeInterval = 0.35
        var recentFactor: CGFloat = 3.0
    }

    let params: Params
    let start: CGPoint
    let startTime: TimeInterval
    let startKey: CGRect
    let distanceThreshold: CGFloat
    let speedThreshold: CGFloat
    private(set) var decision: Decision = .undecided

    init(start: CGPoint, time: TimeInterval, startKey: CGRect, keyWidth: CGFloat,
         sinceLastLetter: TimeInterval?, params: Params = Params()) {
        self.params = params
        self.start = start
        self.startTime = time
        self.startKey = startKey
        let f = Self.recentMultiplier(sinceLastLetter: sinceLastLetter, params)
        distanceThreshold = keyWidth * params.minDistanceKeys * f
        speedThreshold = params.minSpeed * f
    }

    static func recentMultiplier(sinceLastLetter: TimeInterval?, _ p: Params = Params()) -> CGFloat {
        guard let s = sinceLastLetter, s >= 0, s < p.recentWindow, p.recentWindow > 0 else {
            return 1
        }
        return p.recentFactor - (p.recentFactor - 1) * CGFloat(s / p.recentWindow)
    }

    mutating func secondTouch() {
        if decision == .undecided { decision = .tap }
    }

    @discardableResult
    mutating func move(to p: CGPoint, time: TimeInterval) -> Decision {
        guard decision == .undecided else { return decision }
        let elapsed = time - startTime
        if elapsed > params.tapLock { decision = .tap; return decision }
        guard !startKey.contains(p) else { return decision }
        let d = hypot(p.x - start.x, p.y - start.y)
        guard d >= distanceThreshold else { return decision }
        let ms = max(elapsed * 1000, 1)
        if d / CGFloat(ms) >= speedThreshold { decision = .swipe }
        return decision
    }
}

enum SwipePolicy {
    static func enabled(setting: Bool, isPad: Bool, traits: FieldTraits?, voiceOver: Bool) -> Bool {
        guard setting, !isPad, !voiceOver, let t = traits else { return false }
        return !t.passthrough && !t.secure && t.inputKind.isFreeText
    }
}

enum SwipeCase: Equatable {
    case lower, capitalized, upper

    func apply(_ w: String) -> String {
        apply(w, proper: { $0 })
    }

    func apply(_ w: String, proper: (String) -> String) -> String {
        let base = proper(w)
        switch self {
        case .lower: return base
        case .capitalized:
            if base.contains(where: { $0.isUppercase }) { return base }
            return base.prefix(1).uppercased() + base.dropFirst()
        case .upper: return base.uppercased()
        }
    }
}

enum SwipeSpacing {
    static let closers: Set<Character> = [
        ".", ",", ";", ":", "!", "?", ")", "]", "}", "\u{2026}",
        "\u{201D}", "\u{2019}", "\u{00BB}",       // nháy thẳng " ' mơ hồ đóng/mở ⇒ không
    ]

    static func needsLeadingSpace(before ctx: String?) -> Bool {
        guard let last = ctx?.last else { return false }
        return last.isLetter || last.isNumber || closers.contains(last)
    }

    static let openers: Set<Character> = ["(", "[", "{", "\u{201C}", "\u{2018}", "\u{00AB}"]

    static func spaceBefore(_ text: String, afterSwipe: Bool, before: String?) -> Bool {
        guard afterSwipe, startsWord(text) else { return false }
        guard let before else { return true }
        return needsLeadingSpace(before: before)
    }

    static func startsWord(_ text: String) -> Bool {
        guard let c = text.first, let s = c.unicodeScalars.first else { return false }
        if c.isASCII { return c.isNumber || openers.contains(c) || c == "$" }
        if openers.contains(c) || s.properties.generalCategory == .currencySymbol { return true }
        return s.properties.generalCategory == .otherSymbol
            && (s.value >= 0x10000 || c.unicodeScalars.contains("\u{FE0F}"))
    }
}
