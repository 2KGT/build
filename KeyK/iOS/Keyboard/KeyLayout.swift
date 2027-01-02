import CoreGraphics

enum KeyLayout {
    struct Key { let id: String; let units: CGFloat? }   // nil = co giãn

    static let padRows: [[Key]] = [
        [Key(id: "tab", units: 1.31)] + letters("qwertyuiop") + [Key(id: "back", units: 1.31)],
        [Key(id: "caps", units: 1.67)] + letters("asdfghjkl") + [Key(id: "return", units: nil)],
        [Key(id: "shiftL", units: 2.2)] + letters("zxcvbnm")
            + [Key(id: "!,", units: 1), Key(id: "?.", units: 1), Key(id: "shiftR", units: nil)],
    ]
    static let padAnchorRow = 0

    static let padNumberRow: [Key] =
        [Key(id: "-", units: 1.31)] + letters("1234567890") + [Key(id: "=", units: nil)]
    static let digits = "1234567890".map { String($0) }

    static let phoneNumberRows: [[String]] = [
        digits,
        ["-","/",":",";","(",")","$","&","@","\""],
    ]
    static let phoneSymbolRows: [[String]] = [
        ["[","]","{","}","#","%","^","*","+","="],
        ["_","\\","|","~","<",">","€","£","¥","₫"],
    ]
    static let phoneSymbolExtraRow: [String] = ["×","÷","±","≠","≈","√","π","∞","¢","®"]
    static let phoneNumberThird: [String] = [".",",","?","!","'"]
    static let phoneSymbolThird: [String] = ["`","•","°","§","©"]
    static let phoneSymbolicBottomPuncts: Set<String> = [","]
    static func phoneSymbolicBottom(_ side: SpaceSideKey) -> [String] {
        side == .off ? [] : phoneSymbolicBottomPuncts.sorted()
    }
    static func phoneThirdRow(numbers: Bool) -> [String] {
        numbers ? phoneNumberThird : phoneSymbolThird
    }
    static func thirdSplitLeft(_ n: Int) -> Int { n / 2 }
    static func phoneSymbolicRows(numbers: Bool, numberRow: Bool) -> [[String]] {
        guard numberRow else { return numbers ? phoneNumberRows : phoneSymbolRows }
        return numbers ? [digits, phoneSymbolRows[0], phoneNumberRows[1]]
                       : [digits, phoneSymbolExtraRow, phoneSymbolRows[1]]
    }

    static let numberKeyRatio: CGFloat = KeyGeometry.numberKeyRatio
    static func numberRowHeight(unit: CGFloat, fullHeight: Bool = false) -> CGFloat {
        KeyGeometry.numberRowHeight(unit: unit, fullHeight: fullHeight)
    }
    static let numberRowMultiplier: CGFloat = numberKeyRatio
    static var numberRowConstant: CGFloat { numberRowConstant(fullHeight: false) }
    static func numberRowMultiplier(fullHeight: Bool) -> CGFloat { KeyGeometry.numberKeyRatio(fullHeight: fullHeight) }
    static func numberRowConstant(fullHeight: Bool) -> CGFloat {
        (1 - numberRowMultiplier(fullHeight: fullHeight)) * KeyGeometry.rowGap
    }

    static func keyAreaHeight(base: CGFloat, adjust: CGFloat, numberRow: Bool,
                              fullHeight: Bool = false) -> CGFloat {
        let unit = (base + adjust * 4) / 4
        return unit * 4 + (numberRow ? numberRowHeight(unit: unit, fullHeight: fullHeight) : 0)
    }
    static func rowUnit(keyArea: CGFloat, numberRow: Bool, fullHeight: Bool = false) -> CGFloat {
        numberRow ? (keyArea - numberRowConstant(fullHeight: fullHeight))
            / (4 + numberRowMultiplier(fullHeight: fullHeight)) : keyArea / 4
    }

    enum ChromeMode { case keys, emoji, emojiSearch }
    struct Chrome: Equatable {
        var rowsTop: CGFloat   // strip phía trên vùng hàng
        var rows: CGFloat      // chiều cao vùng hàng (kể cả ô tìm emoji)
        var total: CGFloat     // chiều cao xin host
        var minTop: CGFloat = 0
    }

