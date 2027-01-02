import CoreGraphics
import Foundation

enum SuggestionCount {
    static let key = "suggestionCount"
    static let auto = 0
    static let max = 5
    static let range = 0...max
    static let autoSlots = 3
    static let minSlotWidth: CGFloat = 44

    static func parse(_ raw: Any?) -> Int {
        guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else {
            if let s = raw as? String, let i = Int(s) { return Swift.min(Swift.max(i, 0), max) }
            return auto
        }
        return Swift.min(Swift.max(n.intValue, 0), max)
    }

    static func load(_ d: UserDefaults?) -> Int { parse(d?.object(forKey: key)) }

    static func resolved(_ setting: Int) -> Int {
        setting <= 0 ? autoSlots : Swift.min(setting, max)
    }

    static func fit(_ setting: Int, barWidth: CGFloat, minWidth: CGFloat = minSlotWidth) -> Int {
        let want = resolved(setting)
        guard barWidth > 0, minWidth > 0 else { return want }
        let room = Int((barWidth / minWidth).rounded(.down))
        return Swift.max(1, Swift.min(want, room))
    }

    static func step(_ v: Int, by d: Int) -> Int { Swift.min(Swift.max(v + d, 0), max) }
}
