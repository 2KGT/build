import CoreGraphics

enum TouchGeometry {
    static let yOffset: CGFloat = 4
    static func keySelectionPoint(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x, y: p.y - yOffset)
    }
    static func keySelectionPoint(_ p: CGPoint, top: CGFloat) -> CGPoint {
        CGPoint(x: p.x, y: max(p.y - yOffset, min(p.y, top)))
    }
}

enum KeyHitBias {
    static let spaceBand: CGFloat = 0.30
    static let spaceBandRolling: CGFloat = 0.40
    static let spaceRollWindow: TimeInterval = 0.15
    static let maxGap: CGFloat = 16

    static func spaceBand(sinceLetter: TimeInterval?) -> CGFloat {
        if let t = sinceLetter, t >= 0, t < spaceRollWindow { return spaceBandRolling }
        return spaceBand
    }

    static func intrudes(_ p: CGPoint, loser l: CGRect, winner w: CGRect, band: CGFloat,
                         maxGap: CGFloat = maxGap) -> Bool {
        let vOverlap = min(l.maxY, w.maxY) - max(l.minY, w.minY)
        guard vOverlap > 0.5 * min(l.height, w.height) else { return false }
        if w.maxX <= l.minX + 0.5 {                            // winner bên trái
            guard l.minX - w.maxX <= maxGap else { return false }
            return p.x >= w.maxX && p.x < l.minX + band * l.width
        }
        if w.minX >= l.maxX - 0.5 {                            // winner bên phải
            guard w.minX - l.maxX <= maxGap else { return false }
            return p.x <= w.minX && p.x > l.maxX - band * l.width
        }
        return false
    }

    static func spaceClaims(_ p: CGPoint, punct: CGRect, space: CGRect, band: CGFloat) -> Bool {
        !insidePunct(p, punct: punct) && intrudes(p, loser: punct, winner: space, band: band)
    }

    static func insidePunct(_ p: CGPoint, punct r: CGRect) -> Bool {
        p.x >= r.minX && p.x <= r.maxX && p.y >= r.minY && p.y <= r.maxY
    }
}

enum SpecialKeyGutter {
    static let letterReach: CGFloat = 3
    static let maxGap: CGFloat = 16
    static let rowReach: CGFloat = 5.5

    static func owner(_ p: CGPoint, specials: [CGRect], letters: [CGRect]) -> Int? {
        if letters.contains(where: { $0.contains(p) }) { return nil }      // lõi phím chữ
        var best: (Int, CGFloat)?
        for (i, s) in specials.enumerated() {
            let d: CGFloat
            if s.contains(p) {
                d = 0
            } else if p.x >= s.minX, p.x <= s.maxX {                       // khe trên / dưới
                d = max(s.minY - p.y, p.y - s.maxY)
                guard d <= rowReach else { continue }
            } else {
                guard p.y >= s.minY, p.y <= s.maxY else { continue }      // khe cùng hàng
                d = max(s.minX - p.x, p.x - s.maxX)
                guard d > 0, d <= maxGap else { continue }
                if letters.contains(where: {
                    p.y >= $0.minY && p.y <= $0.maxY && $0.insetBy(dx: -letterReach, dy: 0).contains(p)
                }) { return nil }
            }
            if best == nil || d < best!.1 { best = (i, d) }
        }
        return best?.0
    }

    static let letterReachAbove: CGFloat = 21

    static func letterAboveOwns(_ p: CGPoint, shift s: CGRect, letters: [CGRect]) -> Bool {
        guard p.y < s.minY else { return false }
        let lim = letterReachAbove * letterReachAbove
        for l in letters where l.maxY <= s.minY + 0.5 {
            let dx = max(l.minX - p.x, 0, p.x - l.maxX), dy = max(l.minY - p.y, 0, p.y - l.maxY)
            if dx * dx + dy * dy <= lim { return true }
        }
        return false
    }
}

enum PressGuard {
    static let typingWindow: TimeInterval = 0.5
    static let maxSlide: CGFloat = 10
    static let keySideMargin: CGFloat = 2
    static let grazeDuration: TimeInterval = 0.04
    static let lightRatio = 0.7
    static let baselineMinSamples = 8
    private static let baselineWindow = 16

    enum Source { case finger, assistive }

    enum Verdict: String {
        case accepted = "accepted"
        case outside = "ignored:outside"
        case keyDown = "ignored:key-down"
        case typing = "ignored:typing"
        case slid = "ignored:slid"
        case graze = "ignored:graze"
        var log: String { rawValue }
        var accepted: Bool { self == .accepted }
    }

    struct Contact {
        private(set) var count = 0
        private(set) var mean = 0.0
        private var lo = 0.0
        private var hi = 0.0

        mutating func add(_ size: Double) {
            guard size > 0 else { return }
            if count == 0 { mean = size; lo = size; hi = size }
            else {
                if size < lo { lo = size }
                if size > hi { hi = size }
                mean += (size - mean) / Double(min(count + 1, PressGuard.baselineWindow))
            }
            if count < Int.max { count += 1 }
        }

        var usable: Bool { count >= PressGuard.baselineMinSamples && hi > lo }