    static let balloonHeadroom: CGFloat = 20
    static let minimalHeadroom: CGFloat = 2
    static func headroom(needsBalloon: Bool) -> CGFloat { needsBalloon ? balloonHeadroom : minimalHeadroom }

    static func backdropCornerRadius(phone: Bool, systemMajor: Int) -> CGFloat {
        phone && systemMajor >= 26 ? 25 : 0
    }
    static let emojiSearchRow: CGFloat = 46
    static func emojiSearchBarHeight(strip: CGFloat) -> CGFloat { max(emojiSearchRow, strip) }

    static func chrome(keyArea: CGFloat, strip: CGFloat, mode: ChromeMode,
                       headroom: CGFloat = balloonHeadroom) -> Chrome {
        let strip = max(strip, headroom)
        switch mode {
        case .keys: return Chrome(rowsTop: strip, rows: keyArea, total: keyArea + strip,
                                  minTop: headroom)
        case .emoji: return Chrome(rowsTop: 0, rows: keyArea + strip, total: keyArea + strip)
        case .emojiSearch:
            let bar = emojiSearchBarHeight(strip: strip)
            return Chrome(rowsTop: 0, rows: keyArea + bar, total: keyArea + bar)
        }
    }

    static func stripHeight(reserved: Bool, open: CGFloat) -> CGFloat {
        reserved ? open : 0
    }

    static func requestedHeight(spec: KeyGeometry.RowSpec, numberRow: Bool, numberRowFullHeight: Bool,
                                strip: CGFloat, headroom: CGFloat, mode: ChromeMode = .keys,
                                bottomInset: CGFloat = 0) -> CGFloat {
        chrome(keyArea: spec.keyArea(numberRow: numberRow, fullHeight: numberRowFullHeight),
               strip: strip, mode: mode, headroom: headroom).total + bottomInset
    }

    static func layoutWidth(bounds: CGFloat, hint: CGFloat?) -> CGFloat {
        bounds > 0 ? bounds : max(hint ?? 0, 0)
    }

    static func phoneHasHomeButton(screen: CGSize) -> Bool {
        let long = max(screen.width, screen.height)
        return long > 0 && long < 812
    }

    static func preFrameGlobeGuess(remembered: Bool?, phone: Bool, screen: CGSize?) -> Bool? {
        if let remembered { return remembered }
        guard phone, let screen else { return nil }
        return phoneHasHomeButton(screen: screen)
    }

    static func isPhoneLandscape(width: CGFloat, sceneLandscape: Bool?) -> Bool {
        if width > 0 { return width > 500 }
        return sceneLandscape ?? false
    }

    enum PhoneForm: Equatable { case portrait, landscape, unfolded }
    static func phoneForm(viewWidth: CGFloat, screenSize: CGSize?, regularBoth: Bool = false,
                          sceneLandscape: Bool? = nil) -> PhoneForm {
        if let s = screenSize, min(s.width, s.height) >= unfoldedMinShortSide { return .unfolded }
        if regularBoth { return .unfolded }
        return isPhoneLandscape(width: viewWidth, sceneLandscape: sceneLandscape) ? .landscape : .portrait
    }
    static let unfoldedMinShortSide: CGFloat = 600

    static func phoneKeyAreaBase(_ f: PhoneForm) -> CGFloat {
        switch f {
        case .portrait: return 216
        case .landscape: return 162
        case .unfolded: return 208
        }
    }

    static func keyboardSafeBottom(pad: Bool, viewSafeBottom: CGFloat) -> CGFloat {
        pad ? 0 : min(max(viewSafeBottom, 0), 40)
    }

    static let padBottom: [Key] = [
        Key(id: "globe", units: 0.068), Key(id: "plane", units: 0.068),
        Key(id: "emoji", units: 0.068), Key(id: "space", units: nil),
        Key(id: "plane2", units: 0.102), Key(id: "dismiss", units: 0.102),
    ]
    static let phoneBottom: [Key] = [
        Key(id: "plane", units: 0.108), Key(id: "globe", units: 0.10),
        Key(id: "emoji", units: 0.108), Key(id: "space", units: nil),
        Key(id: "comma", units: 0.083), Key(id: "return", units: 0.156),
    ]
    static let phoneLettersComma: CGFloat = 0.071

