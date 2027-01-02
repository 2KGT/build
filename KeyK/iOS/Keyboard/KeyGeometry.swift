import CoreGraphics
import Foundation

enum KeyGeometry {
    static func sideMargin(pad: Bool) -> CGFloat { pad ? 3 : 6.5 }
    static let rowGap: CGFloat = 10
    static let numberKeyRatio: CGFloat = 0.8
    static let numberRowFullHeightKey = "numberRowFullHeight"
    static func numberKeyRatio(fullHeight: Bool) -> CGFloat { fullHeight ? 1 : numberKeyRatio }
    static func numberRowHeight(unit: CGFloat, gap: CGFloat = rowGap, fullHeight: Bool = false) -> CGFloat {
        gap + numberKeyRatio(fullHeight: fullHeight) * max(unit - gap, 0)
    }
    static let phonePortraitBase: CGFloat = 216
    static func bottomRowTrim(pad: Bool, landscape: Bool) -> CGFloat {
        (pad || landscape) ? 0 : 4
    }

    static let phoneBottomKeyHeight: CGFloat = Stock.keyHeight
    static func bottomRowTopMargin(pad: Bool, landscape: Bool) -> CGFloat {
        if pad || landscape { return rowGap }
        return phonePortraitBase / 4 - bottomRowTrim(pad: pad, landscape: landscape) - phoneBottomKeyHeight
    }

    static func letterPitch(width: CGFloat, margin: CGFloat, gap: CGFloat) -> CGFloat {
        (width - 2 * margin - 9 * gap) / 10 + gap
    }
    static func indentedMargin(width: CGFloat, margin: CGFloat, gap: CGFloat, units: CGFloat) -> CGFloat {
        margin + units * letterPitch(width: width, margin: margin, gap: gap)
    }

    static func nearest(_ p: CGPoint, in rects: [CGRect], reach: CGFloat) -> (index: Int, distance: CGFloat)? {
        var best: (Int, CGFloat)?
        for (i, f) in rects.enumerated() {
            let dx = max(f.minX - p.x, 0, p.x - f.maxX)
            let dy = max(f.minY - p.y, 0, p.y - f.maxY)
            let d = (dx * dx + dy * dy).squareRoot()
            if d <= reach, best == nil || d < best!.1 { best = (i, d) }
        }
        return best.map { (index: $0.0, distance: $0.1) }
    }

    struct RowSpec: Equatable {
        var unit: CGFloat
        var gap: CGFloat
        var bottomTrim: CGFloat
        var bottomTop: CGFloat
        var sideMargin: CGFloat
        var keyGap: CGFloat
        var stock: Bool = false

        var bottomRowHeight: CGFloat { unit - bottomTrim }
        var bottomPad: CGFloat { max(-bottomTrim, 0) }
        var letterKeyHeight: CGFloat { unit - gap }
        var bottomKeyHeight: CGFloat { bottomRowHeight - bottomTop - bottomPad }
        func keyArea(numberRow: Bool, fullHeight: Bool = false) -> CGFloat {
            unit * 4 + (numberRow ? numberRowHeight(unit: unit, gap: gap, fullHeight: fullHeight) : 0) - bottomTrim
        }
        var numberRowConstant: CGFloat { numberRowConstant(fullHeight: false) }
        func numberRowConstant(fullHeight: Bool) -> CGFloat { (1 - numberKeyRatio(fullHeight: fullHeight)) * gap }
    }

    static func rowSpec(pad: Bool, landscape: Bool, unfolded: Bool, width: CGFloat,
                        base: CGFloat, adjust: CGFloat, homeButton: Bool = false) -> RowSpec {
        if !pad, !unfolded,
           let m = StockSize.metrics(width: width, landscape: landscape, homeButton: homeButton) {
            let a = RowAdjust.clamp(adjust)
            let trim = m.bottomTrim
            let top = trim >= 0 ? m.pitch - trim - m.keyHeight : m.pitch - m.keyHeight
            return RowSpec(unit: m.pitch + a, gap: m.rowGap, bottomTrim: trim, bottomTop: top,
                           sideMargin: m.sideMargin, keyGap: m.keyGap, stock: true)
        }
        let unit = (base + RowAdjust.clamp(adjust) * 4) / 4
        let flat = pad || landscape          // máy gập mở cũng "ngang" (không cắt hàng đáy)
        return RowSpec(unit: unit, gap: rowGap,
                       bottomTrim: bottomRowTrim(pad: pad, landscape: flat),
                       bottomTop: bottomRowTopMargin(pad: pad, landscape: flat),
                       sideMargin: sideMargin(pad: pad), keyGap: pad ? 10 : 6)
    }