        func isLight(_ size: Double) -> Bool? {
            guard usable, size > 0 else { return nil }
            return size < PressGuard.lightRatio * mean
        }
    }

    static func isGraze(duration: TimeInterval, size: Double, baseline: Contact) -> Bool {
        guard duration > 0, duration < grazeDuration else { return false }
        return baseline.isLight(size) ?? true
    }

    static func shift(duration: TimeInterval, size: Double, baseline: Contact, source: Source = .finger) -> Verdict {
        source == .finger && isGraze(duration: duration, size: size, baseline: baseline) ? .graze : .accepted
    }

    static func clipboardBottom(zoneBottom: CGFloat, iconCenterY: CGFloat, iconHalfHeight: CGFloat) -> CGFloat {
        min(zoneBottom, iconCenterY + iconHalfHeight + keySideMargin)
    }

    static func clipboardContains(_ p: CGPoint, zone: CGRect, bottom: CGFloat, panelOpen: Bool) -> Bool {
        p.x >= zone.minX && p.x < zone.maxX && p.y >= zone.minY && p.y < (panelOpen ? zone.maxY : bottom)
    }

    static func stripDown(inside: Bool, now: TimeInterval, exit: Bool, lastKey: TimeInterval?, keyDown: Bool,
                          source: Source = .finger) -> Verdict {
        guard inside else { return .outside }
        if exit || source == .assistive { return .accepted }
        if keyDown { return .keyDown }
        if let k = lastKey, now - k < typingWindow { return .typing }
        return .accepted
    }

    static func stripUp(downAt: TimeInterval, inside: Bool, now: TimeInterval, travel: CGFloat, size: Double,
                        exit: Bool, lastKey: TimeInterval?, baseline: Contact, source: Source = .finger) -> Verdict {
        guard inside else { return .outside }
        if exit || source == .assistive { return .accepted }
        if travel > maxSlide { return .slid }
        if let k = lastKey, k >= downAt { return .typing }
        if isGraze(duration: now - downAt, size: size, baseline: baseline) { return .graze }
        return .accepted
    }

    static func stripHold(downAt: TimeInterval, exit: Bool, lastKey: TimeInterval?, source: Source = .finger) -> Verdict {
        if exit || source == .assistive { return .accepted }
        if let k = lastKey, k >= downAt { return .typing }
        return .accepted
    }

    static func clipboardDown(at p: CGPoint, now: TimeInterval, zone: CGRect, bottom: CGFloat, panelOpen: Bool,
                              lastKey: TimeInterval?, keyDown: Bool, source: Source = .finger) -> Verdict {
        let open = panelOpen || source == .assistive
        return stripDown(inside: clipboardContains(p, zone: zone, bottom: bottom, panelOpen: open), now: now,
                         exit: panelOpen, lastKey: lastKey, keyDown: keyDown, source: source)
    }

    static func clipboardUp(downAt: TimeInterval, at p: CGPoint, now: TimeInterval, travel: CGFloat, size: Double,
                            zone: CGRect, bottom: CGFloat, panelOpen: Bool, lastKey: TimeInterval?,
                            baseline: Contact, source: Source = .finger) -> Verdict {
        let open = panelOpen || source == .assistive
        return stripUp(downAt: downAt, inside: clipboardContains(p, zone: zone, bottom: bottom, panelOpen: open),
                       now: now, travel: travel, size: size, exit: panelOpen, lastKey: lastKey, baseline: baseline,
                       source: source)
    }

    static func logLine(target: String, duration: TimeInterval?, size: Double, baseline: Contact,
                        sinceKey: TimeInterval?, verdict: Verdict) -> String {
        func num(_ v: Double) -> String { v > 0 ? String((v * 100).rounded() / 100) : "-" }
        func ms(_ t: TimeInterval) -> String { String(Int((max(t, 0) * 1000).rounded())) + "ms" }
        return "press \(target) dur=\(duration.map(ms) ?? "-") size=\(num(size))"
            + " base=\(baseline.usable ? num(baseline.mean) : "-")"
            + " since=\(sinceKey.map(ms) ?? "-") \(verdict.log)"
    }

    struct Gate {
        private(set) var pending = false
        private(set) var downAt: TimeInterval = 0
        private(set) var size = 0.0

        mutating func begin(at now: TimeInterval, size: Double) { pending = true; downAt = now; self.size = size }
        mutating func grow(_ size: Double) { if size > self.size { self.size = size } }
        mutating func activate() -> Bool {
            guard pending else { return false }
            pending = false
            return true
        }
        mutating func release(at now: TimeInterval, baseline: Contact, source: Source = .finger) -> Verdict {
            pending = false
            return PressGuard.shift(duration: now - downAt, size: size, baseline: baseline, source: source)
        }
        mutating func cancel() { pending = false }
    }
}

import UIKit

extension UIScrollView {
    func disableKeyboardEdgeEffects() {
        if #available(iOS 26.0, *) {
            topEdgeEffect.isHidden = true
            bottomEdgeEffect.isHidden = true
            leftEdgeEffect.isHidden = true
            rightEdgeEffect.isHidden = true
        }
    }
}