    static func phoneLettersPuncts(_ side: SpaceSideKey) -> [String] {
        let s = phoneLettersSides(side)
        return s.left + s.right
    }
    static func phoneLettersSides(_ side: SpaceSideKey) -> (left: [String], right: [String]) {
        (side.left.map { [$0] } ?? [], side.right.map { [$0] } ?? [])
    }

    enum PadStyle: Equatable { case full, compact }
    static func padStyle(screenShortSide s: CGFloat) -> PadStyle { s < 800 ? .compact : .full }

    static let compactWideUnits: CGFloat = 1.23
    static let compactIndentUnits: CGFloat = 0.29

    static func padLetterRows(_ s: PadStyle) -> [[Key]] {
        switch s {
        case .full: return padRows
        case .compact: return [
            letters("qwertyuiop") + [Key(id: "back", units: compactWideUnits)],
            [Key(id: "indent", units: compactIndentUnits)] + letters("asdfghjkl") + [Key(id: "return", units: nil)],
            [Key(id: "shiftL", units: 1)] + letters("zxcvbnm")
                + [Key(id: "!,", units: 1), Key(id: "?.", units: 1), Key(id: "shiftR", units: nil)],
        ]
        }
    }

    static func padNumberRows(_ s: PadStyle) -> [[Key]] {
        padSymbolic(s, row2: ["@", "#", "$", "&", "*", "(", ")", "'", "\""],
                    row3: ["%", "-", "+", "=", "/", ";", ":", "!,", "?."], slot: "undo")
    }
    static func padSymbolRows(_ s: PadStyle) -> [[Key]] {
        padSymbolic(s, row2: ["¥", "£", "€", "_", "^", "[", "]", "{", "}"],
                    row3: ["§", "|", "~", "…", "\\", "<", ">", "`", "•"], slot: "redo")
    }
    private static func padSymbolic(_ s: PadStyle, row2: [String], row3: [String], slot: String) -> [[Key]] {
        let digits = letters("1234567890")
        let r2 = row2.map { Key(id: $0, units: 1) }, r3 = row3.map { Key(id: $0, units: 1) }
        switch s {
        case .full: return [
            [Key(id: "tab", units: 1.31)] + digits + [Key(id: "back", units: 1.31)],
            [Key(id: slot, units: 1.67)] + r2 + [Key(id: "return", units: nil)],
            [Key(id: "more", units: 2.2)] + r3 + [Key(id: "more2", units: nil)],
        ]
        case .compact: return [
            digits + [Key(id: "back", units: compactWideUnits)],
            [Key(id: "indent", units: compactIndentUnits)] + r2 + [Key(id: "return", units: nil)],
            [Key(id: "more", units: 1)] + r3 + [Key(id: "more2", units: nil)],
        ]
        }
    }
    static func padSlotTitle(_ id: String) -> String? {
        switch id { case "undo": return ","; case "redo": return "₫"; default: return nil }
    }

    static let padNumberHints: [String: String] = [
        "@": "¥", "#": "£", "$": "€", "&": "_", "*": "^", "(": "[", ")": "]", "'": "{", "\"": "}",
        "%": "§", "-": "|", "+": "~", "=": "…", "/": "\\", ";": "<", ":": ">",
    ]

    static func padBottomRow(_ s: PadStyle, letters: Bool) -> [Key] {
        switch (s, letters) {
        case (.full, true): return padBottom
        case (.full, false): return [
            Key(id: "globe", units: 0.068), Key(id: "plane", units: 0.068),
            Key(id: "emoji", units: 0.068), Key(id: "space", units: nil),
            Key(id: "plane2", units: 0.102), Key(id: "dismiss", units: 0.102),
        ]
        case (.compact, true): return [
            Key(id: "globe", units: 0.079), Key(id: "plane", units: 0.079),
            Key(id: "emoji", units: 0.079), Key(id: "space", units: nil),
            Key(id: "plane2", units: 0.126),
            Key(id: "dismiss", units: 0.126),
        ]
        case (.compact, false): return [
            Key(id: "globe", units: 0.079), Key(id: "plane", units: 0.079),
            Key(id: "emoji", units: 0.079), Key(id: "space", units: nil),
            Key(id: "slot", units: 0.079), Key(id: "plane2", units: 0.079),
            Key(id: "dismiss", units: 0.079),
        ]
        }
    }