    enum RowAdjust {
        static let key = "rowHeightAdjust"
        static let range: ClosedRange<Int> = -10...10
        static let migratedKey = "rowAdjustStockBase"
        static let legacyStockKey = "stockKeySize"
        static let defaultFixKey = "rowAdjustDefaultFix"

        static let raiseKey = "keyboardRaise"
        static let raiseMax = 48
        static let raiseStep = 4

        static func clamp(_ a: Int) -> Int { min(max(a, range.lowerBound), range.upperBound) }
        static func clamp(_ a: CGFloat) -> CGFloat {
            min(max(a, CGFloat(range.lowerBound)), CGFloat(range.upperBound))
        }
        static func clampRaise(_ r: Int) -> Int { min(max(r, 0), raiseMax) }
        static func raise(_ d: UserDefaults?) -> Int { clampRaise(d?.integer(forKey: raiseKey) ?? 0) }

        static let maxPhonePortraitWidth: CGFloat = 500

        static func migrated(oldAdjust: Int?, legacyStock: Bool?, fresh: Bool,
                             pad: Bool, portraitWidth: CGFloat) -> Int {
            let a = clamp(oldAdjust ?? 0)
            if pad { return a }
            if legacyStock ?? fresh { return 0 }
            if oldAdjust == nil, legacyStock == nil { return 0 }
            guard portraitWidth > 0, portraitWidth <= maxPhonePortraitWidth,
                  let m = StockSize.metrics(width: portraitWidth, landscape: false) else { return a }
            return clamp(a + Int((phonePortraitBase / 4 - m.pitch).rounded()))
        }

        static func migrated(_ d: UserDefaults, pad: Bool, portraitWidth: CGFloat,
                             extraStateKeys: [String] = []) -> Int {
            let legacy: Bool? = d.object(forKey: legacyStockKey) != nil ? d.bool(forKey: legacyStockKey) : nil
            let fresh = legacy == nil && StockSize.initialValue(
                existingKeys: Set(d.dictionaryRepresentation().keys),
                stateKeys: StockSize.userStateKeys.union(extraStateKeys))
            let old: Int? = d.object(forKey: key) != nil ? d.integer(forKey: key) : nil
            return migrated(oldAdjust: old, legacyStock: legacy, fresh: fresh,
                            pad: pad, portraitWidth: portraitWidth)
        }

        static func defaultFixed(_ value: Int, pad: Bool, portraitWidth: CGFloat) -> Int {
            let v = clamp(value)
            if pad || v == 0 { return v }
            let legacyDefault = migrated(oldAdjust: 0, legacyStock: false, fresh: false,
                                         pad: false, portraitWidth: portraitWidth)
            return v == legacyDefault ? 0 : v
        }

        static func effectiveAdjust(_ d: UserDefaults?, pad: Bool, portraitWidth: CGFloat) -> Int {
            guard let d else { return 0 }
            if d.bool(forKey: migratedKey) {
                let v = clamp(d.integer(forKey: key))
                return d.bool(forKey: defaultFixKey) ? v : defaultFixed(v, pad: pad, portraitWidth: portraitWidth)
            }
            return migrated(d, pad: pad, portraitWidth: portraitWidth)
        }

        @discardableResult
        static func migrateIfNeeded(_ d: UserDefaults?, pad: Bool, portraitWidth: CGFloat,
                                    extraStateKeys: [String] = []) -> Int {
            guard let d else { return 0 }
            if d.bool(forKey: migratedKey) {
                let v = clamp(d.integer(forKey: key))
                if d.bool(forKey: defaultFixKey) { return v }
                let fixed = defaultFixed(v, pad: pad, portraitWidth: portraitWidth)
                d.set(true, forKey: defaultFixKey)
                if fixed != v { d.set(fixed, forKey: key) }
                return fixed
            }
            let v = migrated(d, pad: pad, portraitWidth: portraitWidth, extraStateKeys: extraStateKeys)
            d.set(true, forKey: migratedKey)
            d.set(true, forKey: defaultFixKey)
            if v != 0 || d.object(forKey: key) != nil { d.set(v, forKey: key) }
            d.removeObject(forKey: legacyStockKey)
            return v
        }
    }

