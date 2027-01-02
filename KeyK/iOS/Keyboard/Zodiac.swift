import Foundation

enum ZodiacElement: String, CaseIterable {
    case fire, earth, air, water

    var title: String {
        switch self {
        case .fire: return L("Hệ Lửa")
        case .earth: return L("Hệ Đất")
        case .air: return L("Hệ Khí")
        case .water: return L("Hệ Nước")
        }
    }

    var slots: ThemeSlots {
        var s = ThemeSlots()
        switch self {
        case .fire:   // đỏ cam — vàng kim
            s.bg = 0xFF12_0A1F; s.key = 0xFF2A_1530; s.special = 0xFF3D_1C38; s.ink = 0xFFFF_F4E6
            s.accent = 0xFFFF_7A2F; s.accentInk = 0xFF1A_0A00; s.fn = 0xFF1E_1028; s.fnInk = 0xFFFF_C857
            s.deco = ThemeDeco(motif: .starfield, color: 0x66FF_D9A0)
        case .earth:  // xanh lá — nâu
            s.bg = 0xFF0C_1A12; s.key = 0xFF1C_2E22; s.special = 0xFF2A_3F2E; s.ink = 0xFFF1_EBDD
            s.accent = 0xFF8D_BF5A; s.accentInk = 0xFF0C_1A12; s.fn = 0xFF14_241A; s.fnInk = 0xFFD9_B88C
            s.deco = ThemeDeco(motif: .starfield, color: 0x59E8_E0C8)
        case .air:    // xanh trời — tím
            s.bg = 0xFF0D_1030; s.key = 0xFF1F_2350; s.special = 0xFF2E_3370; s.ink = 0xFFF2_F0FF
            s.accent = 0xFF8E_C5FF; s.accentInk = 0xFF0D_1030; s.fn = 0xFF16_1A40; s.fnInk = 0xFFC9_B5FF
            s.deco = ThemeDeco(motif: .starfield, color: 0x66C9_D6FF)
        case .water:  // xanh biển sâu — lam ngọc
            s.bg = 0xFF05_1A2A; s.key = 0xFF0E_2E44; s.special = 0xFF16_4260; s.ink = 0xFFE6_FAFF
            s.accent = 0xFF2B_C4C4; s.accentInk = 0xFF04_202A; s.fn = 0xFF0A_2438; s.fnInk = 0xFF7F_E3E0
            s.deco = ThemeDeco(motif: .starfield, color: 0x5999_E6FF)
        }
        return s
    }
}

enum ZodiacSign: String, CaseIterable {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces

    static let key = "zodiacSign"
    static let defaultValue: ZodiacSign = .aries

    static func parse(_ raw: Any?) -> ZodiacSign { (raw as? String).flatMap(ZodiacSign.init(rawValue:)) ?? defaultValue }
    static func load(_ d: UserDefaults?) -> ZodiacSign { parse(d?.object(forKey: key)) }

    var title: String {
        switch self {
        case .aries: return L("Bạch Dương")
        case .taurus: return L("Kim Ngưu")
        case .gemini: return L("Song Tử")
        case .cancer: return L("Cự Giải")
        case .leo: return L("Sư Tử")
        case .virgo: return L("Xử Nữ")
        case .libra: return L("Thiên Bình")
        case .scorpio: return L("Bọ Cạp")
        case .sagittarius: return L("Nhân Mã")
        case .capricorn: return L("Ma Kết")
        case .aquarius: return L("Bảo Bình")
        case .pisces: return L("Song Ngư")
        }
    }

    var glyph: String {
        let base = 0x2648 + (Self.allCases.firstIndex(of: self) ?? 0)
        return String(UnicodeScalar(UInt32(base))!) + "\u{FE0E}"
    }

    var element: ZodiacElement {
        switch self {
        case .aries, .leo, .sagittarius: return .fire
        case .taurus, .virgo, .capricorn: return .earth
        case .gemini, .libra, .aquarius: return .air
        case .cancer, .scorpio, .pisces: return .water
        }
    }