    static func isPadFlick(dx: CGFloat, dy: CGFloat, threshold: CGFloat) -> Bool {
        dy > threshold && dy > abs(dx)
    }

    static func units(_ id: String, in row: [Key]) -> CGFloat? {
        row.first { $0.id == id }?.units
    }

    private static func letters(_ s: String) -> [Key] {
        s.map { Key(id: String($0), units: 1) }
    }

    static func flexCount(_ row: [Key]) -> Int { row.filter { $0.units == nil }.count }

    static func padLetterWidth(rowWidth w: CGFloat, gap: CGFloat, margin: CGFloat) -> CGFloat {
        padLetterWidth(anchor: padRows[padAnchorRow], rowWidth: w, gap: gap, margin: margin)
    }
    static func padLetterWidth(anchor row: [Key], rowWidth w: CGFloat, gap: CGFloat, margin: CGFloat) -> CGFloat {
        let units = row.compactMap(\.units).reduce(0, +)
        return (w - 2 * margin - gap * CGFloat(row.count - 1)) / units
    }

    static func padFlexWidth(row i: Int, rowWidth w: CGFloat, gap: CGFloat, margin: CGFloat) -> CGFloat {
        padFlexWidth(padRows[i], rowWidth: w, gap: gap, margin: margin)
    }
    static func padFlexWidth(_ row: [Key], anchor: [Key]? = nil, rowWidth w: CGFloat,
                             gap: CGFloat, margin: CGFloat) -> CGFloat {
        let q = padLetterWidth(anchor: anchor ?? padRows[padAnchorRow], rowWidth: w, gap: gap, margin: margin)
        let fixed = row.compactMap(\.units).reduce(0, +) * q
        return w - 2 * margin - gap * CGFloat(row.count - 1) - fixed
    }
}

enum SplitLayout {
    static let settingKey = "splitKeyboard"
    static let minWidth: CGFloat = 600
    static func active(setting: Bool, width: CGFloat) -> Bool { setting && width >= minWidth }

    static let halfFraction: CGFloat = 0.38
    static let maxPitch: CGFloat = 62

    struct Metrics: Equatable {
        var pitch: CGFloat      // bước phím chữ (tâm → tâm)
        var keyWidth: CGFloat   // bề rộng phím chữ
        var half: CGFloat       // bề rộng MỖI nửa = 5.5 bước − khe (5 phím + nửa phím thụt)
        func centerGap(width: CGFloat, margin: CGFloat) -> CGFloat { width - 2 * margin - 2 * half }
    }
    static func metrics(width: CGFloat, margin: CGFloat, gap: CGFloat) -> Metrics {
        let pitch = min(maxPitch, (width * halfFraction - margin + gap) / 5.5)
        return Metrics(pitch: pitch, keyWidth: pitch - gap, half: 5.5 * pitch - gap)
    }

    static let letterRows: [(left: String, right: String)] = [
        ("qwert", "yuiop"), ("asdfg", "ghjkl"), ("zxcv", "vbnm"),
    ]
    static let letterIndents: [(left: (l: CGFloat, r: CGFloat), right: (l: CGFloat, r: CGFloat))] = [
        ((0, 0.5), (0.5, 0)), ((0.5, 0), (0, 0.5)), ((0, 0), (0, 0)),
    ]
    static func halves<T>(_ row: [T]) -> (left: [T], right: [T]) {
        let k = (row.count + 1) / 2
        return (Array(row[..<k]), Array(row[k...]))
    }
}

struct HostFill {
    enum Decision: Equatable {
        case none                 // không làm gì
        case wait                 // thấy khoảng hở — chờ lượt layout sau xác nhận
        case apply(CGFloat)       // đặt phần xin thêm (pt) = giá trị này
    }
    static let maxExtra: CGFloat = 48
    static let tolerance: CGFloat = 1

    private(set) var extra: CGFloat = 0
    private(set) var locked = false
    private var pending: CGFloat?
    private var width: CGFloat = 0
    private(set) var settled = false

    mutating func reset() { self = HostFill() }

    static func allocated(viewFrame: CGRect, container: CGRect) -> CGFloat? {
        guard viewFrame.height > 0, container.height > 0,
              abs(container.maxY - viewFrame.maxY) < tolerance else { return nil }
        return viewFrame.maxY - container.minY
    }