    enum StockSize {
        static let largeMinWidth: CGFloat = 420

        struct Metrics: Equatable {
            var pitch: CGFloat
            var keyHeight: CGFloat
            var keyGap: CGFloat
            var sideMargin: CGFloat
            var topPad: CGFloat
            var predictiveTopPad: CGFloat
            var bottomTrim: CGFloat
            var rowGap: CGFloat { pitch - keyHeight }
        }

        static let standardPortrait = Metrics(pitch: 54, keyHeight: 43, keyGap: 6, sideMargin: 6.67,
                                              topPad: 13, predictiveTopPad: 40, bottomTrim: 4)
        static let largePortrait = Metrics(pitch: 56, keyHeight: 45, keyGap: 6, sideMargin: 6.67,
                                           topPad: 12.67, predictiveTopPad: 39.67, bottomTrim: -7)
        static let landscape = Metrics(pitch: 40, keyHeight: 32, keyGap: 6.67, sideMargin: 4.33,
                                       topPad: 7, predictiveTopPad: 51, bottomTrim: -2)
        static let homeButtonPortrait = Metrics(pitch: 54, keyHeight: 42, keyGap: 6, sideMargin: 6.5,
                                                topPad: 13.5, predictiveTopPad: 40.5, bottomTrim: -4)
        static let homeButtonLandscape = Metrics(pitch: 40, keyHeight: 32, keyGap: 6, sideMargin: 6.5,
                                                 topPad: 7, predictiveTopPad: 51, bottomTrim: -4)

        static func metrics(width: CGFloat, landscape: Bool, homeButton: Bool = false) -> Metrics? {
            if homeButton { return landscape ? homeButtonLandscape : homeButtonPortrait }
            if landscape { return Self.landscape }
            return width >= largeMinWidth ? largePortrait : standardPortrait
        }

        static func openStrip(width: CGFloat, landscape: Bool, homeButton: Bool = false) -> CGFloat? {
            guard let m = metrics(width: width, landscape: landscape, homeButton: homeButton) else { return nil }
            return min(defaultOpenStrip, (m.predictiveTopPad - m.rowGap).rounded())
        }
        static let defaultOpenStrip: CGFloat = 34

        static func initialValue(existingKeys: Set<String>, stateKeys: Set<String> = userStateKeys) -> Bool {
            existingKeys.isDisjoint(with: stateKeys)
        }
        static let userStateKeys: Set<String> = [
            "rowHeightAdjust", "numberRow", "showSuggestions", "simpleTelex", "templatesEnabled",
            "userTemplates", "kbLastSeen", "kbFullAccess", "keyboardTheme", "showSpaceLogo",
            "splitKeyboard", "keyPreviewEnabled", "hapticFeedback", "swipeTyping", "uiLanguage",
            "numberRowFullHeight",
        ]
    }

    enum Stock {
        static let rowCentersFromScreenBottom: [CGFloat] = [254.5, 200.5, 146.5, 92.5]
        static let keyHeight: CGFloat = 43
        static let sideMargin: CGFloat = 6.6
        static let viewBottomAboveScreenBottom: CGFloat = 75
        static let planeKeyMidX: CGFloat = 28.3, emojiKeyMidX: CGFloat = 77.7
        static let periodMidXFraction: CGFloat = 302.5 / 393, returnMidXFraction: CGFloat = 355.9 / 393
    }

    enum Typography {
        static let lowercaseSize: CGFloat = 24.5
        static let keycapSize: CGFloat = 22.7
        static let planeKeySize: CGFloat = 18.9
        static let rowToggleSize: CGFloat = 16
        static let fallbackLowercaseSize: CGFloat = 24.5
        static let fallbackKeycapSize: CGFloat = 21.3
        static let stockBaselineFromTop: CGFloat = 28