    static let starts: [(sign: ZodiacSign, month: Int, day: Int)] = [
        (.aquarius, 1, 20), (.pisces, 2, 19), (.aries, 3, 21), (.taurus, 4, 20), (.gemini, 5, 21), (.cancer, 6, 21),
        (.leo, 7, 23), (.virgo, 8, 23), (.libra, 9, 23), (.scorpio, 10, 23), (.sagittarius, 11, 22), (.capricorn, 12, 22),
    ]
    private static let monthDays = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    static func from(day: Int, month: Int) -> ZodiacSign? {
        guard (1...12).contains(month), (1...monthDays[month - 1]).contains(day) else { return nil }
        var out: ZodiacSign = .capricorn   // 1/1 … 19/1
        for s in starts where (month, day) >= (s.month, s.day) { out = s.sign }
        return out
    }

    struct Constellation: Equatable {
        var stars: [ZodiacStar]
        var edges: [ZodiacEdge]
        func edges(ownedBy k: Int) -> [ZodiacEdge] { edges.filter { max($0.a, $0.b) == k } }
    }

    var constellation: Constellation {
        func c(_ s: [(Double, Double)], _ e: [(Int, Int)]) -> Constellation {
            Constellation(stars: s.map { ZodiacStar(x: $0.0, y: $0.1) }, edges: e.map { ZodiacEdge(a: $0.0, b: $0.1) })
        }
        switch self {
        case .aries:
            return c([(0.08, 0.62), (0.42, 0.38), (0.70, 0.42), (0.90, 0.58)], [(0, 1), (1, 2), (2, 3)])
        case .taurus:
            return c([(0.08, 0.12), (0.38, 0.45), (0.52, 0.60), (0.62, 0.44), (0.92, 0.20), (0.30, 0.85)],
                     [(0, 1), (1, 2), (2, 3), (3, 4), (2, 5)])
        case .gemini:
            return c([(0.20, 0.08), (0.22, 0.48), (0.16, 0.92), (0.52, 0.12), (0.56, 0.50), (0.64, 0.92)],
                     [(0, 1), (1, 2), (0, 3), (3, 4), (4, 5), (1, 4)])
        case .cancer:
            return c([(0.52, 0.08), (0.50, 0.45), (0.62, 0.55), (0.18, 0.90), (0.86, 0.88)],
                     [(0, 1), (1, 2), (1, 3), (2, 4)])
        case .leo:
            return c([(0.36, 0.08), (0.20, 0.16), (0.14, 0.34), (0.26, 0.46), (0.30, 0.70), (0.60, 0.50), (0.92, 0.62),
                      (0.66, 0.78)],
                     [(0, 1), (1, 2), (2, 3), (3, 4), (3, 5), (5, 6), (6, 7), (4, 7)])
        case .virgo:
            return c([(0.10, 0.30), (0.32, 0.38), (0.50, 0.30), (0.70, 0.40), (0.55, 0.62), (0.80, 0.90), (0.30, 0.70)],
                     [(0, 1), (1, 2), (2, 3), (2, 4), (4, 5), (1, 6), (4, 6)])
        case .libra:
            return c([(0.50, 0.10), (0.15, 0.45), (0.85, 0.45), (0.30, 0.90)], [(0, 1), (0, 2), (1, 2), (1, 3)])
        case .scorpio:
            return c([(0.10, 0.15), (0.16, 0.30), (0.10, 0.45), (0.30, 0.40), (0.45, 0.55), (0.55, 0.72), (0.70, 0.85),
                      (0.88, 0.78), (0.92, 0.60)],
                     [(0, 1), (1, 2), (1, 3), (3, 4), (4, 5), (5, 6), (6, 7), (7, 8)])
        case .sagittarius:
            return c([(0.20, 0.35), (0.40, 0.30), (0.55, 0.15), (0.70, 0.30), (0.88, 0.40), (0.70, 0.62), (0.40, 0.68),
                      (0.15, 0.75)],
                     [(0, 1), (1, 2), (2, 3), (1, 3), (3, 4), (4, 5), (5, 6), (1, 6), (6, 7), (0, 7)])
        case .capricorn:
            return c([(0.10, 0.20), (0.30, 0.55), (0.55, 0.85), (0.80, 0.60), (0.92, 0.25), (0.50, 0.30)],
                     [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (0, 5)])
        case .aquarius:
            return c([(0.08, 0.30), (0.25, 0.20), (0.40, 0.35), (0.55, 0.25), (0.70, 0.45), (0.60, 0.70), (0.85, 0.85)],
                     [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6)])
        case .pisces:
            return c([(0.10, 0.15), (0.22, 0.35), (0.35, 0.58), (0.50, 0.88), (0.65, 0.62), (0.80, 0.45), (0.90, 0.30),
                      (0.78, 0.22)],
                     [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (5, 7)])
        }
    }
}

