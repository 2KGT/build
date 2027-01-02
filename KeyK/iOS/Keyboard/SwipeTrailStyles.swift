import UIKit
import CoreText

enum SwipeTrailStyle: String, CaseIterable {
    case none, simple, fire, electric, brush, rainbow, neon, stardust, firework, plasma, kaleidoscope, melt, chroma,
         keys, calligraphy, comet, firefly, matrix, petals, theme

    static let key = "swipeTrail"
    static let defaultValue: SwipeTrailStyle = .simple

    static func parse(_ raw: Any?) -> SwipeTrailStyle {
        (raw as? String).flatMap(SwipeTrailStyle.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SwipeTrailStyle { parse(d?.object(forKey: key)) }
    static func displayed(_ raw: Any?, plus: Bool = SwipeTrailGate.allows) -> SwipeTrailStyle {
        let s = parse(raw)
        return s.isPlus && !plus ? .simple : s
    }

    static let themeIds: [String] = allCases.filter { $0 != .theme }.map(\.rawValue)

    var title: String {
        switch self {
        case .none: return L("Tắt")
        case .simple: return L("Đơn giản")
        case .fire: return L("Lửa")
        case .electric: return L("Điện")
        case .brush: return L("Bút lông")
        case .rainbow: return L("Cầu vồng")
        case .neon: return L("Neon")
        case .stardust: return L("Bụi sao")
        case .firework: return L("Pháo hoa cuối nét")
        case .plasma: return L("Plasma")
        case .kaleidoscope: return L("Ảo ảnh")
        case .melt: return L("Tan chảy")
        case .chroma: return L("Vệt lặp")
        case .keys: return L("Phím sáng theo đường")
        case .calligraphy: return L("Thư pháp")
        case .comet: return L("Sao chổi")
        case .firefly: return L("Đom đóm")
        case .matrix: return L("Ma trận")
        case .petals: return L("Cánh hoa")
        case .theme: return L("Theo giao diện")
        }
    }

    var isPlus: Bool { self != .none && self != .simple }

    var spawnEvery: Int {
        switch self {
        case .fire: return 3
        case .stardust: return 4
        case .plasma: return 5
        case .melt: return 4
        case .firefly: return 3
        case .matrix: return 3
        case .petals: return 4
        default: return 0
        }
    }
    var usesParticles: Bool { spawnEvery > 0 || self == .firework }
    var usesKeys: Bool { self == .keys || self == .matrix }

    func strokes(base w: Double, trail: UInt32, accent: UInt32, dark: Bool) -> [SwipeTrailStroke] {
        let a = accent & 0xFFFFFF
        func alpha(_ rgb: UInt32, _ x: Double) -> UInt32 { (UInt32((x * 255).rounded()) << 24) | (rgb & 0xFFFFFF) }
        switch self {
        case .none, .theme: return []
        case .simple, .firework: return [SwipeTrailStroke(width: w, argb: trail)]
        case .fire:
            return [SwipeTrailStroke(width: w * 2.2, argb: 0x73FF_3B1F),
                    SwipeTrailStroke(width: w * 1.1, argb: 0xE6FF_8A1A),
                    SwipeTrailStroke(width: w * 0.45, argb: 0xFFFF_E08A)]
        case .electric:
            return [SwipeTrailStroke(width: w * 1.9, argb: 0x5939_D8FF),
                    SwipeTrailStroke(width: w * 0.9, argb: 0xB37F_E8FF),
                    SwipeTrailStroke(width: w * 0.35, argb: 0xFFFF_FFFF)]
        case .neon:
            return [SwipeTrailStroke(width: w * 2.8, argb: alpha(a, 0.18)),
                    SwipeTrailStroke(width: w * 1.6, argb: alpha(a, 0.40)),
                    SwipeTrailStroke(width: w * 0.6, argb: 0xFF00_0000 | SwipeTrailFx.mix(a, 0xFFFFFF, 0.65))]
        case .rainbow: return [SwipeTrailStroke(width: w, argb: 0xFFFF_FFFF, kind: .gradient)]
        case .brush: return [SwipeTrailStroke(width: 0, argb: dark ? 0xE6F2_F2F2 : 0xE61A_1A1A, kind: .fill)]
        case .stardust: return [SwipeTrailStroke(width: w * 0.45, argb: alpha(a, 0.55))]
        case .plasma:   // = hiệu ứng phím Plasma (PlasmaArc): quầng tím, thân tím nhạt, lõi gần trắng
            return [SwipeTrailStroke(width: w * 2.4, argb: 0x59B4_4CFF),
                    SwipeTrailStroke(width: w * 1.1, argb: 0xBFC7_7DFF),
                    SwipeTrailStroke(width: w * 0.4, argb: 0xFFF3_E0FF)]
        case .kaleidoscope:
            return [SwipeTrailStroke(width: w * 0.6, argb: 0x73FF_FFFF, kind: .mirror),
                    SwipeTrailStroke(width: w * 1.3, argb: 0xFFFF_FFFF, kind: .conic),
                    SwipeTrailStroke(width: w * 0.35, argb: 0xD9FF_FFFF)]
        case .melt:
            return [0.45, 0.75, 1.0].map {
                SwipeTrailStroke(width: w * 1.5, argb: alpha(SwipeTrailFx.hueWheel[0], $0), kind: .melt)
            }
        case .chroma:
            return [SwipeTrailStroke(width: w * 1.1, argb: 0x99FF_2D55, kind: .ghost),
                    SwipeTrailStroke(width: w * 1.1, argb: 0x9930_D158, kind: .ghost),
                    SwipeTrailStroke(width: w * 1.1, argb: 0x990A_84FF, kind: .ghost),
                    SwipeTrailStroke(width: w * 0.6, argb: trail)]
        case .keys:     // nét rất mờ — phím sáng (SwipeTrailFx.keyGlow*) mới là chính
            return [SwipeTrailStroke(width: w * 0.35, argb: alpha(a, 0.3))]
        case .calligraphy:  // mực đậm nền sáng / mực sáng nền tối; bề rộng theo tốc độ × ngòi xiên (calliWidth)
            return [SwipeTrailStroke(width: 0, argb: dark ? 0xF0EE_E8DC : 0xF014_1210, kind: .fill)]
        case .comet:
            let segs = (0..<4).map { i in
                SwipeTrailStroke(width: w * SwipeTrailFx.cometWidths[i],
                                 argb: alpha(SwipeTrailFx.mix(a, 0xFFFFFF, SwipeTrailFx.cometWhite[i]), SwipeTrailFx.cometAlpha[i]),
                                 kind: .segment)
            }
            return segs + [SwipeTrailStroke(width: w * 4.4, argb: alpha(a, 0.28), kind: .head),
                           SwipeTrailStroke(width: w * 1.5, argb: 0xFFFF_FFFF, kind: .head)]
        case .firefly: return [SwipeTrailStroke(width: w * 0.3, argb: 0x40D8_FF5A)]
        case .matrix:
            return [SwipeTrailStroke(width: w * 1.2, argb: 0x2600_FF66),
                    SwipeTrailStroke(width: w * 0.35, argb: 0xD900_E05A)]
        case .petals: return [SwipeTrailStroke(width: w * 0.5, argb: 0x59F5_8FB1)]
        }
    }

    func particleColors(accent: UInt32) -> [UInt32] {
        switch self {
        case .fire: return [0xFFC21A, 0xFF7A1A, 0xFF3B30]
        case .stardust: return [0xFFC93C, accent & 0xFFFFFF, 0xFFE7A0]
        case .firework: return [accent & 0xFFFFFF, 0xFFC93C, 0xFF5E7E, 0x4FC3F7]
        case .plasma: return [0xB44CFF, 0xE0B0FF, 0xF3E0FF]
        case .melt: return [SwipeTrailFx.hueWheel[0], SwipeTrailFx.hueWheel[2], SwipeTrailFx.hueWheel[4]]
        case .firefly: return [0xD8FF5A, 0xF2FF8A, 0xB6F23A]
        case .matrix: return [0x3DFF6E, 0x00E05A, 0xB6FFC8]
        case .petals: return [0xF58FB1, 0xFFC8DA, 0xF7A8C4]   // hồng sen + hồng nhạt
        default: return []
        }
    }
}

struct SwipeTrailStroke: Equatable {
    enum Kind { case stroke, fill, gradient, conic, mirror, melt, ghost, segment, head }
    var width: Double
    var argb: UInt32
    var kind: Kind = .stroke
}

enum SwipeTrailGate {
    static var allows: Bool { PlusGate.isUnlocked(.premiumThemes) }
    static func allows(_ s: SwipeTrailStyle) -> Bool { !s.isPlus || allows }
}

enum SwipeTrailPolicy {
    static func active(setting: SwipeTrailStyle, plus: Bool, themeSwipe: String?, lowPower: Bool) -> SwipeTrailStyle {
        switch setting {
        case .none, .simple: return setting
        default: break
        }
        guard plus, !lowPower else { return .simple }
        guard setting == .theme else { return setting }
        guard let t = themeSwipe.flatMap(SwipeTrailStyle.init(rawValue:)), t != .theme else { return .simple }
        return t
    }

    static func current(_ d: UserDefaults?, themeSwipe: String?) -> SwipeTrailStyle {
        let s = SwipeTrailStyle.load(d)
        guard s.isPlus else { return s }
        return active(setting: s, plus: SwipeTrailGate.allows(s), themeSwipe: themeSwipe,
                      lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}

enum SwipeTrailFx {
    static let particleCap = 24
    static let fireworkCount = 12
    static let electricAmplitude = 4.5
    static let plasmaAmplitude = 6.0
    static let brushMax = 10.0, brushMin = 2.5, brushFast = 1.6, brushSmoothing = 0.35, brushTaper = 6
    static let rainbow: [UInt32] = [0xFF3B30, 0xFF9500, 0xFFCC00, 0x34C759, 0x00C7BE, 0x007AFF, 0xAF52DE,
                                    0xFF3B30, 0xFF9500, 0xFFCC00, 0x34C759, 0x00C7BE, 0x007AFF, 0xAF52DE]
    static let maxParticleLife = 1.25
    static let fade = 0.2

    static let hueWheel: [UInt32] = [0xFF4D6D, 0xFFB84D, 0xE8FF4D, 0x4DFF88, 0x4DD8FF, 0x6B5BFF, 0xE04DFF, 0xFF4D6D]
    static let kaleidoBranches = 6
    static let kaleidoHuePeriod = 4.0
    static let meltHuePeriod = 6.0
    static let meltBreathPeriod = 1.2
    static let meltBreathAmp = 0.3
    static let meltDrip = 7.0
    static let meltSegments: [Double] = [0, 0.35, 0.7, 1]
    static let chromaOffset = 2.5
    static let chromaDrift = 8.0
    static let chromaFade = 0.45
    static let chromaAngles: [Double] = [-90, 30, 150]

    static let cometTail = 0.6
    static func tail(_ s: SwipeTrailStyle) -> Double { s == .comet ? cometTail : 0.3 }
    static let cometSegments: [Double] = [0, 0.4, 0.7, 0.88, 1]
    static let cometWidths: [Double] = [0.45, 0.8, 1.15, 1.5]
    static let cometWhite: [Double] = [0, 0.25, 0.6, 1]
    static let cometAlpha: [Double] = [0.3, 0.55, 0.8, 1]

    static let keyGlowFade = 0.35
    static let keyGlowCap = 12
    static let keyGlowSlop = 2.0
    static let keyGlowCorner = 6.0
    static func keyGlowAlpha(sinceLeave s: Double) -> Double { s <= 0 ? 1 : max(0, 1 - s / keyGlowFade) }
    static func keyHit(x: Double, y: Double, minX: [Double], minY: [Double], maxX: [Double], maxY: [Double]) -> Int {
        var best = -1, bestD = Double.infinity
        let s = keyGlowSlop
        for i in 0..<min(minX.count, minY.count, maxX.count, maxY.count) {
            guard x >= minX[i] - s, x <= maxX[i] + s, y >= minY[i] - s, y <= maxY[i] + s else { continue }
            let cx = (minX[i] + maxX[i]) / 2 - x, cy = (minY[i] + maxY[i]) / 2 - y
            let d = cx * cx + cy * cy
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    static let nibAngle = 35.0
    static let nibMin = 0.3
    static let calliScale = 1.25
    static let calliPoolMax = 4.0
    static let calliPoolSpeed = 0.25
    static func nibFactor(dx: Double, dy: Double) -> Double {
        guard dx != 0 || dy != 0 else { return 1 }
        return nibMin + (1 - nibMin) * abs(sin(atan2(dy, dx) - nibAngle * .pi / 180))
    }
    static func calliPool(speed: Double) -> Double { calliPoolMax * max(0, 1 - max(0, speed) / calliPoolSpeed) }
    static func calliWidth(speed: Double, dx: Double, dy: Double) -> Double {
        brushWidth(speed: speed) * calliScale * nibFactor(dx: dx, dy: dy) + calliPool(speed: speed)
    }
    static let sealSize = 15.0
    static let sealCorner = 3.5
    static let sealLife = 0.9
    static let sealColor: UInt32 = 0xD1352B
    static let sealTilt = -8.0
    static let sealScaleT: [Double] = [0, 0.15, 1], sealScaleV: [Double] = [1.35, 1, 1]
    static let sealAlphaT: [Double] = [0, 0.08, 0.6, 1], sealAlphaV: [Double] = [0, 1, 1, 0]
    static let sealInset = 0.36
    static let sealMarks: [(Double, Double, Double, Double)] = [
        (-0.24, -0.2, -0.02, -0.2), (-0.24, 0, -0.02, 0), (-0.24, 0.2, -0.02, 0.2),
        (0.13, -0.24, 0.13, 0.24), (0.13, -0.02, 0.26, 0.12),
    ]
    static func keyframe(_ f: Double, _ t: [Double], _ v: [Double]) -> Double {
        guard let first = v.first, let last = v.last else { return 0 }
        if f <= t[0] { return first }
        for k in 1..<t.count where f <= t[k] {
            let u = (f - t[k - 1]) / max(1e-9, t[k] - t[k - 1])
            return v[k - 1] + (v[k] - v[k - 1]) * u
        }
        return last
    }

    static let fireflyPulseT: [Double] = [0, 0.15, 0.35, 0.5, 0.7, 0.85, 1]
    static let fireflyPulseV: [Double] = [0, 1, 0.35, 0.95, 0.3, 0.7, 0]

    static let matrixGlyphs: [Character] = Array("abcdefghijklmnopqrstuvwxyz0123456789")
    static func matrixGlyph(spawn n: Int, key: Character?) -> Int {
        let digit = 26 + ((n * 7) % 10 + 10) % 10
        guard n % 3 != 2, var c = key?.asciiValue else { return digit }
        if c >= 65, c <= 90 { c += 32 }
        guard c >= 97, c <= 122 else { return digit }
        return Int(c) - 97
    }

    static func cycleColor(_ f: Double) -> UInt32 {
        let n = hueWheel.count - 1
        var u = f - f.rounded(.down)
        if u < 0 { u += 1 }
        let x = u * Double(n)
        let k = min(n - 1, Int(x))
        return mix(hueWheel[k], hueWheel[k + 1], x - Double(k))
    }
    static func meltBreath(_ phase: Double) -> Double { 1 + meltBreathAmp * sin(2 * .pi * phase) }
    static func meltSag(_ u: Double) -> Double {
        let x = min(1, max(0, u))
        return meltDrip * x * x
    }
    static func chromaShift(_ i: Int, _ e: Double) -> (dx: Double, dy: Double) {
        let d = chromaOffset + (chromaDrift - chromaOffset) * min(1, max(0, e))
        let a = chromaAngles[i % chromaAngles.count] * .pi / 180
        return (cos(a) * d, sin(a) * d)
    }

    static func jitter(seed: Int, index: Int) -> Double {
        var s = UInt32(truncatingIfNeeded: seed &* 31 &+ index) &* 2_654_435_761 &+ 1
        s = s &* 1_103_515_245 &+ 12345
        return Double((s >> 8) & 0xFFFF) / 65535 * 2 - 1
    }

    static func brushWidth(speed: Double) -> Double {
        let f = min(1, max(0, speed) / brushFast)
        return brushMax - (brushMax - brushMin) * f
    }
    static func brushSmooth(_ prev: Double, _ target: Double) -> Double { prev + (target - prev) * brushSmoothing }
    static func brushTaperFactor(_ i: Int, _ n: Int) -> Double {
        let k = Double(brushTaper)
        return max(0.12, min(1, Double(i + 1) / k, Double(n - i) / k))
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ s: UInt32) -> UInt32 {
            let x = Double((a >> s) & 0xFF), y = Double((b >> s) & 0xFF)
            return UInt32((x + (y - x) * t).rounded()) << s
        }
        return ch(16) | ch(8) | ch(0)
    }

    static func variants(_ s: SwipeTrailStyle) -> Int {
        switch s {
        case .fire: return 8
        case .stardust: return 6
        case .firework: return fireworkCount
        case .plasma: return 6
        case .melt: return 6
        case .firefly: return 6
        case .matrix: return 6
        case .petals: return 8
        default: return 0
        }
    }

    static func trajectory(_ s: SwipeTrailStyle, _ v: Int) -> KeyEffectTrajectory {
        let n = max(variants(s), 1)
        let t = n > 1 ? (Double(v) - Double(n - 1) / 2) / (Double(n - 1) / 2) : 0   // −1…1
        switch s {
        case .fire:     // tàn lửa bốc lên, lắc nhẹ
            return KeyEffectTrajectory(dx: t * 8, dy: -(22 + Double(v % 3) * 6), scaleFrom: 1, scaleTo: 0.25,
                                       rotation: 0, duration: 0.55 + Double(v % 3) * 0.06, sway: 2)
        case .stardust: // đứng gần chỗ cũ, xoay + nhấp nháy (opacity keyframes trong renderer)
            return KeyEffectTrajectory(dx: t * 3, dy: -3, scaleFrom: 0.4, scaleTo: 1.0,
                                       rotation: t * 0.8, duration: 0.9 + Double(v % 3) * 0.1)
        case .firework: // toả tròn đều
            let ang = Double(v) * 2 * .pi / Double(fireworkCount)
            let d = 30 + Double(v % 2) * 6
            return KeyEffectTrajectory(dx: cos(ang) * d, dy: sin(ang) * d, scaleFrom: 1, scaleTo: 0.35,
                                       rotation: 0, duration: 0.6)
        case .plasma:   // tia lửa tím bắn ngắn ra hai bên nét, tắt nhanh
            let up = v % 2 == 0 ? -1.0 : 1.0
            return KeyEffectTrajectory(dx: t * 10, dy: up * (6 + Double(v % 3) * 3), scaleFrom: 1, scaleTo: 0.2,
                                       rotation: 0, duration: 0.32 + Double(v % 3) * 0.05)
        case .melt:     // giọt nhỏ khỏi nét, rơi xuống rồi tan
            return KeyEffectTrajectory(dx: t * 2, dy: 10 + Double(v % 3) * 4, scaleFrom: 1, scaleTo: 0.3,
                                       rotation: 0, duration: 0.6 + Double(v % 3) * 0.08)
        case .firefly:  // trôi chậm lên, lượn nhẹ, nhịp sáng (opacity keyframes) rồi tắt
            return KeyEffectTrajectory(dx: t * 6, dy: -(4 + Double(v % 3) * 3), scaleFrom: 0.7, scaleTo: 1,
                                       rotation: 0, duration: 1.0 + Double(v % 3) * 0.1, sway: 2.5)
        case .matrix:   // chữ rơi thẳng xuống một đoạn ngắn rồi tắt
            return KeyEffectTrajectory(dx: 0, dy: 14 + Double(v % 3) * 5, scaleFrom: 1, scaleTo: 1,
                                       rotation: 0, duration: 0.7 + Double(v % 3) * 0.08)
        case .petals:   // cánh hoa rơi chậm, đung đưa, xoay
            return KeyEffectTrajectory(dx: t * 10, dy: 18 + Double(v % 3) * 6, scaleFrom: 1, scaleTo: 0.75,
                                       rotation: t * 2.4, duration: 0.95 + Double(v % 3) * 0.08, sway: 5)
        default:
            return KeyEffectTrajectory(dx: 0, dy: 0, scaleFrom: 1, scaleTo: 1, rotation: 0, duration: 0)
        }
    }

    struct Spawner {
        let every: Int
        private(set) var count = 0
        init(every: Int) { self.every = every }
        mutating func tick() -> Bool {
            guard every > 0 else { return false }
            count += 1
            if count >= every { count = 0; return true }
            return false
        }
        mutating func reset() { count = 0 }
    }
}

extension RGBA {
    var argb32: UInt32 {
        func c(_ x: Double) -> UInt32 { UInt32((min(1, max(0, x)) * 255).rounded()) }
        return c(a) << 24 | c(r) << 16 | c(g) << 8 | c(b)
    }
}

private extension UIColor {
    convenience init(argb: UInt32) {
        self.init(red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
                  blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat(argb >> 24) / 255)
    }
}

final class SwipeTrailRenderer {
    let layer = CALayer()
    private(set) var style: SwipeTrailStyle = .none
    static let tail: TimeInterval = 0.3
    private static let cap = 128
    private var xs = [CGFloat](repeating: 0, count: cap)
    private var ys = [CGFloat](repeating: 0, count: cap)
    private var ts = [TimeInterval](repeating: 0, count: cap)
    private var head = 0, count = 0
    private var hw = [CGFloat](repeating: 0, count: cap)

    private let strokeRoot = CALayer()
    private let particleRoot = CALayer()
    private var strokeLayers: [CAShapeLayer] = []
    private var gradient: CAGradientLayer?
    private var particles: [CAShapeLayer] = []
    private var particleAnims: [CAAnimation] = []
    private var pool = KeyEffectPool(capacity: 1)
    private var spawner = SwipeTrailFx.Spawner(every: 0)
    private var loops: [(layer: CALayer, key: String, anim: CAAnimation)] = []
    private var kaleidoRoot: CALayer?
    private var kaleidoMask: CALayer?
    private var hue: CAGradientLayer?
    private var mirror: CAReplicatorLayer?
    private var mirrorShape: CAShapeLayer?
    private let ghostRoot = CALayer()
    private var ghosts: [CAShapeLayer] = []
    private var tailSec: TimeInterval = SwipeTrailRenderer.tail
    private var pathLayers: [CAShapeLayer] = []
    private var heads: [CAShapeLayer] = []
    private var usesKeys = false
    private var keyRects: [CGRect] = []
    private var keyChars: [Character] = []
    private var keyMinX: [Double] = [], keyMinY: [Double] = [], keyMaxX: [Double] = [], keyMaxY: [Double] = []
    private var keyPaths: [CGPath] = []
    private var hitDy: CGFloat = 0
    private var curKey = -1, curGlow = -1
    private let glowRoot = CALayer()
    private var glows: [CALayer] = []
    private var glowKey: [Int] = []
    private var glowAnim: CAAnimation?
    private var glowPool = KeyEffectPool(capacity: 1)
    private var seal: CAShapeLayer?
    private var sealAnim: CAAnimation?
    private var spawned = 0
    private static let pending: CFTimeInterval = 1e7
    private var seed = 0
    private var lastPoint: CGPoint?
    private var settleGen = 0
    private var configured: (SwipeTrailStyle, UInt32, UInt32, Bool)?
    private static let animBegin: CFTimeInterval = 1e-3

    init() {
        layer.addSublayer(strokeRoot)
        layer.addSublayer(particleRoot)
        for l in [layer, strokeRoot, particleRoot, ghostRoot, glowRoot] { l.actions = Self.noActions }
    }

    private static let noActions: [String: CAAction] = ["position": NSNull(), "bounds": NSNull(), "path": NSNull(),
                                                        "opacity": NSNull(), "hidden": NSNull(), "frame": NSNull(),
                                                        "beginTime": NSNull(), "sublayers": NSNull(),
                                                        "shadowPath": NSNull(), "transform": NSNull()]

    func configure(style: SwipeTrailStyle, trail: RGBA, accent: RGBA, dark: Bool, base: Double = 6) {
        let key = (style, trail.argb32, accent.argb32, dark)
        if let c = configured, c.0 == key.0, c.1 == key.1, c.2 == key.2, c.3 == key.3 { return }
        configured = key
        self.style = style
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        settleNow()
        strokeLayers.forEach { $0.removeFromSuperlayer() }
        strokeLayers.removeAll()
        gradient?.removeFromSuperlayer(); gradient = nil
        particles.forEach { $0.removeFromSuperlayer() }
        particles.removeAll(); particleAnims.removeAll()
        loops.removeAll()
        kaleidoRoot?.removeFromSuperlayer()
        kaleidoRoot = nil; kaleidoMask = nil; hue = nil; mirror = nil; mirrorShape = nil
        ghosts.forEach { $0.removeFromSuperlayer() }
        ghosts.removeAll()
        if style == .chroma { layer.insertSublayer(ghostRoot, at: 0) } else { ghostRoot.removeFromSuperlayer() }
        heads.removeAll(); pathLayers.removeAll()
        glows.forEach { $0.removeFromSuperlayer() }
        glows.removeAll(); glowKey.removeAll(); glowAnim = nil
        glowRoot.removeFromSuperlayer()
        seal?.removeFromSuperlayer(); seal = nil; sealAnim = nil
        tailSec = SwipeTrailFx.tail(style)
        usesKeys = style.usesKeys
        curKey = -1; curGlow = -1
        if !usesKeys { keyRects = []; keyChars = []; keyMinX = []; keyMinY = []; keyMaxX = []; keyMaxY = []; keyPaths = [] }
        var meltIndex = 0, segIndex = 0
        for s in style.strokes(base: base, trail: trail.argb32, accent: accent.argb32 & 0xFFFFFF, dark: dark) {
            let l = CAShapeLayer()
            l.actions = Self.noActions
            l.lineCap = .round
            l.lineJoin = .round
            l.shadowOpacity = 0
            switch s.kind {
            case .stroke:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor(argb: s.argb).cgColor
                strokeRoot.addSublayer(l)
            case .fill:
                l.fillColor = UIColor(argb: s.argb).cgColor
                l.strokeColor = nil
                strokeRoot.addSublayer(l)
            case .gradient:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor.white.cgColor
                let g = CAGradientLayer()
                g.actions = Self.noActions
                g.colors = SwipeTrailFx.rainbow.map { UIColor(argb: 0xFF00_0000 | $0).cgColor }
                g.startPoint = CGPoint(x: 0, y: 0.2)
                g.endPoint = CGPoint(x: 1, y: 0.8)
                g.mask = l
                strokeRoot.addSublayer(g)
                gradient = g
            case .conic, .mirror:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor(argb: s.argb).cgColor
                buildKaleido()
                if s.kind == .conic {
                    kaleidoMask?.addSublayer(l)
                } else {
                    l.transform = Self.branchTurn
                    mirror?.addSublayer(l)
                    mirrorShape = l
                }
            case .melt:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor(argb: s.argb).cgColor
                let seg = SwipeTrailFx.meltSegments
                l.strokeStart = CGFloat(seg[min(meltIndex, seg.count - 2)])
                l.strokeEnd = CGFloat(seg[min(meltIndex + 1, seg.count - 1)])
                l.lineCap = .butt     // đầu tròn chồng nhau ⇒ cục sáng ở chỗ nối đoạn
                meltIndex += 1
                strokeRoot.addSublayer(l)
                let breath = CAKeyframeAnimation(keyPath: "lineWidth")
                breath.values = (0...8).map { s.width * SwipeTrailFx.meltBreath(Double($0) / 8) }
                breath.calculationMode = .cubic
                breath.duration = SwipeTrailFx.meltBreathPeriod
                breath.repeatCount = .infinity
                let tint = CAKeyframeAnimation(keyPath: "strokeColor")
                tint.values = SwipeTrailFx.hueWheel.map { UIColor(argb: (s.argb & 0xFF00_0000) | $0).cgColor }
                tint.duration = SwipeTrailFx.meltHuePeriod
                tint.repeatCount = .infinity
                loops.append((l, "breath", breath))
                loops.append((l, "tint", tint))
            case .ghost:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor(argb: s.argb).cgColor
                l.transform = Self.ghostTransform(ghosts.count, 0)
                ghostRoot.addSublayer(l)
                ghosts.append(l)
            case .segment:
                l.fillColor = nil
                l.lineWidth = CGFloat(s.width)
                l.strokeColor = UIColor(argb: s.argb).cgColor
                let seg = SwipeTrailFx.cometSegments
                l.strokeStart = CGFloat(seg[min(segIndex, seg.count - 2)])
                l.strokeEnd = CGFloat(seg[min(segIndex + 1, seg.count - 1)])
                l.lineCap = .butt     // đầu tròn chồng nhau ⇒ cục sáng ở chỗ nối đoạn (như Tan chảy)
                segIndex += 1
                strokeRoot.addSublayer(l)
            case .head:
                let r = CGFloat(s.width) / 2
                l.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
                l.fillColor = UIColor(argb: s.argb).cgColor
                l.strokeColor = nil
                l.bounds = .zero
                l.isHidden = true
                strokeRoot.addSublayer(l)
                heads.append(l)
            }
            strokeLayers.append(l)
            if s.kind != .head { pathLayers.append(l) }
        }
        if style == .keys { buildGlows(accent: accent.argb32 & 0xFFFFFF) }
        if style == .calligraphy { buildSeal() }
        if style == .electric || style == .plasma {
            let f = CAKeyframeAnimation(keyPath: "opacity")
            f.values = [1, 0.55, 1, 0.8, 0.45, 1]
            f.duration = 0.22
            f.repeatCount = .infinity
            loops.append((strokeRoot, "flicker", f))
        }
        if style.usesParticles { buildParticles(accent: accent.argb32 & 0xFFFFFF) }
        pool = KeyEffectPool(capacity: max(1, particles.count))
        spawner = SwipeTrailFx.Spawner(every: style.spawnEvery)
        CATransaction.commit()
    }

    private static let branchTurn = CATransform3DMakeRotation(2 * .pi / CGFloat(SwipeTrailFx.kaleidoBranches), 0, 0, 1)

    private static func ghostTransform(_ i: Int, _ e: Double) -> CATransform3D {
        let d = SwipeTrailFx.chromaShift(i, e)
        return CATransform3DMakeTranslation(CGFloat(d.dx), CGFloat(d.dy), 0)
    }

    private func buildKaleido() {
        guard kaleidoRoot == nil else { return }
        let root = CALayer(), mask = CALayer(), rep = CAReplicatorLayer(), g = CAGradientLayer()
        for l in [root, mask, rep, g] as [CALayer] { l.actions = Self.noActions }
        g.type = .conic
        g.colors = SwipeTrailFx.hueWheel.map { UIColor(argb: 0xFF00_0000 | $0).cgColor }
        g.startPoint = CGPoint(x: 0.5, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        rep.instanceCount = SwipeTrailFx.kaleidoBranches - 1
        rep.instanceTransform = Self.branchTurn      // quanh tâm replicator = tâm vùng phím
        mask.addSublayer(rep)
        root.addSublayer(g)
        root.mask = mask
        strokeRoot.addSublayer(root)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = 2 * Double.pi
        spin.duration = SwipeTrailFx.kaleidoHuePeriod
        spin.repeatCount = .infinity
        loops.append((g, "spin", spin))
        kaleidoRoot = root; kaleidoMask = mask; mirror = rep; hue = g
    }

    private func buildGlows(accent: UInt32) {
        layer.insertSublayer(glowRoot, at: 0)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1; fade.toValue = 0
        fade.duration = SwipeTrailFx.keyGlowFade
        fade.beginTime = Self.animBegin
        fade.fillMode = .both
        fade.isRemovedOnCompletion = false
        glowAnim = fade
        let corner = CGFloat(SwipeTrailFx.keyGlowCorner)
        for _ in 0..<SwipeTrailFx.keyGlowCap {
            let l = CALayer()
            l.actions = Self.noActions
            l.backgroundColor = UIColor(argb: 0x5200_0000 | accent).cgColor
            l.borderColor = UIColor(argb: 0xE600_0000 | accent).cgColor
            l.borderWidth = 1.5
            l.cornerRadius = corner
            l.shadowColor = UIColor(argb: 0xFF00_0000 | accent).cgColor
            l.shadowOpacity = 0.85
            l.shadowRadius = 6
            l.shadowOffset = .zero
            l.isHidden = true
            glowRoot.addSublayer(l)
            glows.append(l)
            glowKey.append(-1)
        }
        glowPool = KeyEffectPool(capacity: glows.count)
    }

    private func buildSeal() {
        let s = CGFloat(SwipeTrailFx.sealSize), c = CGFloat(SwipeTrailFx.sealCorner)
        var tilt = CGAffineTransform(rotationAngle: CGFloat(SwipeTrailFx.sealTilt * .pi / 180))
        let l = CAShapeLayer()
        l.actions = Self.noActions
        l.path = CGPath(roundedRect: CGRect(x: -s / 2, y: -s / 2, width: s, height: s),
                        cornerWidth: c, cornerHeight: c, transform: &tilt)
        l.fillColor = UIColor(argb: 0xFF00_0000 | SwipeTrailFx.sealColor).cgColor
        l.strokeColor = nil
        l.bounds = .zero
        l.isHidden = true
        let mark = CAShapeLayer()
        mark.actions = Self.noActions
        let m = CGMutablePath()
        let i = CGFloat(SwipeTrailFx.sealInset) * s
        m.addRect(CGRect(x: -i, y: -i, width: 2 * i, height: 2 * i), transform: tilt)
        for (x0, y0, x1, y1) in SwipeTrailFx.sealMarks {
            m.move(to: CGPoint(x: x0 * s, y: y0 * s), transform: tilt)
            m.addLine(to: CGPoint(x: x1 * s, y: y1 * s), transform: tilt)
        }
        mark.path = m
        mark.fillColor = nil
        mark.strokeColor = UIColor(white: 1, alpha: 0.9).cgColor
        mark.lineWidth = 1.1
        mark.lineCap = .round
        mark.bounds = .zero
        l.addSublayer(mark)
        particleRoot.addSublayer(l)
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = SwipeTrailFx.sealScaleV
        scale.keyTimes = SwipeTrailFx.sealScaleT.map { NSNumber(value: $0) }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = SwipeTrailFx.sealAlphaV
        fade.keyTimes = SwipeTrailFx.sealAlphaT.map { NSNumber(value: $0) }
        let g = CAAnimationGroup()
        g.animations = [scale, fade]
        for a in [scale, fade, g] as [CAAnimation] { a.duration = SwipeTrailFx.sealLife }
        g.beginTime = Self.animBegin
        g.fillMode = .both
        g.isRemovedOnCompletion = false
        seal = l; sealAnim = g
    }

    func setKeys(_ rects: [CGRect], _ chars: [Character], hitDy: CGFloat) {
        guard usesKeys else { return }
        self.hitDy = hitDy
        if rects == keyRects, chars == keyChars { return }
        keyRects = rects; keyChars = chars
        keyMinX = rects.map { Double($0.minX) }; keyMinY = rects.map { Double($0.minY) }
        keyMaxX = rects.map { Double($0.maxX) }; keyMaxY = rects.map { Double($0.maxY) }
        let c = CGFloat(SwipeTrailFx.keyGlowCorner)
        keyPaths = rects.map { r -> CGPath in
            let k = max(0, min(c, r.width / 2, r.height / 2))   // bo góc > nửa cạnh ⇒ CGPath crash
            return CGPath(roundedRect: CGRect(origin: .zero, size: r.size), cornerWidth: k, cornerHeight: k, transform: nil)
        }
        curKey = -1
    }

    static func sampleKeys(in b: CGRect) -> (rects: [CGRect], chars: [Character]) {
        let rows: [[Character]] = [Array("qwertyuiop"), Array("asdfghjkl"), Array("zxcvbnm")]
        let w = b.width / 10, h = b.height / 3
        var rects: [CGRect] = [], chars: [Character] = []
        for (r, row) in rows.enumerated() {
            let x0 = b.minX + (b.width - w * CGFloat(row.count)) / 2
            for (k, ch) in row.enumerated() {
                rects.append(CGRect(x: x0 + w * CGFloat(k), y: b.minY + h * CGFloat(r), width: w, height: h).insetBy(dx: 2, dy: 3))
                chars.append(ch)
            }
        }
        return (rects, chars)
    }

    private static let petal: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: -5))
        p.addQuadCurve(to: CGPoint(x: 0, y: 5), control: CGPoint(x: 5, y: -1))
        p.addQuadCurve(to: CGPoint(x: 0, y: -5), control: CGPoint(x: -5, y: -1))
        p.closeSubpath()
        return p
    }()

    static let glyphPaths: [CGPath] = {
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, 12, nil)
        return SwipeTrailFx.matrixGlyphs.map { ch -> CGPath in
            var u = Array(String(ch).utf16)
            var g = [CGGlyph](repeating: 0, count: u.count)
            guard CTFontGetGlyphsForCharacters(font, &u, &g, u.count) else { return CGMutablePath() }
            let box = CTFontGetBoundingRectsForGlyphs(font, .default, &g, nil, 1)
            var t = CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: -box.midX, y: -box.midY)
            return CTFontCreatePathForGlyph(font, g[0], &t) ?? CGMutablePath()
        }
    }()

    private func buildParticles(accent: UInt32) {
        let colors = style.particleColors(accent: accent)
        let star: CGPath = {
            let p = CGMutablePath()
            for k in 0..<8 {
                let r: CGFloat = k % 2 == 0 ? 4.5 : 1.5
                let a = CGFloat(k) * .pi / 4 - .pi / 2
                let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            return p
        }()
        let r: CGFloat = style == .fire ? 2.6 : style == .firefly ? 2.0 : 2.2
        let dot = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        let n = SwipeTrailFx.variants(style)
        for i in 0..<SwipeTrailFx.particleCap {
            let l = CAShapeLayer()
            l.actions = Self.noActions
            switch style {
            case .stardust: l.path = star
            case .petals: l.path = Self.petal
            case .matrix: l.path = Self.glyphPaths[26 + i % 10]   // chữ thật đặt lúc bắn
            default: l.path = dot
            }
            let rgb = colors[i % colors.count]
            l.fillColor = UIColor(argb: 0xFF00_0000 | rgb).cgColor
            if style == .firefly {
                l.shadowColor = UIColor(argb: 0xFF00_0000 | rgb).cgColor
                l.shadowOpacity = 0.9
                l.shadowRadius = 3.5
                l.shadowOffset = .zero
                l.shadowPath = dot
            } else {
                l.shadowOpacity = 0
            }
            l.strokeColor = nil
            l.bounds = .zero
            l.isHidden = true
            l.opacity = 0
            particleRoot.addSublayer(l)
            particles.append(l)
            particleAnims.append(Self.animation(style, SwipeTrailFx.trajectory(style, i % max(n, 1))))
        }
    }

    private static func animation(_ s: SwipeTrailStyle, _ t: KeyEffectTrajectory) -> CAAnimation {
        let move = CABasicAnimation(keyPath: "position")
        move.isAdditive = true
        move.fromValue = NSValue(cgPoint: .zero)
        move.toValue = NSValue(cgPoint: CGPoint(x: t.dx, y: t.dy))
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = t.scaleFrom
        scale.toValue = t.scaleTo
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        if s == .stardust {        // lấp lánh: sáng – mờ – sáng – tắt
            fade.values = [0, 1, 0.3, 1, 0.2, 0.8, 0]
            fade.keyTimes = [0, 0.12, 0.3, 0.45, 0.62, 0.78, 1]
        } else if s == .firefly {  // nhịp sáng chậm (= Android particleAlpha)
            fade.values = SwipeTrailFx.fireflyPulseV
            fade.keyTimes = SwipeTrailFx.fireflyPulseT.map { NSNumber(value: $0) }
        } else {
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.4, 1]
        }
        var parts: [CAAnimation] = [move, scale, fade]
        if t.rotation != 0 {
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0; spin.toValue = t.rotation
            parts.append(spin)
        }
        if t.sway != 0 {
            let sway = CAKeyframeAnimation(keyPath: "position.x")
            sway.isAdditive = true
            sway.values = (0...6).map { t.sway * sin(Double($0) / 6 * 2 * .pi) }
            parts.append(sway)
        }
        for p in parts { p.duration = t.duration }
        let g = CAAnimationGroup()
        g.animations = parts
        g.duration = t.duration
        g.beginTime = animBegin
        g.fillMode = .both
        g.isRemovedOnCompletion = false
        return g
    }

    func begin(bounds: CGRect) {
        settleGen &+= 1
        head = 0; count = 0
        lastPoint = nil
        spawner.reset()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        Self.share(layer, bounds); Self.share(strokeRoot, bounds); Self.share(particleRoot, bounds)
        if let g = gradient { Self.share(g, bounds) }   // gradient dựng lại (đổi kiểu) sau lần begin trước
        for l in [kaleidoRoot, kaleidoMask, mirror, mirrorShape] as [CALayer?] { if let l { Self.share(l, bounds) } }
        if let g = hue {
            let d = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
            g.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            g.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        if !ghosts.isEmpty {
            Self.share(ghostRoot, bounds)
            ghostRoot.removeAnimation(forKey: "fade")
            ghostRoot.opacity = 1
            for (i, g) in ghosts.enumerated() { g.removeAnimation(forKey: "drift"); g.transform = Self.ghostTransform(i, 0) }
        }
        if !glows.isEmpty { Self.share(glowRoot, bounds) }
        curKey = -1; curGlow = -1; spawned = 0
        strokeRoot.removeAnimation(forKey: "fade")
        strokeRoot.opacity = 1
        for l in pathLayers { l.path = nil }
        for h in heads { h.isHidden = true }
        for x in loops { x.layer.add(x.anim, forKey: x.key) }
        CATransaction.commit()
    }

    private static func share(_ l: CALayer, _ b: CGRect) {
        let p = CGPoint(x: b.midX, y: b.midY)
        if l.bounds != b { l.bounds = b }
        if l.position != p { l.position = p }
    }

    func add(_ p: CGPoint, _ t: TimeInterval) {
        if count == Self.cap { head = (head + 1) % Self.cap; count -= 1 }
        let i = (head + count) % Self.cap
        xs[i] = p.x; ys[i] = p.y; ts[i] = t
        count += 1
        while count > 2, ts[head] < t - tailSec { head = (head + 1) % Self.cap; count -= 1 }
        lastPoint = p
        if usesKeys, !keyMinX.isEmpty { trackKey(p) }
        if spawner.every > 0, spawner.tick() { spawn(at: p) }
    }

    private func trackKey(_ p: CGPoint) {
        let k = SwipeTrailFx.keyHit(x: Double(p.x), y: Double(p.y - hitDy),
                                    minX: keyMinX, minY: keyMinY, maxX: keyMaxX, maxY: keyMaxY)
        guard k != curKey else { return }
        curKey = k
        guard !glows.isEmpty, let anim = glowAnim else { return }
        let now = glowRoot.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        releaseGlow(now)
        if k >= 0, k < keyRects.count {
            let i = glowPool.next(), l = glows[i], r = keyRects[k]
            if l.animation(forKey: "fade") == nil { l.add(anim, forKey: "fade") }
            l.bounds = CGRect(origin: .zero, size: r.size)
            l.position = CGPoint(x: r.midX, y: r.midY)
            l.shadowPath = keyPaths[k]
            l.beginTime = now + Self.pending
            l.isHidden = false
            glowKey[i] = k
            curGlow = i
        }
        CATransaction.commit()
    }

    private func releaseGlow(_ now: CFTimeInterval) {
        guard curGlow >= 0 else { return }
        glows[curGlow].beginTime = now
        curGlow = -1
    }

    private func spawn(at p: CGPoint) {
        guard !particles.isEmpty else { return }
        let now = particleRoot.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let i = pool.next()
        if style == .matrix {
            let g = SwipeTrailFx.matrixGlyph(spawn: spawned, key: curKey >= 0 && curKey < keyChars.count ? keyChars[curKey] : nil)
            particles[i].path = Self.glyphPaths[g]
            spawned &+= 1
        }
        fire(i, at: p, now: now)
        CATransaction.commit()
    }

    private func fire(_ i: Int, at p: CGPoint, now: CFTimeInterval) {
        let l = particles[i]
        if l.animation(forKey: "p") == nil { l.add(particleAnims[i], forKey: "p") }
        l.position = p
        l.beginTime = now
        l.isHidden = false
    }

    #if DEBUG
    var debugRedraws = 0
    #endif

    func redraw() {
        guard count > 0, !strokeLayers.isEmpty else { return }
        #if DEBUG
        debugRedraws += 1
        #endif
        let path = CGMutablePath()
        if style == .brush || style == .calligraphy {
            buildBrush(path, calligraphy: style == .calligraphy)
        } else {
            let jag = style == .electric || style == .plasma
            if jag { seed &+= 1 }
            let amp = CGFloat(style == .plasma ? SwipeTrailFx.plasmaAmplitude : SwipeTrailFx.electricAmplitude)
            let melt = style == .melt
            let newest = ts[(head + count - 1) % Self.cap]
            for k in 0..<count {
                let i = (head + k) % Self.cap
                var p = CGPoint(x: xs[i], y: ys[i])
                if melt { p.y += CGFloat(SwipeTrailFx.meltSag((newest - ts[i]) / tailSec)) }
                if jag, k > 0, k < count - 1 {
                    let a = (head + k - 1) % Self.cap, b = (head + k + 1) % Self.cap
                    let dx = xs[b] - xs[a], dy = ys[b] - ys[a]
                    let len = max(0.001, (dx * dx + dy * dy).squareRoot())
                    let o = CGFloat(SwipeTrailFx.jitter(seed: seed, index: k)) * amp
                    p.x += -dy / len * o; p.y += dx / len * o
                }
                if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in pathLayers { l.path = path }
        if !heads.isEmpty {   // Sao chổi: đầu sáng theo ngón — chỉ dời
            let i = (head + count - 1) % Self.cap
            let p = CGPoint(x: xs[i], y: ys[i])
            for h in heads { h.position = p; h.isHidden = false }
        }
        CATransaction.commit()
    }

    private func buildBrush(_ path: CGMutablePath, calligraphy: Bool) {
        let n = count
        guard n >= 2 else { return }
        var w = SwipeTrailFx.brushMax
        for k in 0..<n {
            let i = (head + k) % Self.cap
            if k > 0 {
                let j = (head + k - 1) % Self.cap
                let dx = Double(xs[i] - xs[j]), dy = Double(ys[i] - ys[j])
                let dt = max(0.001, (ts[i] - ts[j]) * 1000)
                let v = (dx * dx + dy * dy).squareRoot() / dt
                w = SwipeTrailFx.brushSmooth(w, calligraphy ? SwipeTrailFx.calliWidth(speed: v, dx: dx, dy: dy)
                                                            : SwipeTrailFx.brushWidth(speed: v))
            }
            hw[k] = CGFloat(w * SwipeTrailFx.brushTaperFactor(k, n) / 2)
        }
        func normal(_ k: Int) -> CGPoint {
            let a = (head + max(0, k - 1)) % Self.cap, b = (head + min(n - 1, k + 1)) % Self.cap
            let dx = xs[b] - xs[a], dy = ys[b] - ys[a]
            let len = max(0.001, (dx * dx + dy * dy).squareRoot())
            return CGPoint(x: -dy / len, y: dx / len)
        }
        for k in 0..<n {
            let i = (head + k) % Self.cap, nm = normal(k)
            let p = CGPoint(x: xs[i] + nm.x * hw[k], y: ys[i] + nm.y * hw[k])
            if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        for k in stride(from: n - 1, through: 0, by: -1) {
            let i = (head + k) % Self.cap, nm = normal(k)
            path.addLine(to: CGPoint(x: xs[i] - nm.x * hw[k], y: ys[i] - nm.y * hw[k]))
        }
        path.closeSubpath()
    }

    func fadeOut(reduceMotion: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if reduceMotion {
            for l in pathLayers { l.path = nil }
            for h in heads { h.isHidden = true }
            for x in loops { x.layer.removeAnimation(forKey: x.key) }
            for g in glows { g.isHidden = true }
            curGlow = -1
        } else {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 1; a.toValue = 0; a.duration = SwipeTrailFx.fade
            strokeRoot.add(a, forKey: "fade")
            strokeRoot.opacity = 0
            if !glows.isEmpty { releaseGlow(glowRoot.convertTime(CACurrentMediaTime(), from: nil)) }
            if let s = seal, let anim = sealAnim, let p = lastPoint {
                if s.animation(forKey: "stamp") == nil { s.add(anim, forKey: "stamp") }
                s.position = p
                s.beginTime = particleRoot.convertTime(CACurrentMediaTime(), from: nil)
                s.isHidden = false
            }
            if !ghosts.isEmpty {
                let g = CABasicAnimation(keyPath: "opacity")
                g.fromValue = 1; g.toValue = 0; g.duration = SwipeTrailFx.chromaFade
                ghostRoot.add(g, forKey: "fade")
                ghostRoot.opacity = 0
                for (i, l) in ghosts.enumerated() {
                    let d = CABasicAnimation(keyPath: "transform")
                    d.fromValue = NSValue(caTransform3D: Self.ghostTransform(i, 0))
                    d.toValue = NSValue(caTransform3D: Self.ghostTransform(i, 1))
                    d.duration = SwipeTrailFx.chromaFade
                    d.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    l.add(d, forKey: "drift")
                    l.transform = Self.ghostTransform(i, 1)
                }
            }
        }
        CATransaction.commit()
        scheduleSettle()
    }

    func commitBurst() {
        guard style == .firework, let p = lastPoint, !particles.isEmpty else { return }
        let now = particleRoot.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for _ in 0..<SwipeTrailFx.fireworkCount { fire(pool.next(), at: p, now: now) }
        CATransaction.commit()
        scheduleSettle()
    }

    private func scheduleSettle() {
        settleGen &+= 1
        let g = settleGen
        DispatchQueue.main.asyncAfter(deadline: .now() + SwipeTrailFx.fade + SwipeTrailFx.maxParticleLife) { [weak self] in
            guard let self, self.settleGen == g else { return }
            self.settleNow()
        }
    }

    func settleNow() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        func strip(_ l: CALayer) { l.removeAllAnimations(); l.sublayers?.forEach(strip) }
        strip(layer)
        for l in pathLayers { l.path = nil }
        for h in heads { h.isHidden = true }
        for l in particles { l.isHidden = true }
        for g in glows { g.isHidden = true }
        seal?.isHidden = true
        curGlow = -1; curKey = -1
        CATransaction.commit()
    }

    #if DEBUG
    var debugStrokeLayers: [CAShapeLayer] { strokeLayers }
    var debugGradient: CAGradientLayer? { gradient }
    var debugHue: CAGradientLayer? { hue }
    var debugMirror: CAReplicatorLayer? { mirror }
    var debugGhosts: [CAShapeLayer] { ghosts }
    var debugLoopCount: Int { loops.count }
    var debugParticles: [CAShapeLayer] { particles }
    var debugVisibleParticles: Int { particles.filter { !$0.isHidden }.count }
    var debugAnimationCount: Int {
        func n(_ l: CALayer) -> Int { (l.animationKeys()?.count ?? 0) + (l.sublayers ?? []).reduce(0) { $0 + n($1) } }
        return n(layer)
    }
    var debugSublayerCount: Int {
        func n(_ l: CALayer) -> Int { (l.sublayers ?? []).reduce(0) { $0 + 1 + n($1) } }
        return n(layer)
    }
    var debugPointCount: Int { count }
    var debugSeed: Int { seed }
    var debugTail: TimeInterval { tailSec }
    var debugHeads: [CAShapeLayer] { heads }
    var debugGlows: [CALayer] { glows }
    var debugLitKeys: [Int] { glows.indices.filter { !glows[$0].isHidden }.map { glowKey[$0] } }
    var debugLitNow: Int? { curGlow >= 0 ? glowKey[curGlow] : nil }
    var debugCurrentKey: Int { curKey }
    var debugSeal: CAShapeLayer? { seal }
    #endif
}