        static func isLowercase(_ title: String) -> Bool {
            !title.isEmpty && title == title.lowercased() && title != title.uppercased()
        }
        static func size(for title: String, compact: Bool) -> CGFloat {
            isLowercase(title) ? (compact ? lowercaseSize : fallbackLowercaseSize)
                               : (compact ? keycapSize : fallbackKeycapSize)
        }
        static func baselineFromTop(keyHeight h: CGFloat) -> CGFloat {
            let k = Stock.keyHeight
            return h >= k ? h - (k - stockBaselineFromTop) : stockBaselineFromTop * h / k
        }
        static func titleOffsetY(keyHeight h: CGFloat, ascender: CGFloat, descender: CGFloat) -> CGFloat {
            let natural = h / 2 + (ascender + descender) / 2
            return baselineFromTop(keyHeight: h) - natural
        }
        static func offsetY(toBaseline target: CGFloat, keyHeight h: CGFloat,
                            ascender: CGFloat, descender: CGFloat) -> CGFloat {
            target - (h / 2 + (ascender + descender) / 2)
        }

        enum Pad {
            struct Metrics: Equatable {
                var stockKeyHeight: CGFloat
                var letterSize: CGFloat
                var letterBaselineBelowCenter: CGFloat
                var hintSize: CGFloat
                var hintBaselineAboveCenter: CGFloat
                var digitSize: CGFloat
                var digitBaselineBelowCenter: CGFloat
                var labelSize: CGFloat
                var labelBaselineAboveBottom: CGFloat
                var labelSideInset: CGFloat
                var iconPointSize: CGFloat
                var iconSideInset: CGFloat
                var iconBottomInset: CGFloat
                var punctSize: CGFloat
                var punctUpperBaselineBelowCenter: CGFloat
                var punctLowerBaselineBelowCenter: CGFloat
                var centerIconPointSize: CGFloat
                var centerLabelSize: CGFloat
                var centerToggleLabelSize: CGFloat

                func scaled(_ v: CGFloat, keyHeight h: CGFloat) -> CGFloat {
                    h > 0 ? v * h / stockKeyHeight : v
                }
            }
            static let portrait = Metrics(
                stockKeyHeight: 54.5,
                letterSize: 22, letterBaselineBelowCenter: 18.25,
                hintSize: 12.5, hintBaselineAboveCenter: 8.75,
                digitSize: 22, digitBaselineBelowCenter: 8.5,
                labelSize: 14.6, labelBaselineAboveBottom: 8.5, labelSideInset: 7.5,
                iconPointSize: 22.5, iconSideInset: 5.5, iconBottomInset: 5.5,
                punctSize: 20.3, punctUpperBaselineBelowCenter: -1.25, punctLowerBaselineBelowCenter: 16.5,
                centerIconPointSize: 23.5, centerLabelSize: 20, centerToggleLabelSize: 18)
            static let landscape = Metrics(
                stockKeyHeight: 74,
                letterSize: 26.6, letterBaselineBelowCenter: 22.25,
                hintSize: 15.5, hintBaselineAboveCenter: 12,
                digitSize: 26.8, digitBaselineBelowCenter: 9.25,
                labelSize: 19.4, labelBaselineAboveBottom: 13.5, labelSideInset: 10,
                iconPointSize: 23.5, iconSideInset: 8.5, iconBottomInset: 9.5,
                punctSize: 30, punctUpperBaselineBelowCenter: -0.5, punctLowerBaselineBelowCenter: 19.5,
                centerIconPointSize: 25, centerLabelSize: 27, centerToggleLabelSize: 23)
            static func metrics(landscape: Bool) -> Metrics { landscape ? Self.landscape : portrait }
            static func hintAlpha(dark: Bool) -> CGFloat { dark ? 0.30 : 0.25 }
            static func iconContentInsets(_ m: Metrics) -> (side: CGFloat, bottom: CGFloat) {
                (max(m.iconSideInset - 0.06 * m.iconPointSize, 0),
                 max(m.iconBottomInset - 0.09 * m.iconPointSize, 0))
            }
        }
    }
}

enum BalloonGeometry {
    static let extraWidth: CGFloat = 24, minWidth: CGFloat = 52, rise: CGFloat = 52
    static let minVisible: Double = 0.07

    static func frame(keyRect k: CGRect, containerWidth W: CGFloat, topLimit: CGFloat) -> CGRect {
        let w = max(k.width + extraWidth, minWidth)
        let top = max(k.minY - rise, topLimit)
        var x = k.midX - w / 2
        if W >= w { x = min(max(x, 0), W - w) }
        x = min(x, k.minX)
        x = max(x, k.maxX - w)
        return CGRect(x: x, y: top, width: w, height: max(k.maxY - top, 0))
    }