    mutating func observe(base: CGFloat, viewHeight: CGFloat, allocated: CGFloat?,
                          width: CGFloat, animating: Bool) -> Decision {
        if width != self.width {
            let had = extra
            self.width = width; pending = nil; extra = 0; settled = false
            if had != 0 { return .apply(0) }
        }
        guard !locked, let allocated, base > 0, viewHeight > 0 else { pending = nil; return .none }
        let band = allocated - viewHeight
        guard band >= Self.tolerance else {                                 // không hở: giữ nguyên
            pending = nil
            if extra > 0 { settled = true }
            return .none
        }
        if extra > 0, allocated - (base + extra) < Self.tolerance { pending = nil; return .none }
        if animating { pending = nil; return .wait }
        let target = (allocated - base).rounded()
        let loop = extra > 0 && !settled
        if !loop, !(target > 0 && target <= Self.maxExtra) { pending = nil; return .none }
        guard let p = pending, abs(p - allocated) < Self.tolerance else {
            pending = allocated
            return .wait
        }
        pending = nil
        if loop {
            locked = true; extra = 0
            return .apply(0)
        }
        extra = target; settled = false
        return .apply(target)
    }
}

struct HeightSettleGuard {
    static let cap: TimeInterval = 0.3

    private(set) var hidden = false
    private var since: TimeInterval = 0

    mutating func arm(now: TimeInterval) { hidden = true; since = now }

    mutating func shouldReveal(decision: HostFill.Decision, base: CGFloat, extra: CGFloat,
                               viewHeight: CGFloat, inWindow: Bool, now: TimeInterval) -> Bool {
        guard hidden else { return false }
        var settled = false
        if case .none = decision, inWindow, viewHeight > 0 {
            settled = extra <= 0 || viewHeight >= base + extra - HostFill.tolerance
        }
        if settled || expired(now: now) { hidden = false; return true }
        return false
    }

    mutating func reveal(now: TimeInterval, force: Bool = false) -> Bool {
        guard hidden, force || expired(now: now) else { return false }
        hidden = false
        return true
    }

    private func expired(now: TimeInterval) -> Bool { now - since >= Self.cap - 0.001 }
}

struct HostOversize {
    enum Decision: Equatable {
        case none        // không làm gì
        case wait        // thấy dư — chờ lượt layout sau xác nhận (khung tạm / animation)
        case remeasure   // báo controller cha cỡ fitting đã đổi (không đổi constraint)
        case bump        // đổi constant chiều cao 1 pixel rồi trả về (đổi cỡ thật ⇒ UIKit tự báo)
    }
    static let threshold: CGFloat = 60
    static let maxNudges = 2

    private(set) var nudges = 0
    private var pending: CGFloat?

    mutating func reset() { self = HostOversize() }

    mutating func observe(requested: CGFloat, viewHeight: CGFloat, inWindow: Bool, animating: Bool) -> Decision {
        guard inWindow, requested > 0, viewHeight - requested > Self.threshold else { pending = nil; return .none }
        guard nudges < Self.maxNudges else { return .none }
        if animating { pending = nil; return .wait }
        guard let p = pending, abs(p - viewHeight) < HostFill.tolerance else {
            pending = viewHeight
            return .wait
        }
        pending = nil
        nudges += 1
        return nudges == 1 ? .remeasure : .bump
    }
}

enum GlobeMemory {
    static let key = "lastNeedsInputModeSwitchKey"
    nonisolated(unsafe) private static var cached: Bool??

    static func remembered(_ d: UserDefaults = .standard) -> Bool? {
        guard enabled else { return nil }
        if let c = cached { return c }
        let v = d.object(forKey: key) as? Bool
        cached = .some(v)
        return v
    }
    static func record(_ on: Bool, _ d: UserDefaults = .standard) {
        guard enabled, remembered(d) != on else { return }
        cached = .some(on)
        d.set(on, forKey: key)
    }
    private static var enabled: Bool {
        #if DEBUG
        if let e = debugEnabled { return e }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
        #endif
        return true
    }
    #if DEBUG
    nonisolated(unsafe) static var debugEnabled: Bool?
    static func debugReset() { cached = nil }
    #endif
}
