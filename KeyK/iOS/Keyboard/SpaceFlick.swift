import CoreGraphics
import Foundation

enum KeyboardLanguage: String, Equatable {
    case vi, en

    var toggled: KeyboardLanguage { self == .vi ? .en : .vi }
    var displayName: String { self == .vi ? "Tiếng Việt" : "English" }

    var shortCode: String { self == .vi ? "VI" : "EN" }

    static let storageKey = "keyboardLanguage"

    static func effective(stored: String?, flickEnabled: Bool) -> KeyboardLanguage {
        guard AppFlavor.vietnameseInput else { return .en }
        guard flickEnabled, let s = stored, let l = KeyboardLanguage(rawValue: s) else { return .vi }
        return l
    }
}

enum SpaceFlick {
    enum Direction: Int, Equatable { case left = -1, right = 1 }

    struct Params: Equatable {
        var minDistanceKeys: CGFloat = GestureClassifier.Params().minDistanceKeys
        var minDistance: CGFloat = 24
        var minSpeed: CGFloat = GestureClassifier.Params().minSpeed
        var maxDuration: TimeInterval = 0.3
        var maxSlope: CGFloat = 0.5
        var previewSlop: CGFloat = 8
    }

    static func classify(dx: CGFloat, dy: CGFloat, duration: TimeInterval, keyWidth: CGFloat,
                         trackpadPossible: Bool = true, _ p: Params = Params()) -> Direction? {
        let ax = abs(dx)
        guard ax >= max(p.minDistance, keyWidth * p.minDistanceKeys),
              abs(dy) <= ax * p.maxSlope else { return nil }
        if trackpadPossible {
            guard duration >= 0, duration < p.maxDuration else { return nil }
            let ms = max(duration * 1000, 1)
            guard ax / CGFloat(ms) >= p.minSpeed else { return nil }
        }
        return dx < 0 ? .left : .right
    }

    static func progress(dx: CGFloat, dy: CGFloat, elapsed: TimeInterval, span: CGFloat,
                         trackpadPossible: Bool = true, _ p: Params = Params()) -> CGFloat {
        let ax = abs(dx)
        guard span > 0, !trackpadPossible || elapsed < p.maxDuration, ax >= p.previewSlop,
              abs(dy) <= ax * p.maxSlope * 2 else { return 0 }
        return max(-1, min(1, dx / span))
    }

    static func previewSpan(keyWidth: CGFloat, _ p: Params = Params()) -> CGFloat {
        2 * max(p.minDistance, keyWidth * p.minDistanceKeys)
    }
}

enum SpaceMark: Equatable {
    case none
    case logo(KeyboardLanguage)
    case code(String)

    static func choose(flickEnabled: Bool, showLogo: Bool, language: KeyboardLanguage) -> SpaceMark {
        if flickEnabled { return .code(language.shortCode) }
        return showLogo ? .logo(language) : .none
    }
}