    static func hideDelay(shownFor: Double) -> Double {
        shownFor >= minVisible ? 0 : minVisible - shownFor
    }
}

enum SpaceSideKey: String, CaseIterable {
    case comma, period, both, at, off
    static let key = "spaceSideKey"
    static let defaultValue: SpaceSideKey = .comma

    var char: String? {
        switch self { case .comma, .both: return ","; case .period, .at: return "."; case .off: return nil }
    }
    var holdAlt: String? {
        switch self { case .comma, .both: return "."; case .period, .at: return ","; case .off: return nil }
    }
    var left: String? {
        switch self { case .both: return ","; case .at: return "@"; default: return nil }
    }
    var right: String? {
        switch self { case .comma: return ","; case .period, .both, .at: return "."; case .off: return nil }
    }
    static func parse(_ raw: Any?) -> SpaceSideKey {
        (raw as? String).flatMap(SpaceSideKey.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SpaceSideKey { parse(d?.object(forKey: key)) }
}

enum SymbolReturn: String, CaseIterable {
    case auto, always, off
    static let key = "symbolReturn"
    static let defaultValue: SymbolReturn = .off
    static func parse(_ raw: Any?) -> SymbolReturn {
        (raw as? String).flatMap(SymbolReturn.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SymbolReturn { parse(d?.object(forKey: key)) }
}

enum KeyboardDismissButton {
    static let key = "keyboardDismissButton"
    static let defaultValue = false
    static func load(_ d: UserDefaults?) -> Bool { d?.bool(forKey: key) ?? defaultValue }
    static let zoneWidth: CGFloat = 52
    static func shown(enabled: Bool, stripReserved: Bool, emojiPlane: Bool) -> Bool {
        enabled && stripReserved && !emojiPlane
    }
    static func rightInset(shown: Bool) -> CGFloat { shown ? zoneWidth : 0 }
}

enum KeepToolStrip {
    static let key = "keepToolStrip"
    static let defaultValue = false
    static func load(_ d: UserDefaults?) -> Bool { d?.bool(forKey: key) ?? defaultValue }
    static func reservesStrip(showSuggestions: Bool, keep: Bool) -> Bool { showSuggestions || keep }
    static func toolsOnly(showSuggestions: Bool, keep: Bool, blankField: Bool) -> Bool {
        !showSuggestions && keep && !blankField
    }
    static func settingVisible(showSuggestions: Bool) -> Bool { !showSuggestions }

    enum Chip: Equatable {
        case notice(String)
        case toolUndo
    }
    static func chip(toolStrip: Bool, composing: Bool, notice: String?, toolUndo: Bool) -> Chip? {
        guard toolStrip, !composing else { return nil }
        if let n = notice { return .notice(n) }
        return toolUndo ? .toolUndo : nil
    }
}

enum DoubleSpacePeriod {
    static let key = "doubleSpacePeriod"
    static let defaultValue = true
    static func load(_ d: UserDefaults?) -> Bool {
        guard let d, d.object(forKey: key) != nil else { return defaultValue }
        return d.bool(forKey: key)
    }
    static let window: TimeInterval = 0.35
    static func fires(enabled: Bool, sinceLast: TimeInterval) -> Bool { enabled && sinceLast < window }
}

enum SwipeDownDismiss {
    static let key = "swipeDownDismiss"
    static let defaultValue = false
    static func load(_ d: UserDefaults?) -> Bool { d?.bool(forKey: key) ?? defaultValue }
    static let minDY: CGFloat = 24
    static let slope: CGFloat = 1.5
    static func starts(enabled: Bool, y: CGFloat, strip: CGFloat) -> Bool { enabled && strip > 0 && y >= 0 && y < strip }
    static func fires(enabled: Bool, dx: CGFloat, dy: CGFloat) -> Bool {
        enabled && dy >= minDY && dy >= slope * abs(dx)
    }
}

enum LargeKeys {
    static let key = "largeKeys"
    static let defaultValue = false
    static func load(_ d: UserDefaults?) -> Bool { d?.bool(forKey: key) ?? defaultValue }

    static func settingVisible(_ side: SpaceSideKey) -> Bool { side != .off }

    static let punctUnits: CGFloat = 0.108
    static let minSpaceUnits: CGFloat = 0.36

    static func widens(_ title: String) -> Bool { title == "," || title == "." }

    static func punctUnits(_ puncts: [(title: String, units: CGFloat)], otherUnits: CGFloat,
                           on: Bool) -> [CGFloat] {
        let off = puncts.map(\.units)
        guard on else { return off }
        let grow = puncts.filter { widens($0.title) }.count
        guard grow > 0 else { return off }
        let fixed = otherUnits + puncts.filter { !widens($0.title) }.reduce(0) { $0 + $1.units }
        let target = min(punctUnits, (1 - minSpaceUnits - fixed) / CGFloat(grow))
        return puncts.map { widens($0.title) ? max($0.units, target) : $0.units }
    }

    static func shiftGap(on: Bool, standard: CGFloat, keyGap: CGFloat) -> CGFloat {
        on ? keyGap : standard
    }

    struct Span: Equatable { var x: CGFloat; var width: CGFloat; var maxX: CGFloat { x + width } }

    static func rowSpans(width: CGFloat, margin: CGFloat, gaps: [CGFloat], units: [CGFloat?]) -> [Span] {
        precondition(gaps.count == max(units.count - 1, 0))
        let fixed = units.compactMap { $0 }.reduce(0, +) * width
        let flex = width - 2 * margin - gaps.reduce(0, +) - fixed
        var x = margin, out: [Span] = []
        for (i, u) in units.enumerated() {
            let w = u.map { $0 * width } ?? flex
            out.append(Span(x: x, width: w))
            x += w + (i < gaps.count ? gaps[i] : 0)
        }
        return out
    }

    static func zRowSpans(width: CGFloat, margin: CGFloat, keyGap: CGFloat, standardShiftGap: CGFloat,
                          on: Bool) -> [Span] {
        let letter = (width - 2 * margin - 9 * keyGap) / 10
        let sg = shiftGap(on: on, standard: standardShiftGap, keyGap: keyGap)
        let side = (width - 2 * margin - 7 * letter - 6 * keyGap - 2 * sg) / 2
        var x = margin, out = [Span(x: x, width: side)]
        x += side + sg
        for i in 0..<7 { out.append(Span(x: x, width: letter)); x += letter + (i < 6 ? keyGap : sg) }
        out.append(Span(x: x, width: side))
        return out
    }
}

enum EmojiKeyPlacement: String, CaseIterable {
    case bottom, top, hidden, translate
    static let key = "emojiKeyPlacement"
    static let defaultValue: EmojiKeyPlacement = .bottom
    static func parse(_ raw: Any?) -> EmojiKeyPlacement {
        (raw as? String).flatMap(EmojiKeyPlacement.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> EmojiKeyPlacement { parse(d?.object(forKey: key)) }

    static func emojiInBar(_ p: EmojiKeyPlacement, barShown: Bool, pad: Bool) -> Bool {
        (p == .top || p == .translate) && barShown && !pad
    }

    enum StripButton: Equatable { case emoji, translate }
    static func stripButton(_ p: EmojiKeyPlacement, barShown: Bool, pad: Bool,
                            translateAvailable: Bool) -> StripButton? {
        guard emojiInBar(p, barShown: barShown, pad: pad) else { return nil }
        return p == .translate && translateAvailable ? .translate : .emoji
    }
    static func displayed(_ p: EmojiKeyPlacement, translateAvailable: Bool) -> EmojiKeyPlacement {
        p == .translate && !translateAvailable ? .top : p
    }
    var label: String {
        switch self {
        case .bottom: return LK("Hàng dưới")
        case .top: return LK("Thanh trên")
        case .translate: return LK("Dịch")
        case .hidden: return LK("Ẩn")
        }
    }
    static func choices(translateAvailable: Bool) -> [EmojiKeyPlacement] {
        translateAvailable ? [.bottom, .top, .translate, .hidden] : [.bottom, .top, .hidden]
    }

    static func dropsBottomKey(_ p: EmojiKeyPlacement, barShown: Bool, pad: Bool) -> Bool {
        (p == .hidden && !pad) || emojiInBar(p, barShown: barShown, pad: pad)
    }
}
