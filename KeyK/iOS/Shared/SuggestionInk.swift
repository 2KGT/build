import Foundation

enum SuggestionInk: String, CaseIterable {
    case muted, bright

    static let key = "suggestionInk"
    static let defaultValue: SuggestionInk = .muted

    static func parse(_ raw: Any?) -> SuggestionInk {
        (raw as? String).flatMap(SuggestionInk.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SuggestionInk { parse(d?.object(forKey: key)) }

    static let mutedAlpha = 0.6
    static let stockLight = RGBA(r: 60 / 255, g: 60 / 255, b: 67 / 255)
    static let stockDark = RGBA(r: 235 / 255, g: 235 / 255, b: 245 / 255)
    static let minContrast = 3.0

    static func color(barInk: RGBA, behind: RGBA, mode: SuggestionInk) -> RGBA {
        guard mode == .muted else { return barInk }
        let tint = stockTint(for: barInk) ?? RGBA(r: barInk.r, g: barInk.g, b: barInk.b)
        var a = mutedAlpha
        while a < 1, RGBA.contrast(tint.alpha(a * barInk.a).over(behind), behind) < minContrast { a += 0.05 }
        let muted = tint.alpha(min(a, 1) * barInk.a)
        return RGBA.contrast(muted.over(behind), behind) >= minContrast ? muted : barInk
    }

    static func stockTint(for ink: RGBA) -> RGBA? {
        let eps = 0.002
        if abs(ink.r) < eps, abs(ink.g) < eps, abs(ink.b) < eps { return stockLight }
        if abs(ink.r - 1) < eps, abs(ink.g - 1) < eps, abs(ink.b - 1) < eps { return stockDark }
        return nil
    }

    static func behindBar(_ p: KeyboardPalette, systemDark: Bool, wallpaper: Bool) -> RGBA {
        let sys = KeyboardTransparency.systemBackdrop(dark: systemDark)
        return (wallpaper ? p.wallpaperOverlay : p.background)?.over(sys) ?? sys
    }
}
