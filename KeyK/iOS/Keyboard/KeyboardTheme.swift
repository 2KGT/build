import UIKit
import CoreText

struct RGBA: Equatable {
    var r: Double, g: Double, b: Double, a: Double = 1
    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    init(hex: UInt32, alpha: Double = 1) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
        a = alpha
    }
    static let white = RGBA(hex: 0xFFFFFF), black = RGBA(hex: 0x000000)
    func alpha(_ x: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: a * x) }
    var ui: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }

    func over(_ bg: RGBA) -> RGBA {
        RGBA(r: r * a + bg.r * (1 - a), g: g * a + bg.g * (1 - a), b: b * a + bg.b * (1 - a))
    }
    var luminance: Double {
        func ch(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)
    }
    static func contrast(_ x: RGBA, _ y: RGBA) -> Double {
        let a = x.luminance, b = y.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

struct KeyboardPalette: Equatable {
    var background: RGBA?
    var background2: RGBA? = nil
    var keyFill: RGBA
    var specialFill: RGBA
    var ink: RGBA
    var trail: RGBA
    var barInk: RGBA
    var balloon: RGBA
    var accent: RGBA
    var accentInk: RGBA
    var keyBorder: RGBA?
    var isDark: Bool
    var keyLabel: RGBA? = nil
    var surfaceAlpha: Double = 1
    var keyLabelPinned = false

    var surfaceDark: Bool? = nil

    var functionFill: RGBA? = nil
    var functionInk: RGBA? = nil
    var decoration: KeyboardDecoration? = nil
    var rainbowBorder = false
    var auroraBorder = false
    var hueFlow = false
    var spaceSoundhole = false
    var cornerGlyph: String? = nil
    var auroraColors: [UInt32]? = nil
    var accentShift = false

    var keyInk: RGBA { keyLabel ?? ink }
    var fnFill: RGBA { functionFill ?? keyFill }
    var fnInk: RGBA { functionInk ?? keyInk }

    func onSystemBackdrop(systemDark: Bool) -> KeyboardPalette {
        var p = self
        p.background = nil
        p.background2 = nil
        p.decoration = nil
        p.barInk = KeyboardTransparency.readable(barInk, on: KeyboardTransparency.systemBackdrop(dark: systemDark))
        p.surfaceDark = systemDark
        return p
    }

    static let wallpaperKeyAlpha = 0.8
    func overWallpaper() -> KeyboardPalette {
        let worst: RGBA = isDark ? .white : .black
        func legible(_ base: RGBA, _ label: RGBA) -> RGBA {
            let translucent = base.a < 1
            let solid = translucent ? (isDark ? RGBA.black : RGBA.white) : base
            var a = translucent ? 0.5 : Self.wallpaperKeyAlpha
            while a < 1, RGBA.contrast(label, solid.alpha(a).over(worst)) < 4.5 { a += 0.05 }
            return solid.alpha(min(a, 1))
        }
        var p = self
        p.keyFill = legible(keyFill, ink)
        p.specialFill = legible(specialFill, ink)
        p.functionFill = functionFill.map { legible($0, functionInk ?? ink) }
        p.background = nil
        p.background2 = nil
        p.decoration = nil
        let bar = KeyboardTransparency.readable(barInk, on: wallpaperOverlay)
        if bar != barInk { p.barInk = bar; p.surfaceDark = isDark }
        return p
    }
    var wallpaperOverlay: RGBA { isDark ? .black : .white }

    func wallpaperLayer(dim: Int) -> (imageAlpha: Double, overlay: RGBA) {
        (1, wallpaperOverlay.alpha(Double(max(0, min(80, dim))) / 100))
    }
}

enum KeyboardTransparency {
    static let keyboardKey = "keyboardTransparency"
    static let labelKey = "keyLabelTransparency"
    static let minLabelContrast = 3.0

    static func clamp(_ v: Int) -> Int { max(0, min(100, v)) }
    static func alpha(_ pct: Int) -> Double { 1 - Double(clamp(pct)) / 100 }

    static func systemBackdrop(dark: Bool) -> RGBA { dark ? RGBA(hex: 0x202020) : RGBA(hex: 0xD4D6DC) }

    static let touchAlpha = 0.01
    static func touchCatcher(dark: Bool) -> RGBA { systemBackdrop(dark: dark).alpha(touchAlpha) }

    static func readable(_ ink: RGBA, on bg: RGBA) -> RGBA {
        guard RGBA.contrast(ink, bg) < minLabelContrast else { return ink }
        let alt: RGBA = RGBA.contrast(.white, bg) >= RGBA.contrast(.black, bg) ? .white : .black
        return RGBA.contrast(alt, bg) > RGBA.contrast(ink, bg) ? alt : ink
    }
}

struct KeyPopupStyle: Equatable {
    var fill: RGBA
    var ink: RGBA
    var border: RGBA?
    var borderWidth: Double
    var cornerPercent: Int?
    var labelScale: Double
    var selectedFill: RGBA
    var selectedInk: RGBA

    static func make(_ p: KeyboardPalette, style: KeyStyle, systemDark: Bool, wallpaper: Bool) -> KeyPopupStyle {
        let sys = KeyboardTransparency.systemBackdrop(dark: systemDark)
        let behind = (wallpaper ? p.wallpaperOverlay : p.background)?.over(sys) ?? sys
        let fill = p.keyFill.over(behind)
        let ink = KeyboardTransparency.readable(RGBA(r: p.ink.r, g: p.ink.g, b: p.ink.b), on: fill)
        let selected = p.accent.over(behind)
        let selInk = KeyboardTransparency.readable(RGBA(r: p.accentInk.r, g: p.accentInk.g, b: p.accentInk.b), on: selected)
        return KeyPopupStyle(fill: fill, ink: ink, border: p.keyBorder.map { $0.over(fill) },
                             borderWidth: p.keyBorder == nil ? 0 : 1, cornerPercent: style.corner,
                             labelScale: Double(style.labelScale), selectedFill: selected, selectedInk: selInk)
    }

    func radius(size: CGSize, fallback: CGFloat) -> CGFloat {
        KeyStyle.cornerRadius(percent: cornerPercent, size: size, fallback: fallback)
    }
}

extension KeyboardPalette {
    func withTransparency(keyboard: Int, labels: Int, systemDark: Bool,
                          wallpaper: Bool) -> KeyboardPalette {
        typealias T = KeyboardTransparency
        let k = T.clamp(keyboard), l = T.clamp(labels)
        guard k > 0 || l > 0 else { return self }
        var p = self
        var label = ink
        if k > 0 {
            let s = T.alpha(k)
            p.surfaceAlpha = s
            p.background = background?.alpha(s)
            p.background2 = background2?.alpha(s)
            p.keyFill = keyFill.alpha(s)
            p.specialFill = specialFill.alpha(s)
            p.accent = accent.alpha(s)
            p.keyBorder = keyBorder?.alpha(s)
            p.functionFill = functionFill?.alpha(s)
            if let d = decoration { p.decoration?.color = d.color.alpha(s) }
            let sys = T.systemBackdrop(dark: systemDark)
            let behind = (wallpaper ? wallpaperOverlay : p.background)?.over(sys) ?? sys
            if !keyLabelPinned {
                label = T.readable(ink, on: p.keyFill.over(behind))
                p.functionInk = functionInk.map { T.readable($0, on: p.fnFill.over(behind)) }
            }
            p.barInk = T.readable(barInk, on: behind)
            p.accentInk = T.readable(accentInk, on: p.accent.over(behind))
            if label != ink { p.isDark = label.luminance > 0.5 }
        }
        let la = T.alpha(l)
        p.keyLabel = label.alpha(la)
        p.functionInk = p.functionInk?.alpha(la)
        p.accentInk = p.accentInk.alpha(la)
        return p
    }
}

enum KeyboardTheme: String, CaseIterable {
    case system, oled, contrast, peach, mint, sky, lavender, glass
    case blackHeart, greenFloral, sage, neon, pink
    case tet, tetMai, xmas, xmasSnow, piano
    case sen
    case typewriter, rgb, space
    case trungthu, valentine, halloween
    case guitar
    case mole
    case neutral
    case pixel, sea, timeOfDay
    case ai
    case nightclub
    case trippy
    case drift
    case mo, stainedGlass
    case rainyNight
    case gym
    case zodiac
    case pride
    case football
    case aquarium
    case cafe
    case iphone
    case charcoal

    var title: String {
        switch self {
        case .system: return L("Hệ thống")
        case .oled: return L("Tối OLED")
        case .contrast: return L("Tương phản cao")
        case .peach: return L("Hồng đào")
        case .mint: return L("Bạc hà")
        case .sky: return L("Trời xanh")
        case .lavender: return L("Oải hương")
        case .glass: return L("Kính")
        case .blackHeart: return L("Tim đen")
        case .greenFloral: return L("Hoa xanh")
        case .sage: return L("Xanh lá")
        case .neon: return L("Neon")
        case .pink: return L("Hồng")
        case .tet: return L("Tết")
        case .tetMai: return L("Tết mai vàng")
        case .xmas: return L("Giáng sinh")
        case .xmasSnow: return L("Giáng sinh tuyết")
        case .piano: return L("Piano")
        case .sen: return L("Sen Việt")
        case .typewriter: return L("Máy chữ cổ")
        case .rgb: return L("Gaming RGB")
        case .space: return L("Vũ trụ")
        case .trungthu: return L("Trung Thu")
        case .valentine: return L("Valentine")
        case .halloween: return L("Halloween")
        case .guitar: return L("Ghi-ta")
        case .mole: return L("Đập chuột")
        case .neutral: return L("Xám trung tính")
        case .pixel: return L("Pixel 8-bit")
        case .sea: return L("Biển")
        case .timeOfDay: return L("Theo giờ")
        case .ai: return L("AI")
        case .nightclub: return L("Neon Night Club")
        case .trippy: return L("Ảo giác")
        case .drift: return L("Lạc trôi")
        case .mo: return L("Gõ mõ")
        case .stainedGlass: return L("Kính màu")
        case .rainyNight: return L("Mưa đêm")
        case .gym: return L("Gym")
        case .zodiac: return L("Cung hoàng đạo")
        case .pride: return L("Tự hào")
        case .football: return L("Bóng đá")
        case .aquarium: return L("Bể cá")
        case .cafe: return L("Cà phê sữa đá")
        case .iphone: return L("Kiểu iPhone")
        case .charcoal: return L("Phím cơ Charcoal")
        }
    }

    var defaultCorner: Int? { spec?.corner }

    var hasOwnBackground: Bool { palette(systemDark: false).background != nil }

    var systemBackdropKey: String? {
        guard hasOwnBackground else { return nil }
        return "systemBackdrop" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    var isInteractive: Bool { spec?.isInteractive ?? false }

    var isPlus: Bool {
        switch self {
        case .system, .oled, .contrast, .neutral, .iphone, .charcoal: return false
        case .peach, .mint, .sky, .lavender, .glass,
             .blackHeart, .greenFloral, .sage, .neon, .pink,
             .tet, .tetMai, .xmas, .xmasSnow, .piano,
             .sen,
             .typewriter, .rgb, .space,
             .trungthu, .valentine, .halloween,
             .guitar,
             .mole,
             .pixel, .sea, .timeOfDay,
             .ai,
             .nightclub,
             .trippy,
             .drift,
             .mo, .stainedGlass,
             .rainyNight,
             .gym,
             .zodiac, .pride,
             .football, .aquarium, .cafe: return true
        }
    }

    func palette(systemDark: Bool) -> KeyboardPalette {
        let blue = RGBA(r: 0, g: 0.478, b: 1)   // ≈ systemBlue
        switch self {
        case .system:
            return systemDark
                ? KeyboardPalette(background: nil, keyFill: RGBA(hex: 0x444444),
                                  specialFill: RGBA(hex: 0x2E2E2E), ink: .white,
                                  trail: RGBA.white.alpha(0.55), barInk: .white,
                                  balloon: RGBA(r: 0.35, g: 0.35, b: 0.35),
                                  accent: blue, accentInk: .white, keyBorder: nil, isDark: true)
                : KeyboardPalette(background: nil, keyFill: .white,
                                  specialFill: RGBA(r: 0.68, g: 0.70, b: 0.74), ink: .black,
                                  trail: blue.alpha(0.55), barInk: .black, balloon: .white,
                                  accent: blue, accentInk: .white, keyBorder: nil, isDark: false)
        case .glass:
            return systemDark
                ? KeyboardPalette(background: nil, keyFill: RGBA.white.alpha(0.16),
                                  specialFill: RGBA.white.alpha(0.32), ink: .white,
                                  trail: RGBA.white.alpha(0.6), barInk: .white,
                                  balloon: RGBA(hex: 0x4A4A4E),
                                  accent: blue, accentInk: .white, keyBorder: RGBA.white.alpha(0.18),
                                  isDark: true)
                : KeyboardPalette(background: nil, keyFill: RGBA.white.alpha(0.55),
                                  specialFill: RGBA.white.alpha(0.3), ink: .black,
                                  trail: blue.alpha(0.55), barInk: .black, balloon: .white,
                                  accent: blue, accentInk: .white, keyBorder: RGBA.white.alpha(0.6),
                                  isDark: false)
        default:
            guard let spec = BuiltinThemes.specs[rawValue] else { return Self.system.palette(systemDark: systemDark) }
            return spec.palette(dark: systemDark)
        }
    }

    func palette(systemDark: Bool, at date: Date, choice: ThemeVariantChoice) -> KeyboardPalette {
        guard let s = spec, s.variant != nil else { return palette(systemDark: systemDark, at: date) }
        return s.palette(dark: systemDark, at: date, choice: choice)
    }

    func palette(systemDark: Bool, at date: Date) -> KeyboardPalette {
        guard let s = spec, s.schedule != nil else { return palette(systemDark: systemDark) }
        return s.palette(dark: systemDark, at: date)
    }

    var spec: ThemeSpec? { BuiltinThemes.specs[rawValue] }
}

struct KeyboardDecoration: Equatable {
    enum Motif: String, CaseIterable {
        case hearts, flowers, mai, dao, snowflake, star, notes
        case lotus
        case starfield
        case lantern, moon, pumpkin, bat
        case strings, inlay
        case pixel, waves, bubbles
        case neural
        case swirl
        case bokeh
        case treadplate
        case pitch
        case aquarium
        case cafe
    }
    var motif: Motif
    var color: RGBA
    var density: Int = 100
    var alt: Motif? = nil

    init(motif: Motif, color: RGBA, density: Int = 100, alt: Motif? = nil) {
        self.motif = motif; self.color = color; self.density = density; self.alt = alt
    }

    func motif(at k: Int) -> Motif { k % 2 == 1 ? (alt ?? motif) : motif }

    var hasStrings: Bool { motif == .strings || alt == .strings }

    static func stringThickness(_ i: Int) -> Double { min(0.6 + 0.3 * Double(i), 1.5) }
    static let stringInset = 6.0

    static func strings(_ placements: [Placement], width: Double?) -> [(x0: Double, x1: Double, y: Double, h: Double)] {
        var ys: [Double] = []
        for p in placements where !ys.contains(p.y) { ys.append(p.y) }
        guard !ys.isEmpty else { return [] }
        let right = width ?? ((placements.map { $0.x + $0.size / 2 }.max() ?? 0) + inset)
        let x0 = stringInset, x1 = right - stringInset
        guard x1 > x0 else { return [] }
        return ys.sorted().enumerated().map { (x0: x0, x1: x1, y: $0.element, h: stringThickness($0.offset)) }
    }

    static let stepX = 64.0, motifSize = 8.0, inset = 14.0, minMotifSize = 5.0
    static let clearance = 1.0
    static let maxMotifs = 120

    struct Gap: Equatable { var center: Double; var height: Double }
    struct Placement: Equatable { var x: Double; var y: Double; var size: Double }

    static func rowGaps(_ spans: [(top: Double, bottom: Double)]) -> [Gap] {
        var rows: [(top: Double, bottom: Double)] = []
        for s in spans.sorted(by: { $0.top < $1.top }) where s.bottom > s.top {
            if let last = rows.last, s.top < last.bottom { rows[rows.count - 1].bottom = max(last.bottom, s.bottom) }
            else { rows.append(s) }
        }
        guard rows.count > 1 else { return [] }
        return (1..<rows.count).compactMap { i in
            let h = rows[i].top - rows[i - 1].bottom
            return h > 0 ? Gap(center: rows[i - 1].bottom + h / 2, height: h) : nil
        }
    }

    static func placements(width w: Double, gaps: [Gap], density: Int = 100) -> [Placement] {
        guard w > 2 * inset else { return [] }
        func layout(_ step: Double) -> [Placement] {
            var out: [Placement] = []
            for (i, g) in gaps.enumerated() {
                let size = min(motifSize, g.height - 2 * clearance)
                guard size >= minMotifSize else { continue }
                var x = inset + size / 2 + (i % 2 == 1 ? step / 2 : 0)
                while x + size / 2 <= w - inset { out.append(Placement(x: x, y: g.center, size: size)); x += step }
            }
            return out
        }
        var step = stepX * 100 / Double(min(max(density, 50), 200))   // kẹp lại: bước luôn > 0
        var pts = layout(step)
        while pts.count > maxMotifs { step *= 1.15; pts = layout(step) }
        return pts
    }

    func path(_ placements: [Placement], width: Double? = nil) -> CGPath {
        let path = CGMutablePath()
        if hasStrings {
            for s in Self.strings(placements, width: width) {
                let t = s.y - s.h / 2, b = s.y + s.h / 2
                path.move(to: CGPoint(x: s.x1, y: t))
                path.addLine(to: CGPoint(x: s.x1, y: b))
                path.addLine(to: CGPoint(x: s.x0, y: b))
                path.addLine(to: CGPoint(x: s.x0, y: t))
                path.closeSubpath()
            }
        }
        let shapes = [motif, alt ?? motif].map(Self.shape)
        for (k, c) in placements.enumerated() {
            let s = CGFloat(c.size)
            let o = CGPoint(x: c.x, y: c.y)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
            switch motif(at: k) {
            case .hearts:
                path.move(to: p(0, 0.45))
                path.addCurve(to: p(-0.5, -0.18), control1: p(-0.35, 0.2), control2: p(-0.5, 0))
                path.addCurve(to: p(-0.22, -0.5), control1: p(-0.5, -0.38), control2: p(-0.36, -0.5))
                path.addCurve(to: p(0, -0.33), control1: p(-0.1, -0.5), control2: p(-0.03, -0.43))
                path.addCurve(to: p(0.22, -0.5), control1: p(0.03, -0.43), control2: p(0.1, -0.5))
                path.addCurve(to: p(0.5, -0.18), control1: p(0.36, -0.5), control2: p(0.5, -0.38))
                path.addCurve(to: p(0, 0.45), control1: p(0.5, 0), control2: p(0.35, 0.2))
                path.closeSubpath()
            case .flowers:
                for i in 0..<5 {
                    let a = Double(i) * 2 * .pi / 5 - .pi / 2
                    let r: CGFloat = 0.18
                    let cx = CGFloat(0.32 * cos(a)), cy = CGFloat(0.32 * sin(a))
                    path.addEllipse(in: CGRect(origin: p(cx - r, cy - r), size: CGSize(width: 2 * r * s, height: 2 * r * s)))
                }
                path.addEllipse(in: CGRect(origin: p(-0.12, -0.12), size: CGSize(width: 0.24 * s, height: 0.24 * s)))
            default:
                for sub in shapes[k % 2] {
                    path.move(to: p(CGFloat(sub.start.0), CGFloat(sub.start.1)))
                    for g in sub.segs {
                        if g.count == 2 { path.addLine(to: p(CGFloat(g[0]), CGFloat(g[1]))) }
                        else { path.addCurve(to: p(CGFloat(g[4]), CGFloat(g[5])), control1: p(CGFloat(g[0]), CGFloat(g[1])),
                                             control2: p(CGFloat(g[2]), CGFloat(g[3]))) }
                    }
                    path.closeSubpath()
                }
            }
        }
        return path
    }

    static let pixelRuns: [(row: Int, x0: Int, x1: Int)] = [(0, 1, 3), (0, 4, 6), (1, 0, 7), (2, 0, 7), (3, 1, 6), (4, 2, 5),
                                                            (5, 3, 4)]

    static let starDots: [(Double, Double, Double)] = [(-2.6, -0.3, 0.1), (-1.4, 0.34, 0.07), (1.5, -0.24, 0.08),
                                                        (2.7, 0.3, 0.11), (0.8, 0.4, 0.05)]

    static let neuralNodes: [(Double, Double, Double)] = [(-0.34, 0.2, 0.12), (0, -0.24, 0.13), (0.34, 0.2, 0.12)]
    static let neuralLinks: [(Int, Int)] = [(0, 1), (1, 2), (0, 2)]
    static let neuralLinkWidth = 0.03
    static let neuralDots: [(Double, Double, Double)] = [(-2.4, 0, 0.07), (-1.6, 0, 0.06), (-0.9, 0, 0.05), (0.9, 0, 0.05),
                                                          (1.6, 0, 0.06), (2.4, 0, 0.07)]

    static let swirlTurns = 1.75
    static let swirlR0 = 0.04, swirlR1 = 0.40, swirlW0 = 0.012, swirlW1 = 0.04
    static let swirlSteps = 36
    static let swirlDots: [(Double, Double, Double)] = [(-1.9, -0.18, 0.06), (-1.1, 0.22, 0.05), (1.1, -0.22, 0.05), (1.9, 0.18, 0.06)]

    static let bokehDots: [(Double, Double, Double)] = [(-2.0, 0.06, 0.4), (-0.9, -0.2, 0.22), (0, 0.02, 0.46), (1.1, -0.16, 0.28),
                                                         (2.1, 0.1, 0.36)]
    static let bokehShade: [(location: Double, argb: UInt32)] = [(0, 0x14FF_FFFF), (0.55, 0x0000_0000), (1, 0x2E00_0000)]
    var hasShade: Bool { motif == .bokeh || alt == .bokeh }

    static let treadBars: [(Double, Double, Double)] = [(-2.4, 0, .pi / 4), (-1.6, 0, -.pi / 4), (-0.8, 0, .pi / 4),
                                                         (0, 0, -.pi / 4), (0.8, 0, .pi / 4), (1.6, 0, -.pi / 4), (2.4, 0, .pi / 4)]
    static let treadLength = 0.62
    static let treadHalfWidth = 0.09

    struct Sub: Equatable { var start: (Double, Double); var segs: [[Double]]
        static func == (a: Sub, b: Sub) -> Bool { a.start == b.start && a.segs == b.segs }
    }

    static func shape(_ m: Motif) -> [Sub] {
        func pol(_ r: Double, _ a: Double) -> [Double] { [r * cos(a), r * sin(a)] }
        func rect(_ bx: Double, _ by: Double, _ ang: Double, _ len: Double, _ w: Double) -> Sub {
            let dx = cos(ang), dy = sin(ang), nx = -dy, ny = dx
            return Sub(start: (bx - nx * w, by - ny * w),
                       segs: [[bx + dx * len - nx * w, by + dy * len - ny * w], [bx + dx * len + nx * w, by + dy * len + ny * w],
                              [bx + nx * w, by + ny * w]])
        }
        func ell(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Sub {
            let k = 0.5523
            return Sub(start: (cx + rx, cy), segs: [
                [cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry],
                [cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy],
                [cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry],
                [cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy]])
        }
        func poly(_ q: [[Double]]) -> Sub { Sub(start: (q[0][0], q[0][1]), segs: Array(q.dropFirst())) }
        switch m {
        case .hearts, .flowers, .strings: return []
        case .pitch, .aquarium, .cafe: return []          // cảnh: ThemeScene vẽ trọn nền
        case .pixel:
            let c = 1.0 / 7, top = -3.0 / 7
            return Self.pixelRuns.map { r in
                let x0 = -0.5 + Double(r.x0) * c, x1 = -0.5 + Double(r.x1) * c
                let y0 = top + Double(r.row) * c, y1 = y0 + c
                return poly([[x0, y0], [x1, y0], [x1, y1], [x0, y1]])
            }
        case .waves:
            let w = 0.14
            return [Sub(start: (-0.5, 0), segs: [[-0.33, -0.3, -0.17, -0.3, 0, 0], [0.17, 0.3, 0.33, 0.3, 0.5, 0],
                                                 [0.5, w], [0.33, 0.3 + w, 0.17, 0.3 + w, 0, w],
                                                 [-0.17, -0.3 + w, -0.33, -0.3 + w, -0.5, w]])]
        case .neural:
            var out: [Sub] = []
            for (a, b) in Self.neuralLinks {
                let p = Self.neuralNodes[a], q = Self.neuralNodes[b]
                out.append(rect(p.0, p.1, atan2(q.1 - p.1, q.0 - p.0), hypot(q.0 - p.0, q.1 - p.1), Self.neuralLinkWidth))
            }
            for n in Self.neuralNodes { out.append(ell(n.0, n.1, n.2, n.2)) }
            for d in Self.neuralDots {
                out.append(Sub(start: (d.0 + d.2, d.1), segs: [[d.0, d.1 + d.2], [d.0 - d.2, d.1], [d.0, d.1 - d.2]]))
            }
            return out
        case .swirl:
            let span = Self.swirlTurns * 2 * .pi, n = Self.swirlSteps
            func edge(_ i: Int, _ sign: Double) -> [Double] {
                let u = Double(i) / Double(n), th = u * span
                let r = Self.swirlR0 + (Self.swirlR1 - Self.swirlR0) * u + sign * (Self.swirlW0 + (Self.swirlW1 - Self.swirlW0) * u)
                return pol(r, th)
            }
            let outer = (0...n).map { edge($0, 1) }, inner = (0...n).reversed().map { edge($0, -1) }
            var out = [Sub(start: (outer[0][0], outer[0][1]), segs: Array(outer.dropFirst()) + inner)]
            for d in Self.swirlDots {
                out.append(Sub(start: (d.0 + d.2, d.1), segs: [[d.0, d.1 + d.2], [d.0 - d.2, d.1], [d.0, d.1 - d.2]]))
            }
            return out
        case .bokeh:
            return Self.bokehDots.map { ell($0.0, $0.1, $0.2, $0.2) }
        case .treadplate:
            return Self.treadBars.map { b in
                let dx = cos(b.2), dy = sin(b.2), nx = -dy, ny = dx, l = Self.treadLength / 2, w = Self.treadHalfWidth
                return Sub(start: (b.0 + dx * l, b.1 + dy * l),
                           segs: [[b.0 + nx * w, b.1 + ny * w], [b.0 - dx * l, b.1 - dy * l], [b.0 - nx * w, b.1 - ny * w]])
            }
        case .bubbles:
            return [ell(-0.12, 0.14, 0.3, 0.3), ell(0.27, -0.2, 0.15, 0.15), ell(0.36, 0.26, 0.09, 0.09)]
        case .inlay:
            return [ell(0, 0, 0.22, 0.22)]
        case .starfield:
            let pts = (0..<8).map { k in pol(k % 2 == 0 ? 0.5 : 0.13, Double(k) * .pi / 4 - .pi / 2) }
            var out = [Sub(start: (pts[0][0], pts[0][1]), segs: Array(pts.dropFirst()))]
            for d in Self.starDots {
                out.append(Sub(start: (d.0 + d.2, d.1), segs: [[d.0, d.1 + d.2], [d.0 - d.2, d.1], [d.0, d.1 - d.2]]))
            }
            return out
        case .mai:
            return (0..<5).map { i in
                let a = Double(i) * 2 * .pi / 5 - .pi / 2
                return Sub(start: (0, 0), segs: [pol(0.74, a - 0.6) + pol(0.74, a + 0.6) + [0, 0]])
            }
        case .dao:
            return (0..<5).map { i in
                let a = Double(i) * 2 * .pi / 5 - .pi / 2
                return Sub(start: (0, 0), segs: [pol(0.5, a - 0.62) + pol(0.58, a - 0.28) + pol(0.4, a),
                                                 pol(0.58, a + 0.28) + pol(0.5, a + 0.62) + [0, 0]])
            }
        case .snowflake:
            var out: [Sub] = []
            for i in 0..<6 {
                let a = Double(i) * .pi / 3 - .pi / 2
                out.append(rect(0, 0, a, 0.48, 0.055))
                let b = pol(0.27, a)
                for sgn in [-1.0, 1.0] { out.append(rect(b[0], b[1], a + sgn * .pi / 3, 0.17, 0.045)) }
            }
            return out
        case .star:
            let pts = (0..<10).map { k in pol(k % 2 == 0 ? 0.5 : 0.21, Double(k) * .pi / 5 - .pi / 2) }
            return [Sub(start: (pts[0][0], pts[0][1]), segs: Array(pts.dropFirst()))]
        case .notes:
            let k = 0.5523, cx = -0.14, cy = 0.3, rx = 0.19, ry = 0.14
            let head = Sub(start: (cx + rx, cy), segs: [
                [cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry],
                [cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy],
                [cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry],
                [cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy]])
            let stem = Sub(start: (0.01, 0.3), segs: [[0.01, -0.48], [0.07, -0.48], [0.07, 0.3]])
            let flag = Sub(start: (0.07, -0.48), segs: [[0.1, -0.3, 0.38, -0.3, 0.3, -0.02], [0.3, -0.2, 0.18, -0.26, 0.07, -0.28]])
            return [head, stem, flag]
        case .lotus:
            let by = 0.28, up = -Double.pi / 2
            func petal(_ a: Double, _ r: Double, _ d: Double) -> Sub {
                Sub(start: (0, by), segs: [[r * cos(a - d), by + r * sin(a - d), r * cos(a + d), by + r * sin(a + d), 0, by]])
            }
            return [petal(up, 0.95, 0.3), petal(up - 0.5, 0.8, 0.3), petal(up + 0.5, 0.8, 0.3),
                    petal(up - 1.1, 0.6, 0.32), petal(up + 1.1, 0.6, 0.32),
                    Sub(start: (-0.38, by), segs: [[-0.15, by - 0.1, 0.15, by - 0.1, 0.38, by],
                                                   [0.15, by + 0.16, -0.15, by + 0.16, -0.38, by]])]
        case .lantern:
            return [poly([[-0.015, -0.5], [0.015, -0.5], [0.015, -0.36], [-0.015, -0.36]]),
                    poly([[-0.13, -0.38], [0.13, -0.38], [0.13, -0.27], [-0.13, -0.27]]),
                    ell(0, 0, 0.37, 0.3),
                    poly([[-0.13, 0.26], [0.13, 0.26], [0.13, 0.36], [-0.13, 0.36]]),
                    poly([[-0.03, 0.35], [0.03, 0.35], [0.07, 0.5], [-0.07, 0.5]])]
        case .moon:
            let rr = 0.44, r = 0.37, cx = 0.17, cy = -0.12
            let d = (cx * cx + cy * cy).squareRoot(), dir = atan2(cy, cx)
            let a = (rr * rr - r * r + d * d) / (2 * d)
            let al = acos(a / rr), ga = acos((d - a) / r)
            var q: [[Double]] = (0...24).map { pol(rr, dir + al + Double($0) / 24 * (2 * .pi - 2 * al)) }
            for i in 1..<16 {
                let t = dir + .pi + ga - Double(i) / 16 * 2 * ga
                q.append([cx + r * cos(t), cy + r * sin(t)])
            }
            return [poly(q)]
        case .pumpkin:
            return [ell(-0.2, 0.07, 0.22, 0.29), ell(0.2, 0.07, 0.22, 0.29), ell(0, 0.05, 0.23, 0.33),
                    poly([[-0.01, -0.45], [0.07, -0.42], [0.04, -0.24], [-0.04, -0.24]]),
                    Sub(start: (0.03, -0.31), segs: [[0.1, -0.45, 0.24, -0.44, 0.29, -0.36],
                                                     [0.21, -0.35, 0.11, -0.31, 0.03, -0.31]])]
        case .bat:
            return [ell(0, 0.04, 0.11, 0.17), ell(0, -0.14, 0.1, 0.1),
                    poly([[-0.09, -0.18], [-0.08, -0.3], [-0.02, -0.22]]),
                    poly([[0.02, -0.22], [0.08, -0.3], [0.09, -0.18]]),
                    Sub(start: (0.06, -0.08), segs: [[0.18, -0.22, 0.36, -0.24, 0.48, -0.12],
                                                     [0.44, -0.04, 0.4, -0.04, 0.36, 0.02],
                                                     [0.32, -0.04, 0.26, -0.02, 0.22, 0.06],
                                                     [0.18, 0, 0.12, 0.02, 0.08, 0.1]]),
                    Sub(start: (-0.08, 0.1), segs: [[-0.12, 0.02, -0.18, 0, -0.22, 0.06],
                                                    [-0.26, -0.02, -0.32, -0.04, -0.36, 0.02],
                                                    [-0.4, -0.04, -0.44, -0.04, -0.48, -0.12],
                                                    [-0.36, -0.24, -0.18, -0.22, -0.06, -0.08]])]
        }
    }
}

enum Soundhole {
    static let holeRatio = 0.34
    static let maxWidthRatio = 0.18
    static let holeAlpha = 0.55
    static let rings: [(radius: Double, width: Double)] = [(1.28, 0.12), (1.13, 0.06)]
    static func radius(width: Double, height: Double) -> Double { max(0, min(holeRatio * height, maxWidthRatio * width)) }
    static func outerExtent(width: Double, height: Double) -> Double {
        let r = radius(width: width, height: height)
        return rings.map { ($0.radius + $0.width / 2) * r }.max() ?? r
    }
}

enum ThemeExtras {
    static let soundOnKey = "keySound"
    static let soundStyleKey = "keySoundStyle"
    static let swipeTypingKey = "swipeTyping"

    struct Outcome: Equatable {
        var effect: String?
        var sound: String?
        var soundHint: Bool
        var swipeTrail: String? = nil
        var swipeSound: String? = nil
    }

    static func plan(_ st: KeyStyle, soundOn: Bool, effectAllowed: (String) -> Bool,
                     soundAllowed: (String) -> Bool, swipeOn: Bool = false, currentTrail: String? = nil,
                     swipeTrailAllowed: (String) -> Bool = { _ in false },
                     swipeSoundAllowed: (String) -> Bool = { _ in false }) -> Outcome {
        let e = st.effect.flatMap { effectAllowed($0) ? $0 : nil }
        let snd = st.sound.flatMap { soundAllowed($0) ? $0 : nil }
        var r = Outcome(effect: e, sound: snd, soundHint: snd != nil && !soundOn)
        guard swipeOn else { return r }
        if currentTrail != SwipeTrailStyle.theme.rawValue {
            r.swipeTrail = st.swipe.flatMap { swipeTrailAllowed($0) ? $0 : nil }
        }
        r.swipeSound = st.swipeSound.flatMap { swipeSoundAllowed($0) ? $0 : nil }
        return r
    }

    static func effectAllowed(_ id: String) -> Bool { KeyEffect(rawValue: id).map(KeyEffectGate.allows) ?? false }
    static func soundAllowed(_ id: String) -> Bool { KeySoundStyle.presetIDs.contains(id) }
    static func swipeTrailAllowed(_ id: String) -> Bool {
        guard let s = SwipeTrailStyle(rawValue: id), s != .theme else { return false }
        return SwipeTrailGate.allows(s)
    }
    static func swipeSoundAllowed(_ id: String) -> Bool {
        guard let s = SwipeSoundStyle(rawValue: id), SwipeSoundStyle.synthesized.contains(s) else { return false }
        return SwipeSoundGate.allows(s)
    }

    @discardableResult
    static func applyOnSelect(_ st: KeyStyle, to d: UserDefaults?) -> Outcome {
        let r = plan(st, soundOn: d?.bool(forKey: soundOnKey) ?? false, effectAllowed: effectAllowed, soundAllowed: soundAllowed,
                     swipeOn: d?.bool(forKey: swipeTypingKey) ?? false, currentTrail: d?.string(forKey: SwipeTrailStyle.key),
                     swipeTrailAllowed: swipeTrailAllowed, swipeSoundAllowed: swipeSoundAllowed)
        if let e = r.effect { d?.set(e, forKey: KeyEffect.key) }
        if let s = r.sound { d?.set(s, forKey: soundStyleKey) }
        if let t = r.swipeTrail { d?.set(t, forKey: SwipeTrailStyle.key) }
        if let s = r.swipeSound { d?.set(s, forKey: SwipeSoundStyle.key) }
        return r
    }

    static var hintText: String { L("Giao diện này có âm thanh riêng — bật Âm thanh phím để nghe.") }

    static func planBuddy(_ b: ThemeBuddy?, allowed: (BuddyCharacter) -> Bool) -> ThemeBuddy? {
        guard let b, let c = BuddyCharacter(rawValue: b.character), c != .off, allowed(c) else { return nil }
        return b
    }
    static func buddyAllowed(_ c: BuddyCharacter) -> Bool { BuddyGate.allows(c) && BuddyCharacter.offered.contains(c) }

    @discardableResult
    static func applyBuddyOnSelect(_ b: ThemeBuddy?, to d: UserDefaults?) -> ThemeBuddy? {
        guard let r = planBuddy(b, allowed: buddyAllowed) else { return nil }
        d?.set(r.character, forKey: BuddyCharacter.key)
        if let n = r.size { d?.set(n, forKey: BuddyPlacement.sizeKey) }
        return r
    }
}

enum ThemePicker {
    struct Section { let title: String; let themes: [KeyboardTheme] }
    static let interactiveOrder = ["nightclub", "ai", "trippy", "sea", "mole", "piano", "space", "rgb", "tet", "tetMai", "guitar",
                                   "drift", "mo", "stainedGlass", "football", "aquarium", "cafe", "zodiac", "pride", "gym"]

    static func groups(_ all: [KeyboardTheme]) -> (free: [KeyboardTheme], interactive: [KeyboardTheme], rest: [KeyboardTheme]) {
        let free = all.filter { !$0.isPlus }
        let tagged = all.filter { $0.isPlus && $0.isInteractive }
        func rank(_ t: KeyboardTheme) -> Int { interactiveOrder.firstIndex(of: t.rawValue) ?? interactiveOrder.count }
        let interactive = tagged.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        let rest = all.filter { $0.isPlus && !$0.isInteractive }
        return (free, interactive, rest)
    }
    static func ordered(_ all: [KeyboardTheme] = KeyboardTheme.allCases) -> [KeyboardTheme] {
        let g = groups(all)
        return g.free + g.interactive + g.rest
    }

    static var sections: [Section] {
        let g = groups(KeyboardTheme.allCases)
        return [Section(title: LK("Miễn phí"), themes: g.free),
                Section(title: LK("Tương tác"), themes: g.interactive),
                Section(title: "Plus", themes: g.rest)].filter { !$0.themes.isEmpty }
    }

    static func badge(_ t: KeyboardTheme) -> String? { t.isInteractive ? L("Tương tác") : nil }
    static func badge(custom spec: ThemeSpec) -> String? { spec.isInteractive ? L("Tương tác") : nil }
    static func select(_ t: KeyboardTheme, in s: ThemeSettings) -> ThemeSettings? {
        guard ThemeGate.allows(t) else { return nil }
        var n = s
        n.select(t)
        return n
    }
    static func select(custom spec: ThemeSpec, in s: ThemeSettings) -> ThemeSettings? {
        guard ThemeGate.allowsCustom else { return nil }
        var n = s
        n.select(custom: spec)
        return n
    }

    enum Tap: Equatable { case select(ThemeSettings), openPlus }
    static func tap(_ t: KeyboardTheme, in s: ThemeSettings) -> Tap {
        select(t, in: s).map(Tap.select) ?? .openPlus
    }
}

enum ThemeGate {
    static func allows(_ theme: KeyboardTheme) -> Bool {
        !theme.isPlus || PlusGate.isUnlocked(.premiumThemes)
    }
    static var allowsWallpaper: Bool { PlusGate.isUnlocked(.premiumThemes) }
}

struct ThemeSettings: Equatable {
    static let themeKey = "keyboardTheme"
    static let wallpaperKey = "wallpaperEnabled"
    static let dimKey = "wallpaperDim"        // % lớp phủ 0…80
    static let blurKey = "wallpaperBlur"      // bán kính mờ 0…20 (app áp khi lưu ảnh)
    static let versionKey = "wallpaperVersion" // đổi mỗi lần lưu ảnh → vứt cache
    static let cropKey = "wallpaperCrop"      // "x,y,w,h" chuẩn hoá theo ảnh gốc; thiếu = cắt giữa

    var theme: KeyboardTheme = .system
    var custom: ThemeSpec?
    var wallpaper = false
    var dim = 30
    var blur = 0
    var version: Double = 0
    var crop: WallpaperCrop?
    var keyboardTransparency = 0
    var labelTransparency = 0
    var systemBackdropThemes: Set<KeyboardTheme> = []
    var keyStyles: [String: KeyStyle] = [:]
    var variantChoice = ThemeVariantChoice()

    var themeId: String { custom?.id ?? theme.rawValue }

    var keyStyle: KeyStyle {
        get { keyStyles[themeId] ?? .default }
        set { keyStyles[themeId] = newValue.isDefault ? nil : newValue }
    }
    func style(for t: KeyboardTheme) -> KeyStyle { keyStyles[t.rawValue] ?? .default }
    mutating func setStyle(_ st: KeyStyle, for t: KeyboardTheme) {
        keyStyles[t.rawValue] = st.isDefault ? nil : st
    }

    mutating func select(_ t: KeyboardTheme) { theme = t; custom = nil }
    var selectedSpec: ThemeSpec? { custom ?? theme.spec }
    mutating func select(custom spec: ThemeSpec) { theme = .system; custom = spec }

    func resetToDefaults() -> ThemeSettings {
        var s = ThemeSettings()
        s.version = version
        s.crop = crop
        s.variantChoice = variantChoice
        return s
    }
    var isDefault: Bool { self == resetToDefaults() }

    static func load(_ d: UserDefaults?) -> ThemeSettings {
        var s = ThemeSettings()
        guard let d else { return s }
        let m = KeyStyleStore.migrate(theme: d.string(forKey: themeKey),
                                      styles: KeyStyleStore.parse(d.string(forKey: KeyStyleStore.key)),
                                      legacy: KeyStyleStore.loadLegacy(d))
        if let raw = m.theme {
            if let t = KeyboardTheme(rawValue: raw) { s.theme = t }
            else if KeyStyleStore.validId(raw) {
                s.custom = CustomThemeStore.active(d.string(forKey: CustomThemeStore.activeKey), id: raw)
            }
        }
        s.keyStyles = m.styles
        s.wallpaper = d.bool(forKey: wallpaperKey)
        if d.object(forKey: dimKey) != nil { s.dim = max(0, min(80, d.integer(forKey: dimKey))) }
        s.blur = max(0, min(20, d.integer(forKey: blurKey)))
        s.version = d.double(forKey: versionKey)
        s.crop = WallpaperCrop(serialized: d.string(forKey: cropKey))
        s.keyboardTransparency = KeyboardTransparency.clamp(d.integer(forKey: KeyboardTransparency.keyboardKey))
        s.labelTransparency = KeyboardTransparency.clamp(d.integer(forKey: KeyboardTransparency.labelKey))
        for t in KeyboardTheme.allCases {
            if let k = t.systemBackdropKey, d.bool(forKey: k) { s.systemBackdropThemes.insert(t) }
        }
        s.variantChoice = ThemeVariantChoice.load(d)
        return s
    }

    @discardableResult
    static func migrateStored(_ d: UserDefaults?) -> Bool {
        guard let d, KeyStyleStore.needsMigration(theme: d.string(forKey: themeKey),
                                                  hasLegacy: KeyStyleStore.hasLegacy(d)) else { return false }
        load(d).save(d)
        return true
    }

    func save(_ d: UserDefaults?) {
        d?.set(themeId, forKey: Self.themeKey)
        if let custom { d?.set(custom.canonical, forKey: CustomThemeStore.activeKey) }
        else { d?.removeObject(forKey: CustomThemeStore.activeKey) }
        d?.set(wallpaper, forKey: Self.wallpaperKey)
        d?.set(dim, forKey: Self.dimKey)
        d?.set(blur, forKey: Self.blurKey)
        d?.set(version, forKey: Self.versionKey)
        if let crop { d?.set(crop.serialized, forKey: Self.cropKey) } else { d?.removeObject(forKey: Self.cropKey) }
        d?.set(keyboardTransparency, forKey: KeyboardTransparency.keyboardKey)
        d?.set(labelTransparency, forKey: KeyboardTransparency.labelKey)
        for t in KeyboardTheme.allCases {
            if let k = t.systemBackdropKey { d?.set(systemBackdropThemes.contains(t), forKey: k) }
        }
        let styles = KeyStyleStore.serialize(keyStyles)
        if styles != KeyStyleStore.empty || d?.object(forKey: KeyStyleStore.key) != nil {
            d?.set(styles, forKey: KeyStyleStore.key)
        }
        KeyStyleStore.removeLegacy(d)
        variantChoice.save(d)
        // Báo bàn phím đang mở nạp lại giao diện ngay.
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(Self.changedNotification as CFString), nil, nil, true)
    }

    static let changedNotification = "com.vstar.keyk.theme-changed"

    var effectiveTheme: KeyboardTheme { ThemeGate.allows(theme) ? theme : .system }
    var effectiveCustom: ThemeSpec? { ThemeGate.allowsCustom ? custom : nil }
    var effectiveKeyStyle: KeyStyle {
        if let c = effectiveCustom { return effectiveStyle(id: c.id ?? "", typography: c.typography) }
        return effectiveStyle(for: effectiveTheme)
    }
    func effectiveStyle(for t: KeyboardTheme) -> KeyStyle {
        effectiveStyle(id: t.rawValue, typography: t.spec?.typography)
    }
    func effectiveStyle(id: String, typography: KeyStyle?) -> KeyStyle {
        var s = ThemeGate.allowsAdvanced ? (keyStyles[id] ?? .default) : .default
        if let t = typography {
            let userSystemFont = s.font != .standard && s.assets.font == nil
            if s.corner == nil { s.corner = t.corner }
            if s.fontScale == nil { s.fontScale = t.fontScale }
            if s.font == .standard { s.font = t.font }
            if s.weight == .regular { s.weight = t.weight }
            if s.sound == nil { s.sound = t.sound }
            if s.effect == nil { s.effect = t.effect }
            if s.swipe == nil { s.swipe = t.swipe }
            if s.swipeSound == nil { s.swipeSound = t.swipeSound }
            if s.game == nil { s.game = t.game }
            if s.keyShape == nil { s.keyShape = t.keyShape }
            if s.photoFx == nil { s.photoFx = t.photoFx }
            if s.keyMotion == nil { s.keyMotion = t.keyMotion }
            s.assets = s.assets.merged(over: t.assets)
            if userSystemFont { s.assets.font = nil }
            if s.assets.font != nil { s.font = .standard }
        }
        return s
    }

    static func styled(_ base: KeyboardPalette, style st: KeyStyle, systemDark: Bool, backdrop: Bool) -> KeyboardPalette {
        var p = st.applyPatch(to: base, dark: systemDark)
        if backdrop { p = p.onSystemBackdrop(systemDark: systemDark) }
        p = st.applyColors(to: p)
        p.keyLabelPinned = st.labelColor != nil || p.keyLabelPinned
        return st.applyAccent(to: p)
    }

    func cardPalette(for t: KeyboardTheme, systemDark: Bool, now: Date? = Date()) -> KeyboardPalette {
        let base = now.map { t.palette(systemDark: systemDark, at: $0, choice: variantChoice) } ?? t.palette(systemDark: systemDark)
        return Self.styled(base, style: effectiveStyle(for: t), systemDark: systemDark, backdrop: false)
    }
    func cardPalette(custom c: ThemeSpec, systemDark: Bool, now: Date? = Date()) -> KeyboardPalette {
        let base = now.map { c.palette(dark: systemDark, at: $0, choice: variantChoice) } ?? c.palette(dark: systemDark)
        return Self.styled(base, style: effectiveStyle(id: c.id ?? "", typography: c.typography),
                           systemDark: systemDark, backdrop: false)
    }

    func exportSpec(for t: KeyboardTheme) -> ThemeSpec {
        let st = effectiveStyle(for: t)
        var s = ThemeSpec.export(id: t.rawValue, nameVi: t.spec?.nameVi ?? (t == .glass ? "Kính" : "Hệ thống"),
                                 nameEn: t.spec?.nameEn ?? (t == .glass ? "Glass" : "System"),
                                 light: cardPalette(for: t, systemDark: false, now: nil),
                                 dark: cardPalette(for: t, systemDark: true, now: nil), style: st)
        s.schedule = t.spec?.schedule   // lịch theo giờ đi nguyên (bản vá không có "schedule")
        s.tags = t.spec?.tags           // nhãn + bạn đồng hành đi nguyên (bản vá không có)
        s.buddy = t.spec?.buddy
        s.variant = t.spec?.variant
        s.particles = t.spec?.particles   // hạt / từ khoá tự tạo đi nguyên (bản vá không có)
        s.keywords = t.spec?.keywords
        return s
    }
    func exportSpec(custom c: ThemeSpec) -> ThemeSpec {
        let st = effectiveStyle(id: c.id ?? "", typography: c.typography)
        var s = ThemeSpec.export(id: c.id, nameVi: c.nameVi, nameEn: c.nameEn,
                                 light: cardPalette(custom: c, systemDark: false, now: nil),
                                 dark: cardPalette(custom: c, systemDark: true, now: nil), style: st)
        s.schedule = c.schedule
        s.tags = c.tags
        s.buddy = c.buddy
        s.variant = c.variant
        s.particles = c.particles
        s.keywords = c.keywords
        return s
    }
    func wallpaperActive(fileExists: Bool) -> Bool {
        wallpaper && fileExists && ThemeGate.allowsWallpaper
    }

    func clearBackground(systemDark: Bool, wallpaperActive: Bool) -> Bool {
        !wallpaperActive && palette(systemDark: systemDark, wallpaperActive: false).background == nil
    }

    var usesSystemBackdrop: Bool {
        effectiveCustom == nil && effectiveTheme.hasOwnBackground && systemBackdropThemes.contains(effectiveTheme)
    }

    func palette(systemDark: Bool, wallpaperActive: Bool, now: Date = Date()) -> KeyboardPalette {
        let base = effectiveCustom?.palette(dark: systemDark, at: now, choice: variantChoice)
            ?? effectiveTheme.palette(systemDark: systemDark, at: now, choice: variantChoice)
        let p = Self.styled(base, style: effectiveKeyStyle, systemDark: systemDark,
                            backdrop: usesSystemBackdrop && !wallpaperActive)
        return (wallpaperActive ? p.overWallpaper() : p)
            .withTransparency(keyboard: keyboardTransparency, labels: labelTransparency,
                              systemDark: systemDark, wallpaper: wallpaperActive)
    }
}

enum KeyLabelFont: String, CaseIterable {
    case standard = "default"
    case rounded, serif, mono, condensed
    case pixel

    var title: String {
        switch self {
        case .standard: return L("Mặc định")
        case .rounded: return L("Tròn")
        case .serif: return L("Có chân")
        case .mono: return L("Đơn cách")
        case .condensed: return L("Hẹp")
        case .pixel: return L("Điểm ảnh")
        }
    }
}

enum KeyLabelWeight: String, CaseIterable {
    case light, regular, medium, bold, heavy

    var title: String {
        switch self {
        case .light: return L("Mỏng")
        case .regular: return L("Thường")
        case .medium: return L("Vừa")
        case .bold: return L("Đậm")
        case .heavy: return L("Rất đậm")
        }
    }
    var uiWeight: UIFont.Weight {
        switch self {
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }
}

struct KeyStyle: Equatable {
    static let labelColorKey = "keyLabelColor"     // 0xRRGGBB; -1 = theo theme
    static let fillColorKey = "keyFillColor"       // 0xRRGGBB; -1 = theo theme
    static let cornerKey = "keyCornerRadius"       // 0…100 (% nửa cạnh ngắn); -1 = mặc định
    static let fontScaleKey = "keyFontScale"       // 80…150 (%); 0 = mặc định
    static let fontKey = "keyLabelFont"            // KeyLabelFont.rawValue
    static let weightKey = "keyLabelWeight"        // KeyLabelWeight.rawValue
    static let fontScaleMin = 80, fontScaleMax = 150

    var labelColor: UInt32? = nil
    var fillColor: UInt32? = nil
    var accentColor: UInt32? = nil
    var corner: Int?
    var fontScale: Int?
    var font: KeyLabelFont = .standard
    var weight: KeyLabelWeight = .regular
    var light = ThemeSlots()
    var dark = ThemeSlots()
    var assets = ThemeAssetSpec()
    var sound: String? = nil
    var effect: String? = nil
    var swipe: String? = nil
    var swipeSound: String? = nil
    var game: String? = nil
    var keyShape: String? = nil
    var photoFx: String? = nil
    var keyMotion: String? = nil

    var borderColor: UInt32? {
        get { (light.border ?? dark.border).map { $0 & 0xFFFFFF } }
        set {
            let v = newValue.map { 0xFF00_0000 | ($0 & 0xFFFFFF) }
            light.border = v
            dark.border = v
        }
    }

    static func borderLocked(_ p: KeyboardPalette, assets: ThemeAssetSpec) -> Bool {
        p.rainbowBorder || p.auroraBorder || p.hueFlow || !assets.keys.isEmpty
    }

    static let `default` = KeyStyle()
    var isDefault: Bool { self == .default }
    var customizesLabels: Bool { font != .standard || weight != .regular || fontScale != nil || assets.font != nil }
    var labelScale: CGFloat { CGFloat(fontScale ?? 100) / 100 }

    static func parseColor(_ v: Int?) -> UInt32? {
        guard let v, v >= 0, v <= 0xFFFFFF else { return nil }
        return UInt32(v)
    }
    static func parseCorner(_ v: Int?) -> Int? {
        guard let v, v >= 0 else { return nil }
        return min(v, 100)
    }
    static func parseFontScale(_ v: Int?) -> Int? {
        guard let v, v > 0 else { return nil }
        return min(max(v, fontScaleMin), fontScaleMax)
    }

    static func cornerRadius(percent: Int?, size: CGSize, fallback: CGFloat) -> CGFloat {
        guard let p = percent else { return fallback }
        let half = max(0, min(size.width, size.height)) / 2
        return half * CGFloat(min(max(p, 0), 100)) / 100
    }

    func applyColors(to p: KeyboardPalette) -> KeyboardPalette {
        guard labelColor != nil || fillColor != nil else { return p }
        var q = p
        q.surfaceDark = p.surfaceDark ?? p.isDark   // thanh gợi ý / emoji giữ tông nền cũ
        if let f = fillColor {
            let c = RGBA(hex: f)
            q.keyFill = c
            let toward: RGBA = c.luminance > 0.4 ? .black : .white
            q.specialFill = toward.alpha(0.18).over(c)
            q.balloon = c
            q.functionFill = nil      // màu người dùng chọn phủ MỌI phím
        }
        if let l = labelColor {
            q.ink = RGBA(hex: l)
            q.functionInk = nil       // chữ người dùng chọn: mọi phím cùng màu
        } else {
            let sys = KeyboardTransparency.systemBackdrop(dark: p.isDark)
            let behind = p.background?.over(sys) ?? sys
            q.ink = KeyboardTransparency.readable(p.ink, on: q.keyFill.over(behind))
            q.functionInk = p.functionInk.map { KeyboardTransparency.readable($0, on: q.fnFill.over(behind)) }
        }
        if RGBA.contrast(q.ink, q.balloon.over(.white)) < KeyboardTransparency.minLabelContrast {
            q.balloon = q.ink.luminance > 0.5 ? RGBA(hex: 0x3A3A3C) : .white
        }
        q.isDark = q.ink.luminance > 0.5
        return q
    }

    func applyAccent(to p: KeyboardPalette) -> KeyboardPalette {
        guard let a = accentColor else { return p }
        let c = RGBA(hex: a)
        var q = p
        q.accent = c
        q.accentInk = Self.accentInk(p.accentInk, on: c)
        q.trail = c.alpha(0.6)
        q.accentShift = true
        if p.functionInk != nil {
            let sys = KeyboardTransparency.systemBackdrop(dark: p.surfaceDark ?? p.isDark)
            let behind = p.background?.over(sys) ?? sys
            q.functionInk = KeyboardTransparency.readable(c, on: p.fnFill.over(behind))
        }
        return q
    }

    static func accentInk(_ themeInk: RGBA, on accent: RGBA) -> RGBA {
        KeyboardTransparency.readable(themeInk, on: accent)
    }

    func applyPatch(to p: KeyboardPalette, dark d: Bool) -> KeyboardPalette {
        let s = d ? dark : light
        guard !s.isEmpty else { return p }
        let c = ThemeColorCode.rgba
        var q = p
        if let v = s.bg { q.background = c(v); q.background2 = nil }   // nền vá = nền phẳng (bỏ gradient)
        if let v = s.bg2, q.background != nil { q.background2 = c(v) }
        if let v = s.key { q.keyFill = c(v); q.balloon = c(v) }
        if let v = s.special { q.specialFill = c(v) }
        if let v = s.ink { q.ink = c(v); q.barInk = c(v); q.isDark = c(v).luminance > 0.5 }
        if let v = s.accent {
            q.accent = c(v)
            q.trail = c(v).alpha(0.6)
            q.accentInk = ThemeSpec.autoAccentInk(c(v))
            q.accentShift = true
        }
        if let v = s.accentInk { q.accentInk = c(v) }
        if let v = s.border { q.keyBorder = v >> 24 == 0 ? nil : c(v) }
        if let v = s.fn { q.functionFill = c(v) }
        if let v = s.fnInk { q.functionInk = c(v) }
        if let v = s.balloon { q.balloon = c(v) }
        if let v = s.trail { q.trail = c(v) }
        if let dc = s.deco {
            q.decoration = dc.motif.map { KeyboardDecoration(motif: $0, color: c(dc.color), density: dc.density, alt: dc.alt) }
        }
        if let fx = s.borderFx {
            q.rainbowBorder = fx == ThemeSlots.rainbow; q.auroraBorder = fx == ThemeSlots.aurora; q.hueFlow = fx == ThemeSlots.hueflow
        }
        if let sd = s.spaceDeco { q.spaceSoundhole = sd == ThemeSlots.soundhole }
        return q
    }

    static func fromEdited(_ edited: ThemeSpec, baseLight: ThemeSlots, baseDark: ThemeSlots) -> (style: KeyStyle, lostBg: Bool) {
        let l = edited.slots(dark: false).patch(from: baseLight)
        let d = edited.slots(dark: true).patch(from: baseDark)
        var st = KeyStyle()
        st.light = l.patch
        st.dark = d.patch
        st.corner = edited.corner
        st.fontScale = edited.fontScale
        st.font = edited.font ?? .standard
        st.weight = edited.weight ?? .regular
        st.assets = edited.assets
        st.sound = edited.sound
        st.effect = edited.effect
        st.swipe = edited.swipe
        st.swipeSound = edited.swipeSound
        st.game = edited.game
        st.keyShape = edited.keyShape
        st.photoFx = edited.photoFx
        st.keyMotion = edited.keyMotion
        return (st, l.lostBg || d.lostBg)
    }
}

enum KeyStyleStore {
    static let key = "keyStyles"
    static let empty = "{}"
    static let pureWhiteAccent: UInt32 = 0xD6336C
    static let removedPureWhite = "pureWhite"
    static let legacyKeys = [KeyStyle.labelColorKey, KeyStyle.fillColorKey, KeyStyle.cornerKey,
                             KeyStyle.fontScaleKey, KeyStyle.fontKey, KeyStyle.weightKey]
    static let removedBackdropKey = "systemBackdropPureWhite"

    static func validId(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.count <= 40 && s.utf8.allSatisfy {
            ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x5F || $0 == 0x2D
        }
    }

    static let limits: StrictJSON.Limits = {
        var l = StrictJSON.Limits()
        l.maxBytes = 512 * 1024
        l.maxMembers = 128
        return l
    }()

    static func parse(_ raw: String?) -> [String: KeyStyle] {
        guard let raw, raw != empty, case .success(.object(let m)) = StrictJSON.parse(raw, limits: limits) else { return [:] }
        var out: [String: KeyStyle] = [:]
        for (id, v) in m where validId(id) {
            if let st = ThemeSpecParser.override(from: v), !st.isDefault { out[id] = st }
        }
        return out
    }

    static func json(_ st: KeyStyle) -> StrictJSON {
        var f: [(String, StrictJSON)] = []
        func rgb(_ v: UInt32) -> StrictJSON { .string(ThemeColorCode.format(0xFF00_0000 | (v & 0xFFFFFF))) }
        if let v = st.labelColor { f.append(("label", rgb(v))) }
        if let v = st.fillColor { f.append(("fill", rgb(v))) }
        if let v = st.accentColor { f.append(("accent", rgb(v))) }
        if let v = st.corner { f.append(("corner", .int(v))) }
        if let v = st.fontScale { f.append(("fontScale", .int(v))) }
        if st.font != .standard, st.assets.font == nil { f.append(("font", .string(st.font.rawValue))) }
        if let fa = st.assets.font { f.append(("font", ThemeSpec.json(fa))) }
        if st.weight != .regular { f.append(("weight", .string(st.weight.rawValue))) }
        ThemeSpec.appendImages(st.assets, to: &f)
        if let v = st.sound { f.append(("sound", .string(v))) }
        if let v = st.effect { f.append(("effect", .string(v))) }
        if let v = st.swipe { f.append(("swipe", .string(v))) }
        if let v = st.swipeSound { f.append(("swipeSound", .string(v))) }
        if let v = st.game { f.append(("game", .string(v))) }
        if let v = st.keyShape { f.append(("keyShape", .string(v))) }
        if let v = st.photoFx { f.append(("photoFx", .string(v))) }
        if let v = st.keyMotion { f.append(("keyMotion", .string(v))) }
        if !st.light.isEmpty { f.append(("light", ThemeSpec.json(st.light))) }
        if !st.dark.isEmpty { f.append(("dark", ThemeSpec.json(st.dark))) }
        return .object(f)
    }

    static func serialize(_ m: [String: KeyStyle]) -> String {
        StrictJSON.object(m.compactMap { id, st in validId(id) && !st.isDefault ? (id, json(st)) : nil }).canonical
    }

    static func normalize(_ raw: String) -> String? {
        guard case .success(.object) = StrictJSON.parse(raw, limits: limits) else { return nil }
        return serialize(parse(raw))
    }

    static func hasLegacy(_ d: UserDefaults) -> Bool { legacyKeys.contains { d.object(forKey: $0) != nil } }

    static func loadLegacy(_ d: UserDefaults) -> KeyStyle? {
        guard hasLegacy(d) else { return nil }
        func int(_ k: String) -> Int? { (d.object(forKey: k) as? NSNumber)?.intValue }
        var s = KeyStyle()
        s.labelColor = KeyStyle.parseColor(int(KeyStyle.labelColorKey))
        s.fillColor = KeyStyle.parseColor(int(KeyStyle.fillColorKey))
        s.corner = KeyStyle.parseCorner(int(KeyStyle.cornerKey))
        s.fontScale = KeyStyle.parseFontScale(int(KeyStyle.fontScaleKey))
        s.font = d.string(forKey: KeyStyle.fontKey).flatMap(KeyLabelFont.init(rawValue:)) ?? .standard
        s.weight = d.string(forKey: KeyStyle.weightKey).flatMap(KeyLabelWeight.init(rawValue:)) ?? .regular
        return s
    }

    static func removeLegacy(_ d: UserDefaults?) {
        for k in legacyKeys { d?.removeObject(forKey: k) }
        d?.removeObject(forKey: removedBackdropKey)
    }

    static func needsMigration(theme: String?, hasLegacy: Bool) -> Bool {
        hasLegacy || theme == removedPureWhite
    }

    static func migrate(theme: String?, styles: [String: KeyStyle], legacy: KeyStyle?)
        -> (theme: String?, styles: [String: KeyStyle]) {
        let sys = KeyboardTheme.system.rawValue
        var t = theme, m = styles
        let fromPureWhite = t == removedPureWhite
        if fromPureWhite { t = sys }
        if let legacy, !legacy.isDefault {
            let id = t.flatMap(KeyboardTheme.init(rawValue:))?.rawValue ?? sys
            if m[id] == nil { m[id] = legacy }
        }
        if fromPureWhite {
            var st = m[sys] ?? .default
            if st.accentColor == nil { st.accentColor = pureWhiteAccent; m[sys] = st }
        }
        m[removedPureWhite] = nil
        return (t, m)
    }
}

struct KeyLabelEm: Equatable {
    var width: CGFloat
    var ascent: CGFloat
    var descent: CGFloat
    var lineAscender: CGFloat
    var lineDescender: CGFloat
    var inkHeight: CGFloat { ascent + descent }

    static let keySample = "WMĐÂĂÊÔƠƯgjpqy"
    static let stackedSample = "ỄẪỖẰẲỮỂgjpqyỵỹ"

    static func measure(_ font: UIFont, sample: String) -> KeyLabelEm {
        let s = font.pointSize
        guard s > 0 else { return KeyLabelEm(width: 0, ascent: 0, descent: 0, lineAscender: 0, lineDescender: 0) }
        var maxW: CGFloat = 0, top: CGFloat = 0, bottom: CGFloat = 0
        for ch in sample {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(ch), attributes: [.font: font]))
            let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            maxW = max(maxW, ink.maxX, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
            top = max(top, ink.maxY)
            bottom = max(bottom, -ink.minY)
        }
        return KeyLabelEm(width: maxW / s, ascent: top / s, descent: bottom / s,
                          lineAscender: font.ascender / s, lineDescender: -font.descender / s)
    }
}

enum KeyLabelFit {
    static let sidePad: CGFloat = 3
    static let vPad: CGFloat = 1

    static func size(want: CGFloat, em: KeyLabelEm, keyWidth: CGFloat, keyHeight: CGFloat) -> CGFloat {
        var s = want
        if em.width > 0, keyWidth > 0 { s = min(s, (keyWidth - 2 * sidePad) / em.width * 0.98) }
        if em.inkHeight > 0, keyHeight > 0 { s = min(s, (keyHeight - 2 * vPad) / em.inkHeight) }
        return max(s, 1)
    }

    static func baseline(preferred: CGFloat, size: CGFloat, em: KeyLabelEm, keyHeight: CGFloat) -> CGFloat {
        let lo = vPad + em.ascent * size, hi = keyHeight - vPad - em.descent * size
        guard lo <= hi else { return (lo + hi) / 2 }
        return min(max(preferred, lo), hi)
    }

    static func centeredSize(want: CGFloat, em: KeyLabelEm, height: CGFloat) -> CGFloat {
        let line = em.lineAscender + em.lineDescender
        let over = max(0, em.ascent - em.lineAscender, em.descent - em.lineDescender)
        let need = line + 2 * over
        guard need > 0, height > 0 else { return want }
        return max(1, min(want, height / need))
    }
}

final class KeyLabelFonts {
    let font: KeyLabelFont
    let weight: KeyLabelWeight
    let scale: CGFloat
    let active: Bool
    private let compact: UIFontDescriptor?
    let custom: CTFontDescriptor?
    private var cache: [CGFloat: UIFont] = [:]
    private var emCache: [String: KeyLabelEm] = [:]

    init(style: KeyStyle, compact: UIFontDescriptor?, custom: CTFontDescriptor? = nil) {
        font = style.font; weight = style.weight; scale = style.labelScale
        active = style.customizesLabels
        self.compact = compact
        self.custom = custom
    }

    func sameCustom(_ d: CTFontDescriptor?) -> Bool {
        switch (custom, d) {
        case (nil, nil): return true
        case let (a?, b?): return a === b
        default: return false
        }
    }

    private func makeFont(size: CGFloat) -> UIFont {
        if let custom { return CTFontCreateWithFontDescriptor(custom, size, nil) as UIFont }
        return Self.make(font, weight, size: size, compact: compact)
    }

    func font(size: CGFloat) -> UIFont {
        if let f = cache[size] { return f }
        let f = makeFont(size: size)
        if cache.count > 64 { cache.removeAll() }
        cache[size] = f
        return f
    }

    static func make(_ design: KeyLabelFont, _ weight: KeyLabelWeight, size: CGFloat,
                     compact: UIFontDescriptor?) -> UIFont {
        let w = weight.uiWeight
        switch design {
        case .standard:
            guard let c = compact else { return .systemFont(ofSize: size, weight: w) }
            if weight == .regular { return UIFont(descriptor: c, size: size) }
            let d = c.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: w]])
            return UIFont(descriptor: d, size: size)
        case .rounded, .serif, .mono:
            let sd: UIFontDescriptor.SystemDesign = design == .rounded ? .rounded : design == .serif ? .serif : .monospaced
            let base = UIFont.systemFont(ofSize: size, weight: w)
            return base.fontDescriptor.withDesign(sd).map { UIFont(descriptor: $0, size: size) } ?? base
        case .condensed:
            return .systemFont(ofSize: size, weight: w, width: .condensed)
        case .pixel:
            guard let d = PixelFont.descriptor else { return make(.mono, .bold, size: size, compact: compact) }
            return CTFontCreateWithFontDescriptor(d, size, nil) as UIFont
        }
    }

    static func previewFont(_ style: KeyStyle, custom: CTFontDescriptor?, size: CGFloat) -> UIFont? {
        guard style.customizesLabels else { return nil }
        if style.assets.font != nil, let custom { return CTFontCreateWithFontDescriptor(custom, size, nil) as UIFont }
        return make(style.font, style.weight, size: size, compact: nil)
    }

    func em(_ sample: String) -> KeyLabelEm {
        if let e = emCache[sample] { return e }
        let e = KeyLabelEm.measure(makeFont(size: 24), sample: sample)
        emCache[sample] = e
        return e
    }
}

enum PixelFont {
    static let fileName = "Tiny5-Regular"
    static var url: URL? { VTBundleResource.url(fileName, "ttf", anchor: KeyLabelFonts.self) }
    static let descriptor: CTFontDescriptor? = url.flatMap {
        (CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor])?.first
    }
}

extension ThemeGate {
    static var allowsAdvanced: Bool { PlusGate.isUnlocked(.premiumThemes) }
    static var allowsCustom: Bool { PlusGate.isUnlocked(.premiumThemes) }
}
