import UIKit
import AudioToolbox
import CoreHaptics

final class KeyboardView: UIView, UIInputViewAudioFeedback, TouchLogNaming {

    enum Key {
        case letter(Character)
        case text(String)
        case space
        case doubleSpacePeriod        // "  " fast → ". " (Apple behavior)
        case newline
        case lineBreak
        case backspace
        case moveCursor(Int)          // space-hold trackpad mode (ký tự, âm = trái)
        case moveLine(Int)            // trackpad lên/xuống (dòng, âm = lên)
        case clearField               // nút thùng rác plane mẫu câu → xoá sạch ô
        case replaceLastLetter(String)
    }

    private enum Plane { case letters, numbers, symbols, emoji, templates, emojiSearch, keypad }
    private var lettersLike: Bool { plane == .letters || plane == .emojiSearch }

    static func touchableClear(dark: Bool) -> UIColor { dark ? touchableDark : touchableLight }
    private static let touchableLight = KeyboardTransparency.touchCatcher(dark: false).ui
    private static let touchableDark = KeyboardTransparency.touchCatcher(dark: true).ui
    var onTouchFillDark: ((Bool) -> Void)?
    var debugTouchFill: UIColor? { backgroundColor }

    static let openStrip: CGFloat = 34
    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    static let keyRadius: CGFloat = 8
    private static var keyGap: CGFloat { isPad ? 10 : 6 }
    private static var sideMargin: CGFloat { KeyGeometry.sideMargin(pad: isPad) }
    private static let compactDescriptor: UIFontDescriptor? = {
        let design = UIFontDescriptor.SystemDesign(rawValue: "NSCTFontUIFontDesignCompact")
        guard let d = UIFont.systemFont(ofSize: 20).fontDescriptor.withDesign(design) else { return nil }
        return UIFont(descriptor: d, size: 20).fontName.localizedCaseInsensitiveContains("compact") ? d : nil
    }()
    static var hasCompactFont: Bool { compactDescriptor != nil }
    static func keyFont(_ size: CGFloat) -> UIFont {
        let lf = labelFonts
        if lf.active { return lf.font(size: size * lf.scale) }
        if let f = defaultKeyFonts[size] { return f }
        let f = compactDescriptor.map { UIFont(descriptor: $0, size: size) } ?? .systemFont(ofSize: size)
        defaultKeyFonts[size] = f
        return f
    }
    nonisolated(unsafe) private static var defaultKeyFonts: [CGFloat: UIFont] = [:]
    nonisolated(unsafe) static var labelFonts = KeyLabelFonts(style: .default, compact: compactDescriptor)
    nonisolated(unsafe) static var cornerPercent: Int?
    private var keyStyle = KeyStyle()
    private func applyKeyStyle(_ style: KeyStyle) {
        keyStyle = style
        let custom = style.assets.font == nil ? nil : themeAssets?.font
        if Self.labelFonts.font != style.font || Self.labelFonts.weight != style.weight
            || Self.labelFonts.scale != style.labelScale || Self.labelFonts.active != style.customizesLabels
            || !Self.labelFonts.sameCustom(custom) {
            Self.labelFonts = KeyLabelFonts(style: style, compact: Self.compactDescriptor, custom: custom)
        }
        Self.cornerPercent = style.corner
        if balloonMade { balloon.invalidateStyle() }   // ô phóng to lấy phông mới lần hiện kế
        refreshBarFonts()
    }
    static func popupFont(_ size: CGFloat, height: CGFloat) -> UIFont {
        let lf = labelFonts
        guard lf.active else { return .systemFont(ofSize: size) }
        let fitted = KeyLabelFit.centeredSize(want: size, em: lf.em(KeyLabelEm.stackedSample), height: height)
        return lf.font(size: fitted.rounded(.down))
    }
    private func applyKeycapFont(_ b: KeyButton, title: String) {
        guard !Self.isPad else { return }
        let size = KeyGeometry.Typography.size(for: title, compact: Self.hasCompactFont)
        if b.requestedFontSize != size || !Self.labelFonts.active && b.titleFont.pointSize != size {
            b.titleFont = Self.keyFont(size)
            b.requestedFontSize = size
        }
        b.baselineAligned = true
    }
    private func applyLabelFont(_ b: KeyButton, size: CGFloat) {
        guard !Self.isPad else { b.padRole = .corner(left: true); return }
        b.titleFont = Self.keyFont(size)
        b.baselineAligned = true
    }
    static let shiftGap: CGFloat = 12
    static let barTopPad: CGFloat = 4
    private enum ShiftState { case off, on, caps }

    var enableInputClicksWhenVisible: Bool { true }

    private let onKey: (Key) -> Void
    private var needsGlobe: Bool
    private weak var inputController: UIInputViewController?

    var onSuggestion: ((String) -> Void)?
    private var heightConstraint: NSLayoutConstraint?
    private(set) var baseRequestedHeight: CGFloat = 0
    var hostFillExtra: CGFloat = 0 {
        didSet { if hostFillExtra != oldValue { updateSuggestionChrome() } }
    }
    var heightNudge: CGFloat = 0 {
        didSet {
            guard heightNudge != oldValue else { return }
            applyHeightConstant()
        }
    }
    nonisolated(unsafe) static var lastConfiguredHeights: [String: CGFloat] = [:]
    nonisolated(unsafe) static var primedDefaults: UserDefaults? =
        NSClassFromString("XCTestCase") == nil ? .standard : nil {
        didSet { persistedHeights = [:] }   // bộ nhớ "đã ghi" thuộc về nơi lưu cũ
    }
    nonisolated(unsafe) private static var persistedHeights: [String: CGFloat] = [:]
    static func primedKey(screen: CGSize, width: CGFloat) -> String {
        let short = Int(min(screen.width, screen.height)), long = Int(max(screen.width, screen.height))
        let landscape = width > CGFloat(short) + 1
        return landscape ? "primedHeight.\(long)x\(short)" : "primedHeight.\(short)x\(long)"
    }
    static func primedKey(screen: CGSize) -> String { primedKey(screen: screen, width: screen.width) }
    static func storedPrimedHeight(screen: CGSize) -> CGFloat {
        storedPrimedHeight(key: primedKey(screen: screen), screen: screen)
    }
    private static func storedPrimedHeight(key: String, screen: CGSize) -> CGFloat {
        guard screen.width > 0, let d = primedDefaults else { return 0 }
        let h = CGFloat(d.double(forKey: key))
        return (100...700).contains(h) ? h : 0
    }
    private static func storePrimedHeight(_ h: CGFloat, key: String, screen: CGSize) {
        guard screen.width > 0, (100...700).contains(h), let d = primedDefaults else { return }
        guard persistedHeights[key] != h else { return }   // gọi mỗi lần đổi constraint: chỉ ghi khi đổi
        persistedHeights[key] = h
        d.set(Double(h), forKey: key)
    }
    var primedScreen: CGSize = .zero
    private var primedHeight: CGFloat = 0
    private(set) var appearanceConfigured = false
    var primesLastHeight = false
    var constraintHeight: CGFloat {
        if primesLastHeight, !appearanceConfigured, primedHeight > 0 { return primedHeight }
        return baseRequestedHeight + hostFillExtra + heightNudge
    }
    private func applyHeightConstant() {
        if primesLastHeight, appearanceConfigured, primedScreen.width > 0 {
            let w = layoutWidth
            let key = Self.primedKey(screen: primedScreen, width: w > 0 ? w : primedScreen.width)
            Self.lastConfiguredHeights[key] = requestedHeight
            Self.storePrimedHeight(requestedHeight, key: key, screen: primedScreen)
        }
        let total = constraintHeight
        if heightConstraint?.constant != total { heightConstraint?.constant = total }
    }
    func applyPrimedHeight() {
        let key = Self.primedKey(screen: primedScreen)
        var h = Self.lastConfiguredHeights[key] ?? 0
        if h <= 0 {
            h = Self.storedPrimedHeight(key: key, screen: primedScreen)
            if h > 0 { Self.lastConfiguredHeights[key] = h }
        }
        primedHeight = h
        applyHeightConstant()
    }
    func markConfigured() {
        appearanceConfigured = true
        applyHeightConstant()
    }
    var requestedHeight: CGFloat { baseRequestedHeight + hostFillExtra }
    var paintsBackdrop: Bool { !themeBackdrop.isHidden || wallpaperActive }
    var heightRequestInfo: String {
        guard let h = heightConstraint else { return "-" }
        return "\(h.constant)@\(Int(h.priority.rawValue)) base=\(baseRequestedHeight) fill=\(hostFillExtra)"
    }
    private let suggestionBar = SuggestionBar()
    private var suggestionsEnabled = false
    var suggestionsShownState: Bool { suggestionsEnabled }
    private var stripReserved = false
    private var toolStripOnly = false
    private var toolStripChipOn = false
    private var stripChromeOn: Bool { suggestionsEnabled || toolStripOnly }

    private var plane: Plane = .letters {
        didSet {
            if oldValue != .numbers, oldValue != .symbols { typedInSymbolPlane = false }
            if oldValue == .letters, shift != .off, PlanePolicy.clearsShiftLeavingLetters(to: planeTarget(plane)) {
                shift = .off
            }
            if heldKeypad, plane != .keypad { heldKeypad = false; keypadStyle = nil }
        }
    }
    private func planeTarget(_ p: Plane) -> PlanePolicy.Target {
        switch p {
        case .letters: return .letters
        case .numbers, .symbols, .keypad: return .symbols
        case .emoji: return .emoji
        case .emojiSearch: return .emojiSearch
        case .templates: return .templates
        }
    }
    private var typedInSymbolPlane = false
    private var shift: ShiftState = .on {        // Apple: sentence start = shifted
        didSet {
            shiftByHand = false                  // mọi đổi khác phím ⇧ (shiftDown đặt lại sau)
            if shift != oldValue, !swipeActive { onShiftChange?() }
            if oldValue == .caps, shift != .caps { Self.pianoShiftChanged(shift == .on ? .on : .off) }
        }
    }
    var onShiftChange: (() -> Void)?
    var suggestionShift: SuggestionCase.Shift {
        switch shift { case .off: return .off; case .on: return .once; case .caps: return .capsLock }
    }
    func releaseOneShotShift() {
        if shift == .on { shift = .off; applyShiftAppearance() }
    }
    private var returnTitle = "return"
    private var dark = false

    private let rowsContainer = KeyGridView()
    private var rowsTopWanted: CGFloat = 0
    private var rowsHeightWanted: CGFloat = 212
    private var rowsMinTop: CGFloat = KeyLayout.balloonHeadroom
    private var rowsBottomGap: CGFloat = 0
    private var rowsSideInsets: (left: CGFloat, right: CGFloat) = (0, 0)
    private var repeatTimer: Timer?
    private var lastSuggestionSig: BarSignature?
    private var wordDeleteTick = 0
    var onDeleteWord: (() -> Void)?
    private var lastSpaceTap: TimeInterval = 0
    private let commits = KeyCommitQueue()
    private var trackpadGesture = TrackpadGesture()
    var trackpadSpeed = TrackpadSpeed.defaultValue
    var doubleSpacePeriodEnabled = DoubleSpacePeriod.defaultValue
    private var backspaceHoldStart: TimeInterval = 0

    private var palette = KeyboardTheme.system.palette(systemDark: false)
    private var systemDark = false
    private var themeSettings = ThemeSettings()
    private var plainFill: UIColor { palette.keyFill.ui }
    private var specialFill: UIColor { palette.specialFill.ui }
    private var ink: UIColor { palette.keyInk.ui }
    private func inkFaded(_ a: Double) -> UIColor { palette.keyInk.alpha(a).ui }
    private var spaceInk: RGBA { palette.functionFill != nil ? palette.fnInk : palette.keyInk }
    private var fnFill: UIColor { palette.fnFill.ui }
    private var fnInk: UIColor { palette.fnInk.ui }
    private let themeBackdrop = UIView()
    private let wallpaperView = UIImageView()
    private let wallpaperDim = UIView()
    private let decorLayer = CAShapeLayer()
    private var decorShade: CAGradientLayer?
    private var decorGaps: [KeyboardDecoration.Gap]?
    private var sceneLayer: ThemeSceneLayer?
    private var decorWidth: CGFloat = 0
    private var auroraBand: CAGradientLayer?
    private var bgGradient: CAGradientLayer?
    private var auroraBandColors: [UInt32]?
    private var cornerGlyphLayer: CATextLayer?
    private var wallpaperActive = false
    private var wallpaperLoadedFor: CGSize = .zero
    private let wallpaperGate = SizedDecodeGate()
    private let themeScreenGate = SizedDecodeGate()
    private var pendingSettle: (size: CGSize, work: DispatchWorkItem)?
    private var settledSize: CGSize?
    private var themeAssets: LoadedThemeAssets?
    private var downloadedAssets: LoadedThemeAssets?
    private let themeImageView = UIImageView()
    private let foregroundView = UIImageView()
    private var themeScreenLoadedFor: (size: CGSize, sig: String)?
    private var builtAssetsSig: String?

    init(needsGlobe: Bool, inputController: UIInputViewController?, deferInitialBuild: Bool = false,
         onKey: @escaping (Key) -> Void) {
        self.needsGlobe = needsGlobe
        self.inputController = inputController
        self.onKey = onKey
        super.init(frame: .zero)
        let height = heightAnchor.constraint(equalToConstant: 216)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height
        isMultipleTouchEnabled = true
        backgroundColor = Self.touchableClear(dark: false)
        addSubview(rowsContainer)
        suggestionBar.isHidden = true
        addSubview(suggestionBar)
        if deferInitialBuild {
            initialBuildPending = true
        } else {
            StartupTrace.span("kv.initRebuild") { rebuild() }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit { repeatTimer?.invalidate() }

    private(set) var isTornDown = false
    func tearDown() {
        guard !isTornDown else { return }
        isTornDown = true
        dropSnapshot()
        repeatTimer?.invalidate(); repeatTimer = nil
        trackpadLink?.invalidate(); trackpadLink = nil
        altTimer?.cancel(); altTimer = nil
        commaTimer?.cancel(); commaTimer = nil
        dropAltHold()
        planeCache.removeAll()
        EmojiData.dropCaches()
        barEmojiTiles?.reset(); barEmojiTiles = nil
        letterKeys.removeAll(); shiftKeys = []; crossRowConstraints = []
        spaceBar = nil; spaceLogo = nil; spaceCode = nil; indentedRow = nil
        overlayPanel?.removeFromSuperview(); overlayPanel = nil
        keyEffects?.halt(); keyEffects = nil; fxRect = nil
        beatFlash?.halt(); beatFlash = nil
        keyFloat?.halt(); keyFloat = nil
        buddy?.halt(); buddy = nil
        leftBuddy?.halt(); leftBuddy = nil
        aiEye?.halt(); aiEye = nil
        rainbow?.halt(); rainbow = nil
        hueFill?.halt(); hueFill = nil
        mole?.halt(); mole = nil
        spotlight?.halt(); spotlight = nil
        wallpaperView.image = nil
        wallpaperLoadedFor = .zero
        themeImageView.image = nil; foregroundView.image = nil; themeScreenLoadedFor = nil
        wallpaperGate.cancel(); themeScreenGate.cancel()
        pendingSettle?.work.cancel(); pendingSettle = nil
        Self.stripSubviews(of: self, constraints: true)
        removeFromSuperview()
    }

    func dropCaches() {
        planeCache.removeAll()
        EmojiData.dropCaches()
        if let t = barEmojiTiles {
            t.reset()   // ô đang hiện giữ ảnh của nó; ô đang chờ (việc nền vừa bị bỏ) xin lại
            for (i, b) in emojiButtons.enumerated() where barEmojiWanted[i] != nil && b.title(for: .normal) == nil
                && (suggestionBar.emojiImages[i]?.isHidden ?? true) { applyBarEmoji(i) }
            t.flush()
        }
        KeyButton.dropTextSizeCache()
    }

    #if DEBUG
    var debugPlaneCacheCount: Int { planeCache.count }
    var debugWallpaperImage: UIImage? { wallpaperView.image }
    #endif

    static func stripSubviews(of v: UIView, constraints: Bool = false) {
        for s in v.subviews {
            stripSubviews(of: s, constraints: constraints)
            s.removeFromSuperview()
        }
        if constraints { v.removeConstraints(v.constraints) }
    }

    func setSuggestionsEnabled(_ on: Bool, reserveStrip: Bool? = nil, toolStrip: Bool = false) {
        let emojiBefore = emojiInBar
        let toolsBefore = toolStripOnly
        suggestionsEnabled = on
        stripReserved = reserveStrip ?? on
        toolStripOnly = toolStrip && !on && stripReserved
        toolStripChipOn = false
        lastSuggestionSig = nil        // chrome đổi → lượt show kế phải ghi lại UI
        dismissTranslatePopup()
        updateSuggestionChrome()
        if toolStripOnly != toolsBefore { setNeedsLayout() }
        if emojiInBar != emojiBefore { rebuild(); setNeedsLayout() }
    }

    var swipeDownDismissEnabled = SwipeDownDismiss.defaultValue {
        didSet {
            guard swipeDownDismissEnabled != oldValue else { return }
            if swipeDownDismissEnabled {
                let g = UIPanGestureRecognizer(target: self, action: #selector(swipeDismissPan(_:)))
                g.maximumNumberOfTouches = 1
                let gate = SwipeDismissGate()
                gate.startsInStrip = { [weak self] y in
                    guard let self else { return false }
                    return SwipeDownDismiss.starts(enabled: self.swipeDownDismissEnabled, y: y,
                                                   strip: self.stripReserved ? self.rowsContainer.frame.minY : 0)
                }
                swipeDismissGate = gate
                g.delegate = gate
                addGestureRecognizer(g)
                swipeDismissPanGR = g
            } else if let g = swipeDismissPanGR {
                removeGestureRecognizer(g)
                swipeDismissPanGR = nil
                swipeDismissGate = nil
            }
        }
    }
    private var swipeDismissPanGR: UIPanGestureRecognizer?
    private var swipeDismissGate: SwipeDismissGate?
    @objc private func swipeDismissPan(_ g: UIPanGestureRecognizer) {
        guard g.state == .ended else { return }
        let t = g.translation(in: self)
        if SwipeDownDismiss.fires(enabled: swipeDownDismissEnabled, dx: t.x, dy: t.y) {
            Self.clickModifier()
            inputController?.dismissKeyboard()
        }
    }
    #if DEBUG
    var debugSwipeDismissRecognizer: UIPanGestureRecognizer? { swipeDismissPanGR }
    #endif

    var dismissButtonEnabled = KeyboardDismissButton.defaultValue {
        didSet { if dismissButtonEnabled != oldValue { stripZonesKey = nil; setNeedsLayout() } }
    }
    private var dismissShownNow: Bool {
        KeyboardDismissButton.shown(enabled: dismissButtonEnabled, stripReserved: stripReserved,
                                    emojiPlane: plane == .emoji || plane == .emojiSearch)
    }
    private var dismissInset: CGFloat { KeyboardDismissButton.rightInset(shown: dismissShownNow) }
    private var dismissZoneMade = false
    private lazy var dismissZone: GuardedStripButton = {
        dismissZoneMade = true
        let b = GuardedStripButton(type: .custom)   // bấm có chủ đích (PressGuard): quệt nhầm là mất bàn phím
        b.owner = self
        b.logName = { "dismiss" }
        b.accessibilityLabel = L("Ẩn bàn phím")
        b.addAction(UIAction { [weak self] _ in
            Self.clickModifier()
            self?.inputController?.dismissKeyboard()
        }, for: .touchUpInside)
        addSubview(b)
        return b
    }()
    #if DEBUG
    var debugDismissButton: UIButton? { dismissZoneMade && !dismissZone.isHidden ? dismissZone : nil }
    #endif
    static func dismissZoneFrame(width: CGFloat, strip: CGFloat) -> CGRect {
        CGRect(x: width - KeyboardDismissButton.zoneWidth, y: 0, width: KeyboardDismissButton.zoneWidth, height: strip)
    }
    private func layoutDismissZone() {
        let show = dismissShownNow && bounds.width > 0
        if !show { if dismissZoneMade { dismissZone.isHidden = true }; return }
        let strip = max(rowsTopWanted, openStripNow)
        let f = Self.dismissZoneFrame(width: bounds.width, strip: strip)
        dismissZone.isHidden = false
        defer { bringSubviewToFront(dismissZone) }
        let key = DismissZoneKey(frame: f, rowTop: barRowKey, ink: palette.barInk)
        guard key != dismissZoneKey else { return }
        dismissZoneKey = key
        dismissZone.frame = f
        dismissZone.setImage(UIImage(systemName: "keyboard.chevron.compact.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)), for: .normal)
        dismissZone.tintColor = palette.barInk.ui.withAlphaComponent(0.45)
        dismissZone.contentEdgeInsets = barContentInsets(strip: strip)   // canh hàng chữ gợi ý như ☰ / 📋
    }
    private struct DismissZoneKey: Equatable { let frame: CGRect; let rowTop: CGFloat; let ink: RGBA }
    private var dismissZoneKey: DismissZoneKey?

    static let stripZoneWidth: CGFloat = 52
    private var burgerZoneMade = false
    private lazy var burgerZone: GuardedStripButton = {
        burgerZoneMade = true
        let b = GuardedStripButton(type: .custom)   // bấm có chủ đích (PressGuard)
        b.owner = self
        b.logName = { "menu" }
        b.isExit = { [weak self] in self?.templatesActive ?? false }   // bảng mẫu câu / công cụ đang mở: nút là nút đóng
        b.addAction(UIAction { [weak self] _ in self?.leftZoneTapped() }, for: .touchUpInside)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(burgerHold(_:)))
        hold.minimumPressDuration = 0.45
        b.addGestureRecognizer(hold)
        addSubview(b)
        return b
    }()
    enum LeftZone: Equatable { case templates, tools, oneHand, none }
    static func leftZone(templatesEnabled: Bool, toolsEnabled: Bool = false,
                         pad: Bool, split: Bool) -> LeftZone {
        if templatesEnabled { return .templates }
        if toolsEnabled { return .tools }
        return pad || split ? .none : .oneHand
    }
    private var leftZone: LeftZone {
        Self.leftZone(templatesEnabled: templatesEnabled, toolsEnabled: textToolsEnabled,
                      pad: Self.isPad, split: splitMode)
    }
    private func leftZoneTapped() {
        switch leftZone {
        case .templates, .tools: toggleTemplates()
        case .oneHand: toggleOneHandFromKeyboard()
        case .none: break
        }
    }
    private func leftZoneImage(pointSize: CGFloat) -> UIImage? {
        let name: String
        switch leftZone {
        case .oneHand:
            let side = oneHand == .off ? lastOneHandSide : oneHand
            name = side == .left ? "keyboard.onehanded.left" : "keyboard.onehanded.right"
        default: name = "line.3.horizontal"
        }
        return UIImage(systemName: name,
                       withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold))
    }
    private func applyLeftZoneAccessibility(_ b: UIButton) {
        switch leftZone {
        case .oneHand:
            b.accessibilityLabel = oneHand == .off ? L("Bật chế độ một tay") : L("Thoát chế độ một tay")
            b.accessibilityHint = nil
        case .tools:
            b.accessibilityLabel = templatesActive ? L("Đóng công cụ văn bản") : L("Công cụ văn bản")
            b.accessibilityHint = Self.isPad ? nil : L("Giữ lâu để bật hoặc tắt chế độ một tay")
        default:
            b.accessibilityLabel = templatesActive ? L("Đóng mẫu câu") : L("Mẫu câu")
            b.accessibilityHint = Self.isPad ? nil : L("Giữ lâu để bật hoặc tắt chế độ một tay")
        }
    }

    @objc private func burgerHold(_ g: UILongPressGestureRecognizer) {
        if g.state == .began { burgerHoldBegan() }
    }
    private func burgerHoldBegan() {
        guard burgerZone.holdFires() else { return }
        toggleOneHandFromKeyboard()
    }
    private func toggleOneHandFromKeyboard() {
        guard !Self.isPad else { return }
        Self.clickModifier()
        setOneHand(OneHand.toggled(oneHand, preferred: lastOneHandSide))
    }

    private func barRowTop(strip: CGFloat) -> CGFloat {
        SuggestionBarHeight.rowTop(strip: strip, capGap: rowSpec.gap, row: barRowNow, topPad: Self.barTopPad)
    }
    private func barContentInsets(strip: CGFloat) -> UIEdgeInsets {
        let (y, h) = suggestionRowSpan()
        let top = max(y, 0)
        return UIEdgeInsets(top: top, left: 0, bottom: max(strip - h - top, 0), right: 0)
    }
    private var barRowKey: CGFloat { let s = suggestionRowSpan(); return s.y * 1024 + s.h }

    private func layoutSuggestionBar() {
        let w = Self.stripZoneWidth
        let right = barRightExtras
        let (y, h) = suggestionRowSpan()
        let f = CGRect(x: w + leftBuddyInset, y: y, width: max(bounds.width - w - leftBuddyInset - right, 0), height: h)
        if suggestionBar.frame != f { suggestionBar.frame = f }
    }

    private func suggestionRowSpan() -> (y: CGFloat, h: CGFloat) {
        let top = barRowTop(strip: max(rowsTopWanted, openStripNow))
        let room = rowsContainer.frame.height > 0 ? rowsContainer.frame.minY - top : .greatestFiniteMagnitude
        let h = max(min(barRowNow, room), min(barRowNow, SuggestionBarHeight.baseRow))
        let squeeze = rowsContainer.frame.height > 0
            ? min(0, rowsContainer.frame.minY - (top + h)) : 0
        return (top + squeeze, h)
    }

    private func layoutStripZones() {
        let open = stripChromeOn && plane != .emoji && plane != .emojiSearch
        let zone = leftZone
        let hideBurger = !open || zone == .none
        if burgerZoneMade || !hideBurger { burgerZone.isHidden = hideBurger }
        layoutDismissZone()   // trước guard: dải trống (ô mật khẩu) vẫn có ⌄
        layoutClipboardExtras(stripOpen: open)
        layoutBuddy(stripOpen: open)
        layoutEmojiBarButton()
        guard open, bounds.width > 0 else { stripZonesKey = nil; return }
        let strip = max(rowsTopWanted, openStripNow)
        let key = StripZonesKey(width: bounds.width, strip: strip, rowTop: barRowKey,
                                templates: templatesActive, ink: palette.barInk,
                                zone: zone, oneHand: oneHand, lastSide: lastOneHandSide)
        guard burgerZoneMade || !hideBurger else { stripZonesKey = nil; return }
        defer { bringSubviewToFront(burgerZone) }
        guard key != stripZonesKey else { return }
        stripZonesKey = key
        let w = Self.stripZoneWidth
        burgerZone.frame = CGRect(x: 0, y: 0, width: w, height: strip)
        let ink = palette.barInk.ui
        burgerZone.setImage(leftZoneImage(pointSize: 13), for: .normal)
        let lit = zone == .oneHand ? oneHand != .off : templatesActive
        burgerZone.tintColor = ink.withAlphaComponent(lit ? 0.9 : 0.45)
        applyLeftZoneAccessibility(burgerZone)
        burgerZone.contentEdgeInsets = barContentInsets(strip: strip)
    }
    private struct StripZonesKey: Equatable {
        let width: CGFloat, strip: CGFloat, rowTop: CGFloat, templates: Bool, ink: RGBA
        let zone: LeftZone, oneHand: OneHandSide, lastSide: OneHandSide
    }
    private var stripZonesKey: StripZonesKey?

    private var rowHeightAdjust: CGFloat = 0
    private var keyboardRaise: CGFloat = 0

    var numberRowEnabled = false {
        didSet { if numberRowEnabled != oldValue { rebuild() } }
    }
    static let numberRowKey = "numberRow"
    var numberRowFullHeight = false {
        didSet { if numberRowFullHeight != oldValue { rebuild() } }
    }
    var spaceSideKey: SpaceSideKey = .defaultValue {
        didSet { if spaceSideKey != oldValue { rebuild() } }
    }
    var largeKeys = LargeKeys.defaultValue {
        didSet { if largeKeys != oldValue { rebuild() } }
    }
    private var largeKeysActive: Bool { largeKeys && !Self.isPad }
    var emojiKeyPlacement: EmojiKeyPlacement = .defaultValue {
        didSet { if emojiKeyPlacement != oldValue { rebuild(); setNeedsLayout() } }
    }
    var emojiInBar: Bool {
        EmojiKeyPlacement.emojiInBar(emojiKeyPlacement, barShown: stripChromeOn, pad: Self.isPad)
    }
    var emojiKeyDropped: Bool {
        EmojiKeyPlacement.dropsBottomKey(emojiKeyPlacement, barShown: stripChromeOn, pad: Self.isPad)
    }
    private var stripButtonNow: EmojiKeyPlacement.StripButton? {
        EmojiKeyPlacement.stripButton(emojiKeyPlacement, barShown: stripChromeOn, pad: Self.isPad,
                                      translateAvailable: translateChipLabel != nil)
    }

    private var altNumbersSetting = true
    private var altSymbolsSetting = false
    var altAccessibility = false {
        didSet { if altAccessibility != oldValue { rebuild() } }
    }
    private var activeAlts: [Character: String] = [:]
    private var builtAlts: [Character: String] = [:]
    private func currentAlts() -> [Character: String] {
        if Self.isPad { return KeyAlternates.padMap() }
        return KeyAlternates.map(numbers: altNumbersSetting, symbols: altSymbolsSetting,
                          numberRow: numberRowEnabled, isPad: Self.isPad, accessibility: altAccessibility)
    }
    func configureKeyAlternates(numbers: Bool, symbols: Bool, holdShift: Bool = true, flickDown: Bool = false) {
        holdShiftSetting = holdShift
        flickDownSetting = flickDown
        shiftAlts = currentShiftAlts()
        guard numbers != altNumbersSetting || symbols != altSymbolsSetting else { return }
        altNumbersSetting = numbers; altSymbolsSetting = symbols
        rebuild()
    }

    private var holdShiftSetting = true
    private var shiftAlts: [Character: String] = [:]
    private var shiftHold = ShiftHold()
    private(set) var literalTextInFlight = false
    private func currentShiftAlts() -> [Character: String] {
        KeyAlternates.shiftMap(enabled: holdShiftSetting, numbers: altNumbersSetting,
                               symbols: altSymbolsSetting, numberRow: numberRowEnabled,
                               isPad: Self.isPad, accessibility: altAccessibility)
    }
    private func shiftTouchDown(_ sender: KeyButton) {
        let t = sender.gateDownTime   // ⇧ qua cổng PressGuard: giờ chạm thật, không phải lúc bật
            ?? sender.lastBeganTouch.flatMap { $0.view === sender && $0.phase == .began ? $0.timestamp : nil }
        shiftDown(now: t ?? CACurrentMediaTime())
        Self.clickShift(shift == .caps ? .caps : (shift == .on ? .on : .off))
    }
    private func shiftDown(now: TimeInterval) {
        shift = Self.fromCase(shiftHold.down(Self.toCase(shift), now: now))
        shiftByHand = shift == .on
        shiftTouchedByHand = true
        applyShiftAppearance()
    }
    private(set) var shiftTouchedByHand = false
    private var shiftByHand = false
    private func shiftUp() {
        let s = Self.fromCase(shiftHold.up(Self.toCase(shift)))
        if s != shift { shift = s; applyShiftAppearance() }
    }
    private static func toCase(_ s: ShiftState) -> SuggestionCase.Shift {
        switch s { case .off: return .off; case .on: return .once; case .caps: return .capsLock }
    }
    private static func fromCase(_ s: SuggestionCase.Shift) -> ShiftState {
        switch s { case .off: return .off; case .once: return .on; case .capsLock: return .caps }
    }
    private func shiftSymbol(for b: KeyButton, time: TimeInterval) -> String? {
        guard shiftKeyTracking else { shiftHold.cancel(); return nil }
        guard let base = letterKeys.first(where: { $0.button === b })?.base.first else { return nil }
        return shiftHold.symbol(base, map: shiftAlts, now: time)
    }
    private func holdShiftForLetter(time: TimeInterval) {
        guard shiftKeyTracking else { shiftHold.cancel(); return }
        let s = Self.fromCase(shiftHold.letter(Self.toCase(shift), now: time))
        if s != shift { shift = s; shiftByHand = true; applyShiftAppearance() }
    }
    private var shiftKeyTracking: Bool {
        #if DEBUG
        if let t = debugShiftTrackingOverride { return t }
        #endif
        return shiftKeys.contains { $0.isTracking || $0.gateActive }
    }
    #if DEBUG
    var debugShiftTrackingOverride: Bool?
    #endif
    private func typeShiftSymbol(_ sym: String, on b: KeyButton) {
        Self.clickLetter()
        showBalloon(over: b, text: sym)
        fxMark(b)
        literalTextInFlight = true
        tapped(.text(sym))
        literalTextInFlight = false
    }
    var altHoldActive: Bool { !currentAlts().isEmpty }
    private var flickDownSetting = false
    private var flickDownActive: Bool {
        flickDownSetting && KeyAlternates.flickDownEnabled(setting: true, swipeTyping: swipeEnabled,
                                                           isPad: Self.isPad, alternates: activeAlts)
    }
    private var flickUpActive: Bool {
        flickDownSetting && KeyAlternates.flickUpEnabled(setting: true, isPad: Self.isPad, alternates: activeAlts)
    }
    private var altHold: (id: ObjectIdentifier, button: KeyButton, hold: KeyAlternates.Hold)?
    private var altTimer: DispatchWorkItem?

    private var landscapeCache: (size: CGSize, landscape: Bool)?
    struct LayoutHint: Equatable {
        var width: CGFloat
        var screen: CGSize?
    }
    var layoutHint: LayoutHint? {
        didSet { if layoutHint != oldValue { phoneFormCache = nil; landscapeCache = nil } }
    }
    private var layoutWidth: CGFloat { KeyLayout.layoutWidth(bounds: bounds.width, hint: layoutHint?.width) }
    private var isLandscapeNow: Bool {
        if !Self.isPad, layoutWidth > 0 { return phoneForm != .portrait }
        if let c = landscapeCache, c.size == bounds.size, window != nil { return c.landscape }
        if let o = window?.windowScene?.interfaceOrientation {
            landscapeCache = (bounds.size, o.isLandscape)
            return o.isLandscape
        }
        return UIDevice.current.userInterfaceIdiom == .phone && layoutWidth > 500
    }
    private var phoneFormCache: (size: CGSize, form: KeyLayout.PhoneForm)?
    private var phoneForm: KeyLayout.PhoneForm {
        if let c = phoneFormCache, c.size == bounds.size { return c.form }
        let t = traitCollection
        var screen = window?.windowScene?.screen.bounds.size ?? layoutHint?.screen
        #if DEBUG
        if let s = debugScreenSize { screen = s }
        #endif
        let f = KeyLayout.phoneForm(viewWidth: layoutWidth, screenSize: screen,
                                    regularBoth: t.horizontalSizeClass == .regular && t.verticalSizeClass == .regular)
        if window != nil, bounds.width > 0 { phoneFormCache = (bounds.size, f) }
        return f
    }
    private var safeBottom: CGFloat = 0
    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        syncSafeBottom()
    }
    private func syncSafeBottom() {
        var v = safeAreaInsets.bottom
        #if DEBUG
        if let o = debugSafeOverride { v = o }
        #endif
        let s = KeyLayout.keyboardSafeBottom(pad: Self.isPad, viewSafeBottom: v)
        if s != safeBottom { safeBottom = s; updateSuggestionChrome() }
    }
    private var bottomInset: CGFloat { safeBottom + keyboardRaise }
    var rowSpec: KeyGeometry.RowSpec {
        let pad = Self.isPad
        let landscape = isLandscapeNow
        let width = layoutWidth
        let form: KeyLayout.PhoneForm? = (!pad && width > 0) ? phoneForm : nil
        let base: CGFloat
        if pad {
            base = landscape ? 300 : 240
        } else {
            base = form.map(KeyLayout.phoneKeyAreaBase) ?? (landscape ? 162 : KeyGeometry.phonePortraitBase)
        }
        return KeyGeometry.rowSpec(pad: pad, landscape: landscape, unfolded: form == .unfolded,
                                   width: width, base: base, adjust: rowHeightAdjust,
                                   homeButton: !pad && needsGlobe)
    }
    private var bottomTrim: CGFloat { rowSpec.bottomTrim }
    private func keyAreaHeight() -> CGFloat {
        rowSpec.keyArea(numberRow: numberRowEnabled, fullHeight: numberRowFullHeight)
    }
    private func rowUnitHeight() -> CGFloat { rowSpec.unit }
    private var sideMarginNow: CGFloat { rowSpec.sideMargin }
    private var keyGapNow: CGFloat { rowSpec.keyGap }

    #if DEBUG
    func debugSetRowAdjust(_ a: Int) {
        rowHeightAdjust = CGFloat(KeyGeometry.RowAdjust.clamp(a))
        lastLayoutWidth = -1; setNeedsLayout(); rebuild()
    }
    func debugSetRaise(_ r: Int) {
        keyboardRaise = CGFloat(KeyGeometry.RowAdjust.clampRaise(r))
        updateSuggestionChrome(); setNeedsLayout()
    }
    func debugSetBarHeight(_ h: SuggestionBarHeight) {
        barHeight = h
        updateSuggestionChrome(); setNeedsLayout()
    }
    var debugOpenStrip: CGFloat { openStripNow }
    var debugBarRow: CGFloat { barRowNow }
    var debugSlotFontSize: CGFloat { slotFont.pointSize }
    var debugSlotHitRect: CGRect {
        guard let b = slotButtons.first else { return .zero }
        return convert(b.bounds.inset(by: b.hitInsets ?? .zero), from: b)
    }
    #endif
    private var openStripNow: CGFloat {
        let spec = rowSpec
        let base = spec.stock
            ? KeyGeometry.StockSize.openStrip(width: layoutWidth, landscape: isLandscapeNow,
                                              homeButton: needsGlobe) ?? Self.openStrip
            : Self.openStrip
        return base + barHeight.delta(landscape: barLandscapeCap)
    }
    private var barHeight = SuggestionBarHeight.defaultValue
    private var barLandscapeCap: Bool { !Self.isPad && layoutWidth > 0 && phoneForm == .landscape }
    private var barRowNow: CGFloat { barHeight.rowHeight(landscape: barLandscapeCap) }
    private var headroomNow: CGFloat {
        KeyLayout.headroom(needsBalloon: keyPreviewEnabled || !activeAlts.isEmpty)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        landscapeCache = nil; phoneFormCache = nil
        if window != nil { lastLayoutWidth = -1; setNeedsLayout(); Self.releaseSystemTouchDelays(for: self) }
    }

    @discardableResult
    static func releaseSystemTouchDelays(for view: UIView) -> Int {
        var all: [UIGestureRecognizer] = []
        var v: UIView? = view.superview
        while let cur = v { all += cur.gestureRecognizers ?? []; v = cur.superview }
        if let w = view.window, w !== view.superview { all += w.gestureRecognizers ?? [] }
        return releaseTouchDelays(all)
    }

    @discardableResult
    static func releaseTouchDelays(_ recognizers: [UIGestureRecognizer]) -> Int {
        var changed = 0
        for g in recognizers where g.delaysTouchesBegan || g.delaysTouchesEnded {
            g.delaysTouchesBegan = false
            g.delaysTouchesEnded = false
            changed += 1
        }
        return changed
    }

    private var chromeMode: KeyLayout.ChromeMode {
        switch plane {
        case .emoji: return .emoji
        case .emojiSearch: return .emojiSearch
        default: return .keys
        }
    }

    private func updateSuggestionChrome() {
        let visible = (suggestionsEnabled || toolStripChipOn) && plane != .emoji && plane != .emojiSearch
        let strip = KeyLayout.stripHeight(reserved: stripReserved, open: openStripNow)
        let spec = rowSpec
        let headroom = headroomNow
        let c = KeyLayout.chrome(keyArea: spec.keyArea(numberRow: numberRowEnabled, fullHeight: numberRowFullHeight),
                                 strip: strip, mode: chromeMode, headroom: headroom)
        if rowsTopWanted != c.rowsTop { rowsTopWanted = c.rowsTop; setNeedsLayout() }
        baseRequestedHeight = KeyLayout.requestedHeight(spec: spec, numberRow: numberRowEnabled,
                                                        numberRowFullHeight: numberRowFullHeight,
                                                        strip: strip, headroom: headroom, mode: chromeMode,
                                                        bottomInset: bottomInset)
        applyHeightConstant()
        if rowsBottomGap != bottomInset || rowsHeightWanted != c.rows || rowsMinTop != c.minTop {
            rowsBottomGap = bottomInset; rowsHeightWanted = c.rows; rowsMinTop = c.minTop
            setNeedsLayout()
        }
        if rowsContainer.headerHeight != nil { rowsContainer.headerHeight = KeyLayout.emojiSearchBarHeight(strip: strip) }
        suggestionBar.isHidden = !visible
        suggestionBar.alpha = 1
        if !visible { if pasteCardMade { pasteCard.isHidden = true }; notePasteOffer(false) }   // emoji plane
        lastSuggestionSig = nil   // chrome đổi → lượt show kế ghi lại (kể cả thẻ Dán)
        if visible { buildSuggestionPoolIfNeeded() }
        refreshBarFonts()
        refreshBarHitInsets()
        layoutEmojiBarButton()   // 😊 Thanh trên: ẩn/hiện theo plane ngay (không đợi layoutSubviews)
    }

    private var lastLayoutWidth: CGFloat = 0
    #if DEBUG
    static var debugNeedsLayoutLog: [String]?
    final class TraceLayer: CALayer {
        override func setNeedsLayout() {
            if KeyboardView.debugNeedsLayoutLog != nil { KeyboardView.debugNeedsLayoutLog!.append(Thread.callStackSymbols.prefix(12).joined(separator: "\n")) }
            super.setNeedsLayout()
        }
    }
    override class var layerClass: AnyClass { TraceLayer.self }
    #endif
    override func layoutSubviews() {
        #if DEBUG
        Self.perfLayoutPasses += 1
        #endif
        inLayoutPass = true
        defer { inLayoutPass = false }
        StartupTrace.span("kv.layout") { layoutSubviewsBody() }
    }
    private func layoutSubviewsBody() {
        if initialBuildPending, !rebuildDeferred, !isTornDown, snapState != .armed { rebuild() }
        if Self.isPad { KeyButton.padLandscape = isLandscapeNow }   // phím tự áp cỡ chữ theo hướng
        super.layoutSubviews()
        letterGeometryCache = nil
        syncSafeBottom()
        if bounds.width != lastLayoutWidth {
            lastLayoutWidth = bounds.width
            updateSuggestionChrome()
            if splitSetting, splitMode || builtSplit { rebuild() }
            else if builtGeom != nil, builtGeom != geomSig { rebuild() }
        }
        applyOversizeShift()
        syncKeyEffectsSpace()
        applyOneHand()
        layoutRowsArea()
        if snapState == .armed || snapState == .showing { layoutSnapshot() }   // khung vùng phím đã biết
        if let r = indentedRow {
            let inset = KeyGeometry.indentedMargin(width: keysWidth, margin: sideMarginNow,
                                                   gap: keyGapNow, units: indentedRowInset)
            if r.margins.left != inset {
                r.margins = UIEdgeInsets(top: rowSpec.gap, left: inset, bottom: 0, right: inset)
            }
        }
        applyBottomTrim()
        if plane == .keypad { applyKeypadMetrics() }
        layoutSuggestionBar()
        layoutStripZones()
        layoutOverlayPanel()
        layoutBackdrop()
        if balloonMade { balloonHost.shareCoordinateSpace(with: self) }
        mole?.shareCoordinateSpace(with: self)
        spotlight?.shareCoordinateSpace(with: self)
        StartupTrace.span("kv.wallpaper+screens") {
            loadWallpaperIfNeeded()
            loadThemeScreensIfNeeded()
        }
        logGeometryIfChanged()
        if pasteCardMade, pasteCard.superview != nil, !pasteCard.isHidden {   // xoay màn hình
            let w = Self.stripZoneWidth
            let clipW = barRightExtras   // chừa nút 📋 / 😊
            pasteCard.frame = CGRect(x: w, y: Self.barTopPad, width: max(bounds.width - w - clipW, 0),
                                     height: openStripNow - Self.barTopPad)
        }
    }

    private(set) var oversizeShift: CGFloat = 0
    private var layoutHeight: CGFloat { bounds.height - oversizeShift }
    private func applyOversizeShift() {
        let k = traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
        let s = KeyRowLayout.oversizeShift(viewHeight: bounds.height, requested: requestedHeight + heightNudge, scale: k)
        oversizeShift = s
        if bounds.origin.y != -s { bounds.origin.y = -s }
    }

    private func layoutRowsArea() {
        let a = KeyRowLayout.rowsArea(viewHeight: layoutHeight, bottomInset: rowsBottomGap, top: rowsTopWanted,
                                      rows: rowsHeightWanted, minTop: rowsMinTop)
        let exact = CGRect(x: rowsSideInsets.left, y: a.top,
                           width: max(bounds.width - rowsSideInsets.left - rowsSideInsets.right, 0), height: a.height)
        let k = traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
        let f = KeyRowLayout.rounded(x0: exact.minX, x1: exact.maxX, y0: exact.minY, y1: exact.maxY, scale: k)
        if rowsContainer.exactFrame != exact { rowsContainer.exactFrame = exact; rowsContainer.setNeedsLayout() }
        if rowsContainer.frame != f { rowsContainer.frame = f }
    }

    struct SuggestionSet {
        var literal: String? = nil
        var word: String? = nil
        var word2: String? = nil       // ứng viên inline thứ hai (khi không có emoji)
        var moreWords: [String] = []
        var emojis: [String] = []
        var nextWords: [String] = []   // gợi ý khi CHƯA gõ (đầu câu / sau space)
        var paste = false               // thẻ Dán thay bar (vừa copy, xem controller)
        var pasteIsImage = false        // clipboard là ẢNH: bàn phím không chèn được → chỉ hướng dẫn
        var restoreLabel: String? = nil // ô "Khôi phục" sau vuốt ⌫ xoá theo từ (slot đầu)
        var restorePayload: String? = nil // payload ô restoreLabel (nil = restoreToken; toolUndoToken = hoàn tác công cụ văn bản)
        var number: String? = nil       // chip số (NumberChips) — luôn ở slot GIỮA, payload numberToken
        var math: String? = nil         // kết quả phép tính "…=" (MathResults) — slot ĐẦU, payload mathToken
        var clipChips: [(display: String, insert: String)] = []
        var actionLabel: String? = nil  // chip hành động slot đầu ("Thêm dấu" / "Hoàn tác")…
        var actionPayload: String? = nil // …và payload (addTonesToken / undoTonesToken)
        var correction = false
        var isEmpty: Bool {
            literal == nil && word == nil && word2 == nil && moreWords.isEmpty && emojis.isEmpty && nextWords.isEmpty
                && number == nil && math == nil
        }
    }

    private var slotButtons: [KeyButton] { suggestionBar.slots }
    private var emojiButtons: [KeyButton] { suggestionBar.emojis }
    private var slotDividers: [UIView] { suggestionBar.dividers }
    private var slotFont = UIFont.systemFont(ofSize: 17, weight: .regular)
    private var chipFont = UIFont.systemFont(ofSize: 14, weight: .regular)
    private func refreshBarFonts() {
        let cap = barLandscapeCap
        let s = barHeight.slotFontSize(landscape: cap), c = barHeight.chipFontSize(landscape: cap)
        let pixel = Self.labelFonts.font == .pixel && Self.labelFonts.custom == nil
        func make(_ size: CGFloat) -> UIFont {
            pixel ? KeyLabelFonts.make(.pixel, .regular, size: size, compact: nil) : .systemFont(ofSize: size, weight: .regular)
        }
        if slotFont.pointSize != s || barPixelFont != pixel { slotFont = make(s) }
        if chipFont.pointSize != c || barPixelFont != pixel { chipFont = make(c) }
        barPixelFont = pixel
    }
    private var barPixelFont = false
    private var barInkApplied: UIColor?
    private var barLabelInkApplied: UIColor?
    private var suggestionInk = SuggestionInk.defaultValue
    private var barWired = false

    private final class SuggestionBar: UIView {
        static let poolSize = SuggestionCount.max
        let slots: [KeyButton]
        let labels: [UILabel]
        let emojis: [KeyButton]
        let dividers: [UIView]
        let pill = UIView()
        private(set) var pillIndex: Int?
        private(set) var cellFrames: [CGRect] = []
        private var laidOut: CGSize = .zero
        private var emojiCount = 0
        var setting = SuggestionCount.auto {
            didSet { if setting != oldValue { relayout() } }
        }
        private(set) var slotCount = SuggestionCount.autoSlots
        var onSlotCountChange: (() -> Void)?
        var widthSensitive = false
        private(set) var chipCount = 0
        var hitInsets: UIEdgeInsets = .zero

        init(makeSlot: () -> KeyButton) {
            slots = (0..<Self.poolSize).map { _ in makeSlot() }
            labels = (0..<Self.poolSize).map { _ in UILabel() }
            emojis = (0..<3).map { _ in makeSlot() }
            dividers = (0..<(Self.poolSize - 1)).map { _ in UIView() }
            super.init(frame: .zero)
            pill.isUserInteractionEnabled = false
            pill.isHidden = true
            pill.layer.cornerCurve = .continuous
            addSubview(pill)
            for (b, l) in zip(slots, labels) {
                l.textAlignment = .center
                l.lineBreakMode = .byTruncatingMiddle   // như titleLabel UIButton cũ
                l.minimumScaleFactor = 0.7              // ô cố định: chữ dài co lại, không nở ô
                l.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                b.addSubview(l)
                addSubview(b)
            }
            for b in emojis {
                b.titleFont = .systemFont(ofSize: 20)   // vừa content box 22pt
                b.isHidden = true
                addSubview(b)
            }
            for d in dividers { d.isUserInteractionEnabled = false; addSubview(d) }
        }
        convenience init() { self.init(makeSlot: { KeyButton() }) }
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != laidOut else { return }
            laidOut = bounds.size
            relayout()
        }

        private func relayout() {
            let n = SuggestionCount.fit(setting, barWidth: bounds.width)
            let changed = n != slotCount
            slotCount = n
            let w = bounds.width / CGFloat(n), h = bounds.height
            cellFrames = (0..<n).map { CGRect(x: CGFloat($0) * w, y: 0, width: w, height: h) }
            layoutSlots()
            layoutEmojis()
            if changed || widthSensitive { onSlotCountChange?() }
        }

        func setChipCount(_ n: Int) {
            let n = min(max(n, 0), 3)
            guard n != chipCount else { return }
            chipCount = n
            layoutSlots()
        }
        private func layoutSlots() {
            guard !cellFrames.isEmpty else { return }
            let n = chipCount > 0 ? chipCount : slotCount
            let cw = bounds.width / CGFloat(n), h = bounds.height
            for (i, b) in slots.enumerated() {
                let cell = i < n ? CGRect(x: CGFloat(i) * cw, y: 0, width: cw, height: h)
                    : i < cellFrames.count ? cellFrames[i] : .zero
                b.frame = cell == .zero ? .zero : cell.insetBy(dx: 3, dy: 0)
                labels[i].frame = b.bounds
                Self.fitShrink(labels[i])
            }
            for (i, d) in dividers.enumerated() {
                let x = i + 1 < n ? CGFloat(i + 1) * cw : i < cellFrames.count ? cellFrames[i].maxX : 0
                d.frame = CGRect(x: x - 0.5, y: 4, width: 1, height: max(h - 8, 0))
            }
            layoutPill()
        }

        func setPill(_ i: Int?) {
            guard i != pillIndex else { return }
            pillIndex = i
            layoutPill()
        }
        private func layoutPill() {
            guard let i = pillIndex, i < slots.count, slots[i].frame != .zero else { pill.isHidden = true; return }
            let f = slots[i].frame.insetBy(dx: 1, dy: -3)
            pill.frame = f
            pill.layer.cornerRadius = min(8, f.height / 2)
            pill.isHidden = false
        }
        var usableDividers: Int { (chipCount > 0 ? chipCount : slotCount) - 1 }
        var shownCells: Int { max(slotCount, chipCount) }

        func setEmojiCount(_ n: Int) {
            guard n != emojiCount else { return }
            emojiCount = n
            layoutEmojis()
        }
        private func layoutEmojis() {
            guard let c = cellFrames.last, emojiCount > 0 else { return }
            let ew = c.width / CGFloat(emojiCount)
            for (i, b) in emojis.enumerated() where i < emojiCount {
                b.frame = CGRect(x: c.minX + CGFloat(i) * ew, y: 0, width: ew, height: c.height)
                if let v = emojiImages[i] { v.frame = emojiImageFrame(in: b.bounds) }
            }
        }

        private(set) var emojiImages: [UIImageView?] = [nil, nil, nil]
        private var emojiImageSide: CGFloat = 0
        func emojiImageView(_ i: Int, side: CGFloat) -> UIImageView {
            if side != emojiImageSide {
                emojiImageSide = side
                for (j, v) in emojiImages.enumerated() { v?.frame = emojiImageFrame(in: emojis[j].bounds) }
            }
            if let v = emojiImages[i] { return v }
            let v = UIImageView()
            v.contentMode = .scaleAspectFit
            v.isUserInteractionEnabled = false
            v.isAccessibilityElement = false
            v.frame = emojiImageFrame(in: emojis[i].bounds)
            emojis[i].addSubview(v)
            emojiImages[i] = v
            return v
        }
        func hideEmojiImage(_ i: Int) {
            guard let v = emojiImages[i], !v.isHidden else { return }
            v.isHidden = true
            v.image = nil
        }
        private func emojiImageFrame(in b: CGRect) -> CGRect {
            let s = emojiImageSide
            let k = traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
            return CGRect(x: ((b.width - s) / 2 * k).rounded() / k, y: ((b.height - s) / 2 * k).rounded() / k,
                          width: s, height: s)
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            bounds.inset(by: hitInsets).contains(point)
        }

        func setText(_ i: Int, _ text: String, font: UIFont) {
            let l = labels[i]
            guard l.text != text || l.font !== font else { return }
            l.text = text
            if l.font !== font { l.font = font }
            slots[i].accessibilityLabel = text
            Self.fitShrink(l)
        }

        static func fitShrink(_ l: UILabel) {
            let n = CGFloat(l.text?.count ?? 0)
            let need = l.bounds.width <= 0 || n * l.font.pointSize * 0.95 > l.bounds.width
            if l.adjustsFontSizeToFitWidth != need { l.adjustsFontSizeToFitWidth = need }
        }
    }

    private var barHitStrip: CGFloat = -1
    private func refreshBarHitInsets() {
        guard barWired else { return }
        let strip = openStripNow
        guard strip != barHitStrip else { return }
        barHitStrip = strip
        let barHit = UIEdgeInsets(top: -8, left: -3, bottom: -max(strip - barRowNow - barRowTop(strip: strip), 0), right: -3)
        suggestionBar.hitInsets = UIEdgeInsets(top: barHit.top, left: 0, bottom: barHit.bottom, right: 0)
        for b in slotButtons + emojiButtons { b.hitInsets = barHit }
    }

    private func buildSuggestionPoolIfNeeded() {
        guard !barWired else { return }
        barWired = true
        suggestionBar.onSlotCountChange = { [weak self] in
            guard let self, let set = self.lastShownSet else { return }
            self.lastSuggestionSig = nil
            self.showSuggestions(set)
        }
        barHitStrip = -1
        refreshBarHitInsets()
        for (i, b) in slotButtons.enumerated() { b.logName = TouchLogName("slot", i) }
        for (i, b) in emojiButtons.enumerated() { b.logName = TouchLogName("emoji-slot", i) }
        for b in slotButtons + emojiButtons {
            b.backgroundColor = .clear
            b.isMultipleTouchEnabled = true
            b.addAction(UIAction { [weak b] _ in b?.downPayload = b?.payload }, for: .touchDown)
            b.addAction(UIAction { [weak self, weak b] _ in
                guard let b else { return }
                let s = b.downPayload ?? b.payload
                b.downPayload = nil
                if let s { self?.onSuggestion?(s); self?.buddy?.cheer() }
            }, for: .touchUpInside)
            b.addAction(UIAction { [weak b] _ in b?.downPayload = nil }, for: [.touchCancel, .touchUpOutside])
        }
    }

    static let templates: [(label: String, text: String)] = {
        guard let url = Bundle(for: KeyboardView.self)
                .url(forResource: "ios-mau-cau", withExtension: "yml"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [("👋", "Chào buổi sáng"), ("😴", "Chúc ngủ ngon"), ("", "Miss you")] }
        let parsed = parseTemplatesYAML(text)
        return parsed.isEmpty ? [("👋", "Chào buổi sáng")] : parsed
    }()

    static func parseTemplatesYAML(_ text: String) -> [(label: String, text: String)] {
        text.split(separator: "\n").compactMap { line in
            var s = line.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty, !s.hasPrefix("#"), s.hasPrefix("- ") else { return nil }
            s = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") {
                s = String(s.dropFirst().dropLast())
                    .replacingOccurrences(of: "\\\"", with: "\"")
            }
            guard !s.isEmpty else { return nil }
            if let r = s.range(of: " | ") {
                let body = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                guard !body.isEmpty else { return nil }
                return (String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces), body)
            }
            return ("", s)
        }
    }

    private var userTemplatesCache: [(label: String, text: String)]?
    private var userTemplates: [(label: String, text: String)] {
        if let c = userTemplatesCache { return c }
        let c: [(label: String, text: String)]
        DynamicSnippets.migrateIfNeeded(UserDefaultsProvider.shared)
        if let raw = UserDefaultsProvider.shared?.array(forKey: "userTemplates") as? [[String: String]] {
            c = raw.compactMap { e in
                guard let t = e["text"], !t.isEmpty else { return nil }
                return (e["label"] ?? "", t)
            }
        } else {
            c = Self.templates
        }
        userTemplatesCache = c
        return c
    }
    #if DEBUG
    var debugTemplatesLoaded: Bool { userTemplatesCache != nil }
    var debugBurgerIconMidY: CGFloat {
        let i = burgerZone.contentEdgeInsets
        return burgerZone.frame.minY + (i.top + burgerZone.frame.height - i.bottom) / 2
    }
    var debugBurgerVisible: Bool { burgerZoneMade && burgerZone.superview != nil && !burgerZone.isHidden }
    var debugLeftZone: LeftZone { leftZone }
    func debugTapLeftZone() { burgerZone.sendActions(for: .touchUpInside) }
    var debugLeftZoneSymbol: String? { burgerZone.accessibilityLabel }
    var debugInTemplates: Bool { plane == .templates }
    @discardableResult
    func debugSelectTemplateChip(_ index: Int) -> Bool {
        guard let chips = rowsContainer.arrangedSubviews.lazy.compactMap({ $0 as? TemplateChipsView }).first
        else { return false }
        return chips.debugSelect(index)
    }
    var debugTemplateHasAdd: Bool {
        rowsContainer.arrangedSubviews.lazy.compactMap { $0 as? TemplateChipsView }.first?.debugHasAdd ?? false
    }
    var debugTemplateItemCount: Int {
        rowsContainer.arrangedSubviews.lazy.compactMap { $0 as? TemplateChipsView }.first?.debugItemCount ?? 0
    }
    var debugTemplateExtras: [String] {
        rowsContainer.arrangedSubviews.lazy.compactMap { $0 as? TemplateChipsView }.first?.debugExtras ?? []
    }
    var debugTemplateSegmented: Bool {
        rowsContainer.arrangedSubviews.lazy.compactMap { $0 as? TemplateChipsView }.first?.debugSegmented ?? false
    }
    func debugSelectTemplateSegment(_ i: Int) {
        rowsContainer.arrangedSubviews.lazy.compactMap { $0 as? TemplateChipsView }.first?.debugSelectSegment(i)
    }
    #endif
    private var templatesEnabled = true
    private var templatesAsList = false
    private var templatesActive: Bool { plane == .templates }
    var onTemplate: ((_ label: String, _ text: String) -> Void)?
    var onOpenTemplates: (() -> Void)?
    var templateAddEnabled = false {
        didSet { if oldValue != templateAddEnabled, templatesActive { rebuildUncachedPlane() } }
    }
    var onAddTemplate: (() -> Void)?

    func templatesChanged() {
        userTemplatesCache = nil
        if templatesActive { rebuildUncachedPlane() }
    }
    static var defaultTemplates: [(label: String, text: String)] { templates }

    var textToolsEnabled = false {
        didSet {
            guard oldValue != textToolsEnabled else { return }
            if templatesActive, !templatesEnabled, !textToolsEnabled { plane = .letters; rebuild() }
            else if templatesActive { rebuildUncachedPlane() }
            setNeedsLayout()   // ô mép trái (☰ / một tay) đổi theo
        }
    }
    var onTextTool: ((TextTool) -> Void)?
    var translateChipLabel: String? {
        didSet {
            if oldValue != translateChipLabel, templatesActive { rebuildUncachedPlane() }
            if (oldValue == nil) != (translateChipLabel == nil), emojiKeyPlacement == .translate {
                emojiZoneKey = nil; setNeedsLayout()
            }
        }
    }
    var onTranslate: (() -> Void)?
    var translateExtraChips: [(label: String, lang: String)] = [] {
        didSet {
            if oldValue.map(\.lang) != translateExtraChips.map(\.lang), templatesActive { rebuildUncachedPlane() }
        }
    }
    var onTranslateTo: ((String) -> Void)?
    private static let translateID = "\u{E000}translate"
    static func translateID(lang: String) -> String { translateID + ":" + lang }
    static func translateLang(id: String) -> String? {
        id.hasPrefix(translateID + ":") ? String(id.dropFirst(translateID.count + 1)) : nil
    }
    static let addTonesID = "\u{E000}addTones"
    var onAddTones: (() -> Void)?
    private var panelTab: QuickPanelTab = .actions
    var onPanelInsert: ((String) -> Void)?
    var onQuickAction: ((QuickAction) -> Void)?
    var onGifPick: ((URL) -> Void)?
    var onOpenWeb: ((URL) -> Void)?
    var panelFullAccess: (() -> Bool)?
    var panelTypedText: (() -> String)?

    private func rebuildUncachedPlane() {
        if plane == .templates { builtPlane = nil }
        rebuild()
    }

    private func toggleTemplates() {
        guard templatesEnabled || textToolsEnabled else { return }
        Self.clickModifier()
        panelTab = .actions
        plane = templatesActive ? .letters : .templates
        lastSuggestionSig = nil
        rebuild()
        styleBurger()
    }

    private func styleBurger() {
        setNeedsLayout()
    }

    static let pasteToken = "\u{E000}paste"
    static let pasteImageToken = "\u{E000}pasteImage"
    static let restoreToken = "\u{E000}restore"
    static let numberToken = "\u{E000}number"
    static let mathToken = "\u{E000}math"
    static let toolUndoToken = "\u{E000}toolUndo"
    static let translateNoticeToken = "\u{E000}translateNotice"
    static let addTonesToken = "\u{E000}addTones"
    static let undoTonesToken = "\u{E000}undoTones"
    static let undoReviseToken = "\u{E000}undoRevise"
    static let undoAutoCorrectToken = "\u{E000}undoAutoCorrect"
    static let keepTypedPrefix = "\u{E000}keep:"
    static let retroOfferToken = "\u{E000}retroOffer"
    static let undoRetroToken = "\u{E000}undoRetro"

    struct BarSignature: Equatable {
        struct Slot: Equatable { let display: String; let insert: String }
        enum Paste: Equatable { case none, text, image }
        let dark: Bool
        let theme: KeyboardTheme
        var ink: RGBA = .black
        let slots: [Slot?]
        let emojis: [String]
        let paste: Paste
        var pill: Int? = nil
    }

    private var lastShownSet: SuggestionSet?

    var suggestionCountSetting: Int {
        get { suggestionBar.setting }
        set { suggestionBar.setting = newValue }
    }
    var suggestionSlotCount: Int { suggestionBar.slotCount }

    private func slotTextFits(_ text: String, width: CGFloat) -> Bool {
        let font = slotFont
        if CGFloat(text.count) * font.pointSize * 0.95 <= width { return true }
        let key = SlotWidthKey(text: text, font: font.fontName, size: font.pointSize)
        let natural: CGFloat
        if let w = slotTextWidths[key] { natural = w } else {
            natural = ceil((text as NSString).size(withAttributes: [.font: font]).width)
            if slotTextWidths.count >= 64 { slotTextWidths.removeAll(keepingCapacity: true) }
            slotTextWidths[key] = natural
        }
        return SuggestionSlots.fitsShrunk(natural: natural, width: width)
    }
    private struct SlotWidthKey: Hashable { let text: String; let font: String; let size: CGFloat }
    private var slotTextWidths: [SlotWidthKey: CGFloat] = [:]

    func showSuggestions(_ set: SuggestionSet) {
        guard suggestionsEnabled || toolStripChipOn else { return }
        buildSuggestionPoolIfNeeded()
        lastShownSet = set

        var texts = [(display: String, insert: String)?](repeating: nil, count: SuggestionBar.poolSize)
        var emojis: [String] = []
        var pasteCardOn = false
        var chipCount = 0
        var pillIndex: Int?
        switch SuggestionSlots.arrange(set, count: suggestionBar.slotCount) {
        case .slots(let s, let e):
            for (i, x) in s.enumerated() where i < texts.count { texts[i] = x.map { ($0.label, $0.payload) } }
            emojis = e
            pillIndex = s.firstIndex { $0?.highlight == true }
        case .chips(let c):
            for (i, x) in c.prefix(3).enumerated() { texts[i] = (x.label, x.payload) }
            chipCount = min(c.count, 3)
        case .pasteCard:
            pasteCardOn = true
        case .pill(let u):
            texts[0] = (u.label, u.payload)
        }
        var phraseSlot = false
        if !set.nextWords.isEmpty, chipCount == 0 {
            let cell = suggestionBar.bounds.width / CGFloat(max(suggestionBar.slotCount, 1)) - 6   // ô lùi 3pt mỗi bên
            for i in texts.indices {
                guard let t = texts[i], t.display == t.insert, t.display.contains(" ") else { continue }
                phraseSlot = true
                guard cell > 0 else { continue }     // chưa layout: vẽ lại khi có bề rộng (widthSensitive)
                let head = SuggestionSlots.phraseHead(t.display, fits: slotTextFits(t.display, width: cell))
                if head != t.display { texts[i] = (head, head) }
            }
        }
        if suggestionBar.widthSensitive != phraseSlot { suggestionBar.widthSensitive = phraseSlot }
        notePasteOffer(pasteCardOn || texts.contains { t in
            t.map { $0.insert == Self.pasteToken || $0.insert.hasPrefix(Self.clipTokenPrefix) } ?? false
        })
        let sig = BarSignature(
            dark: dark, theme: themeSettings.theme, ink: palette.barInk,
            slots: texts.map { $0.map { .init(display: $0.display, insert: $0.insert) } },
            emojis: emojis,
            paste: pasteCardOn ? (set.pasteIsImage ? .image : .text) : .none,
            pill: pillIndex)
        if sig == lastSuggestionSig { return }
        lastSuggestionSig = sig
        if let fx = keyEffects, fx.effect == .tokens {
            var words: [String] = []
            if let w = set.word { words.append(w) }
            if let w = set.word2 { words.append(w) }
            words += set.moreWords; words += set.nextWords; words += set.emojis
            fx.suggestionsChanged(words, bar: suggestionBar.frame)
        }

        suggestionBar.setChipCount(chipCount)
        applyBarInk()
        for (i, b) in slotButtons.enumerated() {
            if let t = texts[i] {
                let chip = t.insert.hasPrefix(Self.clipTokenPrefix) || (t.insert == Self.pasteToken)
                suggestionBar.setText(i, t.display, font: chip ? chipFont : slotFont)
                b.payload = t.insert
                if b.isHidden { b.isHidden = false }
            } else {
                if !b.isHidden { b.isHidden = true }
                b.payload = nil
            }
        }
        suggestionBar.setPill(pillIndex)
        applyPillInk()
        suggestionBar.setEmojiCount(emojis.count)
        for (i, b) in emojiButtons.enumerated() {
            if i < emojis.count {
                if barEmojiWanted[i] != emojis[i] {
                    barEmojiWanted[i] = emojis[i]
                    applyBarEmoji(i)
                }
                b.payload = emojis[i]
                if b.isHidden { b.isHidden = false }
            } else {
                if !b.isHidden { b.isHidden = true }
                b.payload = nil
                barEmojiWanted[i] = nil
            }
        }
        barEmojiTiles?.flush()
        let anyVisible = texts.contains { $0 != nil } || !emojis.isEmpty
        let usable = suggestionBar.usableDividers
        for (i, d) in slotDividers.enumerated() {
            let hide = !anyVisible || pasteCardOn || i >= usable
            if d.isHidden != hide { d.isHidden = hide }
        }
        setPasteCard(visible: pasteCardOn, image: set.pasteIsImage, ink: ink)
    }

    private var barEmojiTiles: SuggestionEmojiTiles?
    private var barEmojiWanted: [String?] = [nil, nil, nil]
    static var barEmojiOpener: (() -> EmojiAtlasStore?)?

    private func barTiles() -> SuggestionEmojiTiles {
        if let t = barEmojiTiles { return t }
        let scale = UIScreen.main.scale
        let open = Self.barEmojiOpener ?? SuggestionEmojiTiles.keyboardOpener(
            scale: scale, pad: UIDevice.current.userInterfaceIdiom == .pad)
        let t = SuggestionEmojiTiles(fontSize: emojiButtons.first?.titleFont.pointSize ?? 20, scale: scale, open: open)
        t.onReady = { [weak self] e in self?.barEmojiReady(e) }
        barEmojiTiles = t
        return t
    }

    private func applyBarEmoji(_ i: Int) {
        guard i < emojiButtons.count, let e = barEmojiWanted[i] else { return }
        let b = emojiButtons[i]
        b.accessibilityLabel = e
        let tiles = barTiles()
        switch tiles.lookup(e) {
        case .image(let img):
            let v = suggestionBar.emojiImageView(i, side: tiles.side)
            if v.image !== img { v.image = img }
            if v.isHidden { v.isHidden = false }
            if b.title(for: .normal) != nil { b.setTitle(nil, for: .normal) }
        case .text:
            suggestionBar.hideEmojiImage(i)
            if b.title(for: .normal) != e { b.setTitle(e, for: .normal) }
        case .pending:
            suggestionBar.hideEmojiImage(i)
            if b.title(for: .normal) != nil { b.setTitle(nil, for: .normal) }
        }
    }

    private func barEmojiReady(_ e: String) {
        for i in barEmojiWanted.indices where barEmojiWanted[i] == e { applyBarEmoji(i) }
        barEmojiTiles?.flush()
    }

    #if DEBUG
    func debugBarEmojiCells() -> [(image: UIImage?, title: String?)] {
        emojiButtons.enumerated().filter { !$0.element.isHidden }.map { i, b in
            let v = suggestionBar.emojiImages[i]
            return (v.flatMap { $0.isHidden ? nil : $0.image }, b.title(for: .normal))
        }
    }
    var debugBarEmojiTiles: SuggestionEmojiTiles? { barEmojiTiles }
    #endif

    func showToolStripChip(_ set: SuggestionSet?) {
        guard toolStripOnly else { return }
        let on = set != nil
        if on != toolStripChipOn {
            toolStripChipOn = on
            lastSuggestionSig = nil
            updateSuggestionChrome()
        }
        if let set { showSuggestions(set) }
    }

    static let clipTokenPrefix = "\u{E000}clip:"
    static let clipZoneWidth: CGFloat = 40
    var onPasteOfferVisible: ((Bool) -> Void)?
    private var pasteOfferOn = false
    private func notePasteOffer(_ on: Bool) {
        guard on || on != pasteOfferOn else { return }
        pasteOfferOn = on
        onPasteOfferVisible?(on)
    }
    private var clipboardButtonVisible = false
    var onOpenClipboard: (() -> Void)?
    weak var overlayPanel: UIView?
    var isDarkAppearance: Bool { dark }
    var keyAreaFrame: CGRect { rowsContainer.frame }

    private var clipZoneMade = false
    private lazy var clipZone: GuardedStripButton = {
        clipZoneMade = true
        let b = GuardedStripButton(type: .custom)
        b.accessibilityLabel = L("Lịch sử clipboard")
        b.owner = self
        b.logName = { "clip" }
        b.isExit = { [weak self] in self?.overlayPanel != nil }           // bảng đang mở: nút là nút đóng
        b.guardedBottom = { [weak self] in self?.clipTargetBottom ?? 0 }  // vùng chạm dừng ở đáy icon
        b.addAction(UIAction { [weak self] _ in
            Self.clickModifier()
            self?.onOpenClipboard?()
        }, for: .touchUpInside)
        addSubview(b)
        return b
    }()

    fileprivate final class GuardedStripButton: UIButton, TouchLogNaming {
        weak var owner: KeyboardView?
        var logName: () -> TouchLogName = { "strip" }
        func touchLogName(for view: UIView) -> TouchLogName? { logName() }
        var isExit: () -> Bool = { false }
        var guardedBottom: (() -> CGFloat)?
        fileprivate var press: StripPress?
        private var tracked: UITouch?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard super.point(inside: point, with: event), let owner else { return false }
            return owner.stripPressStarts(self, at: convert(point, to: owner), event: event)
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let t = tracked, t.phase != .ended, t.phase != .cancelled { return }   // ngón thứ hai: bỏ qua
            guard let t = touches.first, let owner else { return }
            tracked = t
            owner.stripPressBegan(self, at: t.location(in: owner), time: t.timestamp, size: Double(t.majorRadius),
                                  source: KeyboardView.pressSource(of: t))
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = tracked, touches.contains(t), let owner else { return }
            owner.stripPressMoved(self, to: t.location(in: owner), size: Double(t.majorRadius))
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = tracked, touches.contains(t) else { return }
            tracked = nil
            guard let owner else { return }
            owner.stripPressEnded(self, at: t.location(in: owner), time: t.timestamp, size: Double(t.majorRadius))
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = tracked, touches.contains(t) else { return }
            tracked = nil
            press?.live = false              // giữ lâu đã nhận (hoặc hệ thống huỷ): nhấc không còn là một cú chạm
        }
        override func accessibilityActivate() -> Bool {
            sendActions(for: .touchUpInside)
            return true
        }
        func holdFires() -> Bool { owner?.stripHoldFires(self) ?? true }
    }

    fileprivate struct StripPress {
        var down: CGPoint
        var downAt: TimeInterval
        var travel: CGFloat = 0
        var size: Double
        var source: PressGuard.Source
        var since: TimeInterval?
        var live = true
    }
    private var clipTargetBottom: CGFloat = 0
    private var hitTestTime: TimeInterval?
    private var stripRejectLoggedAt: TimeInterval?
    #if DEBUG
    private(set) var debugLastStripVerdict: PressGuard.Verdict?
    var debugLastClipVerdict: PressGuard.Verdict? { debugLastStripVerdict }
    #endif

    private func stripLog(_ b: GuardedStripButton, _ v: PressGuard.Verdict, duration: TimeInterval?, size: Double,
                          since: TimeInterval?) {
        #if DEBUG
        debugLastStripVerdict = v
        #endif
        guard TouchLog.enabled else { return }
        TouchLog.write(PressGuard.logLine(target: b.logName().text, duration: duration, size: size,
                                          baseline: self.contactBaseline, sinceKey: since, verdict: v))
    }
    private func stripContains(_ b: GuardedStripButton, _ p: CGPoint, open: Bool) -> Bool {
        let zone = b.frame
        guard zone.contains(p) else { return false }
        if open { return true }
        return b.guardedBottom.map { p.y < $0() } ?? true
    }
    fileprivate func stripPressStarts(_ b: GuardedStripButton, at p: CGPoint, event: UIEvent?) -> Bool {
        guard b.frame.contains(p) else { return false }
        let assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
        let exit = b.isExit()
        let open = exit || assistive
        let now = hitTestTime ?? event?.timestamp ?? Self.pressClock()
        let v = PressGuard.stripDown(inside: stripContains(b, p, open: open), now: now, exit: exit,
                                     lastKey: lastKeyActivity, keyDown: !open && keyTouchDown,
                                     source: assistive ? .assistive : .finger)
        if !v.accepted, event == nil || event?.type == .touches {
            #if DEBUG
            debugLastStripVerdict = v
            #endif
            if TouchLog.enabled, stripRejectLoggedAt != now {   // UIKit hit-test hai lần mỗi chạm: ghi một dòng
                stripRejectLoggedAt = now
                stripLog(b, v, duration: nil, size: 0, since: lastKeyActivity.map { now - $0 })
            }
        }
        return v.accepted
    }
    fileprivate func stripPressBegan(_ b: GuardedStripButton, at p: CGPoint, time: TimeInterval, size: Double,
                                     source: PressGuard.Source) {
        b.press = StripPress(down: p, downAt: time, size: size, source: source,
                             since: lastKeyActivity.map { time - $0 })
    }
    fileprivate func stripPressMoved(_ b: GuardedStripButton, to p: CGPoint, size: Double) {
        guard var c = b.press, c.live else { return }
        c.travel = max(c.travel, hypot(p.x - c.down.x, p.y - c.down.y))
        c.size = max(c.size, size)
        b.press = c
    }
    fileprivate func stripPressEnded(_ b: GuardedStripButton, at p: CGPoint, time: TimeInterval, size: Double) {
        guard let c = b.press, c.live else { return }
        b.press = nil
        let exit = b.isExit()
        let v = PressGuard.stripUp(downAt: c.downAt, inside: stripContains(b, p, open: exit || c.source == .assistive),
                                   now: time, travel: max(c.travel, hypot(p.x - c.down.x, p.y - c.down.y)),
                                   size: max(c.size, size), exit: exit, lastKey: lastKeyActivity,
                                   baseline: contactBaseline, source: c.source)
        stripLog(b, v, duration: time - c.downAt, size: max(c.size, size), since: c.since)
        if v.accepted { b.sendActions(for: .touchUpInside) }
    }
    fileprivate func stripHoldFires(_ b: GuardedStripButton) -> Bool {
        guard let c = b.press else { return true }   // không qua touch (trợ năng / test gọi thẳng): không lọc
        b.press = nil
        let v = PressGuard.stripHold(downAt: c.downAt, exit: b.isExit(), lastKey: lastKeyActivity, source: c.source)
        stripLog(b, v, duration: Self.pressClock() - c.downAt, size: c.size, since: c.since)
        return v.accepted
    }
    var clipboardToggleOnStrip: Bool {
        stripChromeOn && plane != .emoji && plane != .emojiSearch && clipboardButtonVisible
    }
    #if DEBUG
    var debugClipboardButtonVisible: Bool { clipboardButtonVisible }
    #endif
    func setClipboardButton(visible: Bool) {
        guard visible != clipboardButtonVisible else { return }
        clipboardButtonVisible = visible
        setNeedsLayout()   // bề rộng bar (layoutSuggestionBar)
    }

    private func layoutOverlayPanel() {
        guard let p = overlayPanel, p.superview === self else { return }
        let f = rowsContainer.frame
        if p.frame != f { p.frame = f }
        bringSubviewToFront(p)
    }

    static let emojiZoneWidth: CGFloat = 40
    private var barRightExtras: CGFloat {
        (clipboardButtonVisible ? Self.clipZoneWidth : 0) + (emojiInBar ? Self.emojiZoneWidth : 0) + buddyZone + dismissInset
    }
    private var emojiZoneMade = false
    private lazy var emojiZone: GuardedStripButton = {
        emojiZoneMade = true
        let b = GuardedStripButton(type: .custom)   // bấm có chủ đích (PressGuard)
        b.owner = self
        b.logName = { [weak self] in self?.stripButtonNow == .translate ? "translate" : "emoji" }
        b.accessibilityLabel = "Emoji"
        b.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            Self.clickModifier()
            if self.stripButtonNow == .translate {   // "Nút emoji" = Dịch: đúng việc của chip "Dịch ↔ …"
                self.dismissTranslatePopup()
                self.onTranslate?()
                return
            }
            self.emojiABCSlot = nil          // ABC về chỗ mặc định của plane emoji
            self.plane = .emoji
            self.rebuild()
        }, for: .touchUpInside)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(stripButtonHold(_:)))
        hold.minimumPressDuration = 0.45
        hold.isEnabled = false   // chỉ bật khi ô là nút Dịch (layoutEmojiBarButton) — 😊 giữ lâu y như cũ
        b.addGestureRecognizer(hold)
        emojiZoneHold = hold
        addSubview(b)
        return b
    }()
    private weak var emojiZoneHold: UILongPressGestureRecognizer?
    @objc private func stripButtonHold(_ g: UILongPressGestureRecognizer) {
        if g.state == .began { stripButtonHoldBegan() }
    }
    private func stripButtonHoldBegan() {
        guard emojiZone.holdFires(), stripButtonNow == .translate, !translateExtraChips.isEmpty else { return }
        showTranslatePopup()
    }

    private var translatePopupCatcher: UIView?
    static func translatePopupFrame(anchor: CGRect, rows: Int, width: CGFloat, viewWidth: CGFloat,
                                    rowHeight: CGFloat = 40) -> CGRect {
        let w = min(width, max(viewWidth - 8, 0))
        let x = min(max(anchor.maxX - w, 4), max(viewWidth - w - 4, 4))
        return CGRect(x: x, y: anchor.maxY + 2, width: w, height: CGFloat(rows) * rowHeight)
    }
    private func showTranslatePopup() {
        dismissTranslatePopup()
        let items = translateExtraChips
        guard !items.isEmpty, emojiZoneMade, !emojiZone.isHidden else { return }
        Self.clickModifier()
        let catcher = UIControl(frame: bounds)
        catcher.backgroundColor = .clear
        catcher.layer.zPosition = 30
        catcher.addAction(UIAction { [weak self] _ in self?.dismissTranslatePopup() }, for: .touchUpInside)
        let rowH: CGFloat = 40
        let font = UIFont.systemFont(ofSize: 16)
        let textW = items.map { ($0.label as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let f = Self.translatePopupFrame(anchor: emojiZone.frame, rows: items.count, width: ceil(textW) + 32,
                                         viewWidth: bounds.width, rowHeight: rowH)
        let pop = UIView(frame: f)
        pop.backgroundColor = dark ? UIColor(white: 0.25, alpha: 1) : .white
        pop.layer.cornerRadius = 10
        pop.layer.shadowColor = UIColor.black.cgColor
        pop.layer.shadowOffset = CGSize(width: 0, height: 1)
        pop.layer.shadowRadius = 3
        pop.layer.shadowOpacity = 0.3
        pop.layer.shadowPath = UIBezierPath(roundedRect: pop.bounds, cornerRadius: 10).cgPath
        for (i, item) in items.enumerated() {
            let b = UIButton(type: .custom)
            b.frame = CGRect(x: 0, y: CGFloat(i) * rowH, width: f.width, height: rowH)
            b.setTitle(item.label, for: .normal)
            b.titleLabel?.font = font
            b.setTitleColor(dark ? .white : .black, for: .normal)
            b.contentHorizontalAlignment = .left
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
            let lang = item.lang
            b.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                Self.clickModifier()
                self.dismissTranslatePopup()
                self.onTranslateTo?(lang)
            }, for: .touchUpInside)
            pop.addSubview(b)
        }
        catcher.addSubview(pop)
        addSubview(catcher)
        translatePopupCatcher = catcher
    }
    private func dismissTranslatePopup() {
        guard let c = translatePopupCatcher else { return }
        c.removeFromSuperview()
        translatePopupCatcher = nil
    }
    func touchLogName(for view: UIView) -> TouchLogName? {
        guard let c = translatePopupCatcher, view.isDescendant(of: c) else { return nil }
        if view === c { return "translate-dismiss" }
        return view is UIButton ? "translate-lang" : "translate-popup"
    }
    #if DEBUG
    @discardableResult
    func debugHoldStripTranslate() -> [UIButton] {
        guard stripButtonNow == .translate, !translateExtraChips.isEmpty else { return [] }
        showTranslatePopup()
        return translatePopupCatcher?.subviews.first?.subviews.compactMap { $0 as? UIButton } ?? []
    }
    var debugTranslatePopupOpen: Bool { translatePopupCatcher != nil }
    #endif
    static func emojiBarFrame(width: CGFloat, strip: CGFloat, clip: Bool, buddy: CGFloat = 0,
                              dismiss: CGFloat = 0) -> CGRect {
        let x = width - dismiss - buddy - (clip ? clipZoneWidth : 0) - emojiZoneWidth
        return CGRect(x: x, y: 0, width: emojiZoneWidth, height: strip)
    }
    private func layoutEmojiBarButton() {
        let button = plane != .emoji && plane != .emojiSearch ? stripButtonNow : nil
        guard let button else {
            if emojiZoneMade { emojiZone.isHidden = true }
            dismissTranslatePopup()
            return
        }
        guard bounds.width > 0 else { return }
        let strip = max(rowsTopWanted, openStripNow)
        let f = Self.emojiBarFrame(width: bounds.width, strip: strip,
                                   clip: clipboardButtonVisible, buddy: buddyZone, dismiss: dismissInset)
        emojiZone.isHidden = false
        defer {
            bringSubviewToFront(emojiZone)
            if let c = translatePopupCatcher { bringSubviewToFront(c) }
        }
        let key = EmojiZoneKey(frame: f, rowTop: barRowKey, ink: palette.barInk, button: button)
        guard key != emojiZoneKey else { return }
        emojiZoneKey = key
        emojiZone.frame = f
        let translate = button == .translate
        emojiZone.setImage(UIImage(systemName: translate ? "translate" : "face.smiling",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)),
            for: .normal)
        emojiZone.accessibilityLabel = translate ? L("Dịch") : "Emoji"
        emojiZoneHold?.isEnabled = translate
        emojiZone.accessibilityHint = translate && !translateExtraChips.isEmpty
            ? L("Giữ lâu để chọn ngôn ngữ") : nil
        emojiZone.tintColor = palette.barInk.ui.withAlphaComponent(0.6)
        emojiZone.contentEdgeInsets = barContentInsets(strip: strip)
    }
    private struct EmojiZoneKey: Equatable {
        let frame: CGRect; let rowTop: CGFloat; let ink: RGBA
        var button: EmojiKeyPlacement.StripButton = .emoji
    }
    private var emojiZoneKey: EmojiZoneKey?
    #if DEBUG
    var debugEmojiBarButton: UIButton? { emojiZoneMade && !emojiZone.isHidden ? emojiZone : nil }
    #endif

    private func layoutClipboardExtras(stripOpen: Bool) {
        let showClip = stripOpen && clipboardButtonVisible
        if clipboardButtonVisible || clipZoneMade { clipZone.isHidden = !showClip }
        if showClip, bounds.width > 0 {
            let strip = max(rowsTopWanted, openStripNow)
            let cw = Self.clipZoneWidth
            clipZone.frame = CGRect(x: bounds.width - dismissInset - buddyZone - cw, y: 0, width: cw, height: strip)
            clipZone.setImage(UIImage(systemName: "doc.on.clipboard",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)), for: .normal)
            clipZone.tintColor = palette.barInk.ui.withAlphaComponent(overlayPanel == nil ? 0.45 : 0.9)
            clipZone.contentEdgeInsets = barContentInsets(strip: strip)
            let row = suggestionRowSpan()
            clipTargetBottom = PressGuard.clipboardBottom(
                zoneBottom: strip, iconCenterY: row.y + row.h / 2,
                iconHalfHeight: (clipZone.image(for: .normal)?.size.height ?? 0) / 2)
            bringSubviewToFront(clipZone)
        }
    }

    private var lastGeomKey = ""
    private func logGeometryIfChanged() {
        guard TouchLog.enabled, let w = window else { return }
        let inWin = convert(bounds, to: w)
        let key = "\(w.bounds) \(inWin) \(w.safeAreaInsets) \(safeAreaInsets) \(superview?.frame ?? .zero)"
        guard key != lastGeomKey else { return }
        lastGeomKey = key
        TouchLog.write("geom window=\(NSCoder.string(for: w.bounds)) view=\(NSCoder.string(for: inWin)) "
            + "winSafe=\(NSCoder.string(for: w.safeAreaInsets)) viewSafe=\(NSCoder.string(for: safeAreaInsets)) "
            + "super=\(NSCoder.string(for: superview?.frame ?? .zero)) "
            + "host=\(inputController?.parent.map { String(describing: type(of: $0)) } ?? "-")")
    }

    private var pasteCardMade = false
    private lazy var pasteCard: KeyButton = {
        pasteCardMade = true
        let b = KeyButton()
        b.logName = "paste-card"
        b.backgroundColor = .clear
        b.hitInsets = UIEdgeInsets(top: -8, left: 0, bottom: 0, right: 0)
        b.accessibilityLabel = L("Dán nội dung vừa copy")
        let title = UILabel(), sub = UILabel()
        title.text = L("Dán")
        title.font = .systemFont(ofSize: 14, weight: .regular)
        sub.text = L("Nội dung vừa copy")
        sub.font = .systemFont(ofSize: 10, weight: .regular)
        title.tag = 91; sub.tag = 92
        let icon = UIImageView(image: UIImage(systemName: "doc.on.clipboard",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)))
        icon.tag = 93
        let text = UIStackView(arrangedSubviews: [title, sub])
        text.axis = .vertical; text.alignment = .leading; text.spacing = -2
        let row = UIStackView(arrangedSubviews: [icon, text])
        row.axis = .horizontal; row.alignment = .center; row.spacing = 8
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        b.addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: b.centerXAnchor),
            row.topAnchor.constraint(equalTo: b.topAnchor, constant: 0),
        ])
        b.payload = Self.pasteToken
        b.addAction(UIAction { [weak self, weak b] _ in
            Self.clickModifier()
            if let p = b?.payload { self?.onSuggestion?(p) }
        }, for: .touchUpInside)
        return b
    }()

    func hidePasteCard() {
        notePasteOffer(false)
        guard pasteCardMade, !pasteCard.isHidden else { return }
        pasteCard.isHidden = true
        lastSuggestionSig = nil
    }

    private func setPasteCard(visible: Bool, image: Bool = false, ink: UIColor) {
        if visible {
            (pasteCard.viewWithTag(91) as? UILabel)?.text = image ? L("Ảnh vừa copy") : L("Dán")
            (pasteCard.viewWithTag(92) as? UILabel)?.text = image ? L("Giữ ô nhập → Dán") : L("Nội dung vừa copy")
            (pasteCard.viewWithTag(93) as? UIImageView)?.image = UIImage(
                systemName: image ? "photo.on.rectangle" : "doc.on.clipboard",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular))
            pasteCard.payload = image ? Self.pasteImageToken : Self.pasteToken
            pasteCard.accessibilityLabel = image ? L("Ảnh vừa copy — giữ ô nhập rồi chọn Dán")
                                                 : L("Dán nội dung vừa copy")
            if pasteCard.superview == nil { addSubview(pasteCard) }
            let w = Self.stripZoneWidth
            let clipW = barRightExtras   // chừa nút 📋 / 😊
            pasteCard.frame = CGRect(x: w, y: Self.barTopPad, width: max(bounds.width - w - clipW, 0),
                                     height: openStripNow - Self.barTopPad)
            (pasteCard.viewWithTag(91) as? UILabel)?.textColor = ink
            (pasteCard.viewWithTag(92) as? UILabel)?.textColor = ink.withAlphaComponent(0.55)
            (pasteCard.viewWithTag(93) as? UIImageView)?.tintColor = ink.withAlphaComponent(0.8)
            bringSubviewToFront(pasteCard)
        }
        if visible || pasteCardMade { pasteCard.isHidden = !visible }
        if visible {
            for b in slotButtons + emojiButtons { b.isHidden = true; b.payload = nil }
            for d in slotDividers { d.isHidden = true }
        }
    }

    func configureReturnKey(type: UIReturnKeyType) {
        switch type {
        case .go: returnTitle = "go"
        case .search, .google, .yahoo: returnTitle = "search"
        case .send: returnTitle = "send"
        case .next: returnTitle = "next"
        case .done: returnTitle = "done"
        case .join: returnTitle = "join"
        default: returnTitle = "return"
        }
        rebuild()   // no-op nếu nhãn không đổi (chữ ký trong rebuild)
    }

    func batchConfigure(_ body: () -> Void) {
        beginBatch()
        body()
        endBatch()
    }
    func beginBatch() { batchDepth += 1 }
    func endBatch() {
        guard batchDepth > 0 else { return }
        batchDepth -= 1
        if batchDepth == 0 { rebuild() }
    }
    private var batchDepth = 0
    private var rebuildDeferred: Bool { batchDepth > 0 }
    private(set) var initialBuildPending = false

    enum InputKind {
        case normal, number, email, url, search
        var isFreeText: Bool { self == .normal || self == .search }
    }
    private var inputKind: InputKind = .normal

    func configureInputKind(_ kind: InputKind, keypad: NumericKeypad.Style? = nil) {
        inputKind = kind
        heldKeypad = false
        keypadStyle = keypad
        plane = keypad != nil ? .keypad : (kind == .number) ? .numbers : .letters
        let shiftDropped = plane == .letters && shift == .on
        if shiftDropped { shift = .off }
        rebuild()
        if shiftDropped, plane == .letters { applyShiftAppearance() }
    }

    func updateDark(_ isDark: Bool) {
        guard isDark != systemDark else { return }
        systemDark = isDark
        resolvePalette()
        rebuild()
    }

    private func resolvePalette() {
        let fileExists = Wallpaper.url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        wallpaperActive = themeSettings.wallpaperActive(fileExists: fileExists)
        palette = themeSettings.palette(systemDark: systemDark, wallpaperActive: wallpaperActive)
        dark = palette.isDark
        applyBarInk()
        popup = PopupUI(KeyPopupStyle.make(palette, style: themeSettings.effectiveKeyStyle,
                                           systemDark: systemDark, wallpaper: wallpaperActive))
        if balloonMade { balloon.invalidateStyle() }
        keyEffects.map { $0.configure(effect: $0.effect, color: palette.accent.alpha(1).ui,
                                      keyFill: palette.keyFill.ui, dark: palette.isDark) }
        buddy?.setBar(palette.buddyBar)
        configureTrailColors()
        applyPixelKeys()
        applyBackdrop()
    }

    private func applyPixelKeys() {
        let st = themeSettings.effectiveKeyStyle
        guard st.keyShape == PixelKeys.shape || st.keyShape == GlassKeys.shape, st.assets.keys.isEmpty else {
            if themeAssets !== downloadedAssets { themeAssets = downloadedAssets }
            return
        }
        themeAssets = st.keyShape == GlassKeys.shape ? GlassKeys.assets(over: downloadedAssets, palette: palette)
            : PixelKeys.assets(over: downloadedAssets, palette: palette)
    }

    private func applyBarInk() {
        guard !suggestionBar.labels.isEmpty else { return }   // thanh chưa dựng: lần dựng đầu tự áp
        let ink = palette.barInk.ui
        let label = SuggestionInk.color(barInk: palette.barInk,
                                        behind: SuggestionInk.behindBar(palette, systemDark: systemDark,
                                                                        wallpaper: wallpaperActive),
                                        mode: suggestionInk).ui
        guard barInkApplied != ink || barLabelInkApplied != label else { return }
        barInkApplied = ink
        barLabelInkApplied = label
        for d in slotDividers { d.backgroundColor = ink.withAlphaComponent(0.18) }
        for l in suggestionBar.labels { l.textColor = label }   // cả ô đang ẩn
        pillInkApplied = nil
        applyPillInk()
    }

    static func pillColors(_ p: KeyboardPalette) -> (fill: RGBA, ink: RGBA) { (p.keyFill, p.keyInk) }
    private var pillInkApplied: (index: Int, fill: UIColor, ink: UIColor)?
    private func applyPillInk() {
        guard let i = suggestionBar.pillIndex, i < suggestionBar.labels.count else {
            if let old = pillInkApplied, old.index < suggestionBar.labels.count {
                suggestionBar.labels[old.index].textColor = barLabelInkApplied
            }
            pillInkApplied = nil
            return
        }
        let c = Self.pillColors(palette)
        let fill = c.fill.ui, ink = c.ink.ui
        if let old = pillInkApplied, old.index == i, old.fill == fill, old.ink == ink { return }
        if let old = pillInkApplied, old.index != i, old.index < suggestionBar.labels.count {
            suggestionBar.labels[old.index].textColor = barLabelInkApplied
        }
        suggestionBar.pill.backgroundColor = fill
        suggestionBar.labels[i].textColor = ink
        pillInkApplied = (i, fill, ink)
    }
    var debugPillSlot: Int? { suggestionBar.pill.isHidden ? nil : suggestionBar.pillIndex }
    var debugPillFill: UIColor? { suggestionBar.pill.backgroundColor }
    var debugPillLabelInk: UIColor? { suggestionBar.pillIndex.map { suggestionBar.labels[$0].textColor } }
    var debugBarInkApplied: UIColor? { barInkApplied }
    var debugSuggestionLabelInk: UIColor? { barLabelInkApplied }
    func debugSetSuggestionInk(_ m: SuggestionInk) { suggestionInk = m; applyBarInk() }
    var debugLastShownSet: SuggestionSet? { lastShownSet }
    var debugVisibleSlotTexts: [String] {
        guard !suggestionBar.isHidden, suggestionBar.alpha > 0 else { return [] }
        return zip(slotButtons, suggestionBar.labels).compactMap { b, l in
            b.isHidden ? nil : l.text.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    struct PopupUI {
        let style: KeyPopupStyle
        let fill: UIColor, ink: UIColor, selectedFill: UIColor, selectedInk: UIColor
        let border: CGColor?
        init(_ s: KeyPopupStyle) {
            style = s
            fill = s.fill.ui; ink = s.ink.ui; selectedFill = s.selectedFill.ui; selectedInk = s.selectedInk.ui
            border = s.border?.ui.cgColor
        }
    }
    private var popup = PopupUI(KeyPopupStyle.make(KeyboardTheme.system.palette(systemDark: false), style: .default,
                                                    systemDark: false, wallpaper: false))
    var debugPopupStyle: KeyPopupStyle { popup.style }

    private func applyBackdrop() {
        if themeBackdrop.superview == nil {
            for v in [themeBackdrop, themeImageView, wallpaperView, wallpaperDim] {
                v.isUserInteractionEnabled = false
                v.frame = bounds
                v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            }
            wallpaperView.contentMode = .scaleAspectFill
            wallpaperView.clipsToBounds = true
            themeImageView.contentMode = .scaleAspectFill
            themeImageView.clipsToBounds = true
            themeImageView.isHidden = true
            insertSubview(themeBackdrop, at: 0)
            insertSubview(themeImageView, aboveSubview: themeBackdrop)
            insertSubview(wallpaperView, aboveSubview: themeImageView)
            insertSubview(wallpaperDim, aboveSubview: wallpaperView)
        }
        let clear = themeSettings.clearBackground(systemDark: systemDark, wallpaperActive: wallpaperActive)
        themeBackdrop.backgroundColor = clear ? nil : palette.background?.ui
        themeBackdrop.isHidden = clear || palette.background == nil
        let touchFill = Self.touchableClear(dark: systemDark)
        if backgroundColor != touchFill { backgroundColor = touchFill }
        onTouchFillDark?(systemDark)
        applyBackgroundGradient(hidden: clear)
        applyDecoration(hidden: clear)
        applyAurora(hidden: clear)
        applyCornerGlyph(hidden: clear)
        let r = clear ? 0 : KeyLayout.backdropCornerRadius(phone: !Self.isPad, systemMajor: Self.systemMajor)
        for v in [themeBackdrop, themeImageView, foregroundView, wallpaperView, wallpaperDim] where v.layer.cornerRadius != r {
            v.layer.cornerRadius = r
            v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            v.layer.cornerCurve = .circular   // khớp khung hệ thống (đo pixel, KeyLayout)
        }
        wallpaperView.isHidden = !wallpaperActive
        let wl = palette.wallpaperLayer(dim: themeSettings.dim)
        wallpaperView.alpha = CGFloat(wl.imageAlpha)
        wallpaperDim.isHidden = !wallpaperActive
        wallpaperDim.backgroundColor = wl.overlay.ui
        if !wallpaperActive {
            wallpaperView.image = nil          // nhả bitmap ngay khi tắt ảnh nền
            spotlight?.setPhoto(nil)
            wallpaperLoadedFor = .zero
            wallpaperGate.cancel()             // việc đang chờ không gán lại ảnh
        } else {
            wallpaperLoadedFor = .zero         // version/cỡ có thể đã đổi → nạp lại
            setNeedsLayout()
        }
        applyThemeScreens()
    }

    private func applyThemeScreens() {
        let bg = ThemeAssetPlan.showsThemeBackground(userWallpaperActive: wallpaperActive,
                                                     themeBackgroundReady: themeAssets?.backgroundURL != nil)
        let fg = themeAssets?.foregroundURL != nil
        themeImageView.isHidden = !bg
        if !bg { themeImageView.image = nil }
        if fg, foregroundView.superview == nil {
            foregroundView.isUserInteractionEnabled = false     // chạm xuyên xuống phím
            foregroundView.contentMode = .scaleToFill           // căng đúng cỡ bàn phím
            foregroundView.clipsToBounds = true
            foregroundView.frame = bounds
            insertSubview(foregroundView, aboveSubview: rowsContainer)
        }
        foregroundView.isHidden = !fg
        if !fg { foregroundView.image = nil }
        themeScreenLoadedFor = nil
        if bg || fg { setNeedsLayout() }
    }

    private func loadThemeScreensIfNeeded() {
        guard let a = themeAssets, a.backgroundURL != nil || a.foregroundURL != nil,
              bounds.width > 0, bounds.height > 0 else { return }
        if foregroundView.superview === self, foregroundView.frame != bounds { foregroundView.frame = bounds }
        if let l = themeScreenLoadedFor, l.size == bounds.size, l.sig == a.signature { return }
        guard !deferDecodeForInterimSize() else { return }
        themeScreenLoadedFor = (bounds.size, a.signature)
        let size = bounds.size, sig = a.signature
        let scale = Wallpaper.decodeScale(screenScale: window?.screen.scale ?? UIScreen.main.scale)
        let bgURL = themeImageView.isHidden ? nil : a.backgroundURL, fgURL = a.foregroundURL
        let gate = themeScreenGate, ticket = gate.next()
        Wallpaper.queue.async { [weak self] in
            guard gate.isCurrent(ticket) else { return }     // đã có yêu cầu mới hơn (khung tạm) ⇒ không giải
            let bg = bgURL.flatMap { ThemeAssetLoader.loadScreen($0, viewSize: size, scale: scale, fill: true) }
            guard gate.isCurrent(ticket) else { return }
            let fg = fgURL.flatMap { ThemeAssetLoader.loadScreen($0, viewSize: size, scale: scale, fill: false) }
            DispatchQueue.main.async {
                guard let self, self.themeAssets?.signature == sig else { return }
                switch gate.verdict(ticket, requested: size, current: self.bounds.size) {
                case .stale: return
                case .resized:
                    self.themeScreenLoadedFor = nil; self.setNeedsLayout(); return
                case .apply: break
                }
                #if DEBUG
                self.debugThemeScreenApplies.append(size)
                #endif
                if !self.themeImageView.isHidden { self.themeImageView.image = bg }
                if !self.foregroundView.isHidden { self.foregroundView.image = fg }
            }
        }
    }

    private func deferDecodeForInterimSize() -> Bool {
        guard primesLastHeight, settledSize != bounds.size,
              SizedDecodeGate.isInterim(viewHeight: bounds.height, expected: constraintHeight) else { return false }
        let size = bounds.size
        if let p = pendingSettle, p.size == size { return true }
        pendingSettle?.work.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isTornDown else { return }
            self.pendingSettle = nil
            guard self.bounds.size == size else { return }   // lại đổi cỡ: lượt layout của cỡ mới tự lo
            self.settledSize = size
            self.loadWallpaperIfNeeded()
            self.loadThemeScreensIfNeeded()
        }
        pendingSettle = (size, work)
        DispatchQueue.main.asyncAfter(deadline: .now() + SizedDecodeGate.settleDelay, execute: work)
        return true
    }

    private static let systemMajor = ProcessInfo.processInfo.operatingSystemVersion.majorVersion

    private func layoutBackdrop() {
        for v in [themeBackdrop, themeImageView, wallpaperView, wallpaperDim] where v.superview === self && v.frame != bounds {
            v.frame = bounds
        }
        layoutDecoration()
        layoutAurora()
        if let g = bgGradient, !g.isHidden, g.frame != themeBackdrop.bounds {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            g.frame = themeBackdrop.bounds
            CATransaction.commit()
        }
        layoutCornerGlyph()
        layoutRainbow()
        layoutStringGaps()
    }

    private func applyBackgroundGradient(hidden: Bool) {
        guard let top = palette.background, let bottom = palette.background2, !hidden else {
            bgGradient?.isHidden = true; return
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let g = bgGradient ?? CAGradientLayer()
        if bgGradient == nil {
            g.startPoint = CGPoint(x: 0.5, y: 0); g.endPoint = CGPoint(x: 0.5, y: 1)
            themeBackdrop.layer.insertSublayer(g, at: 0)
            bgGradient = g
        }
        g.colors = [top.ui.cgColor, bottom.ui.cgColor]
        g.isHidden = false
        g.frame = themeBackdrop.bounds
        CATransaction.commit()
    }
    #if DEBUG
    var debugBackgroundGradient: CAGradientLayer? { bgGradient }
    #endif

    static let cornerGlyphSize: CGFloat = 26
    static let cornerGlyphAlpha: CGFloat = 0.22

    private func applyCornerGlyph(hidden: Bool) {
        guard let g = palette.cornerGlyph, !hidden else { cornerGlyphLayer?.isHidden = true; return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let l = cornerGlyphLayer ?? {
            let t = CATextLayer()
            t.contentsScale = UIScreen.main.scale
            t.alignmentMode = .right
            t.font = UIFont.systemFont(ofSize: Self.cornerGlyphSize)
            t.fontSize = Self.cornerGlyphSize
            themeBackdrop.layer.addSublayer(t)
            cornerGlyphLayer = t
            return t
        }()
        l.string = g
        l.foregroundColor = palette.ink.ui.withAlphaComponent(Self.cornerGlyphAlpha).cgColor
        l.isHidden = false
        CATransaction.commit()
        layoutCornerGlyph()
    }

    private func layoutCornerGlyph() {
        guard let l = cornerGlyphLayer, !l.isHidden else { return }
        let top = themeBackdrop.convert(CGPoint.zero, from: self).y
        let h = Self.cornerGlyphSize * 1.25
        let f = CGRect(x: themeBackdrop.bounds.width - h * 1.6 - 6, y: top + 4, width: h * 1.6, height: h)
        guard l.frame != f else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        l.frame = f
        CATransaction.commit()
    }

    private func applyAurora(hidden: Bool) {
        guard palette.auroraBorder, !hidden else { auroraBand?.isHidden = true; return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let band = palette.auroraColors.map(AuroraFx.stops) ?? AuroraFx.band
        if let g = auroraBand, (g.locations ?? []).map(\.doubleValue) != band.map(\.location) || auroraBandColors != palette.auroraColors {
            g.removeFromSuperlayer(); auroraBand = nil
        }
        auroraBandColors = palette.auroraColors
        if auroraBand == nil {
            let g = CAGradientLayer()
            g.colors = band.map { v -> CGColor in
                UIColor(red: CGFloat((v.color >> 16) & 0xFF) / 255, green: CGFloat((v.color >> 8) & 0xFF) / 255,
                        blue: CGFloat(v.color & 0xFF) / 255, alpha: 1).cgColor
            }
            g.locations = band.map { NSNumber(value: $0.location) }
            g.startPoint = CGPoint(x: 0, y: 0.5)
            g.endPoint = CGPoint(x: 1, y: 0.5)
            let m = CAGradientLayer()   // độ đậm theo chiều dọc: AuroraFx.bandOpacity (mép trên → 0)
            let steps = 6
            m.colors = (0...steps).map { UIColor(white: 1, alpha: CGFloat(AuroraFx.bandOpacity(AuroraFx.bandHeight * Double($0) / Double(steps)))).cgColor }
            m.locations = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
            g.mask = m
            themeBackdrop.layer.insertSublayer(g, at: 0)
            auroraBand = g
        }
        auroraBand?.isHidden = false
        CATransaction.commit()
        layoutAurora()
    }

    private func layoutAurora() {
        guard let g = auroraBand, !g.isHidden else { return }
        let top = themeBackdrop.convert(CGPoint.zero, from: self).y
        let f = CGRect(x: 0, y: top, width: themeBackdrop.bounds.width, height: CGFloat(AuroraFx.bandHeight))
        guard g.frame != f else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        g.frame = f
        g.mask?.frame = g.bounds
        CATransaction.commit()
    }

    private func keyRowGaps() -> [KeyboardDecoration.Gap] {
        if snapState == .showing {
            return KeyboardDecoration.rowGaps(snapOutlines.map {
                let f = rowsContainer.convert($0.rect, to: self)
                return (Double(f.minY), Double(f.maxY))
            })
        }
        rowsContainer.layoutIfNeeded()            // khung phím của lượt layout này (hàng xếp lồng nhau)
        var spans: [(top: Double, bottom: Double)] = []
        for row in rowsContainer.arrangedSubviews where !row.isHidden {
            row.layoutIfNeeded()
            func walk(_ v: UIView) {
                if v is KeyButton, !v.isHidden, v.bounds.height > 0 {
                    let f = v.convert(v.bounds, to: self)
                    spans.append((Double(f.minY), Double(f.maxY)))
                } else { v.subviews.forEach(walk) }
            }
            walk(row)
        }
        return KeyboardDecoration.rowGaps(spans)
    }

    private func layoutStringGaps() {
        guard let o = keyEffects, o.effect == .string else { return }
        let g = keyRowGaps()
        if g != o.stringGaps { o.stringGaps = g }
    }

    private func applyDecoration(hidden: Bool) {
        guard let d = palette.decoration, !hidden else {
            if decorLayer.superlayer != nil { decorLayer.isHidden = true }
            decorShade?.isHidden = true
            sceneLayer?.isHidden = true
            return
        }
        if d.isScene, sceneLayer == nil {
            let l = ThemeSceneLayer()
            themeBackdrop.layer.insertSublayer(l, at: 0)
            sceneLayer = l
        }
        sceneLayer?.isHidden = !d.isScene
        sceneLayer?.opacity = Float(palette.surfaceAlpha)   // độ trong suốt phím: cảnh mờ theo nền
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if decorLayer.superlayer == nil { themeBackdrop.layer.addSublayer(decorLayer) }
        decorLayer.isHidden = false
        if d.hasShade {
            if decorShade == nil {
                let g = CAGradientLayer()
                g.colors = KeyboardDecoration.bokehShade.map { RGBA(hex: $0.argb & 0xFF_FFFF, alpha: Double($0.argb >> 24) / 255).ui.cgColor }
                g.locations = KeyboardDecoration.bokehShade.map { NSNumber(value: $0.location) }
                themeBackdrop.layer.insertSublayer(g, below: decorLayer)
                decorShade = g
            }
            decorShade?.isHidden = false
            decorShade?.frame = themeBackdrop.bounds
        } else {
            decorShade?.isHidden = true
        }
        decorLayer.fillColor = d.color.ui.cgColor
        decorGaps = nil                           // motif có thể đã đổi → dựng lại path
        CATransaction.commit()
        layoutDecoration()
    }

    private func layoutDecoration() {
        guard let d = palette.decoration, decorLayer.superlayer != nil, !decorLayer.isHidden else { return }
        let size = themeBackdrop.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        if let g = decorShade, !g.isHidden, g.frame != themeBackdrop.bounds {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            g.frame = themeBackdrop.bounds
            CATransaction.commit()
        }
        if d.isScene, let l = sceneLayer {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            l.update(motif: d.motif, color: d.color, dark: palette.surfaceDark ?? palette.isDark, size: size)
            CATransaction.commit()
        }
        let gaps = keyRowGaps()
        guard gaps != decorGaps || size.width != decorWidth else { return }
        decorGaps = gaps; decorWidth = size.width
        CATransaction.begin(); CATransaction.setDisableActions(true)
        decorLayer.frame = CGRect(origin: .zero, size: size)
        decorLayer.path = d.isScene ? nil
            : d.path(KeyboardDecoration.placements(width: Double(size.width), gaps: gaps, density: d.density), width: Double(size.width))
        CATransaction.commit()
    }
    #if DEBUG
    var debugWallpaperApplies: [CGSize] = []
    var debugThemeScreenApplies: [CGSize] = []
    var debugBackdrop: (frames: [CGRect], radius: CGFloat) {
        ([themeBackdrop.frame, wallpaperView.frame, wallpaperDim.frame], themeBackdrop.layer.cornerRadius)
    }
    var debugWallpaperLayer: (alpha: CGFloat, overlay: UIColor?) { (wallpaperView.alpha, wallpaperDim.backgroundColor) }
    var debugPalette: KeyboardPalette { palette }
    var debugShiftOnColors: (fill: UIColor, ink: UIColor) { (shiftOnFill, shiftOnInk) }
    var debugDecorShade: CAGradientLayer? { decorShade.flatMap { $0.isHidden ? nil : $0 } }
    var debugDecorationVisible: Bool {
        decorLayer.superlayer != nil && !decorLayer.isHidden && !themeBackdrop.isHidden && decorLayer.path != nil
    }
    var debugDecorationBoxes: (motifs: [CGRect], keys: [CGRect]) {
        let motifs = KeyboardDecoration.placements(width: Double(decorWidth), gaps: decorGaps ?? [], density: palette.decoration?.density ?? 100)
            .map { CGRect(x: $0.x - $0.size / 2, y: $0.y - $0.size / 2, width: $0.size, height: $0.size) }
        var keys: [CGRect] = []
        func walk(_ v: UIView) {
            if v is KeyButton, !v.isHidden { keys.append(v.convert(v.bounds, to: self)) } else { v.subviews.forEach(walk) }
        }
        walk(rowsContainer)
        return (decorLayer.isHidden ? [] : motifs, keys)
    }
    var debugRowsMinY: CGFloat { rowsContainer.frame.minY }
    var debugSuggestionBarFrame: CGRect { suggestionBar.frame }
    var debugSoundhole: (count: Int, hole: CGPath?) { (spaceBarButton?.soundholeLayers.count ?? 0, spaceBarButton?.soundholeLayers.first?.path) }
    #endif

    private func loadWallpaperIfNeeded() {
        guard wallpaperActive, bounds.width > 0, bounds.height > 0,
              bounds.size != wallpaperLoadedFor else { return }
        guard !deferDecodeForInterimSize() else { return }   // khung tạm của host: chưa giải
        wallpaperLoadedFor = bounds.size
        let size = bounds.size
        let scale = Wallpaper.decodeScale(screenScale: window?.screen.scale ?? UIScreen.main.scale)
        let version = themeSettings.version
        let gate = wallpaperGate, ticket = gate.next()
        Wallpaper.queue.async { [weak self] in
            guard gate.isCurrent(ticket) else { return }
            let img = Wallpaper.loadForKeyboard(version: version, viewSize: size, scale: scale,
                                                stillWanted: { gate.isCurrent(ticket) })
            DispatchQueue.main.async {
                guard let self, self.wallpaperActive else { return }
                switch gate.verdict(ticket, requested: size, current: self.bounds.size) {
                case .stale: return
                case .resized:
                    self.wallpaperLoadedFor = .zero; self.setNeedsLayout(); return
                case .apply: break
                }
                #if DEBUG
                self.debugWallpaperApplies.append(size)
                #endif
                self.wallpaperView.image = img
                self.spotlight?.setPhoto(img?.cgImage)   // Đèn rọi: CÙNG CGImage (không sao chép)
            }
        }
    }

    func applyAppearance(_ appearance: UIKeyboardAppearance, style: UIUserInterfaceStyle) {
        StartupTrace.span("kv.applyAppearance") { applyAppearanceBody(appearance, style: style) }
    }
    private func applyAppearanceBody(_ appearance: UIKeyboardAppearance, style: UIUserInterfaceStyle) {
        systemDark = AppearancePolicy.isDark(appearance: appearance, style: style)
        themeSettings = ThemeSettings.load(UserDefaultsProvider.shared)
        let assetSpec = themeSettings.effectiveKeyStyle.assets
        if assetSpec.isEmpty {
            if downloadedAssets != nil { ThemeAssetLoader.dropCache() }
            downloadedAssets = nil
        } else {
            downloadedAssets = ThemeAssetLoader.load(ThemeAssetPlan.make(assetSpec))
        }
        themeAssets = downloadedAssets
        applyKeyStyle(themeSettings.effectiveKeyStyle)
        suggestionInk = SuggestionInk.load(UserDefaultsProvider.shared)   // "Màu chữ gợi ý" — resolvePalette áp
        resolvePalette()
        configureKeyEffects()
        configureSwipeTrail()
        configureRainbow()
        StartupTrace.span("kv.buddy") { configureBuddy() }
        configureMole()
        configureSpotlight()
        let screen = window?.windowScene?.screen.bounds.size ?? UIScreen.main.bounds.size
        rowHeightAdjust = CGFloat(KeyGeometry.RowAdjust.effectiveAdjust(
            UserDefaultsProvider.shared, pad: Self.isPad, portraitWidth: min(screen.width, screen.height)))
        keyboardRaise = CGFloat(KeyGeometry.RowAdjust.raise(UserDefaultsProvider.shared))
        numberRowEnabled = UserDefaultsProvider.shared?.bool(forKey: Self.numberRowKey) ?? false
        numberRowFullHeight = UserDefaultsProvider.shared?.bool(forKey: KeyGeometry.numberRowFullHeightKey) ?? false
        spaceSideKey = SpaceSideKey.load(UserDefaultsProvider.shared)
        symbolReturn = SymbolReturn.load(UserDefaultsProvider.shared)
        largeKeys = LargeKeys.load(UserDefaultsProvider.shared)
        emojiKeyPlacement = EmojiKeyPlacement.load(UserDefaultsProvider.shared)
        dismissButtonEnabled = KeyboardDismissButton.load(UserDefaultsProvider.shared)   // "Nút ẩn bàn phím"
        swipeDownDismissEnabled = SwipeDownDismiss.load(UserDefaultsProvider.shared)   // "Vuốt xuống để ẩn bàn phím"
        suggestionBar.setting = SuggestionCount.load(UserDefaultsProvider.shared)   // "Số từ gợi ý"
        barHeight = SuggestionBarHeight.load(UserDefaultsProvider.shared)   // "Chiều cao thanh gợi ý" — rebuild() cuối hàm áp
        splitSetting = UserDefaultsProvider.shared?.bool(forKey: SplitLayout.settingKey) ?? false
        keyPreviewEnabled = Self.keyPreviewSetting(UserDefaultsProvider.shared)
        if !keyPreviewEnabled { hideBalloon() }
        keyPressHighlightEnabled = Self.keyPressHighlightSetting(UserDefaultsProvider.shared)
        snapshotSettingOff = KeySnapshot.featureOn && (UserDefaultsProvider.shared?.bool(forKey: KeySnapshot.disableKey) ?? false)
        let d = UserDefaultsProvider.shared
        templatesEnabled = d?.object(forKey: "templatesEnabled") == nil
            || d?.bool(forKey: "templatesEnabled") == true
        templatesAsList = d?.bool(forKey: "templatesAsList") == true
        userTemplatesCache = nil      // đọc lại (lười) lần mở plane mẫu câu kế — app có thể vừa sửa
        if !templatesEnabled, !textToolsEnabled, plane == .templates { plane = .letters }
        rebuild()
    }

    func setNeedsGlobe(_ on: Bool) {
        guard on != needsGlobe else { return }
        needsGlobe = on
        rebuild()   // globe nằm trong chữ ký → cache (hàng đáy cũ) bị vứt
    }

    var autoShiftProbe: (() -> Bool?)?

    private func reevaluateShiftForLetters() {
        guard shift != .caps else { return }
        shift = PlanePolicy.shiftOnReturnToLetters(autoShift: autoShiftProbe?()) ? .on : .off
    }

    var symbolReturn: SymbolReturn = .defaultValue

    var contextBeforeProbe: (() -> Character?)?

    private func tapSymbol(_ s: String) {
        let inPlane = plane == .numbers || plane == .symbols
        let before = inPlane && PlanePolicy.needsBefore(s, mode: symbolReturn) ? contextBeforeProbe?() : nil
        tapped(.text(s))
        guard inPlane, plane == .numbers || plane == .symbols,
              PlanePolicy.returnToLettersAfterSymbol(s, mode: symbolReturn, inSymbolPlane: true,
                                                      numericField: inputKind == .number, before: before)
        else { return }
        plane = .letters
        reevaluateShiftForLetters()
        rebuild()
    }
    #if DEBUG
    func debugTapSymbol(_ s: String) { typedInSymbolPlane = true; tapSymbol(s) }
    #endif

    func setAutoShift(_ on: Bool) {
        shiftTouchedByHand = false
        guard shift != .caps, plane != .emojiSearch else { return }
        if !on, shiftHold.holdsCapital { return }
        let want: ShiftState = on ? .on : .off
        if shift != want { shift = want; applyShiftAppearance() }
    }

    private var letterKeys: [(button: KeyButton, base: String)] = []
    private weak var spaceBar: KeyButton?
    private var spaceBarButton: KeyButton? { spaceBar as? KeyButton }
    private weak var spaceLogo: UIImageView?
    private weak var spaceCode: UILabel?
    private var spaceMarkView: UIView? { spaceCode ?? spaceLogo }
    private weak var indentedRow: KeyRow?
    private var indentedRowInset: CGFloat = 0
    private var shiftKeys: [KeyButton] = []   // iPad có 2 shift
    private func applyShiftAppearance() {
        if snapState == .showing { goLive(); return }   // ảnh chụp shift cũ ⇒ phím thật (dựng theo shift mới)
        for (b, s) in letterKeys {
            let t = shift == .off && !(UserDefaultsProvider.shared?.bool(forKey: "keycapsUppercase") == true) ? s : s.uppercased()
            b.setTitle(t, for: .normal)
            if let k = b as? KeyButton { applyKeycapFont(k, title: t) }
        }
        for b in shiftKeys {
            let symbol = shift == .caps ? "capslock.fill" : (shift == .on ? "shift.fill" : "shift")
            b.setImage(UIImage(systemName: symbol), for: .normal)
            let fill = shift != .off ? shiftOnFill : fnFill
            b.tintColor = shift != .off ? shiftOnInk : fnInk
            b.normalBackground = fill
            if let k = b as? KeyButton, k.skin != nil {
                b.tintColor = fnInk
                k.setSkinLatched(shift != .off)
                continue
            }
            if !((b as? KeyButton)?.pressShown ?? false) { b.backgroundColor = fill }
        }
        capsKey?.setImage(UIImage(systemName: shift == .caps ? "capslock.fill" : "capslock"),
                          for: .normal)
    }
    private weak var capsKey: KeyButton?
    private var shiftOnFill: UIColor {
        palette.accentShift ? palette.accent.ui : RGBA.white.alpha(palette.surfaceAlpha).ui
    }
    private var shiftOnInk: UIColor {
        if palette.accentShift { return palette.accentInk.ui }
        return palette.surfaceAlpha >= 0.5 ? RGBA.black.alpha(palette.keyInk.a).ui : ink
    }

    private(set) var oneHand: OneHandSide = .off
    var lastOneHandSide: OneHandSide = .right
    var onOneHandChange: ((OneHandSide) -> Void)?

    func configureOneHand(_ side: OneHandSide) {
        let s = Self.isPad ? .off : side
        guard s != oneHand else { return }
        oneHand = s
        if s != .off { lastOneHandSide = s }
        applyOneHand()
        setNeedsLayout()
    }

    private func setOneHand(_ side: OneHandSide) {
        configureOneHand(side)
        onOneHandChange?(oneHand)
    }

    private var oneHandActive: Bool {
        oneHand != .off && !Self.isPad && plane != .emoji && plane != .templates
            && plane != .emojiSearch   // họ emoji: ô tìm + chữ đầy bề ngang (Android y hệt)
            && !splitMode              // bàn tách đôi đã chia hai bên — một tay vô nghĩa
    }
    private var keysWidth: CGFloat {
        oneHandActive ? bounds.width * OneHand.ratio : bounds.width
    }

    private func applyOneHand() {
        let side: OneHandSide = oneHandActive ? oneHand : .off
        let i = OneHand.insets(width: bounds.width, side: side)
        if rowsSideInsets != (i.left, i.right) { rowsSideInsets = (i.left, i.right); setNeedsLayout() }
        layoutRail(side)
    }

    private var railButtons: [KeyButton] = []
    private func layoutRail(_ side: OneHandSide) {
        guard let r = OneHand.rail(width: bounds.width, side: side), r.width >= 24 else {
            railButtons.forEach { $0.isHidden = true }
            return
        }
        if railButtons.isEmpty {
            for (i, symbol) in ["arrow.left.arrow.right", "arrow.up.left.and.arrow.down.right"].enumerated() {
                let b = baseButton(title: "", special: true)
                b.styledKey = false        // nút tròn của rail, không phải phím
                b.setSkin(nil)
                b.setImage(UIImage(systemName: symbol,
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
                b.accessibilityLabel = i == 0 ? L("Đổi bên bàn phím một tay") : L("Thoát chế độ một tay")
                b.logName = i == 0 ? "one-hand-switch" : "one-hand-exit"
                b.addAction(UIAction { _ in Self.clickModifier() }, for: .touchDown)
                b.addAction(UIAction { [weak self] _ in
                    guard let self else { return }
                    self.setOneHand(i == 0 ? self.oneHand.switched : .off)
                }, for: .touchUpInside)
                addSubview(b)
                railButtons.append(b)
            }
        }
        let top = rowsTopWanted
        let h = max(layoutHeight - top, 0)
        let size = min(r.width - 12, 44)
        for (i, b) in railButtons.enumerated() {
            let cy = top + h * (i == 0 ? 0.3 : 0.7)
            b.frame = CGRect(x: r.x + (r.width - size) / 2, y: cy - size / 2, width: size, height: size)
            b.layer.cornerRadius = size / 2
            b.backgroundColor = specialFill
            b.normalBackground = specialFill
            b.pressedBackground = plainFill
            b.tintColor = dark ? .white : .black
            b.isHidden = false
            bringSubviewToFront(b)
        }
    }

    private var builtPlane: Plane?
    private var builtReturn = ""
    private var builtDark = false
    private var builtPalette = KeyboardTheme.system.palette(systemDark: false)
    private var builtWidth: CGFloat = -1
    private var builtGlobe = false
    private var builtKind: InputKind = .normal
    private var builtNumberRow = false
    private var builtNumberRowFull = false
    private var builtSpaceSide: SpaceSideKey = .defaultValue
    private var builtLargeKeys = LargeKeys.defaultValue
    private var builtEmojiInBar = false
    private var builtPressHighlight = KeyboardView.keyPressHighlightDefault
    private struct GeomSig: Equatable { let gap, keyGap, sideMargin: CGFloat }
    private var geomSig: GeomSig {
        let s = rowSpec
        return GeomSig(gap: s.gap, keyGap: s.keyGap, sideMargin: s.sideMargin)
    }
    private var builtGeom: GeomSig?
    private var builtKeyStyle = KeyStyle()

    private struct CachedPlane {
        let rows: [UIView]
        let letterKeys: [(button: KeyButton, base: String)]
        let shiftKeys: [KeyButton]
        let spaceBar: KeyButton?
        let spaceLogo: UIImageView?
        let spaceCode: UILabel?
        let indentedRow: KeyRow?
        let indentedRowInset: CGFloat
        let crossRow: [NSLayoutConstraint]
        let distribution: UIStackView.Distribution   // bàn số lớn (chế độ stack)
        let mode: KeyGridView.Mode
        let heights: KeyRowLayout.Heights            // chế độ lưới: chiều cao hàng
    }
    private var crossRowConstraints: [NSLayoutConstraint] = []
    private func crossRow(_ c: NSLayoutConstraint) {
        c.isActive = true
        crossRowConstraints.append(c)
    }
    private var planeCache: [Plane: CachedPlane] = [:]
    #if DEBUG
    static var perfFullBuilds = 0   // xé + dựng mới cả plane (đắt)
    static var perfCacheSwaps = 0   // tráo rows từ planeCache (rẻ)
    static var perfLayoutPasses = 0
    static var perfKeyLayoutPasses = 0
    #endif

    private enum SnapState { case off, armed, showing, done }
    private var snapState: SnapState = .off
    private var snapLayer: CALayer?
    private var snapEntry: KeySnapshot.Entry?
    private var snapOutlines: [KeySnapshot.Store.Outline] = []
    private var snapBadgePending = false
    private var snapInteracted = false
    private var snapCaptureScheduled = false
    private var snapshotSettingOff = false
    private let snapPost = PostFrameWork()
    private var inLayoutPass = false

    private var snapshotEnabled: Bool { KeySnapshot.featureOn && !snapshotSettingOff }
    private var snapshotEligible: Bool {
        (plane == .letters || plane == .numbers || plane == .symbols)
            && KeySnapshot.themeAllows(
                keyMotion: themeSettings.effectiveKeyStyle.keyMotion, keyShape: themeSettings.effectiveKeyStyle.keyShape,
                floatActive: keyFloat != nil, keyFrameOverlays: mole != nil)
    }
    #if DEBUG
    var debugSnapshotEligible: Bool { snapshotEligible }
    var debugKeyEffectEmits: Int { keyEffects?.debugEmitCount ?? -1 }
    var debugRainbowLayering: (aboveKeys: Bool, insideKeys: Bool, outlines: Int)? {
        guard let r = rainbow, let i = subviews.firstIndex(of: r),
              let k = subviews.firstIndex(of: rowsContainer) else { return nil }
        return (i > k, r.isDescendant(of: rowsContainer), r.outlines.count)
    }
    #endif
    private var displayScaleNow: CGFloat {
        traitCollection.displayScale > 0 ? traitCollection.displayScale : UIScreen.main.scale
    }
    var firstFrameReady: Bool { !initialBuildPending || snapState == .showing }

    func snapshotKeyParts() -> [String] {
        let tc = traitCollection
        func b(_ v: Bool) -> String { v ? "1" : "0" }
        let logo = UserDefaultsProvider.shared?.object(forKey: "showSpaceLogo").map { "\($0)" } ?? "nil"
        let a11y = [UIAccessibility.isBoldTextEnabled, UIAccessibility.isDarkerSystemColorsEnabled,
                    UIAccessibility.isReduceTransparencyEnabled, UIAccessibility.buttonShapesEnabled,
                    UIAccessibility.shouldDifferentiateWithoutColor, UIAccessibility.isGrayscaleEnabled,
                    UIAccessibility.isInvertColorsEnabled].map(b).joined()
        let planeCode: String
        switch plane {
        case .letters: planeCode = "letters"
        case .numbers: planeCode = "numbers"
        case .symbols: planeCode = "symbols"
        case .emoji: planeCode = "emoji"
        case .templates: planeCode = "templates"
        case .emojiSearch: planeCode = "emojiSearch"
        case .keypad: planeCode = "keypad"
        }
        let shiftCode = shift == .off ? "off" : (shift == .on ? "on" : "caps")
        let kindCode: String
        switch inputKind {
        case .normal: kindCode = "normal"
        case .number: kindCode = "number"
        case .email: kindCode = "email"
        case .url: kindCode = "url"
        case .search: kindCode = "search"
        }
        let keypadCode: String
        switch keypadStyle {
        case nil: keypadCode = "-"
        case .digits?: keypadCode = "digits"
        case .decimal(let sep)?: keypadCode = "decimal" + sep
        case .phone?: keypadCode = "phone"
        }
        func alts(_ m: [Character: String]) -> String {
            m.sorted { $0.key < $1.key }.map { "\($0.key)\($0.value)" }.joined(separator: ",")
        }
        let g = geomSig
        let variant = themeSettings.variantChoice
        return [
            KeySnapshot.schema, KeySnapshot.buildVersion,
            "scale=\(displayScaleNow)", "pad=\(b(Self.isPad))", "land=\(b(isLandscapeNow))",
            "dir=\(effectiveUserInterfaceLayoutDirection.rawValue)",
            "cat=\(tc.preferredContentSizeCategory.rawValue)", "legib=\(tc.legibilityWeight.rawValue)",
            "contrast=\(tc.accessibilityContrast.rawValue)", "gamut=\(tc.displayGamut.rawValue)", "a11y=\(a11y)",
            "lang=\(L10n.lang)", "logo=\(b(AppFlavor.spaceBarLogo)),\(logo)",
            "plane=\(planeCode)", "shift=\(shiftCode)", "kind=\(kindCode)", "keypad=\(keypadCode)",
            "ret=\(returnTitle)", "dark=\(b(dark)),\(b(systemDark))", "wall=\(b(wallpaperActive))",
            "theme=\(themeSettings.themeId)", "variant=\(variant.zodiac.rawValue),\(variant.pride.rawValue)",
            "custom=\(themeSettings.custom?.canonical ?? "-")", "palette=\(KeySnapshot.paletteKey(palette))",
            "style=\(KeyStyleStore.json(keyStyle).canonical)",
            "assets=\(themeAssets?.signature ?? "-")", "corner=\(Self.cornerPercent.map { "\($0)" } ?? "-")",
            "globe=\(b(needsGlobe))", "nrow=\(b(numberRowEnabled)),\(b(numberRowFullHeight))",
            "side=\(spaceSideKey.rawValue)", "large=\(b(largeKeys))",
            "emoji=\(b(emojiInBar)),\(emojiKeyPlacement.rawValue)", "press=\(b(keyPressHighlightEnabled))",
            "alts=\(alts(activeAlts))", "salts=\(alts(shiftAlts))", "split=\(b(splitSetting)),\(b(splitMode))",
            "geom=\(g.gap),\(g.keyGap),\(g.sideMargin)", "adj=\(rowHeightAdjust),\(keyboardRaise)",
            "hand=\(oneHand.rawValue)", "space=\(spaceLanguage.rawValue),\(b(spaceFlickEnabled))",
            "piano=\(b(Self.pianoEnabled))",
            "bar=\(b(suggestionsEnabled)),\(barHeight.rawValue),\(b(dismissButtonEnabled)),tools=\(b(toolStripOnly))",
            "tpl=\(b(templatesEnabled)),\(b(textToolsEnabled))",
        ]
    }

    private func snapshotHash() -> String {
        StartupTrace.span("kv.snapshotKey") { KeySnapshot.digest(snapshotKeyParts()) }
    }

    private func armSnapshot() -> Bool {
        guard snapState == .off || snapState == .armed, !isTornDown, snapshotEnabled,
              let stored = KeySnapshot.Store.current() else { return false }
        guard KeySnapshot.decide(enabled: true, voiceOver: KeySnapshot.voiceOverRunning, eligible: snapshotEligible,
                                 stored: stored, hash: stored.hash, frame: nil) == .pending
        else { snapState = .done; return false }
        prepareForDeferredBuild()
        snapState = .armed
        setNeedsLayout()
        return true
    }

    private func prepareForDeferredBuild() {
        letterGeometryCache = nil
        activeAlts = currentAlts()
        shiftAlts = currentShiftAlts()
        updateSuggestionChrome()
        applyOneHand()
    }

    private func layoutSnapshot() {
        let k = displayScaleNow
        let size = rowsContainer.bounds.size
        switch snapState {
        case .armed:
            guard !rebuildDeferred, !isTornDown, initialBuildPending else { return }
            let frame = size.width > 0 && size.height > 0
                ? KeySnapshot.frameKey(exact: rowsContainer.exactFrame, scale: k) : nil
            let use = KeySnapshot.decide(enabled: snapshotEnabled, voiceOver: KeySnapshot.voiceOverRunning,
                                         eligible: snapshotEligible, stored: KeySnapshot.Store.current(),
                                         hash: snapshotHash(), frame: frame,
                                         pixelSize: KeySnapshot.pixelSize(size, scale: k))
            switch use {
            case .pending:
                return   // vùng phím 0 (host chưa đặt khung): chưa vẽ gì — chờ lượt có cỡ
            case .show(let e):
                if let got = StartupTrace.span("kv.snapshotLoad", { KeySnapshot.Store.load(e) }) {
                    snapOutlines = got.outlines
                    showSnapshot(got.image, entry: e)
                    return
                }
                snapState = .done
                rebuild()
            case .build:
                snapState = .done
                rebuild()
            }
        case .showing:
            if snapLayer?.frame.size != size || snapEntry?.hash != snapshotHash() { goLive() }
        case .off, .done:
            break
        }
    }

    private func showSnapshot(_ image: CGImage, entry: KeySnapshot.Entry) {
        let l = CALayer()
        l.contents = image
        l.contentsScale = displayScaleNow
        l.contentsGravity = .resize
        l.frame = rowsContainer.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rowsContainer.layer.addSublayer(l)
        CATransaction.commit()
        snapLayer = l
        snapEntry = entry
        snapState = .showing
        StartupTrace.event("keySnapshot")
        FrameTrace.event("keySnapshot")
        snapPost.schedule { [weak self] in self?.goLive() }
    }

    func goLive() {
        guard snapState == .armed || snapState == .showing else { return }
        StartupTrace.span("kv.snapshotLive") {
            snapPost.cancel()
            snapState = .done
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            snapLayer?.removeFromSuperlayer()
            snapLayer = nil
            snapEntry = nil
            snapOutlines = []
            if !isTornDown {
                if initialBuildPending { rebuild() }   // batch đang mở ⇒ endBatch dựng
                if snapBadgePending, !initialBuildPending { snapBadgePending = false; showLanguageBadge() }
                if inLayoutPass { setNeedsLayout() } else { layoutIfNeeded() }
            }
            CATransaction.commit()
            #if DEBUG
            if StartupTrace.recording != nil, !inLayoutPass { CATransaction.flush() }
            #endif
        }
        StartupTrace.event("keysLive")
        FrameTrace.event("keysLive")
    }

    private func dropSnapshot() {
        snapPost.cancel()
        snapLayer?.removeFromSuperlayer()
        snapLayer = nil
        snapEntry = nil
        snapState = .done
    }

    func scheduleSnapshotCapture() {
        guard snapshotEnabled, !snapCaptureScheduled, !isTornDown else { return }
        snapCaptureScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + KeySnapshot.captureDelay) { [weak self] in
            self?.captureSnapshotIfNeeded()
        }
    }

    @discardableResult
    func captureSnapshotIfNeeded(done: (() -> Void)? = nil) -> Bool {
        guard snapshotEnabled, !isTornDown, window != nil, !KeySnapshot.Store.saving else { return false }
        let k = displayScaleNow
        let px = KeySnapshot.pixelSize(rowsContainer.bounds.size, scale: k)
        guard px.width > 0, px.height > 0 else { return false }
        let entry = KeySnapshot.Entry(hash: snapshotHash(),
                                      frame: KeySnapshot.frameKey(exact: rowsContainer.exactFrame, scale: k),
                                      pixelWidth: px.width, pixelHeight: px.height)
        guard KeySnapshot.shouldCapture(enabled: true, voiceOver: KeySnapshot.voiceOverRunning,
                                        eligible: snapshotEligible, interacted: snapInteracted,
                                        showing: snapState == .armed || snapState == .showing,
                                        keysBuilt: !initialBuildPending && !rowsContainer.arrangedSubviews.isEmpty,
                                        unstable: snapshotUnstable(), stored: KeySnapshot.Store.current(),
                                        entry: entry),
              let ctx = KeySnapshot.Store.makeContext(entry) else { return false }
        StartupTrace.span("kv.snapshotCapture") { renderRows(into: ctx, scale: k, pixelHeight: px.height) }
        KeySnapshot.Store.save(entry, context: ctx, outlines: keyOutlines(), done: done)
        return true
    }

    private func keyOutlines() -> [KeySnapshot.Store.Outline] {
        var out: [KeySnapshot.Store.Outline] = []
        func walk(_ x: UIView) {
            if let b = x as? KeyButton {
                if !b.isHidden, b.bounds.width > 0 {
                    out.append(.init(rect: b.convert(b.bounds, to: rowsContainer), radius: b.layer.cornerRadius))
                }
            } else { x.subviews.forEach(walk) }
        }
        walk(rowsContainer)
        return out
    }

    private func renderRows(into ctx: CGContext, scale k: CGFloat, pixelHeight: Int) {
        ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
        ctx.scaleBy(x: k, y: -k)
        let mark = spaceMarkView
        let markHidden = mark?.isHidden ?? true
        mark?.isHidden = true
        UIGraphicsPushContext(ctx)
        rowsContainer.layer.render(in: ctx)
        UIGraphicsPopContext()
        mark?.isHidden = markHidden
    }

    private func snapshotUnstable() -> Bool {
        func bad(_ l: CALayer) -> Bool {
            if let a = l.animationKeys(), !a.isEmpty { return true }
            if l.filters?.isEmpty == false || l.backgroundFilters?.isEmpty == false || l.compositingFilter != nil {
                return true
            }
            if l is CAEmitterLayer || l is CAMetalLayer || l is CAReplicatorLayer { return true }
            if let m = l.mask, bad(m) { return true }
            return l.sublayers?.contains(where: bad) ?? false
        }
        return bad(rowsContainer.layer)
    }

    #if DEBUG
    var debugSnapshotShowing: Bool { snapState == .showing }
    var debugSnapshotArmed: Bool { snapState == .armed }
    var debugSnapshotHash: String { KeySnapshot.digest(snapshotKeyParts()) }
    var debugSnapshotImage: CGImage? { snapLayer.map { $0.contents as! CGImage } }
    func debugRenderRows() -> (entry: KeySnapshot.Entry, bytes: Data)? {
        let k = displayScaleNow
        let px = KeySnapshot.pixelSize(rowsContainer.bounds.size, scale: k)
        let e = KeySnapshot.Entry(hash: KeySnapshot.digest(snapshotKeyParts()),
                                  frame: KeySnapshot.frameKey(exact: rowsContainer.exactFrame, scale: k),
                                  pixelWidth: px.width, pixelHeight: px.height)
        guard px.width > 0, px.height > 0, let ctx = KeySnapshot.Store.makeContext(e), let p = ctx.data else { return nil }
        renderRows(into: ctx, scale: k, pixelHeight: px.height)
        return (e, Data(bytes: p, count: e.byteCount))
    }    #endif

    private func rebuild() {
        guard !rebuildDeferred else { return }   // batchConfigure rebuild 1 lần cuối
        if snapState == .showing { goLive(); return }
        if initialBuildPending, armSnapshot() { return }
        StartupTrace.span("kv.rebuild") { rebuildBody() }
    }
    private func rebuildBody() {
        if builtPlane != nil, builtPlane != plane { FrameTrace.untilCommit("plane") }   // Instruments: đổi mặt phím → commit
        initialBuildPending = false
        letterGeometryCache = nil
        if palette.decoration != nil || rainbow != nil { setNeedsLayout() }   // + viền cầu vồng: khung phím mới
        if let m = mole, m.isMoleUp || m.game.pending { m.hideNow() }   // Đập chuột: bảng phím đổi ⇒ dẹp chuột
        activeAlts = currentAlts()
        shiftAlts = currentShiftAlts()
        updateSuggestionChrome()
        applyOneHand()                           // plane mới có thể thu hẹp / đầy bề ngang
        let split = splitMode
        let styleChanged = builtReturn != returnTitle || builtDark != dark
            || builtPalette != palette
            || builtGlobe != needsGlobe || builtKind != inputKind
            || builtNumberRow != numberRowEnabled
            || builtNumberRowFull != numberRowFullHeight
            || builtSpaceSide != spaceSideKey
            || builtLargeKeys != largeKeys
            || builtEmojiInBar != emojiKeyDropped
            || builtPressHighlight != keyPressHighlightEnabled
            || builtAlts != activeAlts
            || builtSplit != split
            || builtKeypad != keypadStyle
            || builtKeypadPaste != keypadPasteEnabled
            || builtGeom != geomSig
            || builtKeyStyle != keyStyle
            || builtAssetsSig != themeAssets?.signature
        let widthChanged = builtWidth != bounds.width
        let sigChanged = styleChanged || widthChanged
        if builtPlane == plane, !sigChanged { return }
        if builtPlane == plane, !styleChanged, !split,
           plane != .emoji, plane != .templates, plane != .emojiSearch {
            planeCache.removeAll()
            builtWidth = bounds.width
            return
        }
        if sigChanged {
            planeCache.removeAll()
        } else if let old = builtPlane, old != .emoji, old != .templates, old != .emojiSearch {
            planeCache[old] = CachedPlane(
                rows: rowsContainer.arrangedSubviews, letterKeys: letterKeys,
                shiftKeys: shiftKeys, spaceBar: spaceBar, spaceLogo: spaceLogo, spaceCode: spaceCode,
                indentedRow: indentedRow, indentedRowInset: indentedRowInset,
                crossRow: crossRowConstraints,
                distribution: rowsContainer.distribution,
                mode: rowsContainer.mode, heights: rowsContainer.heights)
        }
        if builtPlane == .emoji || builtPlane == .emojiSearch, plane != builtPlane { EmojiData.dropCaches() }
        builtPlane = plane; builtReturn = returnTitle
        builtDark = dark; builtPalette = palette; builtWidth = bounds.width
        builtKeyStyle = keyStyle
        builtAssetsSig = themeAssets?.signature
        builtGlobe = needsGlobe; builtKind = inputKind
        builtNumberRow = numberRowEnabled
        builtNumberRowFull = numberRowFullHeight
        builtSpaceSide = spaceSideKey
        builtLargeKeys = largeKeys
        builtEmojiInBar = emojiKeyDropped
        builtPressHighlight = keyPressHighlightEnabled
        builtAlts = activeAlts
        builtSplit = split
        builtKeypad = keypadStyle
        builtKeypadPaste = keypadPasteEnabled
        builtGeom = geomSig
        dropAltHold()                            // phím cũ sắp bị gỡ
        commaTimer?.cancel(); commaTimer = nil; commaFired = false
        letterKeys.removeAll()
        shiftKeys = []
        crossRowConstraints = []
        indentedRow = nil
        rowsContainer.distribution = .fillEqually
        if planeSlideArmed { parkRowsForPlaneSlide(rowsContainer.arrangedSubviews) }
        else { rowsContainer.arrangedSubviews.forEach { $0.removeFromSuperview() } }
        rowsContainer.heights = .equal
        rowsContainer.headerHeight = nil
        if let cached = planeCache[plane] {
            rowsContainer.setMode(cached.mode)
            rowsContainer.distribution = cached.distribution
            rowsContainer.heights = cached.heights
            cached.rows.forEach { rowsContainer.addArrangedSubview($0) }
            letterKeys = cached.letterKeys
            shiftKeys = cached.shiftKeys
            spaceBar = cached.spaceBar
            spaceLogo = cached.spaceLogo
            spaceCode = cached.spaceCode
            refreshSpaceMark()                       // ngôn ngữ có thể đã đổi khi plane nằm cache
            indentedRow = cached.indentedRow
            indentedRowInset = cached.indentedRowInset
            crossRowConstraints = cached.crossRow
            NSLayoutConstraint.activate(crossRowConstraints)
            if plane == .letters { applyShiftAppearance() }
            #if DEBUG
            Self.perfCacheSwaps += 1
            #endif
            return
        }
        #if DEBUG
        Self.perfFullBuilds += 1
        #endif
        let stackPlane = plane == .emoji || plane == .templates || (plane == .keypad && keypadStyle != nil)
        rowsContainer.setMode(stackPlane ? .stack : .grid)
        switch plane {
        case .letters: buildLetters()
        case .numbers where builtSplit: buildSplitPlane(rows: numberRows, moreKey: "#+=", altKey: "ABC")
        case .symbols where builtSplit: buildSplitPlane(rows: symbolRows, moreKey: "123", altKey: "ABC")
        case .numbers where Self.isPad: buildPadSymbolic(numbers: true)
        case .symbols where Self.isPad: buildPadSymbolic(numbers: false)
        case .numbers: buildPlane(rows: numberRows, moreKey: "#+=", altKey: "ABC")
        case .symbols: buildPlane(rows: symbolRows, moreKey: "123", altKey: "ABC")
        case .emoji: buildEmoji()
        case .templates: buildTemplates()
        case .emojiSearch: buildEmojiSearch()
        case .keypad: buildKeypad()
        }
    }

    private func buildTemplates() {
        rowsContainer.distribution = .fill
        let header = makePanelTabs()
        rowsContainer.addArrangedSubview(header)
        header.heightAnchor.constraint(equalToConstant: 38).isActive = true
        let content = makePanelContent()
        content.setContentHuggingPriority(.defaultLow, for: .vertical)
        content.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        rowsContainer.addArrangedSubview(content)       // giãn hết phần còn lại
    }

    private func makePanelTabs() -> UIView {
        let stack = UIStackView()
        stack.spacing = 5
        stack.distribution = .fillEqually
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 3, left: 6, bottom: 3, right: 6)
        func pill(_ title: String, selected: Bool, _ action: @escaping () -> Void) {
            let b = UIButton(type: .system)
            b.setTitle(title, for: .normal)
            b.setTitleColor(palette.barInk.ui, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 13, weight: selected ? .bold : .medium)
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.backgroundColor = selected ? plainFill : plainFill.withAlphaComponent(0.4)
            b.layer.cornerRadius = 16
            b.addAction(UIAction { _ in action() }, for: .touchUpInside)
            stack.addArrangedSubview(b)
        }
        for tab in QuickPanelTab.allCases {
            pill(tab.title, selected: tab == panelTab) { [weak self] in
                guard let self, tab != self.panelTab else { return }
                Self.clickModifier()
                self.panelTab = tab
                self.rebuildUncachedPlane()
            }
        }
        return stack
    }

    private func makePanelContent() -> UIView {
        let ink = palette.barInk.ui
        switch panelTab {
        case .actions:
            let tools = textToolsEnabled
                ? Self.toolItems(addTones: PlusGate.isUnlocked(.sentenceDiacritics), translateLabel: translateChipLabel,
                                 extraTranslations: translateExtraChips)
                : []
            let items = QuickAction.allCases.map(\.item) + tools.map { PanelItem(id: $0.id, title: $0.display) }
            return PanelGridView(items: items, cols: 4, cellHeight: 40, fill: plainFill, ink: ink) { [weak self] id in
                self?.panelActionTapped(id)
            }
        case .snippets:
            return TemplateChipsView(items: templatesEnabled ? userTemplates : [],
                                     showGear: templatesEnabled, showAdd: templatesEnabled && templateAddEnabled,
                                     list: templatesAsList, dark: dark, plainFill: plainFill, ink: ink,
                                     onTap: { [weak self] label, text in
                guard let self else { return }
                Self.clickLetter()
                self.closeQuickPanel()
                self.onTemplate?(label, text)
            }, onGear: { [weak self] in
                Self.clickModifier()
                self?.onOpenTemplates?()   // mở tab Mẫu Câu trong app
            }, onAdd: { [weak self] in
                Self.clickModifier()
                self?.onAddTemplate?()     // giữ nguyên bảng ☰ — mẫu mới hiện ở cuối lưới
            })
        case .symbols:
            return PanelGridView(items: PanelData.symbols, cols: 8, cellHeight: 36, fill: plainFill, ink: ink) { [weak self] s in
                self?.onPanelInsert?(s)
            }
        case .art:
            return PanelGridView(items: PanelData.art, cols: 3, cellHeight: 36, fill: plainFill, ink: ink) { [weak self] s in
                self?.onPanelInsert?(s)
            }
        case .gif:
            return GifPanelView(apiKey: AppFlavor.giphyAPIKey, fullAccess: panelFullAccess?() ?? false,
                                typed: panelTypedText?() ?? "", fill: plainFill, ink: ink) { [weak self] url in
                self?.onGifPick?(url)
            }
        }
    }

    private func panelActionTapped(_ id: String) {
        if let action = QuickAction(rawValue: id) {
            if action == .history { closeQuickPanel() }   // bảng clipboard đè lên bàn phím chữ
            onQuickAction?(action)
            return
        }
        let tool = TextTool(rawValue: id)
        let lang = Self.translateLang(id: id)
        guard tool != nil || lang != nil || id == Self.translateID || id == Self.addTonesID else { return }
        closeQuickPanel()
        if let tool { onTextTool?(tool) }
        else if id == Self.addTonesID { onAddTones?() }
        else if let lang { onTranslateTo?(lang) }
        else { onTranslate?() }
    }

    func closeQuickPanel() {
        guard plane == .templates else { return }
        plane = .letters
        rebuild()
        styleBurger()
    }

    static func toolItems(addTones: Bool, translateLabel: String?,
                          extraTranslations: [(label: String, lang: String)] = []) -> [(display: String, id: String)] {
        TextTool.allCases.map { ($0.label, $0.rawValue) }
            + (addTones ? [(L("Thêm dấu"), addTonesID)] : [])
            + (translateLabel.map { [($0, translateID)] } ?? [])
            + (translateLabel == nil ? [] : extraTranslations.map { ($0.label, translateID(lang: $0.lang)) })
    }

    static func snippetCols(width: CGFloat) -> Int { min(8, max(4, Int(width / 72))) }
    static func snippetCols(width: CGFloat, list: Bool) -> Int { list ? 1 : snippetCols(width: width) }
    static func templateCellText(label: String, text: String, list: Bool) -> String {
        let t = text.replacingOccurrences(of: "\n", with: " ")
        let l = label.replacingOccurrences(of: "\n", with: " ")
        if l.isEmpty { return t }
        if !list || l == t { return l }
        return l + "  " + t
    }
    static func snippetCellCount(items: Int, add: Bool, gearCell: Bool) -> Int {
        items + (add ? 1 : 0) + (gearCell ? 1 : 0)
    }
    static func toolCols(width: CGFloat) -> Int { width >= 560 ? 4 : 3 }

    static func templateGrid(count: Int, cols: Int, left: CGFloat, right: CGFloat, top: CGFloat,
                             cellH: CGFloat, gap: CGFloat, stretchLast: Bool) -> [CGRect] {
        guard count > 0, cols > 0 else { return [] }
        var out: [CGRect] = []
        out.reserveCapacity(count)
        let colW = (right - left - gap * CGFloat(cols - 1)) / CGFloat(cols)
        var r = 0, done = 0
        while done < count {
            let k = min(cols, count - done)
            let w = k < cols && stretchLast ? (right - left - gap * CGFloat(k - 1)) / CGFloat(k) : colW
            let t = top + CGFloat(r) * (cellH + gap)
            for i in 0..<k { out.append(CGRect(x: left + CGFloat(i) * (w + gap), y: t, width: w, height: cellH)) }
            done += k; r += 1
        }
        return out
    }

    private final class TemplateChipsView: UIView, UICollectionViewDataSource, UICollectionViewDelegate,
                                           TouchLogNaming {
        func touchLogName(for view: UIView) -> TouchLogName? {
            if let g = gear, view === g { return "phrase-manage" }
            if let s = segment, view.isDescendant(of: s) { return "phrase-tabs" }
            return nil
        }
        private weak var gear: UIButton?
        private let items: [(label: String, text: String)]
        private let extras: [(display: String, id: String)]
        private let gearCell: Bool
        private let addCell: Bool
        private let list: Bool
        private let onExtra: (String) -> Void
        private let dark: Bool
        private let fill: UIColor
        private let ink: UIColor
        private let onTap: (_ label: String, _ text: String) -> Void
        private let onGear: () -> Void
        private let onAdd: () -> Void
        private let onSegment: (Int) -> Void
        private var segment: UISegmentedControl?
        static let cellH: CGFloat = 34
        static let gap: CGFloat = 6

        init(items: [(label: String, text: String)],
             extras: [(display: String, id: String)] = [],
             segments: [String]? = nil, selectedSegment: Int = 0,
             showGear: Bool = true, showAdd: Bool = false, list: Bool = false,
             dark: Bool, plainFill: UIColor, ink: UIColor,
             onSegment: @escaping (Int) -> Void = { _ in },
             onExtra: @escaping (String) -> Void = { _ in },
             onTap: @escaping (_ label: String, _ text: String) -> Void, onGear: @escaping () -> Void,
             onAdd: @escaping () -> Void = {}) {
            self.items = items
            self.extras = extras
            self.gearCell = showGear && segments == nil && extras.isEmpty
            self.addCell = showAdd && extras.isEmpty
            self.onAdd = onAdd
            self.list = list
            self.onExtra = onExtra
            self.dark = dark
            self.fill = plainFill
            self.ink = ink
            self.onTap = onTap
            self.onGear = onGear
            self.onSegment = onSegment
            super.init(frame: .zero)
            let tools = !extras.isEmpty
            let layout = GridLayout(stretchLast: tools,
                                    cols: tools ? KeyboardView.toolCols(width:)
                                        : { [list] w in KeyboardView.snippetCols(width: w, list: list) })
            let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
            cv.backgroundColor = .clear
            cv.disableKeyboardEdgeEffects()
            cv.alwaysBounceVertical = true
            cv.dataSource = self
            cv.delegate = self
            cv.register(ChipCell.self, forCellWithReuseIdentifier: "chip")
            cv.translatesAutoresizingMaskIntoConstraints = false
            addSubview(cv)
            var cvTop = topAnchor
            if let segments {
                let seg = UISegmentedControl(items: segments)
                seg.selectedSegmentIndex = selectedSegment
                seg.selectedSegmentTintColor = plainFill
                seg.backgroundColor = plainFill.withAlphaComponent(0.45)
                seg.setTitleTextAttributes([.foregroundColor: ink, .font: UIFont.systemFont(ofSize: 14, weight: .medium)], for: .normal)
                seg.setTitleTextAttributes([.foregroundColor: ink, .font: UIFont.systemFont(ofSize: 14, weight: .semibold)], for: .selected)
                seg.addTarget(self, action: #selector(segmentChanged(_:)), for: .valueChanged)
                seg.translatesAutoresizingMaskIntoConstraints = false
                addSubview(seg)
                segment = seg
                var cons = [
                    seg.topAnchor.constraint(equalTo: topAnchor, constant: 8),
                    seg.leftAnchor.constraint(equalTo: leftAnchor, constant: 6),
                    seg.heightAnchor.constraint(equalToConstant: Self.cellH),
                ]
                if showGear {
                    let g = UIButton(type: .system)
                    g.setTitle("⚙️", for: .normal)
                    g.titleLabel?.font = .systemFont(ofSize: 16)
                    g.backgroundColor = plainFill
                    g.layer.cornerRadius = 8
                    g.accessibilityLabel = L("Quản lý mẫu câu")
                    g.addTarget(self, action: #selector(gearTapped), for: .touchUpInside)
                    g.translatesAutoresizingMaskIntoConstraints = false
                    addSubview(g)
                    gear = g
                    cons += [
                        g.centerYAnchor.constraint(equalTo: seg.centerYAnchor),
                        g.heightAnchor.constraint(equalToConstant: Self.cellH),
                        g.widthAnchor.constraint(equalToConstant: Self.cellH * 1.4),
                        g.rightAnchor.constraint(equalTo: rightAnchor, constant: -6),
                        seg.rightAnchor.constraint(equalTo: g.leftAnchor, constant: -Self.gap),
                    ]
                } else {
                    cons.append(seg.rightAnchor.constraint(equalTo: rightAnchor, constant: -6))
                }
                NSLayoutConstraint.activate(cons)
                cvTop = seg.bottomAnchor
            }
            NSLayoutConstraint.activate([
                cv.topAnchor.constraint(equalTo: cvTop),
                cv.bottomAnchor.constraint(equalTo: bottomAnchor),
                cv.leftAnchor.constraint(equalTo: leftAnchor),
                cv.rightAnchor.constraint(equalTo: rightAnchor),
            ])
        }
        required init?(coder: NSCoder) { fatalError() }

        @objc private func segmentChanged(_ s: UISegmentedControl) { onSegment(s.selectedSegmentIndex) }
        @objc private func gearTapped() { onGear() }

        private final class GridLayout: UICollectionViewLayout {
            let stretchLast: Bool
            let cols: (CGFloat) -> Int
            private var frames: [CGRect] = []
            private var contentH: CGFloat = 0
            init(stretchLast: Bool, cols: @escaping (CGFloat) -> Int) {
                self.stretchLast = stretchLast; self.cols = cols
                super.init()
            }
            required init?(coder: NSCoder) { fatalError() }
            override func prepare() {
                super.prepare()
                guard let cv = collectionView else { return }
                let w = cv.bounds.width
                frames = KeyboardView.templateGrid(count: cv.numberOfItems(inSection: 0), cols: cols(w),
                                                   left: 6, right: w - 6, top: 8, cellH: TemplateChipsView.cellH,
                                                   gap: TemplateChipsView.gap, stretchLast: stretchLast)
                contentH = (frames.last?.maxY ?? 0) + 8
            }
            override var collectionViewContentSize: CGSize {
                CGSize(width: collectionView?.bounds.width ?? 0, height: contentH)
            }
            private func attrs(_ i: Int) -> UICollectionViewLayoutAttributes {
                let a = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: i, section: 0))
                a.frame = frames[i]
                return a
            }
            override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
                frames.indices.filter { frames[$0].intersects(rect) }.map(attrs)
            }
            override func layoutAttributesForItem(at ip: IndexPath) -> UICollectionViewLayoutAttributes? {
                ip.item < frames.count ? attrs(ip.item) : nil
            }
            override func shouldInvalidateLayout(forBoundsChange b: CGRect) -> Bool {
                b.width != collectionView?.bounds.width
            }
        }

        func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int {
            extras.isEmpty ? KeyboardView.snippetCellCount(items: items.count, add: addCell, gearCell: gearCell)
                : extras.count
        }

        func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
            let cell = cv.dequeueReusableCell(withReuseIdentifier: "chip", for: ip) as! ChipCell
            if !extras.isEmpty {
                cell.set(display: extras[ip.item].display, fill: fill, ink: ink, dark: dark)
                cell.accessibilityLabel = nil
                cell.logName = "tool-cell"
            } else if addCell, ip.item == items.count {
                cell.set(display: "+", fill: fill, ink: ink, dark: dark)
                cell.accessibilityLabel = L("Thêm mẫu câu")
                cell.logName = "phrase-add"
            } else if ip.item >= items.count {
                cell.set(display: "⚙️", fill: fill, ink: ink, dark: dark)
                cell.accessibilityLabel = L("Quản lý mẫu câu")
                cell.logName = "phrase-manage"
            } else {
                let item = items[ip.item]
                cell.set(display: KeyboardView.templateCellText(label: item.label, text: item.text, list: list),
                         fill: fill, ink: ink, dark: dark, leading: list)
                cell.accessibilityLabel = nil
                cell.logName = "phrase-cell"
            }
            return cell
        }

        #if DEBUG
        var debugExtras: [String] { extras.map(\.display) }
        var debugHasAdd: Bool { addCell }
        var debugItemCount: Int { items.count }
        var debugSegmented: Bool { segment != nil }
        func debugSelectSegment(_ i: Int) {
            segment?.selectedSegmentIndex = i
            onSegment(i)
        }
        func debugSelect(_ index: Int) -> Bool {
            guard let cv = subviews.lazy.compactMap({ $0 as? UICollectionView }).first,
                  index < collectionView(cv, numberOfItemsInSection: 0) else { return false }
            collectionView(cv, didSelectItemAt: IndexPath(item: index, section: 0))
            return true
        }
        #endif

        func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
            if !extras.isEmpty { onExtra(extras[ip.item].id) }
            else if addCell, ip.item == items.count { onAdd() }
            else if ip.item >= items.count { onGear() } else { onTap(items[ip.item].label, items[ip.item].text) }
        }

        private final class ChipCell: UICollectionViewCell, TouchLogNaming {
            var logName: TouchLogName = "phrase-cell"
            func touchLogName(for view: UIView) -> TouchLogName? { logName }
            private let label = UILabel()
            override init(frame: CGRect) {
                super.init(frame: frame)
                contentView.layer.cornerRadius = 8
                contentView.layer.shadowColor = UIColor.black.cgColor
                contentView.layer.shadowOffset = CGSize(width: 0, height: 1)
                contentView.layer.shadowRadius = 0
                label.font = .systemFont(ofSize: 16)
                label.textAlignment = .center
                label.lineBreakMode = .byTruncatingTail   // "Chào buổi s…"
                label.translatesAutoresizingMaskIntoConstraints = false
                contentView.addSubview(label)
                NSLayoutConstraint.activate([
                    label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                    label.leftAnchor.constraint(equalTo: contentView.leftAnchor, constant: 6),
                    label.rightAnchor.constraint(equalTo: contentView.rightAnchor, constant: -6),
                ])
            }
            required init?(coder: NSCoder) { fatalError() }
            func set(display: String, fill: UIColor, ink: UIColor, dark: Bool, leading: Bool = false) {
                label.text = display
                label.textAlignment = leading ? .natural : .center   // ô tái dùng: đặt lại mỗi lần
                label.textColor = ink
                contentView.backgroundColor = fill
                contentView.layer.shadowOpacity = dark ? 0.30 : 0.35
                setNeedsLayout()
            }
            override func layoutSubviews() {
                super.layoutSubviews()
                let l = contentView.layer
                let opaque = (contentView.backgroundColor?.cgColor.alpha ?? 0) >= 1
                let path: CGPath? = opaque
                    ? UIBezierPath(roundedRect: l.bounds, cornerRadius: l.cornerRadius).cgPath : nil
                if l.shadowPath != path { l.shadowPath = path }
            }
        }
    }

    private func buildLetters() {
        if plane == .letters, builtSplit { buildSplitLetters(); return }
        if UIDevice.current.userInterfaceIdiom == .pad { buildLettersPad(); return }
        let r1 = "qwertyuiop".map { String($0) }
        let r2 = "asdfghjkl".map { String($0) }
        let r3 = "zxcvbnm".map { String($0) }
        if numberRowEnabled {
            rowsContainer.addArrangedSubview(row(KeyLayout.digits.map { textButton($0) }))
        }
        let r1btns = r1.map(letterButton)
        let row1 = row(r1btns)
        rowsContainer.addArrangedSubview(row1)
        rowsContainer.addArrangedSubview(row(r2.map(letterButton), sideInset: 0.5))
        let shiftBtn = shiftButton()
        let r3btns = r3.map(letterButton)     // z x c v b n m
        let backBtn = backspaceButton()
        var third: [UIView] = [shiftBtn]
        third += r3btns
        third.append(backBtn)
        let thirdRow = row(third)
        rowsContainer.addArrangedSubview(thirdRow)
        if UIDevice.current.userInterfaceIdiom == .phone {
            let sg = LargeKeys.shiftGap(on: largeKeysActive, standard: Self.shiftGap, keyGap: keyGapNow)
            thirdRow.setCustomSpacing(sg, after: shiftBtn)
            if let m = r3btns.last { thirdRow.setCustomSpacing(sg, after: m) }
        }
        for b in r3btns { thirdRow.setWidth(.units(1), for: b) }
        thirdRow.anchor = row1
        rowsContainer.addArrangedSubview(bottomRow(planeKey: "123"))
        applyRowHeights()
    }

    private func applyRowHeights() {
        let rows = rowsContainer.arrangedSubviews
        let numberRow = numberRowEnabled && rows.count == 5
        guard numberRow || !Self.isPad, rows.count >= 4 else { rowsContainer.heights = .equal; return }
        let num = numberRow ? KeyRowLayout.Heights.NumberRow(
            multiplier: KeyLayout.numberRowMultiplier(fullHeight: numberRowFullHeight),
            constant: rowSpec.numberRowConstant(fullHeight: numberRowFullHeight)) : nil
        rowsContainer.heights = .ref(numberRow: num, trim: bottomTrim)
    }

    private func applyBottomTrim() {
        guard !Self.isPad, rowsContainer.mode == .grid,
              case .ref(let num, let oldTrim) = rowsContainer.heights else { return }
        let spec = rowSpec
        let trim = spec.bottomTrim
        if oldTrim != trim { rowsContainer.heights = .ref(numberRow: num, trim: trim) }
        if let bottom = rowsContainer.arrangedSubviews.last as? KeyRow {
            if bottom.margins.top != spec.bottomTop { bottom.margins.top = spec.bottomTop }
            if bottom.margins.bottom != spec.bottomPad { bottom.margins.bottom = spec.bottomPad }
        }
    }

    private lazy var padStyle: KeyLayout.PadStyle = {
        let b = window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        return KeyLayout.padStyle(screenShortSide: min(b.width, b.height))
    }()
    func debugSetPadStyle(compact: Bool) {
        padStyle = compact ? .compact : .full
        planeCache.removeAll(); builtPlane = nil; rebuild()
    }

    private func buildLettersPad() {
        let style = padStyle
        func make(_ id: String) -> UIView? {
            switch id {
            case "caps":
                let b = controlButton(title: "") { [weak self] in
                    guard let self else { return }
                    self.shift = (self.shift == .caps) ? .off : .caps
                    self.applyShiftAppearance()
                }
                b.setImage(UIImage(systemName: "capslock"), for: .normal)
                b.accessibilityLabel = "Caps Lock"
                b.logName = "caps-lock"
                padFunction(b, left: true)
                capsKey = b
                return b
            case "shiftL", "shiftR":
                let b = shiftButton() as! KeyButton
                padFunction(b, left: id == "shiftL")
                return b
            case "-", "=", _ where KeyLayout.digits.contains(id): return textButton(id)
            case "!,": return padPunctButton(lower: ",", upper: "!")
            case "?.": return padPunctButton(lower: ".", upper: "?")
            default: return padCommonKey(id) ?? letterButton(id)
            }
        }
        let layoutRows = (numberRowEnabled ? [KeyLayout.padNumberRow] : []) + KeyLayout.padLetterRows(style)
        buildPadRows(layoutRows, reference: "q", make: make)
        rowsContainer.addArrangedSubview(bottomRow(planeKey: "123"))
        applyRowHeights()
    }

    private func buildPadSymbolic(numbers: Bool) {
        let style = padStyle
        let rows = numbers ? KeyLayout.padNumberRows(style) : KeyLayout.padSymbolRows(style)
        func make(_ id: String) -> UIView? {
            switch id {
            case "more", "more2":
                let title = numbers ? "#+=" : "123"
                let b = controlButton(title: title, fire: .down) { [weak self] in
                    guard let self else { return }
                    self.plane = (self.plane == .numbers) ? .symbols : .numbers
                    self.rebuild()
                }
                b.accessibilityLabel = numbers ? L("Ký hiệu") : L("Số")
                b.logName = "more"
                padFunction(b, left: id == "more")
                return b
            case "undo", "redo":
                let b = textButton(KeyLayout.padSlotTitle(id) ?? ",") as! KeyButton
                b.isSpecial = true          // bề rộng theo units, không bằng phím ký tự
                b.logName = id == "undo" ? "undo" : "redo"
                return b
            case "!,": return padPunctButton(lower: ",", upper: "!")
            case "?.": return padPunctButton(lower: ".", upper: "?")
            default:
                if let v = padCommonKey(id) { return v }
                return textButton(id, hint: numbers ? KeyLayout.padNumberHints[id] : nil)
            }
        }
        buildPadRows(rows, reference: "1", make: make)
        rowsContainer.addArrangedSubview(bottomRow(planeKey: "ABC"))
        applyRowHeights()
    }

    private func padCommonKey(_ id: String) -> UIView? {
        switch id {
        case "tab":
            let b = controlButton(title: "") { [weak self] in self?.tapped(.text("\t")) }
            b.setImage(UIImage(systemName: "arrow.right.to.line"), for: .normal)
            b.accessibilityLabel = "Tab"
            b.logName = "tab"
            padFunction(b, left: true)
            return b
        case "back":
            let b = backspaceButton() as! KeyButton
            padFunction(b, left: false)
            return b
        case "return":
            let b = returnButton()
            if returnTitle == "return" { padFunction(b, left: false) }
            return b
        case "indent":
            return KeySpacer(.flex)
        default: return nil
        }
    }

    private func buildPadRows(_ layoutRows: [[KeyLayout.Key]], reference: String,
                              make: (String) -> UIView?) {
        var anchor: KeyRow?
        var rows: [KeyRow] = []
        for keys in layoutRows {
            let pairs = keys.compactMap { k -> (KeyLayout.Key, UIView)? in
                guard let v = make(k.id) else { return nil }
                return (k, v)
            }
            let r = row(pairs.map(\.1))
            for (k, v) in pairs { r.setWidth(k.units.map { .units($0) } ?? .flex, for: v) }
            if anchor == nil, pairs.contains(where: { $0.0.id == reference }) { anchor = r }
            rows.append(r)
            rowsContainer.addArrangedSubview(r)
        }
        for r in rows where r !== anchor { r.anchor = anchor }
    }

    private func padFunction(_ b: KeyButton, left: Bool) {
        padCorner(b, left: left)
        if padStyle == .compact { b.padRole = .center }
    }

    private func padCorner(_ b: KeyButton, left: Bool) {
        b.backgroundColor = fnFill
        b.normalBackground = fnFill
        b.pressedBackground = specialFill
        b.padRole = .corner(left: left)
        let ink = self.fnInk
        b.tintColor = ink            // icon (tab/⇪/⇧/⌫/return…) đậm, không xanh/mờ
        b.setTitleColor(ink, for: .normal)
    }

    static let padSecondary: [String: String] =
        Dictionary(uniqueKeysWithValues: KeyAlternates.padHints.map { (String($0.key), $0.value) })

    private func padPunctButton(lower: String, upper: String) -> KeyButton {
        let b = baseButton(title: "", special: false)
        b.pressedBackground = specialFill
        for text in [upper, lower] {
            let l = UILabel()
            l.text = text
            l.textColor = ink
            l.isUserInteractionEnabled = false
            l.isAccessibilityElement = false
            b.addOverlay(l, .centerBaseline(belowCenter: 0))
            b.padPunctLabels.append(l)
        }
        b.padRole = .punct
        b.accessibilityLabel = lower
        b.addAction(UIAction { _ in Self.clickLetter() }, for: .touchDown)   // âm/rung như phím ký tự
        armPadAlternate(b, alt: upper)          // vuốt xuống / giữ → ký tự trên như stock
        armCommit(b) { [weak self, weak b] in
            guard let self else { return }
            if b?.takePadAlt() == true {
                self.tapped(.text(upper))
            } else if self.shift != .off {
                if self.shift == .on { self.shift = .off; self.applyShiftAppearance() }
                self.tapped(.text(upper))
            } else {
                self.tapped(.text(lower))
            }
        }
        return b
    }

    private var emojiABCSlot: EmojiPlane.ABCSlot?

    private func buildEmoji() {
        rowsContainer.distribution = .fill
        let plane = EmojiPlane(dark: palette.surfaceDark ?? dark, abcSlot: emojiABCSlot)
        plane.onEmoji = { [weak self] e in self?.tapped(.text(e)) }
        plane.onABC = { [weak self] in
            guard let self else { return }
            self.plane = .letters
            self.reevaluateShiftForLetters()     // shift đã tắt lúc vào emoji
            self.rebuild()
        }
        plane.onBackspace = { [weak self] in self?.tapped(.backspace) }
        plane.onKaomoji = { [weak self] s in self?.onKey(.text(s)) }
        plane.onSearch = { [weak self] in
            guard let self else { return }
            self.emojiSearch.clear()
            self.shift = .off
            self.plane = .emojiSearch
            self.rebuild()
        }
        rowsContainer.addArrangedSubview(plane)
    }

    private lazy var emojiSearch = EmojiSearchSession()
    private weak var searchBar: EmojiSearchBar?

    private func buildEmojiSearch() {
        let bar = EmojiSearchBar(dark: palette.surfaceDark ?? dark)
        bar.onPick = { [weak self] e in
            Self.clickLetter()
            EmojiPlane.noteUsed(e)
            self?.onKey(.text(e))
        }
        bar.onClear = { [weak self] in
            guard let self else { return }
            Self.clickModifier()
            self.emojiSearch.clear()
            self.refreshSearchBar()
        }
        searchBar = bar
        buildLetters()
        rowsContainer.insertArrangedSubview(bar, at: 0)
        let strip = KeyLayout.stripHeight(reserved: stripReserved, open: openStripNow)
        rowsContainer.headerHeight = KeyLayout.emojiSearchBarHeight(strip: strip)
        refreshSearchBar()
    }

    private func refreshSearchBar(now: Bool = false) {
        let q = emojiSearch.query
        searchBar?.setQuery(q)
        if now || q.trimmingCharacters(in: .whitespaces).isEmpty {
            emojiSearchDebounce.cancel()
            runEmojiSearch()
        } else {
            emojiSearchDebounce.schedule(after: Self.emojiSearchDelay)
        }
    }

    private func runEmojiSearch() {
        guard plane == .emojiSearch, let bar = searchBar else { return }
        let q = emojiSearch.query
        let list = q.trimmingCharacters(in: .whitespaces).isEmpty
            ? EmojiPlane.recents : EmojiSearch.search(q)
        emojiSearchRuns += 1
        bar.setResults(list, query: q)
    }

    static let emojiSearchDelay: TimeInterval = 0.04
    private lazy var emojiSearchDebounce: MainDebouncer = {
        let d = MainDebouncer()
        d.action = { [weak self] in self?.runEmojiSearch() }
        return d
    }()
    private(set) var emojiSearchRuns = 0

    private func handleSearchKey(_ key: Key) -> Bool {
        guard plane == .emojiSearch else { return false }
        switch key {
        case .letter(let c): emojiSearch.type(c)
        case .text(let t): emojiSearch.insert(t)
        case .space, .doubleSpacePeriod: emojiSearch.space()
        case .backspace: emojiSearch.backspace()
        case .replaceLastLetter(let t): emojiSearch.backspace(); emojiSearch.insert(t)
        case .newline, .lineBreak:
            plane = .emoji
            rebuild()
            return true
        case .moveCursor, .moveLine, .clearField: return true
        }
        refreshSearchBar()
        return true
    }

    private var numberRows: [[String]] { KeyLayout.phoneSymbolicRows(numbers: true, numberRow: numberRowEnabled) }
    private var symbolRows: [[String]] { KeyLayout.phoneSymbolicRows(numbers: false, numberRow: numberRowEnabled) }
    private func makeMoreKey(_ moreKey: String) -> KeyButton {
        let more = controlButton(title: moreKey, fire: .down) { [weak self] in
            guard let self else { return }
            self.plane = (self.plane == .numbers) ? .symbols : .numbers
            self.rebuild()
        }
        more.accessibilityLabel = moreKey == "#+=" ? L("Ký hiệu") : L("Số")
        more.logName = "more"
        applyLabelFont(more, size: KeyGeometry.Typography.rowToggleSize)
        return more
    }

    private func buildPlane(rows planeRows: [[String]], moreKey: String, altKey: String) {
        for r in planeRows { rowsContainer.addArrangedSubview(row(r.map { textButton($0) })) }
        let more = makeMoreKey(moreKey)
        var third: [UIView] = [more]
        third += KeyLayout.phoneThirdRow(numbers: moreKey == "#+=").map { textButton($0) }
        third.append(backspaceButton())
        rowsContainer.addArrangedSubview(row(third, proportional: true))
        rowsContainer.addArrangedSubview(bottomRow(planeKey: altKey))
        applyRowHeights()
    }

    private var splitSetting = false
    private var splitMode: Bool { splitSetting && SplitLayout.active(setting: true, width: bounds.width) }
    private var builtSplit = false
    private var nestedRows: Bool { builtSplit && (plane == .letters || plane == .numbers || plane == .symbols) }

    private var splitMetrics: SplitLayout.Metrics {
        SplitLayout.metrics(width: bounds.width, margin: sideMarginNow, gap: keyGapNow)
    }
    private func fixWidth(_ v: UIView, _ w: CGFloat) {
        if let b = v as? KeyButton { b.rowWidth = .fixed(w) } else if let r = v as? KeyRow { r.rowWidth = .fixed(w) }
    }
    private func splitHalf(_ views: [UIView], left: CGFloat, right: CGFloat) -> KeyRow {
        KeyRow(views, spacing: keyGapNow, margins: UIEdgeInsets(top: 0, left: left, bottom: 0, right: right))
    }
    private func splitRow(_ l: KeyRow, _ r: KeyRow, half: CGFloat, top: CGFloat? = nil) -> KeyRow {
        fixWidth(l, half)
        fixWidth(r, half)
        return KeyRow([l, KeySpacer(.flex), r], spacing: 0,
                      margins: UIEdgeInsets(top: top ?? rowSpec.gap, left: sideMarginNow, bottom: 0, right: sideMarginNow))
    }

    private func buildSplitLetters() {
        let m = splitMetrics
        indentedRow = nil
        func keys(_ s: String) -> [UIView] {
            s.map { c -> UIView in let b = letterButton(String(c)); fixWidth(b, m.keyWidth); return b }
        }
        if numberRowEnabled {
            let d = SplitLayout.halves(KeyLayout.digits.map { t -> UIView in
                let b = textButton(t); fixWidth(b, m.keyWidth); return b
            })
            rowsContainer.addArrangedSubview(splitRow(splitHalf(d.left, left: 0, right: m.pitch / 2),
                                                      splitHalf(d.right, left: m.pitch / 2, right: 0), half: m.half))
        }
        for i in 0..<2 {
            let r = SplitLayout.letterRows[i], ind = SplitLayout.letterIndents[i]
            rowsContainer.addArrangedSubview(splitRow(
                splitHalf(keys(r.left), left: ind.left.l * m.pitch, right: ind.left.r * m.pitch),
                splitHalf(keys(r.right), left: ind.right.l * m.pitch, right: ind.right.r * m.pitch),
                half: m.half))
        }
        let r3 = SplitLayout.letterRows[2]
        let shiftBtn = shiftButton(), backBtn = backspaceButton()
        let l3 = splitHalf([shiftBtn] + keys(r3.left), left: 0, right: 0)
        let rk = keys(r3.right)
        let r3s = splitHalf(rk + [backBtn], left: 0, right: 0)
        let sg = LargeKeys.shiftGap(on: largeKeysActive, standard: Self.shiftGap, keyGap: keyGapNow)
        l3.setCustomSpacing(sg, after: shiftBtn)
        if let last = rk.last { r3s.setCustomSpacing(sg, after: last) }
        rowsContainer.addArrangedSubview(splitRow(l3, r3s, half: m.half))
        rowsContainer.addArrangedSubview(splitBottomRow(planeKey: "123", m: m))
        applyRowHeights()
    }

    private func buildSplitPlane(rows planeRows: [[String]], moreKey: String, altKey: String) {
        let m = splitMetrics
        indentedRow = nil
        func keys(_ a: [String]) -> [UIView] {
            a.map { t -> UIView in let b = textButton(t); fixWidth(b, m.keyWidth); return b }
        }
        for r in planeRows {
            let h = SplitLayout.halves(r)
            rowsContainer.addArrangedSubview(splitRow(splitHalf(keys(h.left), left: 0, right: m.pitch / 2),
                                                      splitHalf(keys(h.right), left: m.pitch / 2, right: 0),
                                                      half: m.half))
        }
        let more = makeMoreKey(moreKey)
        let back = backspaceButton()
        let third = KeyLayout.phoneThirdRow(numbers: moreKey == "#+=")
        let nl = KeyLayout.thirdSplitLeft(third.count)
        let l3 = splitHalf([more] + keys(Array(third[..<nl])), left: 0, right: m.pitch / 2)
        let r3 = splitHalf(keys(Array(third[nl...])) + [back], left: m.pitch / 2, right: 0)
        rowsContainer.addArrangedSubview(splitRow(l3, r3, half: m.half))
        rowsContainer.addArrangedSubview(splitBottomRow(planeKey: altKey, m: m))
        applyRowHeights()
    }

    private func splitBottomRow(planeKey: String, m: SplitLayout.Metrics) -> KeyRow {
        var left: [UIView] = []
        let planeBtn = makePlaneKey(planeKey)
        fixWidth(planeBtn, m.keyWidth)
        left.append(planeBtn)
        if needsGlobe {
            let g = makeGlobeKey()
            fixWidth(g, m.keyWidth)
            left.append(g)
        }
        let emoji = makeEmojiKey()
        fixWidth(emoji, m.keyWidth)
        left.append(emoji)
        left.append(makeSpaceKey(primary: false))
        var right: [UIView] = [makeSpaceKey(primary: true)]
        let puncts: [(title: String, insert: String, mult: CGFloat)]
        switch planeKey == "123" ? inputKind : .normal {
        case .email: puncts = [("@", "@", 0), (".", ".", 0)]
        case .url: puncts = [(".", ".", 0), ("/", "/", 0)]
        case .search: puncts = [(".", ".", 0)]
        default: puncts = (planeKey == "123" ? [","] : KeyLayout.phoneSymbolicBottom(spaceSideKey)).map { ($0, $0, 0) }
        }
        for p in makePunctKeys(puncts, planeKey: planeKey) {
            let big = largeKeysActive && LargeKeys.widens(p.btn.currentTitle ?? "")
            fixWidth(p.btn, m.keyWidth * (big ? 1 : 0.9))
            right.append(p.btn)
        }
        let ret = returnButton()
        fixWidth(ret, m.keyWidth * 1.9)
        right.append(ret)
        let top = rowSpec.bottomTop
        return splitRow(splitHalf(left, left: 0, right: 0), splitHalf(right, left: 0, right: 0),
                        half: m.half, top: top)
    }

    private func rowControls(_ row: UIView) -> [UIControl] {
        if let stack = row as? UIStackView { return stack.arrangedSubviews.compactMap { $0 as? UIControl } }
        guard let r = row as? KeyRow else { return [] }
        guard nestedRows else { return r.arrangedSubviews.compactMap { $0 as? UIControl } }
        var out: [UIControl] = []
        for v in r.arrangedSubviews {
            if let c = v as? UIControl { out.append(c) }
            else if let h = v as? KeyRow { out += h.arrangedSubviews.compactMap { $0 as? UIControl } }
        }
        return out
    }

    static let returnHoldDuration: TimeInterval = 0.45
    private var returnHoldFired = false

    static func lineBreakAllowed(kind: InputKind, returnTitle: String) -> Bool {
        kind == .normal && (returnTitle == "return" || returnTitle == "send")
    }
    private var lineBreakAllowed: Bool { Self.lineBreakAllowed(kind: inputKind, returnTitle: returnTitle) }

    static func returnTapKey(shiftOn: Bool, byHand: Bool, allowed: Bool) -> Key {
        shiftOn && byHand && allowed ? .lineBreak : .newline
    }

    @objc private func returnHold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let v = g.view, lineBreakAllowed else { return }
        let id = ObjectIdentifier(v)
        guard commits.isArmed(id) else { return }
        commits.disarm(id)                       // nhả tay KHÔNG gửi
        returnHoldFired = true
        Self.flickFeedback()
        showBalloon(over: v, text: "↵", force: true)
        tapped(.lineBreak)
    }

    private func returnButton() -> KeyButton {
        let ret = controlButton(title: returnTitle == "return" ? "" : returnTitle,
                                armed: true, isReturn: true) { [weak self] in
            guard let self else { return }
            let key = Self.returnTapKey(shiftOn: self.shift == .on, byHand: self.shiftByHand,
                                        allowed: self.lineBreakAllowed)
            if case .lineBreak = key { self.shift = .off; self.applyShiftAppearance() }
            self.tapped(key)
        }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(returnHold(_:)))
        hold.minimumPressDuration = Self.returnHoldDuration
        hold.delaysTouchesBegan = false
        hold.delaysTouchesEnded = false
        hold.cancelsTouchesInView = false
        ret.addGestureRecognizer(hold)
        ret.addAction(UIAction { [weak self] _ in
            guard let self, self.returnHoldFired else { return }
            self.returnHoldFired = false
            self.hideBalloon()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        ret.accessibilityLabel = returnTitle == "return" ? L("Xuống dòng") : returnTitle
        ret.logName = "return"
        if Self.isPad, returnTitle == "return" { ret.padRole = .icon }
        if returnTitle == "return" {
            ret.setImage(UIImage(systemName: "return.left",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
            ret.tintColor = fnInk
        } else {
            let accent = palette.accent.ui
            ret.backgroundColor = accent
            ret.normalBackground = accent
            ret.pressedBackground = palette.accent.alpha(0.7).ui
            ret.setTitleColor(palette.accentInk.ui, for: .normal)
            ret.titleFont = .systemFont(ofSize: 16, weight: .semibold)
            if returnTitle == "go" || returnTitle == "search" {
                ret.setTitle("", for: .normal)
                ret.setImage(UIImage(systemName: "arrow.right",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)), for: .normal)
                ret.tintColor = palette.accentInk.ui
            }
        }
        if themeAssets != nil {
            applySkin(ret, role: "return")
            if ret.skin?.pixelated == true {
                if returnTitle != "return" { applySkin(ret, role: PixelKeys.actionReturnRole) }
            } else if ret.skin != nil, returnTitle != "return" {
                ret.setTitleColor(fnInk, for: .normal); ret.tintColor = fnInk
            }
        }
        return ret
    }

    private func makePlaneKey(_ planeKey: String) -> KeyButton {
        let planeBtn = controlButton(title: planeKey, fire: .down) { [weak self] in
            guard let self else { return }
            self.planeSlideArmed = planeKey == "123" && self.plane == .letters && self.keypadStyle == nil
                && !Self.isPad && !self.builtSplit
            self.plane = (self.plane == .letters || self.plane == .emojiSearch)
                ? (self.keypadStyle != nil ? .keypad : .numbers) : .letters
            if self.plane == .letters { self.reevaluateShiftForLetters() }
            self.rebuild()
        }
        planeBtn.accessibilityLabel = planeKey == "123" ? L("Số") : L("Chữ")
        planeBtn.logName = "plane"
        applyLabelFont(planeBtn, size: KeyGeometry.Typography.planeKeySize)
        if planeKey == "123", !Self.isPad {
            planeBtn.addAction(UIAction { [weak self, weak planeBtn] _ in
                guard let self, self.planeSlideArmed else { return }
                self.planeSlideArmed = false
                guard self.plane == .numbers else { self.unparkPlaneSlideRows(); return }
                self.beginPlaneSlide(touch: planeBtn?.lastBeganTouch)
                if self.planeSlide == nil { self.unparkPlaneSlideRows() }   // không trượt (VoiceOver…)
            }, for: .touchDown)
            planeBtn.onTouchPhase = { [weak self] t, phase in self?.planeSlideEvent(t, phase) }
        }
        return planeBtn
    }

    private func makeGlobeKey() -> KeyButton {
        let globe = baseButton(title: "", special: true)
        globe.setImage(UIImage(systemName: "globe",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
        globe.tintColor = fnInk
        globe.accessibilityLabel = L("Bàn phím tiếp theo")
        globe.logName = "globe"
        if Self.isPad { globe.padRole = .icon }
        globe.addAction(UIAction { _ in Self.clickModifier() }, for: .touchDown)
        if let c = inputController {
            globe.addTarget(c, action: #selector(UIInputViewController.handleInputModeList(from:with:)),
                            for: .allTouchEvents)
        }
        return globe
    }

    private func makeEmojiKey() -> KeyButton {
        let emojiBtn = controlButton(title: "", fire: .upOrCancel) { [weak self] in
            guard let self else { return }
            self.plane = .emoji
            self.rebuild()
        }
        emojiBtn.setImage(Self.emojiKeyIcon, for: .normal)
        emojiBtn.addAction(UIAction { [weak self] a in
            guard let self, let v = a.sender as? UIView else { return }
            let r = self.convert(v.bounds, from: v)
            self.emojiABCSlot = .init(minX: r.minX, maxX: r.maxX,
                                      top: self.rowsContainer.frame.maxY - r.minY)
        }, for: .touchDown)
        emojiBtn.tintColor = fnInk
        emojiBtn.accessibilityLabel = "Emoji"
        emojiBtn.logName = "emoji-key"
        return emojiBtn
    }

    private func makeSpaceKey(primary: Bool) -> KeyButton {
        let space = baseButton(title: "", special: true)
        space.backgroundColor = fnFill
        space.normalBackground = fnFill
        applySkin(space, role: "space")
        space.pressedBackground = specialFill      // space sẫm lại khi đè
        space.accessibilityLabel = L("Dấu cách")
        space.logName = "space"
        space.isSpaceKey = true
        if primary { spaceBar = space; installSpaceMark(on: space) }
        if palette.spaceSoundhole {   // Ghi-ta: lỗ thoát âm + vành hoa văn (vẽ một lần, theo cỡ phím)
            space.setSoundhole(ring: palette.accent.alpha(0.85 * palette.surfaceAlpha).ui, inner: spaceInk.alpha(0.45).ui)
        }
        space.addAction(UIAction { _ in Self.clickSpace() }, for: .touchDown)
        space.addTarget(self, action: #selector(spaceTouchDown(_:event:)), for: .touchDown)
        space.addTarget(self, action: #selector(spaceDrag(_:event:)),
                        for: [.touchDragInside, .touchDragOutside, .touchUpInside, .touchUpOutside])
        armCommit(space) { [weak self, weak space] in
            guard let self else { return }
            if self.consumeSpaceFlick() { return }    // flick đổi ngôn ngữ: không ra dấu cách
            if let space { self.fxMark(space) }
            let now = CACurrentMediaTime()
            if DoubleSpacePeriod.fires(enabled: self.doubleSpacePeriodEnabled, sinceLast: now - self.lastSpaceTap) {
                Self.chordSentenceEnd()               // ". " tự chèn = kết câu ⇒ vòng hợp âm cách về đầu
                self.tapped(.doubleSpacePeriod)
            } else {
                self.tapped(.space)
            }
            self.lastSpaceTap = now
            if PlanePolicy.returnToLettersOnSpace(
                inSymbolPlane: self.plane == .numbers || self.plane == .symbols,
                typedInPlane: self.typedInSymbolPlane,
                numericField: self.inputKind == .number) {
                self.plane = .letters
                self.rebuild()
            }
        }
        let spacePan = UILongPressGestureRecognizer(target: self, action: #selector(spaceHold(_:)))
        spacePan.minimumPressDuration = 0.3   // 0.4 → 0.3: vào trackpad nhanh hơn (cảm giác stock)
        spacePan.delaysTouchesBegan = false
        spacePan.delaysTouchesEnded = false
        spacePan.cancelsTouchesInView = false
        space.addGestureRecognizer(spacePan)
        space.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return space
    }

    private func makePunctKeys(_ puncts: [(title: String, insert: String, mult: CGFloat)],
                               planeKey: String, sideKey: SpaceSideKey? = nil) -> [(btn: KeyButton, mult: CGFloat)] {
        var punctKeys: [(btn: KeyButton, mult: CGFloat)] = []
        for p in puncts {
            let b = baseButton(title: p.title, special: false)
            b.pressedBackground = specialFill
            if Self.isPad { b.padRole = .digit }
            let shown = p.title
            let ends = ChordProgression.isSentenceEnd(shown)   // "." hàng đáy: kết câu ⇒ vòng hợp âm cách về đầu
            b.addAction(UIAction { [weak self, weak b] _ in
                Self.clickLetter(sentenceEnd: ends)
                if let self, let b { self.showBalloon(over: b, text: shown) }
            }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in self?.hideBalloonAfterTap() },
                        for: [.touchUpInside, .touchUpOutside, .touchCancel])
            armCommit(b) { [weak self] in self?.tapSymbol(p.insert) }
            if !Self.isPad, let side = sideKey, p.title == side.char, let alt = side.holdAlt, planeKey == "123",
               KeyAlternates.commaHold(alternates: activeAlts),
               DomainPopup.choices(kind: inputKind, key: p.title, lettersPlane: true).isEmpty {
                armCommaHold(b, alt: alt)
            }
            if !Self.isPad, sideKey != nil, planeKey == "123", p.title == "," || p.title == "." {
                armPunctFlick(b)
            }
            let tlds = DomainPopup.choices(kind: inputKind, key: p.title, lettersPlane: planeKey == "123")
            if !tlds.isEmpty { armDomainHold(b, choices: tlds) }
            punctKeys.append((b, p.mult))
        }
        return punctKeys
    }

    private func bottomRow(planeKey: String, clearInsteadOfEmoji: Bool = false) -> KeyRow {
        var views: [UIView] = []
        let planeBtn = makePlaneKey(planeKey)
        views.append(planeBtn)
        let globeBtn = needsGlobe ? makeGlobeKey() : nil
        if let globe = globeBtn { views.append(globe) }
        let emojiBtn: KeyButton?
        if planeKey == "123", !clearInsteadOfEmoji, plane == .letters, emojiKeyDropped {
            emojiBtn = nil
        } else if clearInsteadOfEmoji {
            let clear = controlButton(title: "") { [weak self] in
                self?.tapped(.clearField)
            }
            clear.setImage(UIImage(systemName: "trash",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
            clear.tintColor = fnInk
            clear.accessibilityLabel = L("Xoá ô nhập")
            clear.logName = "clear-field"
            emojiBtn = clear
        } else {
            emojiBtn = makeEmojiKey()
        }
        if let e = emojiBtn { views.append(e) }
        let leftPunctKeys: [(btn: KeyButton, mult: CGFloat)]
        let sideApplies = planeKey == "123" && !Self.isPad && !clearInsteadOfEmoji
            && ![.email, .url, .search].contains(inputKind)
        if sideApplies {
            leftPunctKeys = makePunctKeys(KeyLayout.phoneLettersSides(spaceSideKey).left
                                            .map { ($0, $0, KeyLayout.phoneLettersComma) },
                                          planeKey: planeKey, sideKey: spaceSideKey)
        } else { leftPunctKeys = [] }
        views += leftPunctKeys.map(\.btn)
        let space = makeSpaceKey(primary: true)
        views.append(space)
        let padLetters = Self.isPad && planeKey == "123"
        let padSym = Self.isPad && !padLetters && !clearInsteadOfEmoji
            && (plane == .numbers || plane == .symbols)
        let padStock = padLetters || padSym
        let puncts: [(title: String, insert: String, mult: CGFloat)]
        if padSym {
            let t = KeyLayout.padSlotTitle(plane == .numbers ? "undo" : "redo") ?? ","
            puncts = padStyle == .compact ? [(t, t, KeyLayout.units("slot", in:
                KeyLayout.padBottomRow(.compact, letters: false)) ?? 0.079)] : []
        } else if planeKey == "123" {
            switch inputKind {
            case .email: puncts = [("@", "@", 0.11), (".", ".", 0.09)]
            case .url:   puncts = [(".", ".", 0.075), ("/", "/", 0.075)]
            case .search: puncts = padLetters ? [] : [(".", ".", 0.075)]
            default:     puncts = padLetters ? [] : KeyLayout.phoneLettersSides(spaceSideKey).right
                                                        .map { ($0, $0, KeyLayout.phoneLettersComma) }
            }
        } else if !Self.isPad, plane == .numbers || plane == .symbols {
            puncts = KeyLayout.phoneSymbolicBottom(spaceSideKey).map { ($0, $0, 0.075) }
        } else {
            puncts = [(",", ",", 0.075)]
        }
        let sideKey: SpaceSideKey? = sideApplies ? spaceSideKey : nil
        let rightPunctKeys = makePunctKeys(puncts, planeKey: planeKey, sideKey: sideKey)
        views += rightPunctKeys.map(\.btn)
        let punctKeys = leftPunctKeys + rightPunctKeys
        var ret: KeyButton?
        if !padStock {
            let r = returnButton()
            views.append(r)
            ret = r
        }
        if padStock, let g = globeBtn, let gi = views.firstIndex(where: { $0 === g }) {
            views.remove(at: gi)
            views.insert(g, at: 0)
        }
        var planeBtn2: KeyButton?
        if padStock {
            let b = controlButton(title: planeKey, fire: .down) { [weak self] in
                guard let self else { return }
                self.plane = padLetters ? .numbers : .letters
                if self.plane == .letters { self.reevaluateShiftForLetters() }
                self.rebuild()
            }
            b.accessibilityLabel = padLetters ? L("Số") : L("Chữ")
            b.logName = "plane"
            views.append(b)
            planeBtn2 = b
        }
        var dismissBtn: KeyButton?
        if UIDevice.current.userInterfaceIdiom == .pad {
            let d = baseButton(title: "", special: true)
            d.setImage(UIImage(systemName: "keyboard.chevron.compact.down",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
            d.tintColor = fnInk
            d.accessibilityLabel = L("Ẩn bàn phím")
            d.logName = "hide-keyboard"
            d.padRole = .icon
            d.addAction(UIAction { _ in Self.clickModifier() }, for: .touchDown)
            d.addAction(UIAction { [weak self] _ in
                self?.inputController?.dismissKeyboard()
            }, for: .touchUpInside)
            dismissBtn = d
            views.append(d)
        }

        let bottomTop = rowSpec.bottomTop
        let stack = KeyRow(views, spacing: keyGapNow,
                           margins: UIEdgeInsets(top: bottomTop, left: sideMarginNow,
                                                 bottom: rowSpec.bottomPad, right: sideMarginNow))
        let spec = padStock ? KeyLayout.padBottomRow(padStyle, letters: padLetters) : KeyLayout.phoneBottom
        func frac(_ id: String) -> CGFloat { KeyLayout.units(id, in: spec) ?? 0.1 }
        stack.setWidth(.fraction(frac("plane")), for: planeBtn)
        if let e = emojiBtn { stack.setWidth(.fraction(frac("emoji")), for: e) }
        if let g = globeBtn { stack.setWidth(.fraction(frac("globe")), for: g) }
        let lettersComma = !padStock && planeKey == "123" && !clearInsteadOfEmoji
        let punctUnits: [(title: String, units: CGFloat)] = punctKeys.map { pk in
            let t = pk.btn.currentTitle ?? ""
            let m = t != "," ? pk.mult
                : lettersComma ? KeyLayout.phoneLettersComma : (KeyLayout.units("comma", in: spec) ?? pk.mult)
            return (t, m)
        }
        let large = largeKeysActive && !padStock
        let others = frac("plane") + (globeBtn != nil ? frac("globe") : 0)
            + (emojiBtn != nil ? frac("emoji") : 0) + (ret != nil ? frac("return") : 0)
        let widths = LargeKeys.punctUnits(punctUnits, otherUnits: others, on: large)
        for (pk, m) in zip(punctKeys, widths) { stack.setWidth(.fraction(m), for: pk.btn) }
        if let r = ret { stack.setWidth(.fraction(frac("return")), for: r) }
        if let b = planeBtn2 { stack.setWidth(.fraction(frac("plane2")), for: b) }
        if let d = dismissBtn { stack.setWidth(.fraction(padStock ? frac("dismiss") : 0.07), for: d) }
        if padStock {
            let t = padLetters ? (padStyle == .compact ? "123" : ".?123") : planeKey
            planeBtn.setTitle(t, for: .normal)
            planeBtn2?.setTitle(t, for: .normal)
            padFunction(planeBtn, left: true)
            if let b = planeBtn2 { padFunction(b, left: false) }   // nhãn phải dạt phải như stock
            if let g = globeBtn { padFunction(g, left: true) }
            if let e = emojiBtn { padFunction(e, left: true) }
            if let d = dismissBtn { padFunction(d, left: false) }
            for pk in punctKeys { pk.btn.backgroundColor = plainFill; pk.btn.normalBackground = plainFill }
        }
        return stack
    }

    private func row(_ views: [UIView], sideInset: CGFloat = 0,
                     proportional: Bool = false) -> KeyRow {
        let side = KeyGeometry.indentedMargin(width: keysWidth, margin: sideMarginNow,
                                              gap: keyGapNow, units: sideInset)
        let r = KeyRow(views, spacing: keyGapNow,
                       margins: UIEdgeInsets(top: rowSpec.gap, left: side, bottom: 0, right: side))
        if sideInset > 0 { indentedRow = r; indentedRowInset = sideInset }
        if proportional {
            r.proportional = (
                intrinsic: { ($0 as? KeyButton)?.contentWidth ?? $0.intrinsicContentSize.width },
                group: { v in
                    if let b = v as? KeyButton, !b.isSpecial { return -1 }
                    return views.firstIndex { $0 === v } ?? 0
                },
                minimum: { ($0 as? KeyButton)?.minWidth ?? 0 })
        }
        return r
    }

    private var keypadStyle: NumericKeypad.Style?
    private var heldKeypad = false
    private var builtKeypad: NumericKeypad.Style?
    private var builtKeypadPaste = false
    var keypadPasteEnabled = false {
        didSet { if oldValue != keypadPasteEnabled, plane == .keypad { rebuild() } }
    }
    var onKeypadPaste: (() -> Void)?
    private var keypadLabels: [(digit: UILabel, letters: UILabel)] = []
    private var keypadLandscape: Bool?
    var keypadShown: Bool { plane == .keypad }

    private func buildKeypad() {
        guard let style = keypadStyle else { return buildPlane(rows: numberRows, moreKey: "#+=", altKey: "ABC") }
        indentedRow = nil
        keypadLabels = []
        keypadLandscape = nil
        var firstDigit: UIView?
        for digits in NumericKeypad.gridRows {
            let keys = digits.map { keypadDigit($0, style: style) }
            rowsContainer.addArrangedSubview(keypadRow(keys))      // cùng cha rồi mới ràng buộc
            for k in keys.dropFirst() { k.widthAnchor.constraint(equalTo: keys[0].widthAnchor).isActive = true }
            if firstDigit == nil { firstDigit = keys[0] }
        }
        var corner: [UIView] = []
        for c in NumericKeypad.corner(style: style, needsGlobe: needsGlobe,
                                             paste: keypadPasteEnabled && !heldKeypad) {
            switch c {
            case .globe: corner.append(makeGlobeKey())
            case .letters:
                corner.append(makePlaneKey("ABC"))
            case .text(let t): corner.append(keypadSymbol(t, style: style))
            case .paste: corner.append(makeKeypadPasteKey())
            }
        }
        let zero = keypadDigit("0", style: style)
        let back = backspaceButton()
        rowsContainer.addArrangedSubview(keypadRow(corner + [zero, back]))
        for k in corner.dropFirst() { k.widthAnchor.constraint(equalTo: corner[0].widthAnchor).isActive = true }
        back.widthAnchor.constraint(equalTo: zero.widthAnchor).isActive = true
        if let f = firstDigit { crossRow(zero.widthAnchor.constraint(equalTo: f.widthAnchor)) }
        applyKeypadMetrics()
    }

    private func keypadRow(_ views: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .horizontal
        stack.spacing = Self.keyGap
        stack.distribution = .fill
        stack.isLayoutMarginsRelativeArrangement = true
        stack.insetsLayoutMarginsFromSafeArea = false
        let side = NumericKeypad.sideMargin(keysWidth: keysWidth, margin: Self.sideMargin)
        stack.layoutMargins = UIEdgeInsets(top: KeyGeometry.rowGap, left: side, bottom: 0, right: side)
        return stack
    }

    private func keypadDigit(_ d: String, style: NumericKeypad.Style) -> KeyButton {
        let b = baseButton(title: "", special: false)
        b.accessibilityLabel = d
        let letters = NumericKeypad.letters(under: d, style: style)
        let digit = UILabel(), sub = UILabel()
        digit.text = d
        sub.text = letters
        for l in [digit, sub] {
            l.textColor = ink
            l.textAlignment = .center
            l.isUserInteractionEnabled = false
            l.isAccessibilityElement = false
        }
        let col = UIStackView(arrangedSubviews: [digit, sub])
        col.axis = .vertical
        col.alignment = .center
        col.spacing = -1
        col.isUserInteractionEnabled = false
        col.translatesAutoresizingMaskIntoConstraints = false
        b.addSubview(col)
        NSLayoutConstraint.activate([col.centerXAnchor.constraint(equalTo: b.centerXAnchor),
                                     col.centerYAnchor.constraint(equalTo: b.centerYAnchor)])
        keypadLabels.append((digit, sub))
        keypadPressFeedback(b, preview: d)
        armCommit(b) { [weak self] in self?.tapped(.text(d)) }
        let hold = NumericKeypad.holdChoices(for: d, style: style)
        if !hold.isEmpty { armDomainHold(b, choices: hold, variants: true) }
        return b
    }

    private func makeKeypadPasteKey() -> KeyButton {
        let b = controlButton(title: "") { [weak self] in self?.onKeypadPaste?() }
        b.setImage(UIImage(systemName: "doc.on.clipboard",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
        b.tintColor = fnInk
        b.accessibilityLabel = L("Dán")
        b.logName = "keypad-paste"
        return b
    }

    private func keypadSymbol(_ t: String, style: NumericKeypad.Style) -> KeyButton {
        let b = baseButton(title: t, special: false)
        b.titleFont = Self.keyFont(24)
        keypadPressFeedback(b, preview: t)
        armCommit(b) { [weak self] in self?.tapped(.text(t)) }
        let hold = NumericKeypad.holdChoices(for: t, style: style)
        if !hold.isEmpty { armDomainHold(b, choices: hold, variants: true) }
        return b
    }

    private func keypadPressFeedback(_ b: KeyButton, preview: String) {
        if keyPressHighlightEnabled { b.pressedBackground = specialFill }
        b.addAction(UIAction { [weak self, weak b] _ in
            Self.clickLetter()
            guard let self, let b, !self.keyPressHighlightEnabled else { return }
            self.showBalloon(over: b, text: preview)
        }, for: .touchDown)
        if !keyPressHighlightEnabled {
            b.addAction(UIAction { [weak self] _ in self?.hideBalloon() },
                        for: [.touchUpInside, .touchUpOutside, .touchCancel])
        }
    }

    private func applyKeypadMetrics() {
        let side = NumericKeypad.sideMargin(keysWidth: keysWidth, margin: Self.sideMargin)
        for case let r as UIStackView in rowsContainer.arrangedSubviews where r.layoutMargins.left != side {
            r.layoutMargins = UIEdgeInsets(top: KeyGeometry.rowGap, left: side, bottom: 0, right: side)
        }
        let land = isLandscapeNow
        guard keypadLandscape != land else { return }
        keypadLandscape = land
        let t = NumericKeypad.typography(landscape: land)
        for l in keypadLabels {
            l.digit.font = Self.keyFont(t.digit)
            l.letters.font = .systemFont(ofSize: max(t.letters, 1), weight: .semibold)
            l.letters.isHidden = t.letters == 0 || (l.letters.text ?? "").isEmpty
        }
    }

    final class KeyButton: UIControl, TouchLogNaming {
        var logName: TouchLogName?
        func touchLogName(for view: UIView) -> TouchLogName? { logName }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = true
            accessibilityTraits = .button
        }
        required init?(coder: NSCoder) { fatalError() }

        private var title: String?
        private var titleColorNormal: UIColor?
        var titleFont: UIFont = .systemFont(ofSize: 15) {
            didSet { if titleFont !== oldValue { label?.font = titleFont; setNeedsLayout() } }
        }
        private var label: UILabel?
        private var imageNormal: UIImage?
        private var imageHighlighted: UIImage?
        private var symbolConfigNormal: UIImage.SymbolConfiguration?
        private var symbolConfigHighlighted: UIImage.SymbolConfiguration?
        private var iconView: UIImageView?
        var contentEdgeInsets: UIEdgeInsets = .zero {
            didSet { if contentEdgeInsets != oldValue { setNeedsLayout() } }
        }
        override var contentHorizontalAlignment: UIControl.ContentHorizontalAlignment {
            didSet { if contentHorizontalAlignment != oldValue { setNeedsLayout() } }
        }
        override var contentVerticalAlignment: UIControl.ContentVerticalAlignment {
            didSet { if contentVerticalAlignment != oldValue { setNeedsLayout() } }
        }
        var adjustsImageWhenHighlighted = true

        func setTitle(_ t: String?, for state: UIControl.State) {
            guard state == .normal, t != title else { return }
            title = t
            if let t, !t.isEmpty {
                let l = titleLabel!
                if l.text != t { l.text = t }
                if l.isHidden { l.isHidden = false }
            } else {
                label?.isHidden = true
            }
            setNeedsLayout()
        }
        var currentTitle: String? { title }
        func title(for state: UIControl.State) -> String? { title }

        func setTitleColor(_ c: UIColor?, for state: UIControl.State) {
            guard state == .normal else { return }
            titleColorNormal = c
            label?.textColor = c ?? .white
        }
        func titleColor(for state: UIControl.State) -> UIColor? { titleColorNormal ?? .white }

        var titleLabel: UILabel? {
            if let label { return label }
            let l = UILabel()
            l.font = titleFont
            l.textColor = titleColorNormal ?? .white
            l.lineBreakMode = .byTruncatingMiddle    // như UIButton
            l.isAccessibilityElement = false
            l.text = title
            l.isHidden = (title ?? "").isEmpty
            addSubview(l)
            label = l
            return l
        }

        func setImage(_ img: UIImage?, for state: UIControl.State) {
            if state == .highlighted { imageHighlighted = img } else if state == .normal { imageNormal = img } else { return }
            refreshIcon()
        }
        func image(for state: UIControl.State) -> UIImage? {
            state == .highlighted ? (imageHighlighted ?? imageNormal) : imageNormal
        }
        var currentImage: UIImage? { isHighlighted ? (imageHighlighted ?? imageNormal) : imageNormal }
        var imageView: UIImageView? { iconView }
        func setPreferredSymbolConfiguration(_ c: UIImage.SymbolConfiguration?, forImageIn state: UIControl.State) {
            if state == .highlighted { symbolConfigHighlighted = c } else if state == .normal { symbolConfigNormal = c } else { return }
            refreshIcon()
        }

        override var isHighlighted: Bool {
            didSet { if isHighlighted != oldValue, iconView != nil { refreshIcon() } }
        }
        override func tintColorDidChange() {
            super.tintColorDidChange()
            if isHighlighted, iconView != nil { refreshIcon() }
        }
        private func refreshIcon() {
            let useHighlighted = isHighlighted && imageHighlighted != nil
            var img = useHighlighted ? imageHighlighted : imageNormal
            let cfg = useHighlighted ? (symbolConfigHighlighted ?? symbolConfigNormal) : symbolConfigNormal
            if let c = cfg, let i = img, i.isSymbolImage { img = i.applyingSymbolConfiguration(c) ?? i }
            guard let img else {
                if let v = iconView, v.image != nil { v.image = nil; v.isHidden = true }
                return
            }
            let v = iconView ?? {
                let v = UIImageView()
                v.isAccessibilityElement = false
                if let l = label { insertSubview(v, belowSubview: l) } else { addSubview(v) }
                iconView = v
                return v
            }()
            if v.image !== img {
                if v.image?.size != img.size { setNeedsLayout() }
                v.image = img
            }
            if v.isHidden { v.isHidden = false; setNeedsLayout() }
            let dim = isHighlighted && !useHighlighted && adjustsImageWhenHighlighted
            if dim { v.tintColor = Self.dimmed(tintColor); iconDimmed = true }
            else if iconDimmed { v.tintColor = nil; iconDimmed = false }
        }
        private var iconDimmed = false
        static func dimmed(_ c: UIColor) -> UIColor {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard c.getRed(&r, green: &g, blue: &b, alpha: &a) else { return c }
            let k: CGFloat = 8 / 15
            return UIColor(red: r * k, green: g * k, blue: b * k, alpha: a)
        }

        private struct TextKey: Hashable {
            let text: String, font: String, size: CGFloat, width: CGFloat, fit: Bool, minScale: CGFloat
        }
        nonisolated(unsafe) private static var textSizes: [TextKey: CGSize] = [:]
        static func dropTextSizeCache() { textSizes.removeAll() }
        static func labelSize(_ l: UILabel) -> CGSize {
            guard let t = l.text else { return l.intrinsicContentSize }
            let key = TextKey(text: t, font: l.font.fontName, size: l.font.pointSize, width: -1, fit: false, minScale: 0)
            if let s = textSizes[key] { return s }
            let s = l.intrinsicContentSize
            textSizes[key] = s
            return s
        }

        private func titleTextSize(width: CGFloat = .greatestFiniteMagnitude) -> CGSize {
            guard let t = title, let l = label else { return .zero }
            let w = max(width, 0), fit = l.adjustsFontSizeToFitWidth
            let key = TextKey(text: t, font: l.font.fontName, size: l.font.pointSize, width: w, fit: fit,
                              minScale: fit ? l.minimumScaleFactor : 0)
            if let s = Self.textSizes[key] { return s }
            let r = l.textRect(forBounds: CGRect(x: 0, y: 0, width: w, height: CGFloat.greatestFiniteMagnitude),
                               limitedToNumberOfLines: 1)
            var size = CGSize(width: ceil(r.width), height: ceil(r.height))
            if fit, w < .greatestFiniteMagnitude {
                let natural = (t as NSString).size(withAttributes: [.font: l.font as Any])
                if natural.width > w, natural.width > 0 {
                    let k = max(l.minimumScaleFactor, w / natural.width)
                    let small = l.font.withSize(l.font.pointSize * k)
                    if natural.width * l.minimumScaleFactor <= w {
                        let h = (t as NSString).size(withAttributes: [.font: small]).height
                        size = CGSize(width: ceil(natural.width * k), height: ceil(h))
                    } else {
                        let m = Self.measureLabel
                        m.font = small
                        m.text = t
                        let r2 = m.textRect(forBounds: CGRect(x: 0, y: 0, width: w, height: CGFloat.greatestFiniteMagnitude),
                                            limitedToNumberOfLines: 1)
                        size = CGSize(width: ceil(r2.width), height: ceil(r2.height))
                    }
                }
            }
            Self.textSizes[key] = size
            return size
        }
        private static let measureLabel: UILabel = {
            let l = UILabel()
            l.lineBreakMode = .byTruncatingMiddle
            return l
        }()
        private var pixelScale: CGFloat {
            let s = traitCollection.displayScale
            return s > 0 ? s : UIScreen.main.scale
        }

        private func contentRect() -> CGRect {
            let i = contentEdgeInsets
            let r = CGRect(x: bounds.minX + i.left, y: bounds.minY + i.top,
                           width: max(bounds.width - i.left - i.right, 0), height: max(bounds.height - i.top - i.bottom, 0))
            let k = pixelScale
            let e: CGFloat = 1e-4
            let x0 = (r.minX * k + e).rounded(.down) / k, y0 = (r.minY * k + e).rounded(.down) / k
            let x1 = (r.maxX * k - e).rounded(.up) / k, y1 = (r.maxY * k - e).rounded(.up) / k
            return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }

        private func titleFrame() -> CGRect {
            let content = contentRect()
            var size = titleTextSize(width: content.width)
            var x: CGFloat, y: CGFloat
            switch contentHorizontalAlignment {
            case .left, .leading: x = content.minX
            case .right, .trailing: x = content.maxX - size.width
            case .fill: x = content.minX; size.width = max(content.width, 0)
            default: x = content.minX + (content.width - size.width) / 2
            }
            switch contentVerticalAlignment {
            case .top: y = content.minY
            case .bottom: y = content.maxY - size.height
            case .fill: y = content.minY; size.height = max(content.height, 0)
            default: y = content.minY + (content.height - size.height) / 2
            }
            let k = pixelScale
            let r = CGRect(x: (x * k).rounded() / k, y: (y * k).rounded() / k, width: size.width, height: size.height)
            return baselineAdjusted(r)
        }

        private func imageFrame(_ img: UIImage) -> CGRect {
            let content = contentRect()
            let size = CGSize(width: min(img.size.width, max(content.width, 0)),
                              height: min(img.size.height, max(content.height, 0)))
            var x: CGFloat, y: CGFloat
            switch contentHorizontalAlignment {
            case .left, .leading: x = content.minX
            case .right, .trailing: x = content.maxX - size.width
            default: x = content.minX + (content.width - size.width) / 2
            }
            switch contentVerticalAlignment {
            case .top: y = content.minY
            case .bottom: y = content.maxY - size.height
            default: y = content.minY + (content.height - size.height) / 2
            }
            let k = pixelScale
            return CGRect(x: (x * k).rounded(.down) / k, y: (y * k).rounded(.down) / k, width: size.width, height: size.height)
        }

        private func layoutContent() {
            pixelShift = targetPixelShift()
            let ps = pixelShift
            if let l = label, !l.isHidden {
                let f = titleFrame().offsetBy(dx: ps, dy: ps)
                if l.frame != f { l.frame = f }
            }
            if let v = iconView, !v.isHidden, let img = v.image {
                let f = imageFrame(img).offsetBy(dx: ps, dy: ps)
                if v.frame != f { v.frame = f }
            }
            layoutOverlays()
        }

        enum OverlayPin {
            case topRight(right: CGFloat, top: CGFloat)
            case bottomRight(right: CGFloat, bottom: CGFloat)
            case rightCenterY(right: CGFloat, size: CGSize)
            case centerBaseline(belowCenter: CGFloat)
            case center
        }
        private var overlays: [(view: UIView, pin: OverlayPin)] = []
        var hasOverlays: Bool { !overlays.isEmpty }
        func addOverlay(_ v: UIView, _ pin: OverlayPin) {
            addSubview(v)
            overlays.append((v, pin))
            setNeedsLayout()
        }
        func setOverlayPin(_ v: UIView, _ pin: OverlayPin) {
            guard let i = overlays.firstIndex(where: { $0.view === v }) else { return }
            overlays[i].pin = pin
            setNeedsLayout()
        }
        override func willRemoveSubview(_ subview: UIView) {
            super.willRemoveSubview(subview)
            overlays.removeAll { $0.view === subview }
        }
        var exactFrame: CGRect?
        var roundedOrigin: CGPoint = .zero
        private func layoutOverlays() {
            guard !overlays.isEmpty else { return }
            let k = pixelScale
            let o = exactFrame == nil ? .zero : roundedOrigin
            let bounds = exactFrame ?? self.bounds
            for (v, pin) in overlays {
                let size: CGSize
                var x0: CGFloat, y0: CGFloat
                switch pin {
                case .topRight(let r, let t):
                    size = Self.overlaySize(v)
                    x0 = bounds.maxX - r - size.width; y0 = bounds.minY + t
                case .bottomRight(let r, let b):
                    size = Self.overlaySize(v)
                    x0 = bounds.maxX - r - size.width; y0 = bounds.maxY - b - size.height
                case .rightCenterY(let r, let s):
                    size = s
                    x0 = bounds.maxX - r - s.width; y0 = bounds.midY - s.height / 2
                case .center:
                    size = Self.overlaySize(v)
                    x0 = bounds.midX - size.width / 2; y0 = bounds.midY - size.height / 2
                case .centerBaseline(let below):
                    size = Self.overlaySize(v)
                    x0 = bounds.midX - size.width / 2
                    let ascent = (v as? UILabel)?.font.ascender ?? size.height
                    y0 = bounds.midY + below - Self.firstBaselineOffset(size.height, ascent: ascent, label: v as? UILabel)
                }
                let f = KeyRowLayout.rounded(x0: x0, x1: x0 + size.width, y0: y0, y1: y0 + size.height, scale: k)
                    .offsetBy(dx: -o.x, dy: -o.y)
                if v.frame != f { v.frame = f }
            }
        }
        private static func overlaySize(_ v: UIView) -> CGSize {
            if let l = v as? UILabel { return labelSize(l) }
            return v.intrinsicContentSize
        }
        static func firstBaselineOffset(_ height: CGFloat, ascent: CGFloat, label: UILabel?) -> CGFloat {
            guard let f = label?.font else { return ascent }
            return (height - f.lineHeight) / 2 + f.ascender
        }

        var rowWidth: KeyRowLayout.Width?
        var minWidth: CGFloat = 0

        var contentWidth: CGFloat {
            var w: CGFloat = 0
            if let img = currentImage { w = img.size.width }
            else if let t = title, !t.isEmpty { _ = titleLabel; w = max(titleTextSize().width, 30) }
            else { w = 30 }
            return w + contentEdgeInsets.left + contentEdgeInsets.right
        }

        override var accessibilityLabel: String? {
            get { super.accessibilityLabel ?? ((title ?? "").isEmpty ? nil : title) }
            set { super.accessibilityLabel = newValue }
        }

        var isSpecial = false
        var isSpaceKey = false
        var payload: String?    // suggestion slot: nội dung sẽ chèn khi bấm
        var downPayload: String? // payload chốt lúc chạm xuống (slot gợi ý)
        var normalBackground: UIColor?
        var pressedBackground: UIColor?
        func showPressed(_ on: Bool) {
            if let sl = skinLayer {
                pressShown = on
                let img = on || skinLatched ? (skinPressed ?? skinNormal) : skinNormal
                if (sl.contents as AnyObject?) !== img { sl.contents = img }
                setPixelSunk(on || skinLatched)
                return
            }
            guard let c = on ? pressedBackground : (pressedBackground != nil ? normalBackground : nil) else { return }
            pressShown = on
            if backgroundColor != c { backgroundColor = c }
        }
        private(set) var pressShown = false

        private(set) var skinLayer: CALayer?
        private(set) var skinNormal: CGImage?
        private var skinPressed: CGImage?
        private var skinInsets: [Int]?
        private var skinLaidOut: CGSize = .zero
        private var skinLatched = false
        func setSkinLatched(_ on: Bool) {
            guard let sl = skinLayer, skinLatched != on else { return }
            skinLatched = on
            guard !pressShown else { return }
            let img = on ? (skinPressed ?? skinNormal) : skinNormal
            if (sl.contents as AnyObject?) !== img { sl.contents = img }
            setPixelSunk(on)
        }
        private var pixelShift: CGFloat = 0
        private var pixelSunk = false
        private var pixelBlock: CGFloat { bounds.height / CGFloat(PixelKeys.cells) }
        private func targetPixelShift() -> CGFloat {
            guard skin?.pixelated == true, bounds.height > 0 else { return 0 }
            return CGFloat(PixelKeys.labelShift(block: Double(pixelBlock), pressed: pixelSunk))
        }
        private func setPixelSunk(_ sunk: Bool) {
            guard skin?.pixelated == true, sunk != pixelSunk else { return }
            pixelSunk = sunk
            let t = targetPixelShift(), d = t - pixelShift
            guard d != 0 else { return }
            pixelShift = t
            if let l = label, !l.isHidden { l.center = CGPoint(x: l.center.x + d, y: l.center.y + d) }
            if let v = iconView, !v.isHidden { v.center = CGPoint(x: v.center.x + d, y: v.center.y + d) }
        }
        private(set) var skin: LoadedThemeAssets.Skin?
        override var backgroundColor: UIColor? {
            get { super.backgroundColor }
            set { super.backgroundColor = skinLayer == nil ? newValue : .clear }
        }
        func setSkin(_ s: LoadedThemeAssets.Skin?) {
            skin = s
            guard let s else {
                if let sl = skinLayer { sl.removeFromSuperlayer(); skinLayer = nil; backgroundColor = normalBackground }
                skinNormal = nil; skinPressed = nil; skinInsets = nil
                return
            }
            let sl = skinLayer ?? {
                let l = CALayer()
                l.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(),
                             "contentsScale": NSNull(), "contentsCenter": NSNull(), "frame": NSNull()]
                layer.insertSublayer(l, at: 0)
                skinLayer = l
                return l
            }()
            skinNormal = s.normal; skinPressed = s.pressed; skinInsets = s.insets
            sl.contents = s.normal
            let filter: CALayerContentsFilter = s.pixelated ? .nearest : .linear
            if sl.magnificationFilter != filter { sl.magnificationFilter = filter }
            pixelSunk = false
            sl.contentsCenter = s.insets.map { NineSlice.contentsCenter($0, w: s.normal.width, h: s.normal.height) }
                ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            super.backgroundColor = .clear
            layer.borderWidth = 0
            if s.pressed != nil, pressedBackground == nil { pressedBackground = .clear }
            skinLaidOut = .zero
            setNeedsLayout()
        }
        private func layoutSkin() {
            guard let sl = skinLayer, let img = skinNormal, bounds.size != skinLaidOut,
                  bounds.width > 0, bounds.height > 0 else { return }
            skinLaidOut = bounds.size
            sl.frame = bounds
            let h = Double(img.height)
            if let ins = skinInsets {
                let k = NineSlice.shrink(ins, srcH: img.height, width: Double(bounds.width), height: Double(bounds.height))
                sl.contentsScale = CGFloat(h / (Double(bounds.height) * k))
            } else {
                sl.contentsScale = CGFloat(h / Double(bounds.height))
            }
        }
        #if DEBUG
        var debugSkinLayer: CALayer? { skinLayer }
        #endif
        private var pressedAt: CFTimeInterval = 0
        private(set) var releasePending = false
        func press() {
            guard pressedBackground != nil else { return }
            if releasePending {
                releasePending = false
                NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(releaseDeferred),
                                                       object: nil)
            }
            pressedAt = CACurrentMediaTime()
            showPressed(true)
            TypingBuddyFx.tap(self)
        }
        func release() {
            guard pressedBackground != nil, pressShown, !releasePending else { return }
            let d = BalloonGeometry.hideDelay(shownFor: CACurrentMediaTime() - pressedAt)
            guard d > 0 else { showPressed(false); return }
            releasePending = true
            perform(#selector(releaseDeferred), with: nil, afterDelay: d, inModes: [.common])
        }
        @objc private func releaseDeferred() {
            guard releasePending else { return }
            releasePending = false
            showPressed(false)
        }
        var hitInsets: UIEdgeInsets?
        var baselineAligned = false
        private func baselineAdjusted(_ r: CGRect) -> CGRect {
            guard baselineAligned, let f = label?.font, bounds.height > 0 else { return r }
            let dy: CGFloat
            if let below = padBaselineBelowCenter {
                let m = KeyGeometry.Typography.Pad.metrics(landscape: Self.padLandscape)
                dy = KeyGeometry.Typography.offsetY(toBaseline: bounds.height / 2 + m.scaled(below, keyHeight: bounds.height),
                                                    keyHeight: bounds.height,
                                                    ascender: f.ascender, descender: f.descender)
            } else {
                dy = KeyGeometry.Typography.titleOffsetY(keyHeight: bounds.height,
                                                         ascender: f.ascender, descender: f.descender)
            }
            let lf = KeyboardView.labelFonts
            if styledKey, lf.active {
                let h = bounds.height
                let natural = h / 2 + (f.ascender + f.descender) / 2   // baseline khi căn giữa hộp dòng
                let fitted = KeyLabelFit.baseline(preferred: natural + dy, size: f.pointSize,
                                                  em: lf.em(KeyLabelEm.keySample), keyHeight: h)
                return r.offsetBy(dx: 0, dy: (bounds.midY - r.midY) + fitted - natural)
            }
            return r.offsetBy(dx: 0, dy: (bounds.midY - r.midY) + dy)
        }

        enum PadRole { case letter, digit, corner(left: Bool), icon, punct, center }
        static var padLandscape = false
        var padRole: PadRole? { didSet { padApplied = nil; setNeedsLayout() } }
        private var padApplied: (landscape: Bool, height: CGFloat)?
        private var padBaselineBelowCenter: CGFloat?
        weak var padHint: UILabel?
        var padAlt: String?
        var padAltChosen = false
        var padAltStart: CGPoint?
        var padAltTimer: DispatchWorkItem?
        var onPadAltChoose: (() -> Void)?
        var preTouchDown: ((KeyButton, UITouch, UIEvent?) -> Bool)?
        var onForwardedTouches: ((UITouch.Phase, Set<UITouch>, UIEvent?) -> Void)?
        private var forwardedTouches: Set<ObjectIdentifier> = []
        weak var lastBeganTouch: UITouch?
        var slideInsert: String?
        var onTouchPhase: ((UITouch, UITouch.Phase) -> Void)?
        weak var gateOwner: KeyboardView?
        private(set) var gate = PressGuard.Gate()
        private(set) var gateActive = false
        var gateDown: Bool { gate.pending || gateActive }
        private(set) var gateDownTime: TimeInterval?
        private var gateTouch: UITouch?
        private var gateTimer: DispatchWorkItem?
        private var gateSince: TimeInterval?

        func gateBegin(at time: TimeInterval, size: Double, lag: TimeInterval = 0, sinceKey: TimeInterval?) {
            gateTimer?.cancel()
            gate.begin(at: time, size: size)
            gateSince = sinceKey
            let w = DispatchWorkItem { [weak self] in self?.gateHeld() }
            gateTimer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + max(PressGuard.grazeDuration - max(lag, 0), 0), execute: w)
        }
        func gateHeld() {
            gateTimer?.cancel(); gateTimer = nil
            if let t = gateTouch, t.phase == .ended || t.phase == .cancelled {   // nút bị gỡ giữa chừng, không có nhấc
                gateTouch = nil; gate.cancel(); gateActive = false
                return
            }
            guard gate.activate() else { return }
            if gateFire(), let t = gateTouch {
                forwardedTouches.insert(ObjectIdentifier(t))
                gateTouch = nil
            }
        }
        private func gateFire() -> Bool {
            if let t = gateTouch, let pre = preTouchDown, pre(self, t, nil) { return true }
            gateActive = true
            isHighlighted = true
            gateDownTime = gate.downAt
            sendActions(for: .touchDown)
            gateDownTime = nil
            return false
        }
        func gateEnd(at time: TimeInterval, size: Double, inside: Bool, cancelled: Bool) {
            gateTimer?.cancel(); gateTimer = nil
            gate.grow(size)
            var verdict = PressGuard.Verdict.accepted
            let touch = gateTouch
            gateTouch = nil
            if gate.pending {
                if cancelled { gate.cancel(); return }
                verdict = gate.release(at: time, baseline: gateOwner?.contactBaseline ?? PressGuard.Contact())
                if verdict.accepted {
                    gateTouch = touch
                    let moved = gateFire()
                    gateTouch = nil
                    if moved, let touch { onForwardedTouches?(.ended, [touch], nil) }
                }
            }
            if TouchLog.enabled {
                let g = gate, since = gateSince
                TouchLog.write(PressGuard.logLine(target: "shift", duration: time - g.downAt, size: g.size,
                    baseline: self.gateOwner?.contactBaseline ?? PressGuard.Contact(), sinceKey: since, verdict: verdict))
            }
            guard gateActive else { return }
            gateActive = false
            isHighlighted = false
            sendActions(for: cancelled ? .touchCancel : inside ? .touchUpInside : .touchUpOutside)
        }
        private func gateTakes(_ touches: Set<UITouch>) -> Bool {
            guard let owner = gateOwner else { return false }
            if let g = gateTouch {
                if g.phase != .ended && g.phase != .cancelled { return true }   // ngón thứ hai trên ⇧: nuốt
                gateTouch = nil; gate.cancel(); gateActive = false
            }
            guard !isTracking, touches.count == 1, let t = touches.first, KeyboardView.pressSource(of: t) == .finger
            else { return false }
            gateTouch = t
            gateBegin(at: t.timestamp, size: Double(t.majorRadius), lag: CACurrentMediaTime() - t.timestamp,
                      sinceKey: owner.lastKeyActivity.map { t.timestamp - $0 })
            return true
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            lastBeganTouch = touches.first
            if gateOwner != nil, gateTakes(touches) { return }
            guard let pre = preTouchDown else { return super.touchesBegan(touches, with: event) }
            var keep = touches
            for t in touches where pre(self, t, event) {
                keep.remove(t)
                forwardedTouches.insert(ObjectIdentifier(t))
                gestureRecognizers?.forEach { $0.isEnabled = false; $0.isEnabled = true }
            }
            if !keep.isEmpty { super.touchesBegan(keep, with: event) }
        }
        private func splitForwarded(_ touches: Set<UITouch>, _ phase: UITouch.Phase, _ event: UIEvent?) -> Set<UITouch> {
            guard !forwardedTouches.isEmpty else { return touches }
            var fwd = Set<UITouch>(), rest = Set<UITouch>()
            for t in touches {
                let id = ObjectIdentifier(t)
                guard forwardedTouches.contains(id) else { rest.insert(t); continue }
                fwd.insert(t)
                if phase != .moved { forwardedTouches.remove(id) }
            }
            if !fwd.isEmpty { onForwardedTouches?(phase, fwd, event) }
            return rest
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let g = gateTouch {
                if touches.contains(g) { gate.grow(Double(g.majorRadius)) }
                return
            }
            let rest = splitForwarded(touches, .moved, event)
            if let f = onTouchPhase { for t in rest { f(t, .moved) } }
            if !rest.isEmpty { super.touchesMoved(rest, with: event) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let g = gateTouch {
                if touches.contains(g) {
                    gateEnd(at: g.timestamp, size: Double(g.majorRadius),
                            inside: bounds.contains(g.location(in: self)), cancelled: false)
                }
                return
            }
            let rest = splitForwarded(touches, .ended, event)
            if let f = onTouchPhase { for t in rest { f(t, .ended) } }
            if !rest.isEmpty { super.touchesEnded(rest, with: event) }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let g = gateTouch {
                if touches.contains(g) { gateEnd(at: g.timestamp, size: Double(g.majorRadius), inside: false, cancelled: true) }
                return
            }
            let rest = splitForwarded(touches, .cancelled, event)
            if let f = onTouchPhase { for t in rest { f(t, .cancelled) } }
            if !rest.isEmpty { super.touchesCancelled(rest, with: event) }
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            if padAlt != nil { padAltStart = touch.location(in: self) }
            return super.beginTracking(touch, with: event)
        }
        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            if padAlt != nil, !padAltChosen, let s = padAltStart {
                let p = touch.location(in: self)
                if KeyLayout.isPadFlick(dx: p.x - s.x, dy: p.y - s.y, threshold: KeyboardView.flickDistance) {
                    onPadAltChoose?()
                } else if hypot(p.x - s.x, p.y - s.y) > KeyAlternates.slop {
                    padAltTimer?.cancel(); padAltTimer = nil
                }
            }
            return super.continueTracking(touch, with: event)
        }
        func takePadAlt() -> Bool { defer { padAltChosen = false }; return padAltChosen }
        var padPunctLabels: [UILabel] = []

        override func layoutSubviews() {
            #if DEBUG
            KeyboardView.perfKeyLayoutPasses += 1
            #endif
            applyPadTypographyIfNeeded()
            applyKeyStyleIfNeeded()
            layoutSkin()
            layoutSoundhole()
            super.layoutSubviews()
            layoutContent()
        }

        private(set) var soundholeLayers: [CAShapeLayer] = []
        private var soundholeLaidOut: CGSize = .zero
        func setSoundhole(ring: UIColor, inner: UIColor) {
            if soundholeLayers.isEmpty {
                for i in 0..<3 {
                    let l = CAShapeLayer()
                    l.actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull(), "frame": NSNull()]
                    if i == 0 { l.strokeColor = nil } else { l.fillColor = nil }
                    layer.insertSublayer(l, at: UInt32(skinLayer == nil ? i : i + 1))
                    soundholeLayers.append(l)
                }
            }
            soundholeLayers[0].fillColor = UIColor.black.withAlphaComponent(CGFloat(Soundhole.holeAlpha)).cgColor
            soundholeLayers[1].strokeColor = ring.cgColor
            soundholeLayers[2].strokeColor = inner.cgColor
            soundholeLaidOut = .zero
            setNeedsLayout()
        }
        private func layoutSoundhole() {
            guard !soundholeLayers.isEmpty, bounds.size != soundholeLaidOut, bounds.width > 0, bounds.height > 0 else { return }
            soundholeLaidOut = bounds.size
            let r = CGFloat(Soundhole.radius(width: Double(bounds.width), height: Double(bounds.height)))
            let c = CGPoint(x: bounds.midX, y: bounds.midY)
            func circle(_ rr: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr), transform: nil) }
            soundholeLayers[0].frame = bounds; soundholeLayers[0].path = circle(r)
            for (i, ring) in Soundhole.rings.enumerated() {
                let l = soundholeLayers[1 + i]
                l.frame = bounds
                l.lineWidth = CGFloat(ring.width) * r
                l.path = circle(CGFloat(ring.radius) * r)
            }
        }
        var styledKey = false
        var requestedFontSize: CGFloat = 0
        private func applyKeyStyleIfNeeded() {
            guard styledKey, bounds.width > 0, bounds.height > 0 else { return }
            if let pct = KeyboardView.cornerPercent {
                let r = KeyStyle.cornerRadius(percent: pct, size: bounds.size, fallback: KeyboardView.keyRadius)
                if layer.cornerRadius != r { layer.cornerRadius = r }
            }
            let lf = KeyboardView.labelFonts
            guard lf.active, let t = currentTitle, !t.isEmpty else { return }
            let f = titleFont
            let em = lf.em(KeyLabelEm.keySample)
            var fitted = KeyLabelFit.size(want: f.pointSize, em: em, keyWidth: bounds.width, keyHeight: bounds.height)
            if t.count > 1 {   // nhãn nhiều ký tự (123, return…): đo thật bề ngang
                let w = (t as NSString).size(withAttributes: [.font: f]).width
                let room = bounds.width - 2 * KeyLabelFit.sidePad
                if w > room, w > 0 { fitted = min(fitted, f.pointSize * room / w) }
            }
            if fitted < f.pointSize - 0.25 { titleFont = lf.font(size: fitted.rounded(.down)) }
        }
        private func applyPadSymbolSize(_ m: KeyGeometry.Typography.Pad.Metrics) {
            let c = UIImage.SymbolConfiguration(pointSize: m.iconPointSize, weight: .regular)
            setPreferredSymbolConfiguration(c, forImageIn: .normal)
            setPreferredSymbolConfiguration(c, forImageIn: .highlighted)
            for st in [UIControl.State.normal, .highlighted] {
                if let img = image(for: st), img.isSymbolImage,
                   img.symbolConfiguration?.isEqual(to: c) != true {
                    setImage(img.withConfiguration(c), for: st)
                }
            }
        }
        private func applyPadTypographyIfNeeded() {
            guard let role = padRole else { return }
            let land = Self.padLandscape, h = bounds.height
            if let a = padApplied, a.landscape == land, a.height == h { return }
            padApplied = (land, h)
            let m = KeyGeometry.Typography.Pad.metrics(landscape: land)
            switch role {
            case .letter, .digit:
                if case .letter = role { titleFont = KeyboardView.keyFont(m.letterSize) }
                else { titleFont = KeyboardView.keyFont(m.digitSize) }
                contentVerticalAlignment = .center
                contentEdgeInsets = .zero
                baselineAligned = true
                if case .letter = role {
                    padBaselineBelowCenter = m.letterBaselineBelowCenter
                    padHint?.font = KeyboardView.keyFont(m.hintSize)
                    if let l = padHint { setOverlayPin(l, .centerBaseline(belowCenter: -m.scaled(m.hintBaselineAboveCenter, keyHeight: h))) }
                } else {
                    padBaselineBelowCenter = m.digitBaselineBelowCenter
                }
            case .corner(let left):
                contentHorizontalAlignment = left ? .left : .right
                contentVerticalAlignment = .bottom
                if let t = currentTitle, !t.isEmpty {
                    let f = KeyboardView.keyFont(m.labelSize)
                    titleFont = f
                    titleLabel?.adjustsFontSizeToFitWidth = true
                    titleLabel?.minimumScaleFactor = 0.7
                    let bottom = max(m.labelBaselineAboveBottom + f.descender, 0)
                    contentEdgeInsets = UIEdgeInsets(top: 0, left: m.labelSideInset,
                                                     bottom: bottom, right: m.labelSideInset)
                } else {
                    let sym = currentImage?.isSymbolImage ?? true
                    let ins = sym ? KeyGeometry.Typography.Pad.iconContentInsets(m)
                                  : (side: m.iconSideInset, bottom: m.iconBottomInset)
                    contentEdgeInsets = UIEdgeInsets(top: 0, left: ins.side, bottom: ins.bottom, right: ins.side)
                }
                applyPadSymbolSize(m)
            case .icon:
                applyPadSymbolSize(m)
            case .center:
                contentHorizontalAlignment = .center
                contentVerticalAlignment = .center
                contentEdgeInsets = .zero
                if let t = currentTitle, !t.isEmpty {
                    let size = t == "#+=" ? m.centerToggleLabelSize : m.centerLabelSize
                    titleFont = KeyboardView.keyFont(size)
                    titleLabel?.adjustsFontSizeToFitWidth = true
                    titleLabel?.minimumScaleFactor = 0.6
                }
                var c = m
                c.iconPointSize = m.centerIconPointSize
                applyPadSymbolSize(c)
            case .punct:
                let f = KeyboardView.keyFont(m.punctSize)
                for (i, l) in padPunctLabels.enumerated() {
                    l.font = f
                    let v = i == 0 ? m.punctUpperBaselineBelowCenter : m.punctLowerBaselineBelowCenter
                    setOverlayPin(l, .centerBaseline(belowCenter: m.scaled(v, keyHeight: h)))
                }
            }
        }
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            if let i = hitInsets { return bounds.inset(by: i).contains(point) }
            return bounds.insetBy(dx: -3, dy: -5.5).contains(point)
        }
    }

    private static let emojiKeyIcon: UIImage = {
        let d: CGFloat = 21, lw: CGFloat = 1.7
        let img = UIGraphicsImageRenderer(size: CGSize(width: d, height: d)).image { ctx in
            let c = ctx.cgContext
            UIColor.black.set()
            c.setLineWidth(lw)
            c.strokeEllipse(in: CGRect(x: lw / 2, y: lw / 2, width: d - lw, height: d - lw))
            let er: CGFloat = 1.2
            c.fillEllipse(in: CGRect(x: 7.4 - er, y: 8 - er, width: 2 * er, height: 2 * er))
            c.fillEllipse(in: CGRect(x: 13.6 - er, y: 8 - er, width: 2 * er, height: 2 * er))
            let l = CGPoint(x: 4.3, y: 12.3), r = CGPoint(x: 16.7, y: 12.3)
            let mouth = CGMutablePath()
            mouth.move(to: l)
            mouth.addQuadCurve(to: r, control: CGPoint(x: 10.5, y: 14.9))
            mouth.addCurve(to: l, control1: CGPoint(x: 16.2, y: 19.6),
                           control2: CGPoint(x: 4.8, y: 19.6))
            mouth.closeSubpath()
            c.addPath(mouth); c.fillPath()
            c.saveGState()
            c.addPath(mouth); c.clip()
            c.setBlendMode(.clear)
            let band = CGMutablePath()
            band.move(to: CGPoint(x: 3, y: 12.7))
            band.addQuadCurve(to: CGPoint(x: 18, y: 12.7), control: CGPoint(x: 10.5, y: 15.3))
            band.addLine(to: CGPoint(x: 18, y: 14.7))
            band.addQuadCurve(to: CGPoint(x: 3, y: 14.7), control: CGPoint(x: 10.5, y: 17.3))
            band.closeSubpath()
            c.addPath(band); c.fillPath()
            c.setBlendMode(.normal)
            c.setLineWidth(1.3)
            c.addPath(mouth); c.strokePath()
            c.restoreGState()
        }
        return img.withRenderingMode(.alwaysTemplate)
    }()

    private func baseButton(title: String, special: Bool) -> KeyButton {
        let b = KeyButton()
        b.addAction(UIAction { [weak self, weak b] _ in
            self?.lastKeyActivity = Self.pressClock()   // PressGuard: nút 📋 không mở khi đang gõ
            self?.settleAltHold()                 // ký tự phụ đang giữ chốt TRƯỚC phím mới
            self?.commits.flush(except: b.map(ObjectIdentifier.init))
        }, for: .touchDown)
        b.preTouchDown = { [weak self] b, t, e in self?.flushBeforeButtonDown(b, touch: t, event: e) ?? false }
        b.onForwardedTouches = { [weak self] phase, ts, e in self?.reroutedTouchEvents(phase, ts, e) }
        b.isMultipleTouchEnabled = true
        b.isSpecial = special
        if !special { b.logName = "key" }   // phím ký tự: log không ghi ký tự; phím chức năng tự đặt tên riêng
        b.setTitle(title, for: .normal)
        b.titleFont = .systemFont(ofSize: special ? 16 : 23)
        if !special { applyKeycapFont(b, title: title) }
        b.layer.cornerRadius = Self.keyRadius
        b.styledKey = true
        if let border = palette.keyBorder {
            b.layer.borderWidth = 1
            b.layer.borderColor = border.ui.cgColor
        }
        b.setTitleColor(special ? fnInk : ink, for: .normal)
        b.backgroundColor = special ? fnFill : plainFill
        b.normalBackground = b.backgroundColor
        if special { b.pressedBackground = specialFill }
        b.addAction(UIAction { [weak b] _ in b?.press() }, for: .touchDown)
        b.addAction(UIAction { [weak self, weak b] _ in
            self?.lastKeyActivity = Self.pressClock()
            b?.release()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        if themeAssets != nil { applySkin(b, role: special ? "special" : "default") }
        return b
    }

    private(set) var lastKeyActivity: TimeInterval?
    nonisolated(unsafe) static var pressClock: () -> TimeInterval = { CACurrentMediaTime() }
    private(set) var contactBaseline = PressGuard.Contact()
    static func pressSource(of t: UITouch) -> PressGuard.Source {
        if UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning { return .assistive }
        return t.type == .direct && t.majorRadius > 0 ? .finger : .assistive
    }
    private var keyTouchDown: Bool {
        if !routedTouches.isEmpty { return true }
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row) where c.isTracking || ((c as? KeyButton)?.gateDown ?? false) { return true }
        }
        return false
    }
    private func activatePendingShift(except b: KeyButton? = nil) {
        for k in shiftKeys where k !== b && k.gate.pending { k.gateHeld() }
    }

    private func applySkin(_ b: KeyButton, role: String) {
        guard let a = themeAssets else { return }
        b.setSkin(a.skins[role])
    }

    nonisolated(unsafe) static var hapticsEnabled = false
    nonisolated(unsafe) static var customSoundEnabled = false
    nonisolated(unsafe) static var systemClickEnabled = false
    nonisolated(unsafe) static var swipeSound: SwipeSound?
    nonisolated(unsafe) static var pianoEnabled = false
    nonisolated(unsafe) static var pianoMap: NoteMap = .piano
    nonisolated(unsafe) static var pianoPedal = PianoPedal()
    nonisolated(unsafe) static var chordProgression = ChordProgression(count: 0)
    nonisolated(unsafe) static var progressionClock: () -> Double = { CACurrentMediaTime() }
    static var pianoActive: Bool { customSoundEnabled && pianoEnabled }
    #if DEBUG
    nonisolated(unsafe) static var debugLastClickRoute: String?
    #endif
    private static func feedback(_ kind: KeySoundKind) {
        if customSoundEnabled {
            KeySound.shared.play(kind)
            #if DEBUG
            debugLastClickRoute = "custom:\(kind)"
            #endif
        } else if systemClickEnabled {
            UIDevice.current.playInputClick()
            #if DEBUG
            debugLastClickRoute = "system"
            #endif
        } else {
            #if DEBUG
            debugLastClickRoute = "silent"
            #endif
        }
        if hapticsEnabled { impact() }
    }
    private static func impact() {
        if KeyHaptics.shared.play() { return }
        AudioServicesPlaySystemSound(KeyHaptics.fallbackSoundID(forPercent: KeyHaptics.shared.percent))
    }
    static func clickLetter(_ key: String? = nil, sentenceEnd: Bool = false) {
        if pianoActive {
            if chordProgression.count > 0 {
                chordProgression.typed(now: progressionClock(), sentenceEnd: sentenceEnd || ChordProgression.isSentenceEnd(key))
            }
            piano(.note(pianoMap.midi(forKey: key)), typed: true)
            return
        }
        feedback(.letter)
    }
    static func clickDelete() {
        if pianoActive {
            if chordProgression.count > 0 { chordProgression.typed(now: progressionClock(), sentenceEnd: false) }
            piano(.delete, typed: false)
            return
        }
        feedback(.delete)
    }
    static func clickModifier() { feedback(.modifier) }
    static func clickSpace() {
        if pianoActive {
            if chordProgression.count > 0 { piano(.chord(chordProgression.space(now: progressionClock())), typed: false) }
            else { piano(.space, typed: false) }
            return
        }
        feedback(.modifier)
    }
    static func clickReturn() {
        if pianoActive {
            if chordProgression.count > 0 { chordProgression.returnKey(now: progressionClock()) }   // chủ rồi về đầu vòng
            piano(.returnKey, typed: false)
            return
        }
        if customSoundEnabled {
            KeySound.shared.playReturn()
            #if DEBUG
            debugLastClickRoute = "custom:return"
            #endif
            if hapticsEnabled { impact() }
            return
        }
        feedback(.modifier)
    }
    static func clickShift(_ result: PianoPedal.Shift) {
        guard pianoActive else { feedback(.modifier); return }
        switch pianoPedal.shiftPressed(result) {
        case .pedalDown: KeySound.shared.playPiano(.pedal, sustain: false)
        case .damper: KeySound.shared.damper()
        case .none: break
        }
        #if DEBUG
        debugLastClickRoute = "piano:pedal:\(pianoPedal.state)"
        #endif
        if hapticsEnabled { impact() }
    }
    static func chordSentenceEnd() {
        guard pianoActive, chordProgression.count > 0 else { return }
        chordProgression.typed(now: progressionClock(), sentenceEnd: true)
    }
    static func pianoShiftChanged(_ now: PianoPedal.Shift) {
        guard pianoActive, pianoPedal.shiftChanged(now) == .damper else { return }
        KeySound.shared.damper()
    }
    private static func piano(_ ev: PianoEvent, typed: Bool) {
        let sustain = typed ? pianoPedal.noteTyped() : pianoPedal.isDown
        KeySound.shared.playPiano(ev, sustain: sustain)
        #if DEBUG
        if case .note(let m) = ev { debugLastClickRoute = "piano:\(m)\(sustain ? ":sustain" : "")" }
        else { debugLastClickRoute = "piano:\(ev)" }
        #endif
        if hapticsEnabled { impact() }
    }
    static func clickWordStep() {
        if customSoundEnabled { KeySound.shared.play(.delete) } else if systemClickEnabled { UIDevice.current.playInputClick() }
    }
    static func flickFeedback() {
        guard hapticsEnabled else { return }
        impact()
    }

    private func letterButton(_ s: String) -> UIView {
        let title = (shift == .off && !(UserDefaultsProvider.shared?.bool(forKey: "keycapsUppercase") == true)) ? s : s.uppercased()
        let b = baseButton(title: title, special: false)
        b.isUserInteractionEnabled = false
        if keyPressHighlightEnabled { b.pressedBackground = specialFill }
        if themeAssets != nil, ThemeAssetSpec.skinKeys.contains(s.lowercased()) { applySkin(b, role: s.lowercased()) }
        letterKeys.append((b, s))
        if Self.isPad {
            if let sec = Self.padSecondary[s] { addPadHint(sec, to: b) }
            b.padRole = .letter
        } else if let c = s.first, let alt = activeAlts[c] {
            let l = UILabel()
            l.text = alt
            l.font = .systemFont(ofSize: 10, weight: .medium)
            l.textColor = inkFaded(0.45)
            l.isUserInteractionEnabled = false
            l.isAccessibilityElement = false
            b.addOverlay(l, .topRight(right: 3, top: 2))
        }
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b else { return }
            Self.clickLetter(s)                      // feedback tức thì (Piano: nốt theo phím)
            self.showBalloon(over: b, text: b.currentTitle ?? title)
            self.fxMark(b)
            self.shiftBeforeLastLetter = self.shift
            let cased: Character = (self.shift == .off) ? Character(s) : Character(s.uppercased())
            if let d = self.deferredLetterID {        // gõ vuốt / vuốt-lên-lệnh + vùng chọn: chèn lúc nhấc
                let report = self.deferredLetterReport, fx = self.fxRect
                self.fxRect = nil
                self.commits.arm(d) { [weak self] in
                    report?()
                    self?.fxRect = fx
                    self?.tapped(.letter(cased))
                }
            } else {
                self.tapped(.letter(cased))
            }
            if self.shift == .on, !self.shiftHold.holdsCapital { self.shift = .off; self.applyShiftAppearance() }
        }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in
            self?.hideBalloonAfterTap()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return b
    }

    private final class BalloonView: UIView {
        let label = UILabel()
        private let shape = CAShapeLayer()
        private var pathKey = ""
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.zPosition = 10
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOffset = CGSize(width: 0, height: 1)
            layer.shadowRadius = 2
            layer.shadowOpacity = 0.3
            layer.addSublayer(shape)
            label.font = .systemFont(ofSize: 34)
            label.textAlignment = .center
            addSubview(label)
        }
        required init?(coder: NSCoder) { fatalError() }
        func invalidateStyle() { pathKey = "" }

        private var skinLayer: CALayer?
        private var skinFor: (image: CGImage, w: CGFloat, h: CGFloat)?
        private func applySkin(_ skin: LoadedThemeAssets.Skin?, bubble: CGSize) {
            guard let skin else { skinLayer?.isHidden = true; return }
            let sl = skinLayer ?? {
                let l = CALayer()
                l.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "hidden": NSNull(),
                             "contentsScale": NSNull(), "contentsCenter": NSNull()]
                layer.insertSublayer(l, above: shape)
                skinLayer = l
                return l
            }()
            sl.isHidden = false
            if let f = skinFor, f.image === skin.normal, f.w == bubble.width, f.h == bubble.height { return }
            skinFor = (skin.normal, bubble.width, bubble.height)
            sl.contents = skin.normal
            sl.magnificationFilter = skin.pixelated ? .nearest : .linear
            sl.frame = CGRect(origin: .zero, size: bubble)
            let img = skin.normal
            if let ins = skin.insets {
                sl.contentsCenter = NineSlice.contentsCenter(ins, w: img.width, h: img.height)
                let k = NineSlice.shrink(ins, srcH: img.height, width: Double(bubble.width), height: Double(bubble.height))
                sl.contentsScale = CGFloat(Double(img.height) / (Double(bubble.height) * k))
            } else {
                sl.contentsCenter = CGRect(x: 0, y: 0, width: 1, height: 1)
                sl.contentsScale = CGFloat(img.height) / max(bubble.height, 1)
            }
        }
        #if DEBUG
        var debugSkinContents: AnyObject? { skinLayer?.isHidden == false ? skinLayer?.contents as AnyObject? : nil }
        #endif

        func present(keyRect: CGRect, text: String, popup: PopupUI, topLimit: CGFloat, containerWidth: CGFloat,
                     skin: LoadedThemeAssets.Skin? = nil) {
            frame = BalloonGeometry.frame(keyRect: keyRect, containerWidth: containerWidth, topLimit: topLimit)
            let bubbleW = frame.width, top = frame.minY
            let kx0 = keyRect.minX - frame.minX, kx1 = keyRect.maxX - frame.minX
            let bubbleH = max(keyRect.minY - top - 6, 22)
            let H = frame.height
            let key = "\(bubbleW)|\(kx0)|\(H)|\(bubbleH)|\(keyRect.width)"
            if key != pathKey {
                pathKey = key
                let st = popup.style
                let kr = min(st.radius(size: keyRect.size, fallback: KeyboardView.keyRadius), keyRect.width / 2, (H - bubbleH) / 2)
                let r = min(st.radius(size: keyRect.size, fallback: 9), bubbleH / 2, bubbleW / 2)
                let neckY = min(bubbleH + 12, H)
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 0, y: bubbleH))
                p.addLine(to: CGPoint(x: 0, y: r))
                p.addQuadCurve(to: CGPoint(x: r, y: 0), controlPoint: .zero)
                p.addLine(to: CGPoint(x: bubbleW - r, y: 0))
                p.addQuadCurve(to: CGPoint(x: bubbleW, y: r),
                               controlPoint: CGPoint(x: bubbleW, y: 0))
                p.addLine(to: CGPoint(x: bubbleW, y: bubbleH))
                p.addCurve(to: CGPoint(x: kx1, y: neckY),
                           controlPoint1: CGPoint(x: bubbleW, y: bubbleH + 7),
                           controlPoint2: CGPoint(x: kx1, y: bubbleH + 5))
                p.addLine(to: CGPoint(x: kx1, y: H - kr))
                p.addQuadCurve(to: CGPoint(x: kx1 - kr, y: H),
                               controlPoint: CGPoint(x: kx1, y: H))
                p.addLine(to: CGPoint(x: kx0 + kr, y: H))
                p.addQuadCurve(to: CGPoint(x: kx0, y: H - kr),
                               controlPoint: CGPoint(x: kx0, y: H))
                p.addLine(to: CGPoint(x: kx0, y: neckY))
                p.addCurve(to: CGPoint(x: 0, y: bubbleH),
                           controlPoint1: CGPoint(x: kx0, y: bubbleH + 5),
                           controlPoint2: CGPoint(x: 0, y: bubbleH + 7))
                p.close()
                shape.path = p.cgPath
                layer.shadowPath = p.cgPath
                label.frame = CGRect(x: 0, y: 0, width: bubbleW, height: bubbleH)
                let size = min(34 * CGFloat(st.labelScale), (bubbleH * 0.9).rounded())
                let f = KeyboardView.popupFont(size, height: bubbleH)
                if label.font != f { label.font = f }
                shape.fillColor = popup.fill.cgColor
                shape.strokeColor = popup.border
                shape.lineWidth = CGFloat(st.borderWidth)
                label.textColor = popup.ink
            }
            if skin != nil || skinLayer != nil {
                applySkin(skin, bubble: CGSize(width: bubbleW, height: max(keyRect.minY - top - 6, 22)))
            }
            label.text = text
            isHidden = false
        }
    }

    static let keyPreviewKey = "keyPreviewEnabled"
    private(set) var keyPreviewEnabled = true
    static func keyPreviewSetting(_ d: UserDefaults?) -> Bool {
        d?.object(forKey: keyPreviewKey) == nil || d?.bool(forKey: keyPreviewKey) == true
    }
    static let keyPressHighlightKey = "keyPressHighlight"
    static let keyPressHighlightDefault = true
    var keyPressHighlightEnabled = KeyboardView.keyPressHighlightDefault {
        didSet { if keyPressHighlightEnabled != oldValue { rebuild() } }
    }
    static func keyPressHighlightSetting(_ d: UserDefaults?) -> Bool {
        guard let d, d.object(forKey: keyPressHighlightKey) != nil else { return keyPressHighlightDefault }
        return d.bool(forKey: keyPressHighlightKey)
    }
    private var balloonMade = false
    private lazy var balloon: BalloonView = { balloonMade = true; return BalloonView() }()
    private lazy var balloonHost: UIView = {
        let v = UIView(frame: bounds)
        v.isUserInteractionEnabled = false
        v.backgroundColor = nil
        v.layer.zPosition = 10   // như ô phóng to cũ: trên phím / hiệu ứng / tiền cảnh
        return v
    }()
    var debugBalloonMade: Bool { balloonMade }
    #if DEBUG
    var debugCoordinateOverlays: [UIView] {
        [keyEffects, balloonMade ? balloonHost : nil, mole, spotlight].compactMap { $0 }
    }
    var debugThemeAssets: LoadedThemeAssets? { themeAssets }
    var debugThemeImageView: UIImageView { themeImageView }
    var debugForegroundView: UIImageView { foregroundView }
    var debugBalloonSkin: AnyObject? { balloonMade ? balloon.debugSkinContents : nil }
    func debugShowBalloon(over key: UIView, text: String) { showBalloon(over: key, text: text, force: true) }
    var debugZOrder: (rows: Int?, foreground: Int?, balloon: Int?) {
        (subviews.firstIndex(of: rowsContainer), subviews.firstIndex(of: foregroundView),
         balloonMade ? subviews.firstIndex(of: balloonHost) : nil)
    }
    #endif
    private func showBalloon(over key: UIView, text: String, force: Bool = false) {
        guard keyPreviewEnabled || force else { return }
        let f = convert(key.bounds, from: key)
        let topLimit: CGFloat = 0
        if balloonHost.superview !== self { addSubview(balloonHost) }
        balloonHost.shareCoordinateSpace(with: self)
        if balloon.superview !== balloonHost { balloonHost.addSubview(balloon) }
        if balloonHidePending {               // balloon chạm trước đang chờ ẩn trễ — huỷ
            balloonHidePending = false
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideBalloonDeferred), object: nil)
        }
        balloon.present(keyRect: f, text: text, popup: popup, topLimit: topLimit, containerWidth: bounds.width,
                        skin: themeAssets == nil ? nil : (key as? KeyButton)?.skin)
        balloonShownAt = CACurrentMediaTime()
    }
    private func hideBalloon() { if balloonMade { balloon.isHidden = true } }
    private func hideBalloonAfterTap() {
        guard balloonMade, !balloon.isHidden else { return }
        let d = BalloonGeometry.hideDelay(shownFor: CACurrentMediaTime() - balloonShownAt)
        guard d > 0 else { balloon.isHidden = true; return }
        balloonHidePending = true
        perform(#selector(hideBalloonDeferred), with: nil, afterDelay: d, inModes: [.common])
    }
    @objc private func hideBalloonDeferred() {
        guard balloonHidePending else { return }
        balloonHidePending = false
        hideBalloon()
    }
    private var balloonShownAt: CFTimeInterval = 0
    private var balloonHidePending = false
    #if DEBUG
    var debugBalloonHidePending: Bool { balloonHidePending }
    #endif

    private func textButton(_ s: String, hint: String? = nil) -> UIView {
        let b = baseButton(title: s, special: false)
        if keyPressHighlightEnabled { b.pressedBackground = specialFill }
        if Self.isPad { b.padRole = .digit }   // số/ký hiệu: cỡ chữ iPad, căn giữa như stock
        b.slideInsert = s
        if let hint {
            addPadHint(hint, to: b)
            b.padRole = .letter
            armPadAlternate(b, alt: hint)
        }
        b.addAction(UIAction { [weak self, weak b] _ in
            Self.clickLetter(s)
            if let self, let b { self.showBalloon(over: b, text: s); self.fxMark(b) }
        }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in self?.hideBalloonAfterTap() },
                    for: [.touchUpInside, .touchUpOutside, .touchCancel])
        armCommit(b) { [weak self, weak b] in
            guard let self else { return }
            self.typedInSymbolPlane = true
            let onLetters = self.plane == .letters
            self.tapSymbol(b?.takePadAlt() == true ? (hint ?? s) : s)
            if onLetters { self.releaseOneShotShift() }
        }
        if hint == nil {
            let v = KeyVariants.variants(for: s, symbolPlane: plane == .numbers || plane == .symbols,
                                         numericField: inputKind == .number)
            if !v.isEmpty { armDomainHold(b, choices: v, variants: true) }
        }
        return b
    }

    private func addPadHint(_ text: String, to b: KeyButton) {
        let l = UILabel()
        l.text = text
        l.textColor = inkFaded(Double(KeyGeometry.Typography.Pad.hintAlpha(dark: dark)))
        l.isUserInteractionEnabled = false
        l.isAccessibilityElement = false
        b.addOverlay(l, .centerBaseline(belowCenter: 0))
        b.padHint = l
    }

    private func armPadAlternate(_ b: KeyButton, alt: String) {
        b.padAlt = alt
        b.onPadAltChoose = { [weak self, weak b] in
            guard let self, let b else { return }
            self.choosePadAlt(b)
        }
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b else { return }
            b.padAltChosen = false
            b.padAltTimer?.cancel()
            let w = DispatchWorkItem { [weak self, weak b] in
                guard let self, let b, b.isTracking else { return }
                self.choosePadAlt(b)
            }
            b.padAltTimer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyAlternates.holdDelay, execute: w)
        }, for: .touchDown)
        b.addAction(UIAction { [weak self, weak b] _ in
            b?.padAltTimer?.cancel(); b?.padAltTimer = nil
            self?.hideBalloon()   // vô điều kiện: takePadAlt() (action chốt) có thể đã reset padAltChosen trước
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }
    private func choosePadAlt(_ b: KeyButton) {
        guard !b.padAltChosen, let alt = b.padAlt else { return }
        b.padAltChosen = true
        b.padAltTimer?.cancel(); b.padAltTimer = nil
        showBalloon(over: b, text: alt)
    }

    private var catOverlay: CatOverlayView?
    private func catStrike(_ key: UIView) {
        let raw = UserDefaults(suiteName: AppFlavor.appGroup)?.string(forKey: "catSkin") ?? "off"
        guard let skin = CatSkin(rawValue: raw) else { catOverlay?.removeFromSuperview(); catOverlay = nil; return }
        let cat = catOverlay ?? CatOverlayView()
        catOverlay = cat
        if cat.superview !== self { addSubview(cat) }
        cat.frame = bounds
        bringSubviewToFront(cat)
        cat.setSkin(skin)
        cat.setDarkMode(traitCollection.userInterfaceStyle == .dark)
        cat.layoutIfNeeded()
        let p = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: cat)
        cat.onKeyStrike(keyX: p.x, keyY: p.y, type: .letter)
    }

    private func armCommit(_ b: UIControl, fire: @escaping () -> Void) {
        b.addAction(UIAction { [weak self, weak b] _ in if let b { self?.catStrike(b) } }, for: .touchDown)
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b else { return }
            self.commits.arm(ObjectIdentifier(b), fire: fire)
        }, for: .touchDown)
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b else { return }
            self.commits.release(ObjectIdentifier(b))
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    private func controlButton(title: String, armed: Bool = false, fire: ControlFire = .up, isReturn: Bool = false,
                               action: @escaping () -> Void) -> KeyButton {
        let b = baseButton(title: title, special: true)
        b.addAction(UIAction { _ in if isReturn { Self.clickReturn() } else { Self.clickModifier() } }, for: .touchDown)
        if armed { armCommit(b, fire: action) }
        else if case .down = fire {
            b.addAction(UIAction { [weak self] a in
                guard let self, let v = a.sender as? KeyButton else { action(); return }
                let slot = self.controlSlot(of: v)
                action()
                self.carryPress(from: v, slot: slot)
            }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in self?.releaseCarriedPress() },
                        for: [.touchUpInside, .touchUpOutside, .touchCancel])
        }
        else { b.addAction(UIAction { _ in action() }, for: fire.events) }
        return b
    }
    private weak var carriedPress: KeyButton?
    private func controlSlot(of c: UIControl) -> (row: Int, index: Int)? {
        let rows = rowsContainer.arrangedSubviews
        for (r, row) in rows.enumerated() {
            if let i = rowControls(row).firstIndex(where: { $0 === c }) { return (rows.count - 1 - r, i) }
        }
        return nil
    }
    private func carryPress(from old: KeyButton, slot: (row: Int, index: Int)?) {
        releaseCarriedPress()
        guard let slot, !old.isDescendant(of: rowsContainer) else { return }
        old.showPressed(false)   // nằm cache plane cũ — đừng để sẫm treo lúc quay lại
        let rows = rowsContainer.arrangedSubviews
        guard slot.row < rows.count else { return }
        let cs = rowControls(rows[rows.count - 1 - slot.row])
        guard slot.index < cs.count, let nb = cs[slot.index] as? KeyButton,
              nb.isSpecial, nb.pressedBackground != nil else { return }
        nb.press()
        carriedPress = nb
        watchCarriedTouch(old.lastBeganTouch)
    }
    private func releaseCarriedPress() {
        carriedWatch?.invalidate(); carriedWatch = nil
        carriedPress?.release()
        carriedPress = nil
    }
    private var carriedWatch: Timer?
    private func watchCarriedTouch(_ touch: UITouch?) {
        carriedWatch?.invalidate()
        let start = CACurrentMediaTime()
        carriedWatch = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self, weak touch] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if Self.carriedTouchEnded(phase: touch?.phase, elapsed: CACurrentMediaTime() - start) {
                    self.releaseCarriedPress()
                }
            }
        }
    }

    private var planeSlideArmed = false
    private var planeSlide: PlaneSlide<KeyButton>?
    private weak var planeSlideTouch: UITouch?
    private var planeSlideWatch: Timer?

    private func beginPlaneSlide(touch: UITouch?) {
        guard let touch, touch.phase != .ended, touch.phase != .cancelled,
              !UIAccessibility.isVoiceOverRunning else { return }
        startPlaneSlide(touch: touch)
        let start = CACurrentMediaTime()
        planeSlideWatch = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self, weak touch] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let touch, CACurrentMediaTime() - start < 10 else {
                    self.endPlaneSlide(at: nil, cancelled: true)
                    return
                }
                if touch.phase != .ended, touch.phase != .cancelled,
                   NumericKeypad.holdOpens(elapsed: CACurrentMediaTime() - start,
                                           slidOverKey: self.planeSlide?.over != nil,
                                           fieldHasKeypad: self.keypadStyle != nil) {
                    self.openHeldKeypad()
                    return
                }
                self.planeSlideEvent(touch, touch.phase == .ended || touch.phase == .cancelled ? touch.phase : .moved)
            }
        }
    }

    private func openHeldKeypad() {
        endPlaneSlide(at: nil, cancelled: true)
        releaseCarriedPress()
        guard keypadStyle == nil, plane == .numbers, !Self.isPad else { return }
        Self.flickFeedback()
        keypadStyle = NumericKeypad.heldStyle()
        heldKeypad = true
        plane = .keypad
        rebuild()
    }
    #if DEBUG
    func debugOpenHeldKeypad() { openHeldKeypad() }
    #endif

    private func planeSlideSecondTouch() { endPlaneSlide(at: nil, cancelled: true) }

    private let planeSlidePark: UIView = { let v = UIView(); v.isHidden = true; return v }()
    private func parkRowsForPlaneSlide(_ rows: [UIView]) {
        if planeSlidePark.superview == nil { insertSubview(planeSlidePark, at: 0) }
        planeSlidePark.frame = rowsContainer.frame
        rows.forEach { planeSlidePark.addSubview($0) }
    }
    private func unparkPlaneSlideRows() {
        guard planeSlidePark.superview != nil else { return }
        planeSlidePark.subviews.forEach { $0.removeFromSuperview() }
        planeSlidePark.removeFromSuperview()
    }

    private func startPlaneSlide(touch: UITouch?) {
        planeSlide = PlaneSlide()
        planeSlideTouch = touch
    }

    private func planeSlideEvent(_ t: UITouch, _ phase: UITouch.Phase) {
        guard planeSlide != nil, t === planeSlideTouch else { return }
        let p = t.location(in: self)
        switch phase {
        case .ended: endPlaneSlide(at: p, cancelled: false)
        case .cancelled: endPlaneSlide(at: p, cancelled: true)
        default: planeSlideMove(to: p)
        }
    }

    private func slideInsertKey(at p: CGPoint) -> KeyButton? {
        layoutIfNeeded()                         // plane số vừa dựng lúc chạm, có thể chưa layout
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row) {
                guard let b = c as? KeyButton, b.slideInsert != nil, !b.isHidden,
                      convert(b.bounds, from: b).contains(p) else { continue }
                return b
            }
        }
        return nil
    }

    private func planeSlideMove(to p: CGPoint) {
        guard var s = planeSlide else { return }
        let change = s.move(over: slideInsertKey(at: p))
        planeSlide = s
        guard let change else { return }
        if let old = change.leave { old.release(); hideBalloon() }
        if let k = change.enter {
            releaseCarriedPress()                // ABC (chỗ 123 cũ) thôi sẫm: ngón đã rời
            k.press()
            showBalloon(over: k, text: k.slideInsert ?? "")
        }
    }

    private func endPlaneSlide(at p: CGPoint?, cancelled: Bool) {
        guard let s = planeSlide else { return }
        planeSlide = nil
        planeSlideTouch = nil
        planeSlideWatch?.invalidate(); planeSlideWatch = nil
        if let o = s.over { o.release(); hideBalloon() }
        let k = cancelled ? nil : p.flatMap(slideInsertKey(at:))
        guard let target = PlaneSlide.lift(over: k, cancelled: cancelled) else { unparkPlaneSlideRows(); return }
        releaseCarriedPress()
        target.sendActions(for: .touchDown)
        target.sendActions(for: .touchUpInside)
        if plane != .letters {                   // như chạm ABC
            plane = .letters
            reevaluateShiftForLetters()
            rebuild()
        }
        unparkPlaneSlideRows()                   // hàng plane chữ đã về lưới (cache) — dọn chỗ đậu
    }

    static func carriedTouchEnded(phase: UITouch.Phase?, elapsed: CFTimeInterval) -> Bool {
        guard let phase, elapsed < 10 else { return true }
        return phase == .ended || phase == .cancelled
    }
    enum ControlFire {
        case up, upOrCancel, down
        var events: UIControl.Event {
            switch self {
            case .up: return [.touchUpInside, .touchUpOutside]
            case .upOrCancel: return [.touchUpInside, .touchUpOutside, .touchCancel]
            case .down: return .touchDown
            }
        }
    }

    private func shiftButton() -> UIView {
        let symbol = shift == .caps ? "capslock.fill" : (shift == .on ? "shift.fill" : "shift")
        let b = baseButton(title: "", special: true)
        applySkin(b, role: "shift")
        b.setImage(UIImage(systemName: symbol), for: .normal)
        if Self.isPad { b.padRole = .icon }
        b.accessibilityLabel = "Shift"
        b.logName = "shift"
        if shift != .off, b.skin != nil {
            b.tintColor = fnInk
            b.setSkinLatched(true)
        } else if shift != .off {
            b.backgroundColor = shiftOnFill
            b.tintColor = shiftOnInk
        } else {
            b.tintColor = fnInk
        }
        b.normalBackground = b.backgroundColor
        b.gateOwner = self   // lọc chạm phớt (PressGuard) — chỉ phím ⇧
        shiftKeys.append(b)
        b.addAction(UIAction { [weak self, weak b] _ in
            if let self, let b { self.shiftTouchDown(b) }
        }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in
            self?.shiftUp()   // đã giữ ⇧ gõ ký tự phụ ⇒ không để lại viết hoa một lần
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        b.minWidth = 42
        return b
    }

    private func backspaceButton() -> UIView {
        let b = baseButton(title: "", special: true)
        applySkin(b, role: "delete")
        b.setImage(UIImage(systemName: "delete.left"), for: .normal)
        if Self.isPad { b.padRole = .icon }   // icon cỡ stock iPad (Typography.Pad)
        b.setImage(UIImage(systemName: "delete.left.fill"), for: .highlighted)
        b.tintColor = fnInk
        b.accessibilityLabel = L("Xoá")
        b.logName = "delete"
        b.addTarget(self, action: #selector(backspaceDown(_:event:)), for: .touchDown)
        b.addTarget(self, action: #selector(backspaceDrag(_:event:)),
                    for: [.touchDragInside, .touchDragOutside])
        b.addTarget(self, action: #selector(backspaceUp(_:event:)),
                    for: [.touchUpInside, .touchUpOutside, .touchCancel])
        let long = UILongPressGestureRecognizer(target: self, action: #selector(backspaceHold(_:)))
        long.minimumPressDuration = BackspaceHold.delay
        long.delaysTouchesBegan = false
        long.delaysTouchesEnded = false
        long.cancelsTouchesInView = false
        b.addGestureRecognizer(long)
        b.minWidth = 42
        return b
    }

    @objc private func backspaceHold(_ g: UILongPressGestureRecognizer) {
        switch g.state {
        case .began:
            guard !wordSwipe.active else { return }   // đang vuốt → không giữ-lặp
            backspaceHoldStart = CACurrentMediaTime()
            wordDeleteTick = 0
            repeatTimer = Timer.scheduledTimer(withTimeInterval: BackspaceHold.interval, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.backspaceRepeatStep(held: CACurrentMediaTime() - self.backspaceHoldStart)
            }
        case .ended, .cancelled, .failed:
            repeatTimer?.invalidate()
            repeatTimer = nil
        default: break
        }
    }

    private func backspaceRepeatStep(held: TimeInterval) {
        let deleteWord = plane != .emojiSearch ? onDeleteWord : nil
        switch BackspaceHold.step(held: held, wordTick: wordDeleteTick, wordsAllowed: deleteWord != nil) {
        case .word: deleteWord?(); buddy?.deletePressed()
        case .chars(let n): for _ in 0..<n { tapped(.backspace) }
        case .none: break
        }
        if BackspaceHold.inWordStage(held: held, wordsAllowed: deleteWord != nil) { wordDeleteTick += 1 }
    }

    var onBackspaceTouchDown: (() -> Void)?
    var wordSwipeLimit: (() -> Int)?
    var onWordSwipeEnd: ((Int) -> Void)?

    private struct WordSwipeState {
        var startX: CGFloat = 0
        var tracking = false
        var active = false
        var maxWords = 0
        var words = 0
    }
    private var wordSwipe = WordSwipeState()
    private weak var wordSwipeKey: UIView?
    private var wordSwipePill: UILabel?

    @objc private func backspaceDown(_ sender: UIControl, event: UIEvent?) {
        Self.clickDelete()
        if plane == .emojiSearch { tapped(.backspace); return }
        onBackspaceTouchDown?()
        let x = event?.allTouches?.first(where: { $0.view === sender })?.location(in: self).x
        wordSwipeKey = sender
        backspaceSwipeBegan(x: x ?? 0)
        tapped(.backspace)
    }

    @objc private func backspaceDrag(_ sender: UIControl, event: UIEvent?) {
        guard let x = event?.allTouches?.first(where: { $0.view === sender })?.location(in: self).x
        else { return }
        backspaceSwipeMoved(x: x)
    }

    @objc private func backspaceUp(_ sender: UIControl, event: UIEvent?) {
        backspaceSwipeEnded()
    }

    private func backspaceSwipeBegan(x: CGFloat) {
        wordSwipe = WordSwipeState(startX: x, tracking: true)
    }

    private func backspaceSwipeMoved(x: CGFloat) {
        guard wordSwipe.tracking else { return }
        let dragLeft = wordSwipe.startX - x
        if !wordSwipe.active {
            guard dragLeft >= WordDelete.swipeActivation, repeatTimer == nil else { return }
            let limit = wordSwipeLimit?() ?? 0
            guard limit > 0 else { wordSwipe.tracking = false; return }
            wordSwipe.active = true
            wordSwipe.maxWords = limit
        }
        let step = WordDelete.swipeStep(letterKeyWidth: letterKeys.first?.button.bounds.width)
        let n = WordDelete.words(dragLeft: dragLeft, step: step, max: wordSwipe.maxWords)
        if n != wordSwipe.words {
            wordSwipe.words = n
            Self.clickWordStep()
        }
        showWordSwipePill(words: n)
    }

    private func backspaceSwipeEnded() {
        let s = wordSwipe
        wordSwipe = WordSwipeState()
        hideWordSwipePill()
        guard s.active else { return }
        onWordSwipeEnd?(s.words)
    }

    private func showWordSwipePill(words n: Int) {
        let pill: UILabel
        if let p = wordSwipePill { pill = p } else {
            pill = UILabel()
            pill.font = .systemFont(ofSize: 15, weight: .semibold)
            pill.textAlignment = .center
            pill.layer.cornerRadius = 8
            pill.layer.masksToBounds = true
            pill.isUserInteractionEnabled = false
            wordSwipePill = pill
        }
        pill.text = n > 0 ? L("\u{232B} %@ từ", n) : L("Huỷ")
        pill.textColor = popup.ink
        pill.backgroundColor = popup.fill
        if pill.superview == nil { addSubview(pill) }
        bringSubviewToFront(pill)
        let key = wordSwipeKey.map { convert($0.bounds, from: $0) }
            ?? CGRect(x: bounds.width - 50, y: layoutHeight - 100, width: 44, height: 42)
        let size = pill.intrinsicContentSize
        let w = size.width + 20, h: CGFloat = 32
        pill.frame = CGRect(x: max(4, min(key.maxX - w, bounds.width - w - 4)),
                            y: max(0, key.minY - h - 6), width: w, height: h)
        pill.isHidden = false
    }

    private func hideWordSwipePill() {
        wordSwipePill?.isHidden = true
    }

    @objc private func spaceTouchDown(_ sender: UIControl, event: UIEvent) {
        if spaceFlickEnabled, plane != .emojiSearch,
           let touch = event.allTouches?.first(where: { $0.view === sender }) {
            flickStart = (touch.location(in: self), CACurrentMediaTime())
            flickLast = flickStart?.p
            flickHoldGone = false
        } else {
            flickStart = nil
        }
        guard TouchLog.enabled else { return }       // Debug mode tắt ⇒ 0 việc mỗi lần space
        TouchLog.buttonDown("space", touchTimestamp: event.allTouches?.first(where: { $0.view === sender })?.timestamp)
    }

    @objc private func spaceHold(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: self)
        let t = CACurrentMediaTime()
        switch g.state {
        case .began:
            if let v = g.view { commits.disarm(ObjectIdentifier(v)) }
            if flickStart != nil { flickStart = nil; endFlickPreview(committed: false, animated: false) }
            trackpadBegan(p, t: t)
        case .changed:
            trackpadMoved(p, t: t)
        case .ended, .cancelled, .failed:
            trackpadEnded()
        default: break
        }
    }

    var onTrackpad: ((Bool) -> Void)?
    private var trackpadCoalescer = TrackpadCoalescer()
    private var trackpadLink: CADisplayLink?
    private(set) var trackpadActive = false

    private func trackpadBegan(_ p: CGPoint, t: CFTimeInterval) {
        if trackpadGesture.curve != trackpadSpeed.curve { trackpadGesture = TrackpadGesture(speed: trackpadSpeed) }
        trackpadGesture.begin(x: Double(p.x), y: Double(p.y), t: t)
        _ = trackpadCoalescer.drain()
        trackpadActive = true
        setTrackpadDimmed(true)            // phản hồi thị giác NGAY, không chờ host
        onTrackpad?(true)
    }

    private func trackpadMoved(_ p: CGPoint, t: CFTimeInterval) {
        guard trackpadActive,
              let step = trackpadGesture.move(x: Double(p.x), y: Double(p.y), t: t) else { return }
        trackpadCoalescer.add(step)
        if trackpadLink == nil, window != nil {
            let link = CADisplayLink(target: TrackpadLinkTarget(self), selector: #selector(TrackpadLinkTarget.tick))
            link.add(to: .main, forMode: .common)
            trackpadLink = link
        }
        trackpadLink?.isPaused = false
    }

    fileprivate func trackpadFrame() {
        let steps = trackpadCoalescer.drain()
        if steps.isEmpty { trackpadLink?.isPaused = true; return }
        for s in steps {
            tapped(s.axis == .horizontal ? .moveCursor(s.count) : .moveLine(s.count))
        }
    }

    private var trackpadExtraFingerSeen = false
    private func trackpadExtraFinger() {
        guard !trackpadExtraFingerSeen else { return }
        trackpadExtraFingerSeen = true
        Self.flickFeedback()
    }

    private func trackpadEnded() {
        guard trackpadActive else { return }
        trackpadExtraFingerSeen = false
        trackpadFrame()                    // bước cuối chưa xả
        trackpadLink?.invalidate(); trackpadLink = nil
        trackpadActive = false
        setTrackpadDimmed(false)
        onTrackpad?(false)
    }

    private final class TrackpadLinkTarget: NSObject {
        weak var owner: KeyboardView?
        init(_ o: KeyboardView) { owner = o }
        @objc func tick() { owner?.trackpadFrame() }
    }

    private var trackpadDimmed = false
    private func setTrackpadDimmed(_ dim: Bool) {
        guard dim != trackpadDimmed else { return }
        trackpadDimmed = dim
        hideBalloon()
        func walk(_ v: UIView) {
            if let b = v as? KeyButton {
                for sub in b.subviews { sub.alpha = dim ? 0.2 : 1 }
                b.backgroundColor = dim ? plainFill : (b.normalBackground ?? b.backgroundColor)
            } else {
                v.subviews.forEach(walk)
            }
        }
        walk(rowsContainer)
    }

    var onSpaceFlick: (() -> Void)?
    var spaceFlickConvertsWord: Bool { plane == .letters }
    private(set) var spaceFlickEnabled = false
    var spaceLanguage: KeyboardLanguage = .vi {
        didSet { if oldValue != spaceLanguage { refreshSpaceMark() } }
    }
    private var flickStart: (p: CGPoint, t: CFTimeInterval)?
    private var flickLast: CGPoint?
    private var flickHoldGone = false
    private var flickCarousel: (box: UIView, cur: UILabel, next: UILabel)?

    func configureSpaceFlick(enabled: Bool, language: KeyboardLanguage) {
        if snapState == .showing, enabled != spaceFlickEnabled || language != spaceLanguage { goLive() }
        let changed = spaceFlickEnabled != enabled
        spaceFlickEnabled = enabled
        if !enabled { flickStart = nil; endFlickPreview(committed: false, animated: false) }
        spaceLanguage = language
        if changed {
            planeCache.removeAll()
            if let space = spaceBar { installSpaceMark(on: space) }
        }
        refreshSpaceMark()
    }

    private func installSpaceMark(on space: KeyButton) {
        let showLogo = AppFlavor.spaceBarLogo && (UserDefaultsProvider.shared?.object(forKey: "showSpaceLogo") == nil
            || UserDefaultsProvider.shared?.bool(forKey: "showSpaceLogo") == true)
        if spaceLogo?.superview === space { spaceLogo?.removeFromSuperview() }
        if spaceCode?.superview === space { spaceCode?.removeFromSuperview() }
        spaceLogo = nil; spaceCode = nil
        // Giống iOS gốc: chữ ngôn ngữ mờ ở góc phải phím cách (VI, EN…).
        let l = UILabel()
        l.text = spaceLanguage.shortCode
        l.font = .systemFont(ofSize: Self.isPad ? 13 : 11, weight: .medium)
        l.textColor = spaceInk.alpha(0.45).ui
        l.isUserInteractionEnabled = false
        l.isAccessibilityElement = false
        space.viewWithTag(0x57A3)?.removeFromSuperview()
        if let stamp = UserDefaultsProvider.shared?.string(forKey: "spaceStamp"), !stamp.isEmpty {
            let m = UILabel()
            m.tag = 0x57A3
            m.text = stamp
            m.textAlignment = .right
            m.adjustsFontSizeToFitWidth = true
            m.font = .systemFont(ofSize: 15, weight: .medium)
            m.textColor = spaceInk.alpha(0.55).ui
            m.isAccessibilityElement = false
            space.addOverlay(m, .rightCenterY(right: 34, size: CGSize(width: 90, height: 22)))
        }
        spaceCode = l
        space.addOverlay(l, .bottomRight(right: Self.isPad ? 10 : 7, bottom: Self.isPad ? 6 : 4))
    }

    private func refreshSpaceMark() {
        spaceLogo?.image = spaceLogoImage()
        spaceCode?.text = spaceLanguage.shortCode
    }

    private func spaceLogoImage() -> UIImage? {
        UIImage(named: spaceLanguage == .en ? "SpaceLogoEN" : "SpaceLogo")?.withRenderingMode(.alwaysTemplate)
    }

    private var flickKeyWidth: CGFloat { bounds.width / 10 }

    @objc private func spaceDrag(_ sender: UIControl, event: UIEvent) {
        guard let start = flickStart,
              let touch = event.allTouches?.first(where: { $0.view === sender }) else { return }
        let p = touch.location(in: self)
        flickLast = p
        guard touch.phase == .moved, let space = spaceBar else { return }
        let dx = p.x - start.p.x, dy = p.y - start.p.y
        let elapsed = CACurrentMediaTime() - start.t
        if !flickHoldGone, !trackpadActive,
           let hold = sender.gestureRecognizers?.lazy.compactMap({ $0 as? UILongPressGestureRecognizer }).first,
           hold.state == .failed
            || (elapsed < hold.minimumPressDuration && hypot(dx, dy) > hold.allowableMovement) {
            flickHoldGone = true
        }
        let q = SpaceFlick.progress(dx: dx, dy: dy, elapsed: elapsed,
                                    span: SpaceFlick.previewSpan(keyWidth: flickKeyWidth),
                                    trackpadPossible: !flickHoldGone)
        if q == 0 {
            if flickCarousel != nil { endFlickPreview(committed: false, animated: true) }
            return
        }
        let c = flickCarousel ?? makeFlickCarousel(in: space)
        layoutFlickCarousel(c, q: q)
    }

    private func consumeSpaceFlick() -> Bool {
        guard let start = flickStart else { return false }
        flickStart = nil
        let p = flickLast ?? start.p
        let dir = SpaceFlick.classify(dx: p.x - start.p.x, dy: p.y - start.p.y,
                                      duration: CACurrentMediaTime() - start.t, keyWidth: flickKeyWidth,
                                      trackpadPossible: !flickHoldGone)
        guard let dir, spaceFlickEnabled else {
            if flickCarousel != nil { endFlickPreview(committed: false, animated: true) }
            return false
        }
        Self.flickFeedback()
        if flickCarousel == nil, let space = spaceBar {
            layoutFlickCarousel(makeFlickCarousel(in: space), q: dir == .left ? -0.2 : 0.2)
        }
        onSpaceFlick?()
        endFlickPreview(committed: true, animated: true, direction: dir)
        return true
    }

    private func makeFlickCarousel(in space: UIView) -> (box: UIView, cur: UILabel, next: UILabel) {
        let box = UIView(frame: space.bounds)
        box.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.clipsToBounds = true
        box.isUserInteractionEnabled = false
        func label(_ l: KeyboardLanguage) -> UILabel {
            let v = UILabel()
            v.text = l.displayName
            v.font = .systemFont(ofSize: 16, weight: .regular)
            v.textColor = spaceInk.ui
            v.sizeToFit()
            box.addSubview(v)
            return v
        }
        let c = (box, label(spaceLanguage), label(spaceLanguage.toggled))
        space.addSubview(box)
        spaceMarkView?.alpha = 0
        flickCarousel = c
        return c
    }

    private func layoutFlickCarousel(_ c: (box: UIView, cur: UILabel, next: UILabel), q: CGFloat) {
        let w = c.box.bounds.width, mid = CGPoint(x: w / 2, y: c.box.bounds.height / 2)
        let off = q * w / 2
        c.cur.center = CGPoint(x: mid.x + off, y: mid.y)
        c.next.center = CGPoint(x: mid.x + off - (q < 0 ? -1 : 1) * w / 2, y: mid.y)
        c.cur.alpha = 0.6 * (1 - abs(q))
        c.next.alpha = 0.6 * abs(q)
    }

    private func endFlickPreview(committed: Bool, animated: Bool,
                                 direction: SpaceFlick.Direction = .right) {
        guard let c = flickCarousel else { return }
        flickCarousel = nil
        let restoreLogo = { [weak self] in
            c.box.removeFromSuperview()
            guard let self, self.flickCarousel == nil else { return }
            UIView.animate(withDuration: 0.2) { self.spaceMarkView?.alpha = 1 }
        }
        guard animated else { restoreLogo(); return }
        if committed {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.layoutFlickCarousel(c, q: direction == .left ? -1 : 1)
                c.next.alpha = 1
            } completion: { _ in
                UIView.animate(withDuration: 0.3, delay: 0.5, options: [.curveEaseOut]) {
                    c.next.alpha = 0
                } completion: { _ in restoreLogo() }
            }
        } else {
            UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.layoutFlickCarousel(c, q: 0.0001)
                c.cur.alpha = 0; c.next.alpha = 0
            } completion: { _ in restoreLogo() }
        }
    }

    func showLanguageBadge() {
        if snapState == .armed || snapState == .showing { snapBadgePending = true; return }
        guard let space = spaceBar else { return }
        let l = UILabel()
        l.text = spaceLanguage == .en ? KeyboardLanguage.en.displayName : "KeyK"
        l.font = .systemFont(ofSize: 16, weight: .regular)
        l.textColor = spaceInk.ui
        spaceMarkView?.isHidden = true     // logo Vᴛ nhường chỗ, khỏi đè lên badge
        space.addOverlay(l, .center)
        UIView.animate(withDuration: 0.3, delay: 0.7, options: [.curveEaseOut]) {
            l.alpha = 0
        } completion: { [weak self] _ in
            l.removeFromSuperview()
            self?.spaceMarkView?.isHidden = false
        }
    }

    private var routedTouches: [ObjectIdentifier: KeyButton] = [:]

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if snapState == .showing { goLive() }
        if event?.type == .touches { snapInteracted = true }
        let v = routedHitTest(point, with: event, time: event?.timestamp)
        if TouchLog.enabled, let e = event, e.type == .touches {
            TouchLog.hitTest(view: v, router: self, y: Double(point.y), stamp: e.timestamp)
        }
        return v
    }

    private func routedHitTest(_ point: CGPoint, with event: UIEvent?, time: TimeInterval?) -> UIView? {
        let v = specialRoutedHitTest(point, with: event, time: time)
        if let b = v as? KeyButton, lettersLike, shiftKeys.contains(where: { $0 === b }),
           SpecialKeyGutter.letterAboveOwns(point, shift: convert(b.bounds, from: b), letters: letterGeometry().rects) {
            return self
        }
        return v
    }

    private func specialRoutedHitTest(_ point: CGPoint, with event: UIEvent?, time: TimeInterval?) -> UIView? {
        hitTestTime = time                       // nút thanh gợi ý (PressGuard) xét "đang gõ" theo giờ của chính cú chạm
        defer { hitTestTime = nil }
        if let c = translatePopupCatcher {
            return bounds.contains(point) ? (c.hitTest(convert(point, to: c), with: event) ?? c) : nil
        }
        if trackpadActive, bounds.contains(point) { return self }
        if let buddy = buddyFigureView, !buddy.isHidden, !suggestionBar.isHidden, bounds.contains(point) {
            let strip = max(rowsTopWanted, openStripNow)
            let zone = Self.buddyZoneFrame(width: bounds.width, strip: strip, placement: buddyPlacement,
                                           dismiss: dismissInset)
            if BuddyTap.tickles(x: Double(point.x), y: Double(point.y),
                                zone: BuddyRect(x: Double(zone.minX), y: Double(zone.minY), w: Double(zone.width), h: Double(zone.height)),
                                stripHeight: Double(strip), figure: BuddyRect(x: Double(buddy.frame.minX), y: Double(buddy.frame.minY), w: Double(buddy.frame.width), h: Double(buddy.frame.height))),
               stripPressStarts(buddyTickleZone, at: point, event: event) { return buddyTickleZone }
        }
        let v = super.hitTest(point, with: event)
        if let p = overlayPanel, !p.isHidden, p.frame.contains(point) { return v }
        if lettersLike, letterCoreContains(point) { return self }
        if let c = v as? UIControl {
            if let r = biasedHit(c, at: point, time: time) { return r }
            return v
        }
        if v != nil, lettersLike, let s = gutterSpecial(at: point) { return biasedHit(s, at: point, time: time) ?? s }
        if v != nil, let ends = spaceGapEndsWord, let s = gapSpace(at: point, event: event, ends: ends) { return s }
        if v != nil, let b = nearestControl(at: point) {
            if let l = nearestLetterDistance(at: TouchGeometry.keySelectionPoint(point, top: rowsContainer.frame.minY)),
               l < b.distance { return self }
            return biasedHit(b.button, at: point, time: time) ?? b.button
        }
        if v != nil, nearestLetterButton(at: point) != nil { return self }
        return v
    }

    private func biasedHit(_ c: UIControl, at point: CGPoint, time: TimeInterval?) -> UIView? {
        if let s = c as? KeyButton, s.isSpaceKey, let row = s.superview {
            for case let k as KeyButton in row.subviews
            where k !== s && !k.isSpecial && !k.isHidden && k.isUserInteractionEnabled {
                if KeyHitBias.insidePunct(point, punct: convert(k.bounds, from: k)) { return k }
            }
            return nil
        }
        guard !Self.isPad else { return nil }
        if let space = spaceBar, c !== space, let b = c as? KeyButton, !b.isSpecial,
           b.superview != nil, b.superview === space.superview {
            let pf = convert(b.bounds, from: b)
            if !KeyHitBias.insidePunct(point, punct: pf),
               KeyHitBias.intrudes(point, loser: pf, winner: convert(space.bounds, from: space), band: 0) {
                return space
            }
        }
        let since = time.flatMap { t in lastLetterDownTime.map { t - $0 } }
        if let space = spaceBar, c !== space, let b = c as? KeyButton,
           let t = b.currentTitle, t == "," || t == ".",
           b.superview != nil, b.superview === space.superview {
            let band = KeyHitBias.spaceBand(sinceLetter: since)
            if KeyHitBias.spaceClaims(point, punct: convert(b.bounds, from: b),
                                      space: convert(space.bounds, from: space), band: band) {
                return space
            }
        }
        return nil
    }

    private func gutterSpecial(at point: CGPoint) -> UIControl? {
        guard point.y >= rowsContainer.frame.minY, rowsContainer.frame.contains(point) else { return nil }
        var buttons: [UIControl] = []
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row)
            where c.isUserInteractionEnabled && !c.isHidden && c.alpha > 0.01 {
                buttons.append(c)
            }
        }
        guard !buttons.isEmpty else { return nil }
        let i = SpecialKeyGutter.owner(point, specials: buttons.map { convert($0.bounds, from: $0) },
                                       letters: letterGeometry().rects)
        return i.map { buttons[$0] }
    }

    private func nearestControl(at point: CGPoint) -> (button: UIControl, distance: CGFloat)? {
        guard point.y >= rowsContainer.frame.minY, rowsContainer.frame.contains(point) else { return nil }
        var buttons: [UIControl] = []
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row)
            where c.isUserInteractionEnabled && !c.isHidden && c.alpha > 0.01 {
                buttons.append(c)
            }
        }
        let rects = buttons.map { convert($0.bounds, from: $0) }
        guard let n = KeyGeometry.nearest(point, in: rects, reach: 22) else { return nil }
        return (buttons[n.index], n.distance)
    }

    private func nearestLetterDistance(at p: CGPoint) -> CGFloat? {
        guard lettersLike, !letterKeys.isEmpty else { return nil }
        let rects = letterKeys.map { convert($0.button.bounds, from: $0.button) }
        return KeyGeometry.nearest(p, in: rects, reach: 22)?.distance
    }

    private func letterCoreContains(_ point: CGPoint) -> Bool {
        guard point.y >= rowsContainer.frame.minY else { return false }
        return letterGeometry().rects.contains { $0.contains(point) }
    }

    private var letterGeometryCache: (rects: [CGRect], chars: [Character])? {
        didSet { if letterGeometryCache == nil { spaceGeometryCache = nil } }
    }
    private var spaceGeometryCache: [(key: KeyButton, rect: CGRect)]?
    private func spaceGeometry() -> [(key: KeyButton, rect: CGRect)] {
        if let c = spaceGeometryCache { return c }
        var out: [(key: KeyButton, rect: CGRect)] = []
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row) {
                if let k = c as? KeyButton, k.isSpaceKey, !k.isHidden { out.append((k, convert(k.bounds, from: k))) }
            }
        }
        spaceGeometryCache = out
        return out
    }

    var spaceGapEndsWord: ((Character) -> Bool)?

    private func gapSpace(at point: CGPoint, event: UIEvent?, ends: (Character) -> Bool) -> KeyButton? {
        guard plane == .letters, let bottom = letterGeometry().rects.last?.maxY, point.y >= bottom,
              !swipeEnabled || builtSplit, !keyCommandsEnabled, !(shiftHold.held && !shiftAlts.isEmpty),
              event == nil || event?.type == .touches,
              let space = spaceGeometry().first(where: { point.x >= $0.rect.minX && point.x < $0.rect.maxX }),
              point.y < space.rect.minY, !UIAccessibility.isVoiceOverRunning else { return nil }
        settleAltHold()
        commits.flush(except: nil)
        let p = TouchGeometry.keySelectionPoint(point, top: rowsContainer.frame.minY)
        guard var hit = nearestLetterButton(at: p) else { return nil }
        if let lp = letterPrior { hit = smartPick(hit, at: p, prior: lp) }
        guard let i = letterKeys.firstIndex(where: { $0.button === hit }), let c = letterKeys[i].base.first,
              SpaceGap.contains(point, letter: letterGeometry().rects[i], space: space.rect), ends(c) else { return nil }
        return space.key
    }
    private func letterGeometry() -> (rects: [CGRect], chars: [Character]) {
        if let c = letterGeometryCache, c.rects.count == letterKeys.count { return c }
        let g = (letterKeys.map { convert($0.button.bounds, from: $0.button) },
                 letterKeys.map { $0.base.first ?? " " })
        letterGeometryCache = g
        return g
    }

    private func nearestLetterButton(at point: CGPoint) -> KeyButton? {
        guard lettersLike, !letterKeys.isEmpty,
              point.y >= rowsContainer.frame.minY else { return nil }
        var best: (Int, CGFloat)?
        for (i, f) in letterGeometry().rects.enumerated() {
            if f.insetBy(dx: -3, dy: -5.5).contains(point) { return letterKeys[i].button }
            let dx = max(f.minX - point.x, 0, point.x - f.maxX)
            let dy = max(f.minY - point.y, 0, point.y - f.maxY)
            let d = dx * dx + dy * dy
            if best == nil || d < best!.1 { best = (i, d) }
        }
        guard let (i, d) = best else { return nil }
        if d <= 21 * 21 { return letterKeys[i].button }
        let rects = letterGeometry().rects, f = rects[i]
        guard point.y >= f.minY, point.y <= f.maxY else { return nil }
        let first = i == 0 || rects[i - 1].midY != f.midY
        let last = i == rects.count - 1 || rects[i + 1].midY != f.midY
        if (first && point.x < f.minX) || (last && point.x > f.maxX) { return letterKeys[i].button }
        return nil
    }

    var letterPrior: (() -> ((Character) -> Float?)?)?

    var onLetterTouch: ((Float, Float) -> Void)?

    private func smartPick(_ hit: KeyButton, at p: CGPoint,
                           prior lp: () -> ((Character) -> Float?)?) -> KeyButton {
        guard plane == .letters,
              let hi = letterKeys.firstIndex(where: { $0.button === hit }),
              !TouchTarget.inCore(p, letterGeometry().rects[hi]) else { return hit }
        commits.flush(except: nil)
        guard let prior = lp(), let idx = letterKeys.firstIndex(where: { $0.button === hit }) else { return hit }
        let g = letterGeometry()
        return letterKeys[TouchTarget.choose(p, rects: g.rects, keys: g.chars, nearest: idx, prior: prior)].button
    }

    private var reroutedTouches: [ObjectIdentifier: UITouch] = [:]
    private var reroutedControls: [ObjectIdentifier: UIControl] = [:]

    private func flushBeforeButtonDown(_ b: KeyButton, touch t: UITouch, event: UIEvent?) -> Bool {
        activatePendingShift(except: b)
        if planeSlide != nil, t !== planeSlideTouch { planeSlideSecondTouch() }
        sweepReroutedTouches()
        settleAltHold()
        guard commits.flush(except: ObjectIdentifier(b), changes: { plane }),
              !b.isDescendant(of: self) else { return false }
        layoutIfNeeded()                         // plane mới vừa dựng: khung phím cho router
        let id = ObjectIdentifier(t), raw = t.location(in: self)
        let target = bounds.contains(raw) ? routedHitTest(raw, with: event, time: t.timestamp) : nil
        if target === self {
            reroutedTouches[id] = t
            routeDown(id, at: raw, time: t.timestamp, batch: 1)
        } else if let c = target as? UIControl, c !== b {
            reroutedTouches[id] = t
            reroutedControls[id] = c
            c.sendActions(for: .touchDown)
        }
        return true
    }

    private func reroutedTouchEvents(_ phase: UITouch.Phase, _ touches: Set<UITouch>, _ event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard reroutedTouches[id] != nil else { continue }
            if phase == .moved {
                if reroutedControls[id] == nil { touchesMoved([t], with: event) }
                continue
            }
            endRerouted(id, touch: t, cancelled: phase == .cancelled)
        }
    }

    private func endRerouted(_ id: ObjectIdentifier, touch t: UITouch, cancelled: Bool) {
        reroutedTouches[id] = nil
        if let c = reroutedControls.removeValue(forKey: id) {
            let inside = c.bounds.contains(t.location(in: c))
            c.sendActions(for: cancelled ? .touchCancel : inside ? .touchUpInside : .touchUpOutside)
        } else {
            routeUp(id, at: t.location(in: self), time: t.timestamp, cancelled: cancelled)
        }
    }

    private func sweepReroutedTouches() {
        guard !reroutedTouches.isEmpty else { return }
        for (id, t) in reroutedTouches where t.phase == .ended || t.phase == .cancelled {
            endRerouted(id, touch: t, cancelled: true)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        sweepReroutedTouches()
        for t in touches {
            if t.type == .direct, t.location(in: self).y >= rowsContainer.frame.minY {
                contactBaseline.add(Double(t.majorRadius))
            }
            routeDown(ObjectIdentifier(t), at: t.location(in: self), time: t.timestamp,
                      batch: touches.count)
        }
    }

    private func routeDown(_ id: ObjectIdentifier, at raw: CGPoint, time: TimeInterval, batch: Int) {
        activatePendingShift()
        if TrackpadTouch.swallows(trackpadActive: trackpadActive, isTrackpadFinger: false) {
            trackpadExtraFinger()
            return
        }
        let p = TouchGeometry.keySelectionPoint(raw, top: rowsContainer.frame.minY)
        var b = swipeActive ? nil : nearestLetterButton(at: p)
        let shiftSym = shiftHold.held && !shiftAlts.isEmpty && plane == .letters
            ? b.flatMap { shiftSymbol(for: $0, time: time) } : nil
        if shiftSym == nil, let hit = b, let lp = letterPrior { b = smartPick(hit, at: p, prior: lp) }
        TouchLog.touchBegan(active: routedTouches.count, batch: batch,
                            touchTimestamp: time, hit: b != nil, y: Double(p.y),
                            key: b?.currentTitle)
        guard let b else { return }
        if classifier != nil {                   // ngón thứ hai lúc chưa quyết ⇒ khoá chạm
            classifier?.secondTouch()
            stopClassifying()
        }
        if keyCmd != nil { cancelKeyCommand() }  // ngón thứ hai ⇒ không còn là cử chỉ lệnh
        routedTouches[id] = b
        if Self.isPad || flickDownActive { routedStart[id] = raw }
        let since = lastLetterDownTime.map { time - $0 }
        lastLetterDownTime = time
        if let sym = shiftSym {                  // không vuốt / lệnh / giữ ký tự phụ cho chạm này
            typeShiftSymbol(sym, on: b)
            return
        }
        if !commits.isEmpty { settleAltHold(); commits.flush(except: nil) }
        var report: (() -> Void)?
        if let r = onLetterTouch, plane == .letters {               // tự sửa: lệch so với tâm phím
            let k = convert(b.bounds, from: b)
            if k.width > 0, k.height > 0 {
                let dx = Float((p.x - k.midX) / k.width), dy = Float((p.y - k.midY) / k.height)
                report = { r(dx, dy) }
            }
        }
        var cmd: KeyCommandGesture?
        if keyCommandsEnabled, plane == .letters, routedTouches.count == 1 {
            cmd = beginKeyCommand(b, at: raw)
        }
        let selectionDefer = cmd != nil && keyCommandHasSelection?() == true
        var upAlt: String?
        if cmd == nil, flickUpActive, plane == .letters, routedTouches.count == 1 {
            (cmd, upAlt) = beginFlickUp(b, at: raw)
        }
        let swipeKW = !selectionDefer && swipeEnabled && plane == .letters && !builtSplit
            && routedTouches.count == 1 ? letterKeyPitch() : nil
        if selectionDefer || swipeKW != nil {
            deferredLetterID = id
            deferredLetterReport = report
        } else {
            report?()
        }
        if shiftHold.held, plane == .letters { holdShiftForLetter(time: time) }
        b.sendActions(for: .touchDown)
        deferredLetterID = nil
        deferredLetterReport = nil
        if let cmd {
            keyCmd = cmd
            keyCmdTouchID = id
            keyCmdButton = b
            keyCmdAlt = upAlt
        }
        guard !selectionDefer else { return }
        if let kw = swipeKW {
            startClassifying(id, at: p, time: time, key: convert(b.bounds, from: b),
                             keyWidth: kw, since: since)
        }
        if !activeAlts.isEmpty { armAltHold(id, button: b, at: raw) }
    }

    private func armAltHold(_ id: ObjectIdentifier, button b: KeyButton, at raw: CGPoint) {
        guard let base = letterKeys.first(where: { $0.button === b })?.base.first,
              let alt = activeAlts[base] else { return }
        altHold = (id, b, KeyAlternates.Hold(alt: alt, start: raw))
        let w = DispatchWorkItem { [weak self] in self?.fireAltHold() }
        altTimer = w
        DispatchQueue.main.asyncAfter(deadline: .now() + KeyAlternates.holdDelay, execute: w)
    }

    private func fireAltHold() {
        altTimer = nil
        guard var h = altHold, !swipeActive, h.hold.fire() else { return }
        altHold = h
        if swipeTouchID == h.id { stopClassifying() }   // đã là giữ: trôi sau đó không thành vuốt
        if keyCmdTouchID == h.id { cancelKeyCommand() } // popup ký tự phụ thắng vuốt-lên
        Self.flickFeedback()
        showBalloon(over: h.button, text: h.hold.alt, force: true)
    }

    private func settleAltHold() {
        guard let h = altHold else { return }
        altTimer?.cancel(); altTimer = nil
        altHold = nil
        guard let alt = h.hold.commit else { return }
        commits.release(h.id)                    // chữ hoãn (gõ vuốt bật) chèn trước rồi mới thay
        commitAlt(alt)
    }

    private func dropAltHold() {
        altTimer?.cancel(); altTimer = nil
        altHold = nil
    }

    private func armCommaHold(_ b: KeyButton, alt: String = KeyAlternates.commaAlt) {
        let l = UILabel()
        l.text = alt
        l.font = .systemFont(ofSize: 10, weight: .medium)
        l.textColor = inkFaded(0.45)
        l.isUserInteractionEnabled = false
        l.isAccessibilityElement = false
        b.addOverlay(l, .topRight(right: 3, top: 2))
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b else { return }
            self.commaTimer?.cancel()
            let w = DispatchWorkItem { [weak self, weak b] in
                guard let self, let b else { return }
                self.fireCommaHold(b, alt: alt)
            }
            self.commaTimer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyAlternates.holdDelay, execute: w)
        }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.commaTimer?.cancel(); self.commaTimer = nil
            if self.commaFired { self.commaFired = false; self.hideBalloon() }
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    private func fireCommaHold(_ b: KeyButton, alt: String = KeyAlternates.commaAlt) {
        commaTimer = nil
        let fired = KeyAlternates.holdComma(commits, id: ObjectIdentifier(b), alt: alt) { [weak self] alt in
            self?.hideBalloon()
            self?.tapped(.text(alt))
        }
        guard fired else { return }
        commaFired = true
        Self.flickFeedback()
        showBalloon(over: b, text: alt, force: true)
    }
    private var commaTimer: DispatchWorkItem?
    private var commaFired = false

    private func armPunctFlick(_ b: KeyButton) {
        b.addTarget(self, action: #selector(punctFlickTouch(_:event:)),
                    for: [.touchDown, .touchDragInside, .touchDragOutside])
        b.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.punctFlickStart = nil
            if self.commaFired { self.commaFired = false; self.hideBalloon() }
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }
    @objc private func punctFlickTouch(_ sender: UIControl, event: UIEvent?) {
        guard let b = sender as? KeyButton,
              let t = event?.allTouches?.first(where: { $0.view === sender }) else { return }
        let p = t.location(in: self), id = ObjectIdentifier(b)
        if t.phase == .began || punctFlickStart?.id != id { punctFlickStart = (id, p); return }
        punctFlickMoved(b, to: p)
    }
    private func punctFlickMoved(_ b: KeyButton, to p: CGPoint) {
        guard let s = punctFlickStart, s.id == ObjectIdentifier(b), !commaFired,
              KeyAlternates.isPunctFlick(dx: p.x - s.p.x, dy: p.y - s.p.y),
              let alt = KeyAlternates.punctFlick(b.currentTitle ?? "", setting: flickDownSetting,
                                                 alternates: activeAlts) else { return }
        commaTimer?.cancel()
        fireCommaHold(b, alt: alt)
    }
    private var punctFlickStart: (id: ObjectIdentifier, p: CGPoint)?

    private func armDomainHold(_ b: KeyButton, choices: [String], variants: Bool = false) {
        b.addTarget(self, action: #selector(domainTouch(_:event:)),
                    for: [.touchDown, .touchDragInside, .touchDragOutside])
        b.addAction(UIAction { [weak self, weak b] _ in
            guard let self, let b, !UIAccessibility.isVoiceOverRunning else { return }
            self.domainTimer?.cancel()
            let w = DispatchWorkItem { [weak self, weak b] in
                guard let self, let b, b.isTracking else { return }
                self.fireDomainHold(b, choices: choices, variants: variants)
            }
            self.domainTimer = w
            DispatchQueue.main.asyncAfter(deadline: .now() + KeyAlternates.holdDelay, execute: w)
        }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in
            self?.domainTimer?.cancel(); self?.domainTimer = nil
            self?.closeDomainPopup()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    @objc private func domainTouch(_ sender: UIControl, event: UIEvent?) {
        guard let t = event?.allTouches?.first(where: { $0.view === sender }) else { return }
        let p = t.location(in: self)
        domainLastPoint = p
        if domainHold?.button === sender { domainMoved(to: p) }
    }

    private func fireDomainHold(_ b: KeyButton, choices: [String], variants: Bool = false) {
        domainTimer = nil
        let id = ObjectIdentifier(b)
        guard commits.isArmed(id) else { return }       // "." đã chốt (ngón khác chạm trước)
        commits.disarm(id)
        commits.arm(id) { [weak self] in
            guard let self else { return }
            let s = self.domainHold.flatMap { h in h.track.selection.map { h.choices[$0] } }
            self.closeDomainPopup()
            if let s {
                if variants {                                    // như chạm thường (space / dấu kết vế về chữ)
                    self.typedInSymbolPlane = true
                    self.tapSymbol(s)
                } else {
                    self.tapped(.text(s))
                }
            }
        }
        let key = convert(b.bounds, from: b)
        let itemW: CGFloat = variants ? (Self.isPad ? 56 : 38) : (Self.isPad ? 68 : 56)
        let panelH: CGFloat = Self.isPad ? 52 : 46
        let l = DomainPopup.layout(keyMidX: key.midX, itemWidth: itemW, count: choices.count,
                                   containerWidth: bounds.width, rowHeight: panelH,
                                   maxRows: key.minY - 8 - 2 * panelH >= 0 ? 2 : 1)
        let top = max(key.minY - 8 - panelH * CGFloat(l.rows), 0)       // không vượt mép trên (bị cắt)
        let p = domainLastPoint ?? CGPoint(x: key.midX, y: key.midY)
        let track = DomainPopup.Track(layout: l, top: top, bottom: key.maxY, start: p)
        let sel = track.selection
        domainHold = (b, choices, track)
        debugLastDomainLayout = l
        debugLastDomainTop = top
        hideBalloon()
        domainPopupMade = true
        if domainPopup == nil { domainPopup = DomainPopupView() }
        guard let v = domainPopup else { return }
        if v.superview == nil { addSubview(v) }
        v.present(layout: l, key: key, top: top, panelH: panelH, choices: choices,
                  popup: popup,
                  fontSize: (variants ? (Self.isPad ? 26 : 24) : (Self.isPad ? 20 : 18)) * CGFloat(popup.style.labelScale))
        v.select(sel)
        Self.flickFeedback()
    }

    private func domainMoved(to p: CGPoint) {
        guard var h = domainHold, h.track.move(to: p) else { return }
        let sel = h.track.selection
        domainHold = h
        domainPopup?.select(sel)
        if sel != nil { Self.flickFeedback() }
    }

    private func closeDomainPopup() {
        domainHold = nil
        domainLastPoint = nil
        domainPopup?.isHidden = true
    }

    private var domainTimer: DispatchWorkItem?
    private var domainLastPoint: CGPoint?
    private var domainHold: (button: KeyButton, choices: [String], track: DomainPopup.Track)?
    private var domainPopup: DomainPopupView?
    private var domainPopupMade = false
    var debugDomainPopupMade: Bool { domainPopupMade }
    private(set) var debugLastDomainLayout: DomainPopup.Layout?
    private(set) var debugLastDomainTop: CGFloat?
    #if DEBUG
    func debugDomainKeyFrame(_ title: String) -> CGRect? { debugButton(title).map { convert($0.bounds, from: $0) } }
    func debugDomainKeyView(_ title: String) -> UIView? { debugButton(title) }
    #endif
    var debugDomainSelection: String? { domainHold.flatMap { h in h.track.selection.map { h.choices[$0] } } }
    var debugDomainPopupVisible: Bool { domainPopup.map { !$0.isHidden && $0.superview != nil } ?? false }

    private final class DomainPopupView: UIView {
        private let shape = CAShapeLayer()
        private let highlight = CALayer()
        private var labels: [UILabel] = []
        private var slots: [CGRect] = []
        private var ink: UIColor = .label
        private var selectedInk: UIColor = .white
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.zPosition = 11
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOffset = CGSize(width: 0, height: 1)
            layer.shadowRadius = 3
            layer.shadowOpacity = 0.3
            layer.addSublayer(shape)
            highlight.backgroundColor = UIColor.systemBlue.cgColor
            highlight.cornerRadius = 7
            highlight.actions = ["position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
            layer.addSublayer(highlight)
        }
        required init?(coder: NSCoder) { fatalError() }

        func present(layout l: DomainPopup.Layout, key: CGRect, top: CGFloat, panelH: CGFloat,
                     choices: [String], popup: PopupUI, fontSize: CGFloat) {
            let inset: CGFloat = 4
            let panel = CGRect(x: l.originX - inset, y: top, width: l.width + inset * 2,
                               height: panelH * CGFloat(l.rows))
            let f = panel.union(key)
            frame = f
            let lp = panel.offsetBy(dx: -f.minX, dy: -f.minY)
            let lk = key.offsetBy(dx: -f.minX, dy: -f.minY)
            let st = popup.style
            let path = UIBezierPath(roundedRect: lp, cornerRadius: min(st.radius(size: lk.size, fallback: 10), lp.height / 2))
            let neck = CGRect(x: lk.minX, y: lp.maxY - 10, width: lk.width, height: lk.maxY - lp.maxY + 10)
            path.append(UIBezierPath(roundedRect: neck,
                                     cornerRadius: min(st.radius(size: lk.size, fallback: KeyboardView.keyRadius), lk.width / 2)))
            shape.path = path.cgPath
            shape.fillColor = popup.fill.cgColor
            shape.strokeColor = popup.border
            shape.lineWidth = CGFloat(st.borderWidth)
            layer.shadowPath = path.cgPath
            self.ink = popup.ink
            self.selectedInk = popup.selectedInk
            highlight.backgroundColor = popup.selectedFill.cgColor
            while labels.count < choices.count {
                let lb = UILabel()
                lb.textAlignment = .center
                lb.adjustsFontSizeToFitWidth = true
                lb.minimumScaleFactor = 0.7
                addSubview(lb)
                labels.append(lb)
            }
            slots = []
            for (i, lb) in labels.enumerated() {
                guard i < choices.count else { lb.isHidden = true; continue }
                let rowTop = lp.minY + panelH * CGFloat(l.rows - 1 - l.rowOf(i))
                let r = CGRect(x: l.slotMinX(i) - f.minX, y: rowTop + inset,
                               width: l.itemWidth, height: panelH - inset * 2)
                slots.append(r)
                lb.isHidden = false
                lb.text = choices[i]
                lb.font = KeyboardView.popupFont(fontSize, height: r.height)
                lb.frame = r
            }
            isHidden = false
        }

        func select(_ i: Int?) {
            for (j, lb) in labels.enumerated() { lb.textColor = j == i ? selectedInk : ink }
            guard let i, i < slots.count else { highlight.isHidden = true; return }
            highlight.frame = slots[i].insetBy(dx: 1, dy: 0)
            highlight.isHidden = false
        }
    }

    private func commitAlt(_ alt: String) {
        hideBalloon()
        if shiftBeforeLastLetter == .on, shift == .off { shift = .on; applyShiftAppearance() }
        tapped(.replaceLastLetter(alt))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let h = altHold, !h.hold.fired {
            for t in touches where ObjectIdentifier(t) == h.id {
                if altHold?.hold.move(to: t.location(in: self)) == true { dropAltHold() }
            }
        }
        if let kid = keyCmdTouchID {
            for t in touches where ObjectIdentifier(t) == kid { keyCommandMoved(to: t.location(in: self)) }
        }
        if !Self.isPad, !routedStart.isEmpty {          // công tắc tắt ⇒ routedStart rỗng ⇒ 0 việc
            for t in touches { flickPreviewMoved(ObjectIdentifier(t), to: t.location(in: self)) }
        }
        guard let id = swipeTouchID else { return }     // tắt / không theo dõi ⇒ 0 việc
        for t in touches where ObjectIdentifier(t) == id {
            let samples = (event?.coalescedTouches(for: t) ?? [t]).lazy.map { ($0.location(in: self), $0.timestamp) }
            if !swipeMovedBatch(samples) { return }
        }
    }

    @discardableResult
    private func swipeMovedBatch<S: Sequence>(_ samples: S) -> Bool where S.Element == (CGPoint, TimeInterval) {
        var dirty = false
        defer { if dirty { trail?.redraw() } }
        for (p, time) in samples {
            if swipeMoved(to: p, time: time) { dirty = true }
            if swipeTouchID == nil { return false }
        }
        return true
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            routeUp(ObjectIdentifier(t), at: t.location(in: self), time: t.timestamp, cancelled: false)
        }
    }

    private func routeUp(_ id: ObjectIdentifier, at raw: CGPoint, time: TimeInterval, cancelled: Bool) {
        var command: KeyCommand?
        var upAlt: String?
        if id == keyCmdTouchID {
            if keyCmdAlt != nil { upAlt = flickUpEnd(at: raw, time: time, cancelled: cancelled) }
            else { command = keyCommandUp(at: raw, time: time, cancelled: cancelled) }
        }
        let swiped = swipeUp(id, at: raw, time: time)
        let b = routedTouches.removeValue(forKey: id)
        let start = routedStart.removeValue(forKey: id)
        if flickShownID == id { flickShownID = nil; hideBalloonAfterTap() }
        TouchLog.touchEnded(cancelled: cancelled, routed: b != nil)
        let letterDeferred = commits.isArmed(id)
        if letterDeferred, command != nil { commits.disarm(id) }
        if letterDeferred { commits.release(id) }
        guard let b else { return }
        if let command {
            if altHold?.id == id { dropAltHold() }
            b.sendActions(for: .touchUpInside)
            onKeyCommand?(command, letterDeferred)
            return
        }
        var alt: String?
        if let h = altHold, h.id == id { alt = h.hold.commit; dropAltHold() }
        b.sendActions(for: .touchUpInside)
        if let upAlt, !swiped {
            if shiftBeforeLastLetter == .on, shift == .off { shift = .on; applyShiftAppearance() }
            tapped(.replaceLastLetter(upAlt))
            return
        }
        if let alt, !swiped { commitAlt(alt); return }  // cancel vẫn chốt như chữ thường
        guard !swiped, !cancelled else { return }
        if let start, KeyLayout.isPadFlick(dx: raw.x - start.x, dy: raw.y - start.y,
                                           threshold: Self.flickDistance),
           let base = letterKeys.first(where: { $0.button === b })?.base,
           Self.isPad, let sec = Self.padSecondary[base] {
            if shiftBeforeLastLetter == .on, shift == .off { shift = .on; applyShiftAppearance() }
            tapped(.replaceLastLetter(sec))
        } else if !Self.isPad, let start, flickDownActive,
                  KeyAlternates.isFlickDown(dx: raw.x - start.x, dy: raw.y - start.y),
                  let c = letterKeys.first(where: { $0.button === b })?.base.first, let sec = activeAlts[c] {
            if shiftBeforeLastLetter == .on, shift == .off { shift = .on; applyShiftAppearance() }
            tapped(.replaceLastLetter(sec))
        }
    }
    private var routedStart: [ObjectIdentifier: CGPoint] = [:]
    private var flickShownID: ObjectIdentifier?

    private func flickPreviewMoved(_ id: ObjectIdentifier, to raw: CGPoint) {
        guard let start = routedStart[id], flickDownActive else { return }
        let down = KeyAlternates.isFlickDown(dx: raw.x - start.x, dy: raw.y - start.y)
        guard down != (flickShownID == id) else { return }       // đường thường: hai phép so
        if let h = altHold, h.id == id, h.hold.fired { return }
        guard let b = routedTouches[id] else { return }
        let alt = KeyAlternates.flickPreview(
            enabled: true,
            alt: letterKeys.first(where: { $0.button === b })?.base.first.flatMap { activeAlts[$0] },
            dx: raw.x - start.x, dy: raw.y - start.y)
        if let alt {
            flickShownID = id
            showBalloon(over: b, text: alt, force: true)
        } else if flickShownID == id {
            flickShownID = nil
            if keyPreviewEnabled { showBalloon(over: b, text: b.currentTitle ?? "") } else { hideBalloon() }
        }
    }
    private var shiftBeforeLastLetter: ShiftState = .off
    fileprivate static let flickDistance: CGFloat = 18

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            routeUp(ObjectIdentifier(t), at: t.location(in: self), time: t.timestamp, cancelled: true)
        }
    }

    var keyCommandsEnabled = false {
        didSet { if !keyCommandsEnabled, oldValue { cancelKeyCommand() } }
    }
    var keyCommandHasSelection: (() -> Bool)?
    var keyCommandLabel: ((KeyCommand) -> String)?
    var onKeyCommand: ((KeyCommand, Bool) -> Void)?

    private var keyCmd: KeyCommandGesture?
    private var keyCmdTouchID: ObjectIdentifier?
    private weak var keyCmdButton: KeyButton?
    private var deferredLetterID: ObjectIdentifier?
    private var deferredLetterReport: (() -> Void)?
    private var keyCmdPill: UILabel?
    private var keyCmdAlt: String?

    private func beginFlickUp(_ b: KeyButton, at raw: CGPoint) -> (KeyCommandGesture?, String?) {
        guard let base = letterKeys.first(where: { $0.button === b })?.base.first,
              let alt = activeAlts[base], let kw = letterKeyPitch() else { return (nil, nil) }
        let key = convert(b.bounds, from: b), top = rowsContainer.frame.minY
        guard KeyAlternates.isTopRow(keyMinY: key.minY, keyHeight: key.height, keyAreaTop: top),
              let g = KeyCommandGesture.beginUp(start: raw, keyAreaTop: top, keyPitch: kw) else { return (nil, nil) }
        return (g, alt)
    }

    private func flickUpEnd(at raw: CGPoint, time: TimeInterval, cancelled: Bool) -> String? {
        guard var g = keyCmd, let alt = keyCmdAlt else { endKeyCommand(); return nil }
        let fired = !cancelled && g.endArmed(at: raw)
        endKeyCommand()
        if !fired, !cancelled, !swipeActive, var c = classifier {
            let d = c.move(to: TouchGeometry.keySelectionPoint(raw), time: time)
            classifier = c
            if d == .swipe { beginSwipe() }
        }
        return fired ? alt : nil
    }

    private func beginKeyCommand(_ b: KeyButton, at raw: CGPoint) -> KeyCommandGesture? {
        guard let base = letterKeys.first(where: { $0.button === b })?.base.first,
              let kw = letterKeyPitch() else { return nil }
        return KeyCommandGesture.begin(enabled: true, key: base, start: raw,
                                       keyAreaTop: rowsContainer.frame.minY, keyPitch: kw)
    }

    private func keyCommandMoved(to raw: CGPoint) {
        guard var g = keyCmd else { return }
        let e = g.move(to: raw)
        keyCmd = g
        switch e {
        case .armed:
            Self.flickFeedback()
            hideBalloon()
            (keyCmdButton as? KeyButton)?.showPressed(false)
            if let alt = keyCmdAlt { showKeyCommandPill(alt) }
            else if let c = g.command { showKeyCommandPill(keyCommandLabel?(c) ?? L(c.viLabel)) }
        case .disarmed:
            hideKeyCommandPill()
        case .rejected:
            cancelKeyCommand()
        case .none:
            break
        }
    }

    private func keyCommandUp(at raw: CGPoint, time: TimeInterval, cancelled: Bool) -> KeyCommand? {
        guard var g = keyCmd else { endKeyCommand(); return nil }
        let fired = cancelled ? nil : g.end(at: raw)
        endKeyCommand()
        if fired == nil, !cancelled, !swipeActive, var c = classifier {
            let d = c.move(to: TouchGeometry.keySelectionPoint(raw), time: time)
            classifier = c
            if d == .swipe { beginSwipe() }
        }
        return fired
    }

    private func endKeyCommand() {
        keyCmd = nil
        keyCmdTouchID = nil
        keyCmdButton = nil
        keyCmdAlt = nil
        hideKeyCommandPill()
    }

    private func cancelKeyCommand() {
        keyCmd = nil
        keyCmdTouchID = nil
        keyCmdButton = nil
        keyCmdAlt = nil
        hideKeyCommandPill()
    }

    private func showKeyCommandPill(_ text: String) {
        keyCmdFlash?.cancel(); keyCmdFlash = nil
        let pill: UILabel
        if let p = keyCmdPill { pill = p } else {
            pill = UILabel()
            pill.font = .systemFont(ofSize: 15, weight: .semibold)
            pill.textAlignment = .center
            pill.layer.cornerRadius = 8
            pill.layer.masksToBounds = true
            pill.isUserInteractionEnabled = false
            keyCmdPill = pill
        }
        pill.text = text
        pill.textColor = popup.ink
        pill.backgroundColor = popup.fill
        if pill.superview == nil { addSubview(pill) }
        bringSubviewToFront(pill)
        let key = keyCmdButton.map { convert($0.bounds, from: $0) }
            ?? CGRect(x: bounds.midX - 22, y: rowsContainer.frame.minY, width: 44, height: 42)
        let w = pill.intrinsicContentSize.width + 20, h: CGFloat = 32
        pill.frame = CGRect(x: max(4, min(key.midX - w / 2, bounds.width - w - 4)),
                            y: rowsContainer.frame.minY + 4, width: w, height: h)
        pill.isHidden = false
    }

    private func hideKeyCommandPill() {
        keyCmdFlash?.cancel(); keyCmdFlash = nil
        keyCmdPill?.isHidden = true
    }

    func flashKeyCommandHint(_ text: String) {
        showKeyCommandPill(text)
        let w = DispatchWorkItem { [weak self] in self?.keyCmdPill?.isHidden = true }
        keyCmdFlash?.cancel()
        keyCmdFlash = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: w)
    }
    private var keyCmdFlash: DispatchWorkItem?

    #if DEBUG
    var debugKeyCommandPill: String? { keyCmdPill?.isHidden == false ? keyCmdPill?.text : nil }
    private(set) var debugSwipeUps = 0
    func debugKeyAreaTop() -> CGFloat {
        layoutIfNeeded()
        return rowsContainer.frame.minY
    }
    #endif

    var swipeEnabled = false {
        didSet { if !swipeEnabled, oldValue { cancelSwipeTracking() } }
    }
    var onSwipeBegan: (() -> Void)?
    var onSwipeEnded: ((SwipePath, SwipeCase) -> Void)?

    private var swipeTouchID: ObjectIdentifier?
    private var classifier: GestureClassifier?
    private var swipePath: SwipePath?           // cấp một lần, dùng lại
    private var swipeActive = false
    private var swipeCase: SwipeCase = .lower
    private var lastLetterDownTime: TimeInterval?
    private var trail: SwipeTrailRenderer?      // chỉ tạo khi có cú vuốt đầu; kiểu Tắt ⇒ nil
    private(set) var trailStyle: SwipeTrailStyle = .simple

    private func configureSwipeTrail() {
        trailStyle = SwipeTrailPolicy.current(UserDefaultsProvider.shared,
                                              themeSwipe: themeSettings.effectiveKeyStyle.swipe)
        if trailStyle == .none {
            trail?.settleNow(); trail?.layer.removeFromSuperlayer(); trail = nil
            return
        }
        configureTrailColors()
    }

    private func configureTrailColors() {
        trail?.configure(style: trailStyle, trail: palette.trail, accent: palette.accent.alpha(1), dark: palette.isDark)
    }

    func swipeCommitted() { trail?.commitBurst() }

    private func letterKeyPitch() -> CGFloat? {
        guard letterKeys.count >= 2,
              let q = letterKeys.first(where: { $0.base == "q" })?.button,
              let w = letterKeys.first(where: { $0.base == "w" })?.button else { return nil }
        let d = convert(w.bounds, from: w).midX - convert(q.bounds, from: q).midX
        return d > 1 ? d : nil
    }

    func swipeLayout() -> SwipeLayout? {
        guard plane == .letters, !builtSplit, let kw = letterKeyPitch() else { return nil }
        var m: [Character: (x: Float, y: Float)] = [:]
        for (b, s) in letterKeys {
            guard s.count == 1, let c = s.first else { continue }
            let f = convert(b.bounds, from: b)
            m[c] = (Float(f.midX), Float(f.midY))
        }
        guard m.count == 26 else { return nil }
        return SwipeLayout(keyWidth: Float(kw), centers: m)
    }

    private func startClassifying(_ id: ObjectIdentifier, at p: CGPoint, time: TimeInterval,
                                  key: CGRect, keyWidth kw: CGFloat, since: TimeInterval?) {
        classifier = GestureClassifier(start: p, time: time, startKey: key, keyWidth: kw,
                                       sinceLastLetter: since)
        swipeTouchID = id
        let minD = Float(kw / 5)
        if swipePath?.minDistance != minD { swipePath = SwipePath(minDistance: minD) }
        swipePath?.reset()
        swipePath?.add(x: Float(p.x), y: Float(p.y), t: time)
    }

    private func stopClassifying() {
        classifier = nil
        if !swipeActive { swipeTouchID = nil }
    }

    private func swipeMoved(to raw: CGPoint, time: TimeInterval) -> Bool {
        let p = TouchGeometry.keySelectionPoint(raw)
        swipePath?.add(x: Float(p.x), y: Float(p.y), t: time)
        if swipeActive {
            Self.swipeSound?.move(x: Double(p.x), y: Double(p.y), t: time)   // cùng toạ độ swipePath (begin)
            trail?.add(raw, time)   // hạt (pháo hoa…) vẫn bắn theo từng điểm
            return trail != nil
        }
        guard var c = classifier else { return false }
        if keyCmd?.isCandidate == true { return false }    // vuốt-lên-lệnh còn sống ⇒ chưa quyết vuốt
        let d = c.move(to: p, time: time)
        classifier = c
        switch d {
        case .swipe: beginSwipe(redraw: false); return trail != nil
        case .tap: stopClassifying()
        case .undecided: break
        }
        return false
    }

    private func beginSwipe(redraw: Bool = true) {
        swipeActive = true
        classifier = nil
        if let id = swipeTouchID { commits.disarm(id) }   // chữ đầu hoãn: bỏ, chưa từng chèn
        dropAltHold()
        hideBalloon()
        for b in routedTouches.values { (b as? KeyButton)?.showPressed(false) }   // vuốt: phím đầu thôi sẫm
        if shiftBeforeLastLetter == .on, shift == .off { shift = .on; applyShiftAppearance() }
        swipeCase = shift == .caps ? .upper : (shift == .on ? .capitalized : .lower)
        onSwipeBegan?()
        if let s = Self.swipeSound, let path = swipePath, path.count > 0 {
            s.begin(x: Double(path.xs[0]), y: Double(path.ys[0]), t: path.ts[0])
            for j in 1..<path.count { s.move(x: Double(path.xs[j]), y: Double(path.ys[j]), t: path.ts[j]) }
        }
        guard trailStyle != .none else { return }
        let t = trail ?? SwipeTrailRenderer()
        if trail == nil {
            trail = t
            t.configure(style: trailStyle, trail: palette.trail, accent: palette.accent.alpha(1), dark: palette.isDark)
        }
        if trailStyle.usesKeys {   // Phím sáng theo đường / Ma trận: khung phím chữ (cache) — một lần mỗi cú vuốt
            let g = letterGeometry()
            t.setKeys(g.rects, g.chars, hitDy: TouchGeometry.yOffset)
        }
        t.begin(bounds: bounds)
        layer.addSublayer(t.layer)               // lên trên cùng
        if let path = swipePath {
            for i in 0..<path.count {
                t.add(CGPoint(x: CGFloat(path.xs[i]), y: CGFloat(path.ys[i]) + TouchGeometry.yOffset),
                      path.ts[i])
            }
        }
        if redraw { t.redraw() }
    }

    private func swipeUp(_ id: ObjectIdentifier, at raw: CGPoint, time: TimeInterval) -> Bool {
        guard id == swipeTouchID else { return false }
        guard swipeActive, swipePath != nil else { stopClassifying(); return false }
        let p = TouchGeometry.keySelectionPoint(raw)
        swipePath?.add(x: Float(p.x), y: Float(p.y), t: time, force: true)
        guard let path = swipePath else { return false }
        let sc = swipeCase
        swipeActive = false
        swipeTouchID = nil
        classifier = nil
        trail?.fadeOut(reduceMotion: false)
        if let ss = Self.swipeSound {          // điểm nhấc tay vào đo tốc độ, rồi tiếng nhấc tay (kiểu có)
            ss.move(x: Double(p.x), y: Double(p.y), t: time)
            ss.end(liftAt: time)
        }
        if shift == .on { shift = .off; applyShiftAppearance() }
        #if DEBUG
        debugSwipeUps += 1
        #endif
        onSwipeEnded?(path, sc)
        return true
    }

    private func cancelSwipeTracking() {
        swipeActive = false
        swipeTouchID = nil
        classifier = nil
        trail?.fadeOut(reduceMotion: true)
        Self.swipeSound?.end()
    }

    #if DEBUG
    var debugTrail: SwipeTrailRenderer? { trail }
    #endif

    private func tapped(_ key: Key) {
        snapInteracted = true   // đã gõ ⇒ không còn trạng thái mở đầu, không chụp ảnh lưới phím
        let fx = fxRect
        fxRect = nil
        if handleSearchKey(key) { return }
        onKey(key)
        Wardrobe.earn(); KeystrokeCounter.tick()                  // tắt (mặc định) ⇒ đọc một hằng số
        if let f = beatFlash, Self.isBeatKey(key) { f.kick() }   // Sàn nhảy LED: flash nền ở phím cách; kiểu khác ⇒ nil
        if let fx {
            keyEffects?.emit(key: fx, isReturn: Self.isReturnKey(key))
            spotlight?.light(key: fx)            // Đèn rọi (theme "photoFx":"spotlight"): theme khác ⇒ nil
        }
        rainbow?.poke()                          // Gaming RGB: theme khác ⇒ nil, chỉ đọc một optional
        if let h = hueFill { h.poke(at: fx.map { CGPoint(x: $0.midX, y: $0.midY) }) }   // Ảo giác: nền đổi sắc + gợn sóng
        if let b = buddy {                       // Bạn đồng hành: tắt ⇒ nil, chỉ đọc một optional
            if case .backspace = key { b.deletePressed() } else { b.keyPressed() }
            leftBuddy?.keyPressed()
        }
        if let e = aiEye, let fx { e.keyPressed(at: CGPoint(x: fx.midX, y: fx.midY)) }   // Mắt AI: nhìn về phím vừa bấm
        keyFloat?.poke()                         // Lơ lửng (Lạc trôi / hiệu ứng "float"): khác ⇒ nil
        if let m = mole { m.typed(Self.moleLetter(key), at: CACurrentMediaTime()) }   // Đập chuột: theme khác ⇒ nil
    }

    private(set) var buddy: BuddyView?
    private var buddyTickleZoneMade = false
    private lazy var buddyTickleZone: GuardedStripButton = {
        buddyTickleZoneMade = true
        let v = GuardedStripButton(type: .custom)   // bấm có chủ đích (PressGuard)
        v.owner = self
        v.logName = { "buddy" }
        v.accessibilityLabel = L("Cù bạn đồng hành")
        v.addAction(UIAction { [weak self] _ in
            self?.buddy?.tickle()
            self?.aiEye?.tickle()
            if KeyboardView.customSoundEnabled || KeyboardView.systemClickEnabled { UIDevice.current.playInputClick() }
        }, for: .touchUpInside)
        addSubview(v)
        return v
    }()
    static let buddyZoneWidth: CGFloat = 34
    private var buddyZone: CGFloat {
        buddy == nil && aiEye == nil ? 0 : CGFloat(buddyPlacement.zoneWidth(Double(Self.buddyZoneWidth)))
    }
    private var buddyFigureView: UIView? { buddy ?? aiEye }

    private(set) var aiEye: AIEyeView?

    static func aiEyeFrame(width: CGFloat, strip: CGFloat, rowMid: CGFloat? = nil, placement: BuddyPlacement = .standard,
                           height: CGFloat? = nil, dismiss: CGFloat = 0) -> CGRect {
        let zone = buddyZoneFrame(width: width, strip: strip, placement: placement, dismiss: dismiss)
        let slot = AIEye.slot(strip: Double(strip), rowMid: Double(rowMid ?? strip / 2))
        let s = CGFloat(slot.side)
        let base = BuddyRect(x: Double(min(zone.midX - s / 2, width - s)), y: slot.top, w: Double(s), h: Double(s))
        let f = placement.frame(standard: base, minWidth: Double(s), fullHeight: height.map(Double.init))
        return CGRect(x: f.x, y: f.y, width: f.w, height: f.h)
    }

    func tokenTargetPoint() -> CGPoint {
        if let e = aiEye, !e.isHidden, e.bounds.width > 0 { return e.eyeCenter }
        let f = suggestionBar.frame
        if !suggestionBar.isHidden, f.width > 0, f.height > 0 { return CGPoint(x: f.midX, y: f.midY) }
        return CGPoint(x: bounds.midX, y: bounds.minY + 14)
    }
    private var buddyPlacement = BuddyPlacement.standard

    static let buddyOverlapRatio: CGFloat = 0.65

    static func buddyZoneFrame(width: CGFloat, strip: CGFloat, placement: BuddyPlacement = .standard,
                               dismiss: CGFloat = 0) -> CGRect {
        let w = CGFloat(placement.zoneWidth(Double(buddyZoneWidth)))
        return CGRect(x: width - dismiss - w, y: 0, width: w, height: strip)
    }

    static func buddyFrame(width: CGFloat, strip: CGFloat, placement: BuddyPlacement = .standard,
                           height: CGFloat? = nil, dismiss: CGFloat = 0) -> CGRect {
        let zone = buddyZoneFrame(width: width, strip: strip, dismiss: dismiss)
        let h = (strip * (1 + buddyOverlapRatio)).rounded()
        let w = max(zone.width, h)
        let base = BuddyRect(x: Double(min(zone.midX - w / 2, width - w)), y: 0, w: Double(w), h: Double(h))
        let f = placement.frame(standard: base, minWidth: Double(zone.width), fullHeight: height.map(Double.init))
        return CGRect(x: f.x, y: f.y, width: f.w, height: f.h)
    }

    private(set) var leftBuddy: BuddyView?
    private var leftBuddyInset: CGFloat { leftBuddy == nil ? 0 : buddyZone }

    private func configureLeftBuddy() {
        let on = UserDefaultsProvider.shared?.bool(forKey: "buddyBothSides") ?? false
        guard on, let main = buddy else {
            if leftBuddy != nil { leftBuddy?.halt(); leftBuddy?.removeFromSuperview(); leftBuddy = nil; setNeedsLayout() }
            return
        }
        if let b = leftBuddy, b.character == main.character, b.season == main.season, b.artStyle == main.artStyle {
            b.setBar(palette.buddyBar); return
        }
        leftBuddy?.halt(); leftBuddy?.removeFromSuperview()
        let b = BuddyView(character: main.character, bar: palette.buddyBar, lowPower: main.lowPower,
                          season: main.season, artStyle: main.artStyle, asyncAtlas: true)
        addSubview(b)
        leftBuddy = b
        setNeedsLayout()
    }

    private func layoutLeftBuddy() {
        guard let l = leftBuddy, let r = buddy else { return }
        l.isHidden = r.isHidden
        guard !r.isHidden else { l.halt(); return }
        l.transform = CGAffineTransform(scaleX: -1, y: 1)   // quay mặt vào trong
        l.bounds = r.bounds
        l.center = CGPoint(x: Self.stripZoneWidth + buddyZone / 2, y: r.center.y)
        l.layer.zPosition = 1000
        bringSubviewToFront(l)
    }

    private func configureBuddy() {
        defer { configureLeftBuddy() }
        let c = BuddyPolicy.current(UserDefaultsProvider.shared)
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        if c == .off {
            buddy?.halt(); buddy?.removeFromSuperview(); buddy = nil
            aiEye?.halt(); aiEye?.removeFromSuperview(); aiEye = nil
            if buddyTickleZoneMade { buddyTickleZone.isHidden = true }
            return
        }
        let placementNow = BuddyPlacement.load(UserDefaultsProvider.shared)
        if placementNow != buddyPlacement { buddyPlacement = placementNow; setNeedsLayout() }
        if c == .ai {
            buddy?.halt(); buddy?.removeFromSuperview(); buddy = nil
            if let e = aiEye { e.lowPower = low; return }
            let e = AIEyeView(lowPower: low)
            addSubview(e)
            aiEye = e
            setNeedsLayout()
            return
        }
        aiEye?.halt(); aiEye?.removeFromSuperview(); aiEye = nil
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        let season = BuddySeason.resolve(themeID: themeSettings.effectiveTheme.rawValue,
                                         year: today.year ?? 0, month: today.month ?? 0, day: today.day ?? 0)
        let style = BuddyStyle.load(UserDefaultsProvider.shared, c)
        let stamp = (today.year ?? 0) * 10_000 + (today.month ?? 0) * 100 + (today.day ?? 0)
        let hour = Calendar(identifier: .gregorian).component(.hour, from: Date())
        let part = BuddyClock.part(hour: hour, minute: 0)
        if let b = buddy, b.character == c, b.season == season, b.artStyle == style,
           b.appearanceDay == stamp, (style != .vector || season != nil || b.outfitClockPart == part) {
            b.lowPower = low
            b.setBar(palette.buddyBar)
            return
        }
        buddy?.halt(); buddy?.removeFromSuperview()
        let b = BuddyView(character: c, bar: palette.buddyBar, lowPower: low, season: season, artStyle: style,
                          asyncAtlas: true)
        b.onTimeChanged = { [weak self] in self?.configureBuddy() }
        addSubview(b)
        buddy = b
        setNeedsLayout()
    }

    private func layoutBuddy(stripOpen requested: Bool) {
        TypingBuddyFx.install(in: self)
        defer { layoutLeftBuddy() }
        let stripOpen = requested && plane != .templates   // bảng ☰: không đè thanh chọn trang
        if let e = aiEye { layoutAIEye(e, stripOpen: stripOpen); return }
        guard let b = buddy else { return }
        b.alpha = TypingBuddyFx.replacesBuddy ? 0 : 1
        leftBuddy?.alpha = b.alpha
        let wasHidden = b.isHidden
        let zone = Self.buddyZoneFrame(width: bounds.width, strip: max(rowsTopWanted, openStripNow), placement: buddyPlacement,
                                       dismiss: dismissInset)
        buddyTickleZone.isHidden = !stripOpen
        buddyTickleZone.frame = zone
        bringSubviewToFront(buddyTickleZone)
        let show = stripOpen && bounds.width > 0
        b.isHidden = !show
        guard show else { b.halt(); return }
        if wasHidden { b.tick() }
        let strip = min(max(rowsTopWanted, openStripNow),
                        rowsContainer.frame.height > 0 ? rowsContainer.frame.minY : .greatestFiniteMagnitude)
        let f = Self.buddyFrame(width: bounds.width, strip: strip, placement: buddyPlacement, height: layoutHeight,
                                dismiss: dismissInset)
        if b.frame != f { b.frame = f }
        b.layer.zPosition = 1000   // trên cùng: không bị phím / popup / hiệu ứng đè hay chèn
        bringSubviewToFront(b)
    }

    private func layoutAIEye(_ e: AIEyeView, stripOpen: Bool) {
        let zone = Self.buddyZoneFrame(width: bounds.width, strip: max(rowsTopWanted, openStripNow), placement: buddyPlacement,
                                       dismiss: dismissInset)
        buddyTickleZone.isHidden = !stripOpen
        buddyTickleZone.frame = zone
        bringSubviewToFront(buddyTickleZone)
        let show = stripOpen && bounds.width > 0
        e.isHidden = !show
        guard show else { e.halt(); return }
        let strip = min(max(rowsTopWanted, openStripNow),
                        rowsContainer.frame.height > 0 ? rowsContainer.frame.minY : .greatestFiniteMagnitude)
        let bar = suggestionBar.frame
        let row = bar.height > 0 ? (y: bar.minY, h: bar.height) : suggestionRowSpan()
        let f = Self.aiEyeFrame(width: bounds.width, strip: strip, rowMid: row.y + row.h / 2, placement: buddyPlacement,
                                height: layoutHeight, dismiss: dismissInset)
        if e.frame != f { e.frame = f }
        e.layer.zPosition = 1000   // trên cùng như nhân vật (token bay VÀO mắt: lớp hiệu ứng ở dưới)
        bringSubviewToFront(e)
    }

    private(set) var mole: MoleOverlayView?
    var moleWordPrefix: (() -> String)?

    @inline(__always) static func moleLetter(_ key: Key) -> Character? {
        guard case .letter(let c) = key, let a = c.asciiValue else { return nil }
        if a >= 65 && a <= 90 { return Character(Unicode.Scalar(a + 32)) }
        return a >= 97 && a <= 122 ? c : nil
    }

    private func configureMole() {
        let on = MolePolicy.active(game: themeSettings.effectiveKeyStyle.game,
                                   plus: PlusGate.isUnlocked(.premiumThemes),
                                   lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                   voiceOver: UIAccessibility.isVoiceOverRunning)
        KeySound.shared.setSqueakEnabled(on)
        guard on else {
            mole?.halt(); mole?.removeFromSuperview(); mole = nil
            return
        }
        let v = mole ?? MoleOverlayView()
        if v.superview !== self {
            addSubview(v)
            v.layer.zPosition = 6                 // trên phím + hiệu ứng (5), dưới ô phóng to (10)
        }
        v.shareCoordinateSpace(with: self)
        v.keyFrame = { [weak self, weak v] c in
            guard let self, let v, self.lettersLike, !self.rowsContainer.isHidden,
                  let b = self.letterKeys.first(where: { $0.base.count == 1 && $0.base.first == c })?.button,
                  !b.isHidden, b.bounds.width > 0, b.window != nil || self.window == nil else { return nil }
            return (b.convert(b.bounds, to: v), b.layer.cornerRadius)
        }
        v.context = { [weak self] in
            guard let self else { return ("", []) }
            let set = self.lastShownSet
            var words: [String] = []
            for w in [set?.word, set?.word2].compactMap({ $0 }) { words.append(w) }
            words += set?.moreWords ?? []
            words += set?.nextWords ?? []
            return (self.moleWordPrefix?() ?? "", words)
        }
        mole = v
    }

    #if DEBUG
    func debugMoleKeyFrame(_ c: Character) -> CGRect? { mole?.keyFrame?(c)?.rect }
    #endif

    private(set) var spotlight: SpotlightView?

    private func configureSpotlight() {
        let on = SpotlightPolicy.active(photoFx: themeSettings.effectiveKeyStyle.photoFx,
                                        plus: PlusGate.isUnlocked(.premiumThemes),
                                        lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        guard on else {
            spotlight?.halt(); spotlight?.removeFromSuperview(); spotlight = nil
            return
        }
        let v = spotlight ?? SpotlightView()
        if v.superview !== self {
            if wallpaperDim.superview === self { insertSubview(v, aboveSubview: wallpaperDim) }
            else { insertSubview(v, belowSubview: rowsContainer) }
        }
        v.shareCoordinateSpace(with: self)
        v.setCornerRadius(wallpaperView.layer.cornerRadius)
        v.dancer = NightDancer.character(BuddyCharacter.load(UserDefaultsProvider.shared))
        v.setPhoto(wallpaperActive ? wallpaperView.image?.cgImage : nil)
        spotlight = v
    }

    private(set) var rainbow: RainbowBorderView?

    private func configureRainbow() {
        configureHueFill()
        guard palette.rainbowBorder || palette.auroraBorder || palette.hueFlow else {
            rainbow?.halt(); rainbow?.removeFromSuperview(); rainbow = nil
            return
        }
        let kind: RainbowBorderView.Kind = palette.auroraBorder ? .aurora : palette.hueFlow ? .hueflowBorder : .rainbow
        if let r = rainbow, r.kind != kind || r.auroraColors != (kind == .aurora ? palette.auroraColors : nil) {
            r.halt(); r.removeFromSuperview(); rainbow = nil
        }
        let v = rainbow ?? RainbowBorderView(kind: kind, colors: palette.auroraColors)
        if v.superview !== self {
            v.frame = bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            insertSubview(v, aboveSubview: rowsContainer)
        }
        rainbow = v
        layoutRainbow()
    }

    private(set) var hueFill: RainbowBorderView?
    private func configureHueFill() {
        guard palette.hueFlow, !wallpaperActive else { hueFill?.halt(); hueFill?.removeFromSuperview(); hueFill = nil; return }
        let v = hueFill ?? RainbowBorderView(kind: .hueflowFill)
        if v.superview !== self {
            v.frame = bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            insertSubview(v, belowSubview: rowsContainer)
        }
        hueFill = v
    }

    private func layoutRainbow() {
        if let h = hueFill, h.frame != bounds { h.frame = bounds }
        guard let v = rainbow else { return }
        if v.frame != bounds { v.frame = bounds }
        var frames: [CGRect] = [], radii: [CGFloat] = []
        if snapState == .showing {
            for o in snapOutlines { frames.append(rowsContainer.convert(o.rect, to: v)); radii.append(o.radius) }
        } else if !rowsContainer.isHidden {
            rowsContainer.layoutIfNeeded()
            for row in rowsContainer.arrangedSubviews where !row.isHidden { row.layoutIfNeeded() }
            func walk(_ x: UIView) {
                if let b = x as? KeyButton {
                    if !b.isHidden, b.bounds.width > 0 { frames.append(b.convert(b.bounds, to: v)); radii.append(b.layer.cornerRadius) }
                } else { x.subviews.forEach(walk) }
            }
            walk(rowsContainer)
        }
        v.setKeys(frames, radii: radii)
    }

    private(set) var keyEffects: KeyEffectOverlay?
    private var fxRect: CGRect?
    @inline(__always) private func fxMark(_ v: UIView) {
        guard keyEffects != nil || aiEye != nil || spotlight != nil || hueFill != nil else { return }
        fxRect = convert(v.bounds, from: v)
        if let o = keyEffects, o.effect == .keyglow {
            let b = v as? KeyButton
            o.markGlowGlyph(b?.currentTitle, font: b?.titleFont)
        }
    }
    private func syncKeyEffectsSpace() {
        beatFlash?.shareCoordinateSpace(with: self)
        guard let o = keyEffects else { return }
        KeyEffectOverlay.match(o, to: self)
    }

    private(set) var beatFlash: BeatFlashView?
    static func isBeatKey(_ k: Key) -> Bool {
        switch k {
        case .space, .doubleSpacePeriod: return true
        default: return false
        }
    }
    static func isReturnKey(_ k: Key) -> Bool {
        switch k {
        case .newline, .lineBreak: return true
        default: return false
        }
    }
    private func configureBeatFlash(_ on: Bool) {
        guard on else {
            beatFlash?.halt(); beatFlash?.removeFromSuperview(); beatFlash = nil
            keyEffects?.flashGate = nil
            return
        }
        let v = beatFlash ?? BeatFlashView()
        if let i = subviews.firstIndex(of: v), let k = subviews.firstIndex(of: rowsContainer), i == k - 1 {
        } else {
            v.removeFromSuperview()
            insertSubview(v, belowSubview: rowsContainer)
        }
        v.shareCoordinateSpace(with: self)
        beatFlash = v
        keyEffects?.flashGate = v.gate   // nháy cả bàn phím dùng chung cổng ≤ 3 lần / giây
    }
    private func configureKeyEffects() {
        keyEffects = KeyEffectOverlay.install(KeyEffectPolicy.current(UserDefaultsProvider.shared),
                                              color: palette.accent.alpha(1).ui, keyFill: palette.keyFill.ui,
                                              dark: palette.isDark, in: self, keys: rowsContainer, existing: keyEffects,
                                              themeFx: ThemeFxPolicy.current(themeSettings.effectiveSpec))
        if keyEffects == nil { fxRect = nil }
        let spaceAnchored = keyEffects?.effect == .laser || keyEffects?.effect == .merit
        keyEffects?.laserOrigin = spaceAnchored ? { [weak self] in self?.spaceBarFrame() } : nil
        keyEffects?.meritStore = keyEffects?.effect == .merit ? MeritStore.defaults(UserDefaultsProvider.shared) : nil
        keyEffects?.tokenTarget = keyEffects?.effect == .tokens ? { [weak self] in self?.tokenTargetPoint() } : nil
        let sea = keyEffects?.effect == .sea
        let goal = keyEffects?.effect == .goal
        KeySound.shared.setEventSound(sea ? .surf : goal ? .cheer : nil)
        keyEffects?.onSeaWave = sea ? { Self.seaSurf(size: $0) } : nil
        keyEffects?.onThemeEvent = goal ? { Self.goalCheer() } : nil
        keyEffects?.themeDefaults = keyEffects?.effect == .fishfeed ? UserDefaultsProvider.shared : nil
        configureBeatFlash(keyEffects?.effect == .dancefloor)
        if keyEffects?.effect == .constellation { keyEffects?.zodiacSign = themeSettings.variantChoice.zodiac }
        if keyEffects?.effect == .rainbowburst { keyEffects?.prideFlag = themeSettings.variantChoice.pride }
        syncKeyEffectsSpace()
        layoutStringGaps()
        configureKeyFloat()
    }

    private(set) var keyFloat: KeyFloat?
    private func configureKeyFloat() {
        let on = FloatPolicy.active(effect: keyEffects?.effect ?? .none,
                                    keyMotion: themeSettings.effectiveKeyStyle.keyMotion,
                                    plus: PlusGate.isUnlocked(.premiumThemes),
                                    lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        if on {
            if keyFloat == nil { keyFloat = KeyFloat(target: rowsContainer) { $0 is KeyButton } }
        } else {
            keyFloat?.halt(); keyFloat = nil
        }
    }

    #if DEBUG
    nonisolated(unsafe) static var debugSurfs = 0
    #endif
    static func seaSurf(size: Double) {
        guard SeaFx.shouldSurf(customSound: customSoundEnabled) else { return }
        #if DEBUG
        debugSurfs += 1
        #endif
        KeySound.shared.playSurf(volume: Float(SeaFx.surfVolume(size: size)))
    }

    #if DEBUG
    nonisolated(unsafe) static var debugCheers = 0
    #endif
    static func goalCheer() {
        guard customSoundEnabled else { return }
        #if DEBUG
        debugCheers += 1
        #endif
        KeySound.shared.playSurf(volume: Float(KeySoundSynth.cheerVolume))
    }

    private func spaceBarFrame() -> CGRect? {
        guard let s = spaceBar, s.window != nil, !s.isHidden, s.bounds.width > 0 else { return nil }
        return convert(s.bounds, from: s)
    }

    #if DEBUG
    func debugCycleThroughNumbers() {
        plane = .numbers; rebuild()
        plane = .letters; rebuild()
    }
    func debugTapBurger() { toggleTemplates() }
    func debugCycleThroughTemplates() {
        plane = .templates; rebuild(); layoutIfNeeded()
        plane = .letters; rebuild()
    }
    @discardableResult
    func debugBackspaceSwipe(from x0: CGFloat, through xs: [CGFloat]) -> String? {
        onBackspaceTouchDown?()
        backspaceSwipeBegan(x: x0)
        tapped(.backspace)
        for x in xs { backspaceSwipeMoved(x: x) }
        let label = wordSwipePill?.isHidden == false ? wordSwipePill?.text : nil
        backspaceSwipeEnded()
        return label
    }
    func debugSlotControl(_ i: Int) -> UIControl { slotButtons[i] }
    func debugSlotTitles() -> [String?] {
        zip(slotButtons, suggestionBar.labels).prefix(suggestionBar.shownCells).map { $0.isHidden ? nil : $1.text }
    }
    func debugSlotPayloads() -> [String?] {
        slotButtons.prefix(suggestionBar.shownCells).map { $0.isHidden ? nil : $0.payload }
    }
    func debugSuggestionGeometry() -> (cells: [CGRect], dividers: [CGRect],
                                        visibleTitles: [CGRect], pasteCard: CGRect?) {
        layoutIfNeeded()
        let cells = suggestionBar.cellFrames.map { convert($0, from: suggestionBar) }
        let divs = slotDividers.prefix(max(suggestionBar.shownCells - 1, 0)).map { convert($0.bounds, from: $0) }
        let barShown = !suggestionBar.isHidden && suggestionBar.alpha > 0
        var titles: [CGRect] = []
        let shown = Array(zip(slotButtons, suggestionBar.labels.map { $0 as UILabel? }))
            + Array(zip(emojiButtons, emojiButtons.map(\.titleLabel)))
        for (b, l) in shown where barShown && !b.isHidden && !(l?.text ?? "").isEmpty {
            b.layoutIfNeeded()
            if let l { titles.append(convert(l.bounds, from: l)) }
        }
        for (i, b) in emojiButtons.enumerated() where barShown && !b.isHidden {
            if let v = suggestionBar.emojiImages[i], !v.isHidden, v.image != nil { titles.append(convert(v.bounds, from: v)) }
        }
        let card = pasteCardMade && pasteCard.superview != nil && !pasteCard.isHidden ? pasteCard.frame : nil
        return (cells, divs, titles, card)
    }
    func debugStripLayout() -> (bar: CGRect, clip: CGRect?, cells: [CGRect],
                                slots: [CGRect], dividers: [CGRect]) {
        layoutIfNeeded()
        let clip: CGRect? = clipZoneMade && !clipZone.isHidden ? clipZone.frame : nil
        return (suggestionBar.frame, clip,
                suggestionBar.cellFrames.map { convert($0, from: suggestionBar) },
                slotButtons.filter { !$0.isHidden }.map { convert($0.bounds, from: $0) },
                slotDividers.filter { !$0.isHidden }.map { convert($0.bounds, from: $0) })
    }
    func debugBarVerticalCenters() -> (bar: CGFloat, icons: [String: CGFloat], capTop: CGFloat) {
        layoutIfNeeded()
        func mid(_ b: UIButton) -> CGFloat { b.frame.minY + b.bounds.inset(by: b.contentEdgeInsets).midY }
        var icons: [String: CGFloat] = [:]
        if burgerZoneMade, !burgerZone.isHidden { icons["burger"] = mid(burgerZone) }
        if clipZoneMade, !clipZone.isHidden { icons["clip"] = mid(clipZone) }
        if emojiZoneMade, !emojiZone.isHidden { icons["emoji"] = mid(emojiZone) }
        return (suggestionBar.frame.midY, icons, rowsContainer.frame.minY + rowSpec.gap)
    }
    func debugRefreshChrome() { updateSuggestionChrome() }
    func debugTrackpadDrag(_ pts: [(x: CGFloat, y: CGFloat, t: CFTimeInterval)],
                           frameEvery: Int = 2, coalesce: Bool = true) {
        guard let first = pts.first else { return }
        trackpadBegan(CGPoint(x: first.x, y: first.y), t: first.t)
        for (i, e) in pts.dropFirst().enumerated() {
            trackpadMoved(CGPoint(x: e.x, y: e.y), t: e.t)
            if !coalesce || (i + 1) % max(frameEvery, 1) == 0 { trackpadFrame() }
        }
        trackpadEnded()
    }
    var debugTrackpadDimmed: Bool { trackpadDimmed }
    func debugTrackpadBegin() { trackpadBegan(.zero, t: CACurrentMediaTime()) }
    func debugTrackpadEnd() { trackpadEnded() }
    func debugSetKeyPreview(_ on: Bool) { keyPreviewEnabled = on }
    func debugShowEmojiPlane() { plane = .emoji; rebuild() }
    func debugEmojiABC() {
        (rowsContainer.arrangedSubviews.first { $0 is EmojiPlane } as? EmojiPlane)?.onABC?()
    }
    var debugEmojiKeyFrame: CGRect? { debugControl("Emoji").map { convert($0.bounds, from: $0) } }
    var debugBalloonVisible: Bool { balloonMade && !balloon.isHidden && balloon.superview?.superview != nil }
    @discardableResult
    func debugTouch(from p0: CGPoint, through points: [CGPoint], dt: TimeInterval = 0.016,
                    start t0: TimeInterval, coalesced: Int = 1) -> Bool {
        let token = NSObject()
        let id = ObjectIdentifier(token)
        routeDown(id, at: p0, time: t0, batch: 1)
        var t = t0
        var swiped = false
        let n = max(coalesced, 1)
        for start in stride(from: 0, to: points.count, by: n) {
            let chunk = points[start..<min(start + n, points.count)]
            var samples: [(CGPoint, TimeInterval)] = []
            for p in chunk { t += dt; samples.append((p, t)) }
            if keyCmdTouchID == id, let last = chunk.last { keyCommandMoved(to: last) }
            if swipeTouchID == id { swipeMovedBatch(samples) }
            if swipeActive { swiped = true }
        }
        let ups = debugSwipeUps
        routeUp(id, at: points.last ?? p0, time: t, cancelled: false)
        withExtendedLifetime(token) {}
        return swiped || debugSwipeUps != ups   // vuốt có thể được quyết lúc nhấc (vuốt-lên-lệnh)
    }
    @discardableResult
    func debugHold(_ s: String, drift: CGFloat = 0, fire: Bool = true, secondTouch: String? = nil) -> Bool {
        guard let f = debugLetterFrame(s) else { return false }
        let token = NSObject(), id = ObjectIdentifier(token)
        let c = CGPoint(x: f.midX, y: f.midY)
        routeDown(id, at: c, time: 1, batch: 1)
        let armed = altHold != nil
        if drift > 0, let h = altHold, h.id == id, altHold?.hold.move(to: CGPoint(x: c.x + drift, y: c.y)) == true {
            dropAltHold()
        }
        if fire { altTimer?.cancel(); fireAltHold() }
        if let s2 = secondTouch, let f2 = debugLetterFrame(s2) {
            let t2 = NSObject(), id2 = ObjectIdentifier(t2)
            routeDown(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.1, batch: 1)
            routeUp(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.2, cancelled: false)
            withExtendedLifetime(t2) {}
        }
        routeUp(id, at: CGPoint(x: c.x + drift, y: c.y), time: 2, cancelled: false)
        withExtendedLifetime(token) {}
        return armed
    }
    func debugFlickDown(_ s: String, dx: CGFloat = 0, dy: CGFloat) {
        guard let f = debugLetterFrame(s) else { return }
        let token = NSObject(), id = ObjectIdentifier(token)
        let c = CGPoint(x: f.midX, y: f.midY)
        routeDown(id, at: c, time: 1, batch: 1)
        if let h = altHold, h.id == id, altHold?.hold.move(to: CGPoint(x: c.x + dx, y: c.y + dy)) == true {
            dropAltHold()
        }
        routeUp(id, at: CGPoint(x: c.x + dx, y: c.y + dy), time: 1.15, cancelled: false)
        withExtendedLifetime(token) {}
    }
    @discardableResult
    func debugCommaHold(fire: Bool = true, secondTouch: String? = nil, secondBeforeFire: Bool = false) -> Bool {
        guard let b = debugCommaButton else { return false }
        b.sendActions(for: .touchDown)
        let armed = commaTimer != nil
        func second() {
            guard let s2 = secondTouch, let f2 = debugLetterFrame(s2) else { return }
            let t2 = NSObject(), id2 = ObjectIdentifier(t2)
            routeDown(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.1, batch: 1)
            routeUp(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.2, cancelled: false)
            withExtendedLifetime(t2) {}
        }
        if secondBeforeFire { second() }
        if fire, armed { commaTimer?.cancel(); fireCommaHold(b, alt: spaceSideKey.holdAlt ?? KeyAlternates.commaAlt) }   // như timer bắn
        if !secondBeforeFire { second() }
        b.sendActions(for: .touchUpInside)
        return armed
    }
    @discardableResult
    func debugDomainHold(_ title: String, fire: Bool = true, dx: CGFloat = 0, dy: CGFloat = 0,
                         secondTouch: String? = nil, keepOpen: Bool = false) -> Bool {
        guard let b = debugButton(title) else { return false }
        let key = convert(b.bounds, from: b)
        domainLastPoint = CGPoint(x: key.midX, y: key.midY)
        b.sendActions(for: .touchDown)
        let armed = domainTimer != nil
        if fire, armed {
            domainTimer?.cancel()
            let tlds = DomainPopup.choices(kind: inputKind, key: title, lettersPlane: plane == .letters)
            if tlds.isEmpty {
                fireDomainHold(b, choices: KeyVariants.variants(
                    for: title, symbolPlane: plane == .numbers || plane == .symbols,
                    numericField: inputKind == .number), variants: true)
            } else {
                fireDomainHold(b, choices: tlds)
            }
        }
        if dx != 0 || dy != 0 { domainMoved(to: CGPoint(x: key.midX + dx, y: key.midY + dy)) }
        if let s2 = secondTouch, let f2 = debugLetterFrame(s2) {
            let t2 = NSObject(), id2 = ObjectIdentifier(t2)
            routeDown(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.1, batch: 1)
            routeUp(id2, at: CGPoint(x: f2.midX, y: f2.midY), time: 1.2, cancelled: false)
            withExtendedLifetime(t2) {}
        }
        if !keepOpen { b.sendActions(for: .touchUpInside) }
        return armed
    }
    #if DEBUG
    @discardableResult
    func debugTapPlaneKey() -> Bool {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.accessibilityLabel == L("Số") || b.accessibilityLabel == L("Chữ") { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        guard let b = find(rowsContainer) else { return false }
        b.sendActions(for: .touchDown)
        b.sendActions(for: .touchUpInside)
        return true
    }
    func debugPressPlaneKeyDownOnly() -> Bool {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.accessibilityLabel == L("Số") || b.accessibilityLabel == L("Chữ") { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        guard let b = find(rowsContainer) else { return false }
        b.sendActions(for: .touchDown)
        return true
    }
    var debugCarriedPressActive: Bool { carriedPress != nil }
    var debugCarriedPressShown: Bool { carriedPress?.pressShown ?? false }
    #endif
    private func debugButton(_ title: String) -> KeyButton? {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.currentTitle == title { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        return find(rowsContainer)
    }
    func debugPunctFlick(_ title: String, dx: CGFloat, dy: CGFloat) {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.currentTitle == title { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        guard let b = find(rowsContainer) else { return }
        b.sendActions(for: .touchDown)
        let c = convert(b.bounds, from: b)
        punctFlickStart = (ObjectIdentifier(b), CGPoint(x: c.midX, y: c.midY))
        punctFlickMoved(b, to: CGPoint(x: c.midX + dx, y: c.midY + dy))
        b.sendActions(for: .touchUpOutside)
    }
    private var debugCommaButton: KeyButton? {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.currentTitle == (spaceSideKey.char ?? ",") { return b }
            for s in v.subviews { if let b = find(s) { return b } }
            return nil
        }
        return find(rowsContainer)
    }
    var debugCommaHint: String? {
        guard let b = debugCommaButton else { return nil }
        return b.subviews.compactMap { ($0 as? UILabel) }.first { $0 !== b.titleLabel }?.text
    }
    func debugAltHint(_ s: String) -> String? {
        guard let b = letterKeys.first(where: { $0.base == s })?.button else { return nil }
        return b.subviews.compactMap { ($0 as? UILabel) }.first { $0 !== b.titleLabel }?.text
    }
    func debugEmojiSearch(_ keys: [Key], settle: Bool = true) -> (query: String, results: [String]) {
        emojiSearch.clear()
        plane = .emojiSearch; rebuild()
        for k in keys { tapped(k) }
        if settle, plane == .emojiSearch { refreshSearchBar(now: true) }   // không chờ nhịp gộp
        return (emojiSearch.query, searchBar?.shownResults ?? [])
    }
    func debugEmojiSearchType(_ keys: [Key]) { for k in keys { tapped(k) } }
    func debugEmojiSearchSettle() { refreshSearchBar(now: true) }
    var debugEmojiSearchBar: EmojiSearchBar? { searchBar }
    var debugEmojiSearchQueryShown: String { emojiSearch.query }
    var debugInEmojiSearch: Bool { plane == .emojiSearch }
    var debugScreenSize: CGSize? { didSet { phoneFormCache = nil; lastLayoutWidth = -1; setNeedsLayout() } }
    func debugSetSafeBottom(_ v: CGFloat) {
        debugSafeOverride = v
        syncSafeBottom()
    }
    private(set) var debugSafeOverride: CGFloat?
    var debugRowStacks: [KeyRow] {
        var out: [KeyRow] = []
        func walk(_ v: UIView, depth: Int) {
            guard depth < 4 else { return }
            for c in v.subviews { if let st = c as? KeyRow { out.append(st) }; walk(c, depth: depth + 1) }
        }
        walk(rowsContainer, depth: 0)
        return out
    }
    func debugSetSplit(_ on: Bool) { splitSetting = on; rebuild() }
    var debugIsSplit: Bool { builtSplit }
    var debugLetterKeyCount: Int { letterKeys.count }
    var debugOneHandActive: Bool { oneHandActive }
    func debugRowFrames() -> [CGRect] {
        rowsContainer.arrangedSubviews.map { convert($0.bounds, from: $0) }
    }
    func debugSetPlane(numbers: Bool) {
        plane = numbers ? .numbers : .letters; rebuild()
    }
    func debugSpaceMark() -> String? {
        if let c = spaceCode, c.superview != nil { return c.text }
        if let l = spaceLogo, l.superview != nil { return "logo" }
        return nil
    }
    func debugKeyButton(_ title: String) -> KeyButton? {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, !b.isSpecial, b.currentTitle == title { return b }
            for s in v.subviews { if let r = find(s) { return r } }
            return nil
        }
        return rowsContainer.arrangedSubviews.lazy.compactMap(find).first
    }
    func debugAllKeyButtons() -> [KeyButton] {
        var out: [KeyButton] = []
        func walk(_ v: UIView) {
            if let b = v as? KeyButton { out.append(b); return }
            v.subviews.forEach(walk)
        }
        walk(rowsContainer)
        return out
    }
    func debugKeyColors(_ b: KeyButton) -> (current: UIColor?, normal: UIColor?, pressed: UIColor?) {
        let k = b as? KeyButton
        return (b.backgroundColor, k?.normalBackground, k?.pressedBackground)
    }
    func debugSkinContents(_ b: KeyButton) -> AnyObject? {
        (b as? KeyButton)?.debugSkinLayer?.contents as AnyObject?
    }
    func debugSkinLayer(_ b: KeyButton) -> CALayer? { (b as? KeyButton)?.debugSkinLayer }
    func debugPress(_ b: KeyButton, _ on: Bool) {
        guard let k = b as? KeyButton else { return }
        if on { k.press() } else { k.showPressed(false) }
    }
    func debugPressedKeys() -> [KeyButton] {
        var out: [KeyButton] = []
        func walk(_ v: UIView) {
            if let b = v as? KeyButton, b.pressShown, b.backgroundColor == b.pressedBackground { out.append(b) }
            v.subviews.forEach(walk)
        }
        walk(rowsContainer)
        return out
    }
    func debugReleasePending(_ b: KeyButton) -> Bool { (b as? KeyButton)?.releasePending ?? false }
    func debugLetterButton(_ s: String) -> KeyButton? { letterKeys.first { $0.base == s }?.button }
    var debugBalloonFrame: CGRect? { debugBalloonVisible ? balloon.frame : nil }
    func debugRailFrames() -> [CGRect] {
        railButtons.filter { !$0.isHidden }.map { $0.frame }
    }
    func debugTapRail(_ i: Int) {
        railButtons[i].sendActions(for: .touchUpInside)
    }
    func debugHoldBurger() { toggleOneHandFromKeyboard() }
    func debugHitTest(_ p: CGPoint, time: TimeInterval) -> UIView? {
        routedHitTest(p, with: nil, time: time)
    }
    func debugRouteDown(_ id: ObjectIdentifier, at p: CGPoint, time: TimeInterval) {
        routeDown(id, at: p, time: time, batch: 1)
    }
    func debugRouteUp(_ id: ObjectIdentifier, at p: CGPoint, time: TimeInterval) {
        routeUp(id, at: p, time: time, cancelled: false)
    }
    @discardableResult
    func debugPlaneSlideBegin() -> Bool {
        func find(_ v: UIView) -> KeyButton? {
            if let b = v as? KeyButton, b.isSpecial, b.currentTitle == "123" { return b }
            for s in v.subviews { if let r = find(s) { return r } }
            return nil
        }
        guard let b = rowsContainer.arrangedSubviews.lazy.compactMap(find).first else { return false }
        b.sendActions(for: .touchDown)
        guard plane == .numbers else { return false }
        startPlaneSlide(touch: nil)
        return true
    }
    func debugPlaneSlideMove(to p: CGPoint) { planeSlideMove(to: p) }
    func debugPlaneSlideLift(at p: CGPoint, cancelled: Bool = false) { endPlaneSlide(at: p, cancelled: cancelled) }
    func debugPlaneSlideSecondTouch() { if planeSlide != nil { planeSlideSecondTouch() } }
    var debugPlaneSlideActive: Bool { planeSlide != nil }
    var debugPlaneSlideOver: String? { planeSlide?.over?.slideInsert }
    func debugRouteCancel(_ id: ObjectIdentifier, at p: CGPoint, time: TimeInterval) {
        routeUp(id, at: p, time: time, cancelled: true)
    }
    @discardableResult
    func debugRouteMove(_ id: ObjectIdentifier, through points: [CGPoint], dt: TimeInterval = 0.016,
                        start t0: TimeInterval) -> Bool {
        var t = t0
        for p in points {
            t += dt
            if keyCmdTouchID == id { keyCommandMoved(to: p) }
            if swipeTouchID == id { swipeMovedBatch([(p, t)]) }
        }
        return swipeActive && swipeTouchID == id
    }
    func benchTap(at p: CGPoint, time: TimeInterval) {
        _ = hitTest(p, with: nil)
        let token = NSObject()
        let id = ObjectIdentifier(token)
        routeDown(id, at: p, time: time, batch: 1)
        routeUp(id, at: p, time: time + 0.06, cancelled: false)
        withExtendedLifetime(token) {}
    }
    func benchSpace() {
        Self.clickModifier()
        tapped(.space)
    }
    func debugRowLabels() -> [[String]] {
        rowsContainer.arrangedSubviews.map { r in
            ((r as? KeyRow)?.arrangedSubviews ?? (r as? UIStackView)?.arrangedSubviews ?? []).map { v in
                guard let b = v as? KeyButton else { return "␣" }
                if b.isSpecial || (b.currentTitle ?? "").isEmpty {
                    if let t = b.currentTitle, !t.isEmpty, b.accessibilityLabel == nil { return t }
                    return b.accessibilityLabel ?? b.currentTitle ?? "?"
                }
                return b.currentTitle ?? "?"
            }
        }
    }
    func debugPadHint(_ title: String) -> String? {
        (debugKeyButton(title) as? KeyButton)?.padHint?.text
    }
    func debugPadAlternate(_ title: String) {
        guard let b = debugKeyButton(title) as? KeyButton else { return }
        b.sendActions(for: .touchDown)
        choosePadAlt(b)
        b.sendActions(for: .touchUpInside)
    }
    func debugChoosePadAlt(_ c: UIControl) { if let b = c as? KeyButton { choosePadAlt(b) } }
    func debugPadAltArmsOnTouchDown(_ title: String) -> Bool {
        guard let b = debugKeyButton(title) as? KeyButton else { return false }
        b.sendActions(for: .touchDown)
        let armed = b.padAltTimer != nil
        b.sendActions(for: .touchCancel)
        return armed
    }
    func debugControl(_ label: String) -> UIControl? {
        func find(_ v: UIView) -> UIControl? {
            if let c = v as? UIControl, c.accessibilityLabel == label { return c }
            for s in v.subviews { if let r = find(s) { return r } }
            return nil
        }
        return find(rowsContainer)
    }
    var debugPlaneName: String { "\(plane)" }
    func debugKeypadKey(_ label: String) -> UIControl? {
        guard plane == .keypad else { return nil }
        for row in rowsContainer.arrangedSubviews {
            for c in rowControls(row) {
                if c.accessibilityLabel == label || (c as? KeyButton)?.currentTitle == label { return c }
            }
        }
        return nil
    }
    func debugKeypadLetters(_ d: String) -> String {
        guard let b = debugKeypadKey(d) else { return "" }
        let ls = (b.subviews.first { $0 is UIStackView } as? UIStackView)?.arrangedSubviews
            .compactMap { $0 as? UILabel } ?? []
        guard ls.count == 2, !ls[1].isHidden else { return "" }
        return ls[1].text ?? ""
    }
    func debugKeypadHold(_ label: String) {
        guard let b = debugKeypadKey(label) as? KeyButton else { return }
        let key = convert(b.bounds, from: b)
        domainLastPoint = CGPoint(x: key.midX, y: key.midY)
        b.sendActions(for: .touchDown)
        domainTimer?.cancel()
        fireDomainHold(b, choices: NumericKeypad.holdChoices(for: label, style: keypadStyle ?? .digits),
                       variants: true)
        b.sendActions(for: .touchUpInside)
    }
    var debugShiftOn: Bool { shift != .off }
    var debugShiftCaps: Bool { shift == .caps }
    var debugClipboardZone: (frame: CGRect, bottom: CGFloat)? {
        clipZoneMade && !clipZone.isHidden ? (clipZone.frame, clipTargetBottom) : nil
    }
    enum DebugStripButton { case clip, menu, emoji, dismiss, buddy }
    private func debugStripButton(_ w: DebugStripButton) -> GuardedStripButton? {
        switch w {
        case .clip: return clipZoneMade && !clipZone.isHidden ? clipZone : nil
        case .menu: return burgerZoneMade && !burgerZone.isHidden ? burgerZone : nil
        case .emoji: return emojiZoneMade && !emojiZone.isHidden ? emojiZone : nil
        case .dismiss: return dismissZoneMade && !dismissZone.isHidden ? dismissZone : nil
        case .buddy: return buddyTickleZoneMade && !buddyTickleZone.isHidden ? buddyTickleZone : nil
        }
    }
    func debugStripControl(_ w: DebugStripButton) -> UIControl? { debugStripButton(w) }
    @discardableResult
    func debugStripPressBegan(_ w: DebugStripButton, down: CGPoint? = nil, at t0: TimeInterval, size: Double = 0) -> Bool {
        debugLastStripVerdict = nil
        guard let b = debugStripButton(w) else { return false }
        let d = down ?? CGPoint(x: b.frame.midX, y: b.frame.midY)
        guard routedHitTest(d, with: nil, time: t0) === b else {
            if debugLastStripVerdict == nil { debugLastStripVerdict = .outside }
            return false
        }
        stripPressBegan(b, at: d, time: t0, size: size, source: .finger)
        return true
    }
    @discardableResult
    func debugStripPressEnded(_ w: DebugStripButton, via: CGPoint? = nil, up: CGPoint? = nil, at t1: TimeInterval,
                              size: Double = 0) -> Bool {
        guard let b = debugStripButton(w), let c = b.press else { return false }
        debugLastStripVerdict = nil
        if let via { stripPressMoved(b, to: via, size: size) }
        if let up { stripPressMoved(b, to: up, size: size) }
        stripPressEnded(b, at: up ?? c.down, time: t1, size: size)
        return debugLastStripVerdict == .accepted
    }
    @discardableResult
    func debugStripPress(_ w: DebugStripButton, down: CGPoint? = nil, at t0: TimeInterval, via: CGPoint? = nil,
                         up: CGPoint? = nil, at t1: TimeInterval, size: Double = 0) -> Bool {
        guard debugStripPressBegan(w, down: down, at: t0, size: size) else { return false }
        return debugStripPressEnded(w, via: via, up: up, at: t1, size: size)
    }
    func debugStripHoldFired(_ w: DebugStripButton) {
        switch w {
        case .menu: burgerHoldBegan()
        case .emoji: stripButtonHoldBegan()
        default: break
        }
    }
    @discardableResult
    func debugClipboardPress(down: CGPoint, at t0: TimeInterval, up: CGPoint? = nil, at t1: TimeInterval,
                             size: Double = 0) -> Bool {
        debugStripPress(.clip, down: down, at: t0, up: up, at: t1, size: size)
    }
    @discardableResult
    func debugClipboardAccessibilityActivate() -> Bool { clipZoneMade && clipZone.accessibilityActivate() }
    func debugAddContactSamples(_ sizes: [Double]) { for s in sizes { contactBaseline.add(s) } }
    func debugShiftPressBegan(at time: TimeInterval, size: Double = 0) {
        debugShiftGateKey?.gateBegin(at: time, size: size, sinceKey: lastKeyActivity.map { time - $0 })
    }
    func debugShiftPressHeld() { debugShiftGateKey?.gateHeld() }
    func debugShiftPressEnded(at time: TimeInterval, size: Double = 0) {
        debugShiftGateKey?.gateEnd(at: time, size: size, inside: true, cancelled: false)
    }
    private var debugShiftGateKey: KeyButton? { (debugControl("Shift") as? KeyButton) ?? shiftKeys.first }
    var debugShiftGateInfo: String {
        let live = debugControl("Shift") as? KeyButton
        let registered = live.map { l in shiftKeys.contains { $0 === l } } ?? false
        return "shiftKeys=\(shiftKeys.count) live=\(live != nil) registered=\(registered) "
            + "owner=\(live?.gateOwner != nil) pending=\(live?.gate.pending ?? false) "
            + "active=\(live?.gateActive ?? false) shift=\(shift) plane=\(plane)"
    }
    func debugShiftDown(at time: TimeInterval) { debugShiftTrackingOverride = true; shiftDown(now: time) }
    func debugShiftUp() { shiftUp(); debugShiftTrackingOverride = nil }
    func debugTapLetter(_ s: String, at time: TimeInterval) {
        guard let f = debugLetterFrame(s) else { return }
        let token = NSObject(), id = ObjectIdentifier(token)
        let c = CGPoint(x: f.midX, y: f.midY)
        routeDown(id, at: c, time: time, batch: 1)
        routeUp(id, at: c, time: time + 0.05, cancelled: false)
        withExtendedLifetime(token) {}
    }
    func debugBalloon(letter s: String, text: String) -> (frame: CGRect, label: CGRect, fontSize: CGFloat)? {
        guard let b = letterKeys.first(where: { $0.base == s })?.button else { return nil }
        showBalloon(over: b, text: text, force: true)
        let l = balloon.label
        return (balloon.frame, convert(l.bounds, from: l), l.font.pointSize)
    }
    var debugRequestedHeight: CGFloat { heightConstraint?.constant ?? 0 }
    var debugRowsTop: CGFloat { rowsTopWanted }
    func debugEnterEmojiSearch() { plane = .emojiSearch; rebuild() }
    func debugLetterStyle(_ s: String) -> (font: UIFont?, radius: CGFloat, size: CGSize)? {
        letterKeys.first { $0.base == s }.map { ($0.button.titleLabel?.font, $0.button.layer.cornerRadius, $0.button.bounds.size) }
    }
    var debugBackdropViews: [UIView] { [themeBackdrop, themeImageView, wallpaperView, wallpaperDim] }
    var debugAuroraBand: CAGradientLayer? { auroraBand }
    var debugCornerGlyph: CATextLayer? { cornerGlyphLayer }
    var debugRowsContainer: UIView { rowsContainer }
    func debugTapped(_ k: Key) { tapped(k) }
    func debugLetterFrame(_ s: String) -> CGRect? {
        letterKeys.first { $0.base == s }.map { convert($0.button.bounds, from: $0.button) }
    }
    func debugLetterFrames(_ s: String) -> [CGRect] {
        letterKeys.filter { $0.base == s }.map { convert($0.button.bounds, from: $0.button) }
    }
    #endif
}

final class SwipeDismissGate: NSObject, UIGestureRecognizerDelegate {
    var startsInStrip: (CGFloat) -> Bool = { _ in false }
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer, let v = g.view else { return false }
        let vel = pan.velocity(in: v)
        return vel.y > 0 && vel.y >= SwipeDownDismiss.slope * abs(vel.x)
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let v = g.view else { return false }
        return startsInStrip(touch.location(in: v).y)
    }
}
