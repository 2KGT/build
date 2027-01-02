import CoreGraphics
import Foundation

enum SuggestionBarHeight: String, CaseIterable {
    case low, medium, high

    static let key = "suggestionBarHeight"
    static let defaultValue: SuggestionBarHeight = .medium

    var nominal: CGFloat {
        switch self { case .low: return 30; case .medium: return 36; case .high: return 44 }
    }
    var delta: CGFloat { nominal - SuggestionBarHeight.low.nominal }
    static let landscapeMaxDelta: CGFloat = 6
    func delta(landscape: Bool) -> CGFloat {
        landscape ? min(delta, Self.landscapeMaxDelta) : delta
    }

    static let baseRow: CGFloat = 20
    func rowHeight(landscape: Bool) -> CGFloat { Self.baseRow + delta(landscape: landscape) }

    static func rowTop(strip: CGFloat, capGap: CGFloat, row: CGFloat, topPad: CGFloat) -> CGFloat {
        let centered = ((strip + max(capGap, 0) - row) / 2).rounded()
        return max(topPad, min(centered, strip - row))
    }

    func slotFontSize(landscape: Bool) -> CGFloat {
        switch delta(landscape: landscape) { case ..<1: return 17; case ..<10: return 18; default: return 19 }
    }
    func chipFontSize(landscape: Bool) -> CGFloat { delta(landscape: landscape) < 1 ? 14 : 15 }

    static func parse(_ raw: Any?) -> SuggestionBarHeight {
        (raw as? String).flatMap(SuggestionBarHeight.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SuggestionBarHeight { parse(d?.object(forKey: key)) }
}