struct ZodiacStar: Equatable { var x: Double; var y: Double }
struct ZodiacEdge: Equatable { var a: Int; var b: Int }

enum ConstellationFx {
    static let starFadeIn = 0.18
    static let resetGap = 2.4
    static let fadeOut = 0.5
    static let glowTime = 0.4
    static let glowFade = 0.6
    static let pool = 2
    static let widthFactor = 0.6, maxWidth = 240.0, aspect = 0.6, maxHeightFactor = 0.7, margin = 6.0
    static let starRadius = 3.2, starInner = 1.1, haloRadius = 7.0, lineWidth = 1.0, lineAlpha = 0.65
    static let starColor: UInt32 = 0xFFF6D8

    static func box(cx: Double, cy: Double, bounds b: (x: Double, y: Double, w: Double, h: Double))
        -> (x: Double, y: Double, w: Double, h: Double) {
        let availW = max(b.w - 2 * margin, 1), availH = max(b.h - 2 * margin, 1)
        var w = min(b.w * widthFactor, maxWidth, availW)
        var h = w * aspect
        let maxH = min(b.h * maxHeightFactor, availH)
        if h > maxH { h = maxH; w = min(h / aspect, availW) }
        let x = min(max(cx - w / 2, b.x + margin), b.x + b.w - margin - w)
        let y = min(max(cy - h * 0.75, b.y + margin), b.y + b.h - margin - h)
        return (x, y, w, h)
    }

    static func point(_ s: ZodiacStar, box: (x: Double, y: Double, w: Double, h: Double)) -> (x: Double, y: Double) {
        (box.x + s.x * box.w, box.y + s.y * box.h)
    }

    static func starAlpha(_ dt: Double) -> Double { dt < 0 ? 0 : min(1, dt / starFadeIn) }
    static func cycleAlpha(_ dt: Double, completed: Bool) -> Double {
        let hold = completed ? glowTime : resetGap, fade = completed ? glowFade : fadeOut
        if dt < 0 { return 1 }
        if dt < hold { return 1 }
        return max(0, 1 - (dt - hold) / fade)
    }
    static func glowAlpha(_ dt: Double) -> Double {
        let up = 0.15, peak = 0.85, end = glowTime + glowFade
        if dt < 0 || dt >= end { return 0 }
        if dt < up { return peak * dt / up }
        return peak * (1 - (dt - up) / (end - up))
    }
    static func lifetime(completed: Bool) -> Double { completed ? glowTime + glowFade : resetGap + fadeOut }
}

struct ConstellationTrace {
    struct Step: Equatable {
        var star: Int
        var newCycle: Bool
        var completes: Bool
    }
    let count: Int
    private(set) var lit = 0
    private(set) var cycle = 0
    private(set) var last = -Double.greatestFiniteMagnitude
    init(count: Int) { self.count = max(1, count) }

    mutating func press(at t: Double) -> Step {
        let fresh = lit == 0 || lit >= count || t - last > ConstellationFx.resetGap
        if fresh { lit = 0; cycle += 1 }
        let star = lit
        lit += 1
        last = t
        return Step(star: star, newCycle: fresh, completes: lit >= count)
    }
}
