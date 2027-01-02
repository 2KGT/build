import Foundation

enum TrackpadSpeed: String, CaseIterable {
    case slow, medium, fast

    static let key = "trackpadSpeed"
    static let defaultValue: TrackpadSpeed = .medium

    struct Curve: Equatable {
        let hSlow: Double, hFast: Double, hMax: Double
        let vSlow: Double, vFast: Double, vMax: Double
    }

    var curve: Curve {
        switch self {
        case .slow: return Curve(hSlow: 300, hFast: 1500, hMax: 3, vSlow: 250, vFast: 1000, vMax: 2)
        case .medium: return Curve(hSlow: 210, hFast: 1200, hMax: 4, vSlow: 180, vFast: 850, vMax: 2.5)
        case .fast: return Curve(hSlow: 120, hFast: 900, hMax: 5, vSlow: 120, vFast: 700, vMax: 3)
        }
    }

    static func parse(_ raw: Any?) -> TrackpadSpeed {
        (raw as? String).flatMap(TrackpadSpeed.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> TrackpadSpeed { parse(d?.object(forKey: key)) }
}
