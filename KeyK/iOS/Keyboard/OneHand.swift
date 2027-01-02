import CoreGraphics

enum OneHandSide: String, CaseIterable {
    case off, left, right

    var switched: OneHandSide {
        switch self {
        case .left: return .right
        case .right: return .left
        case .off: return .off
        }
    }
}

enum OneHand {
    static let ratio: CGFloat = 0.82

    static let key = "oneHandMode"
    static let seenGroupKey = "oneHandSeenGroup"
    static let lastSideKey = "oneHandLastSide"

    static func insets(width: CGFloat, side: OneHandSide) -> (left: CGFloat, right: CGFloat) {
        let gap = width * (1 - ratio)
        switch side {
        case .off: return (0, 0)
        case .left: return (0, gap)
        case .right: return (gap, 0)
        }
    }

    static func rail(width: CGFloat, side: OneHandSide) -> (x: CGFloat, width: CGFloat)? {
        let i = insets(width: width, side: side)
        switch side {
        case .off: return nil
        case .left: return (width - i.right, i.right)
        case .right: return (0, i.left)
        }
    }

    static func toggled(_ side: OneHandSide, preferred: OneHandSide = .right) -> OneHandSide {
        side != .off ? .off : (preferred == .off ? .right : preferred)
    }

    static func resolve(group: String?, seenGroup: String?, local: String?) -> OneHandSide {
        let g = group.flatMap(OneHandSide.init(rawValue:))
        if group != seenGroup, let g { return g }
        return local.flatMap(OneHandSide.init(rawValue:)) ?? g ?? .off
    }
}
