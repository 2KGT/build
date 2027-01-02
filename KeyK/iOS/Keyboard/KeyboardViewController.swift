import UIKit
import os.log
import TelexCore

final class KeyboardViewController: UIInputViewController {

    private lazy var bridge = EngineBridge()
    private var keyboard: KeyboardView!
    fileprivate var hostFill = HostFill()
    fileprivate var hostFillRecheckScheduled = false
    fileprivate var settleGuard = HeightSettleGuard()
    fileprivate var hostOversize = HostOversize()
    fileprivate var settleArmedAt: CFTimeInterval = 0
    nonisolated(unsafe) fileprivate static var processStart: CFTimeInterval = 0
    nonisolated(unsafe) fileprivate static var processShows = 0
    nonisolated(unsafe) fileprivate static var controllersLoaded = 0
    fileprivate var loadedAt: CFTimeInterval = 0
    fileprivate var willAppearAt: CFTimeInterval?
    fileprivate var controllerShows = 0
    fileprivate var remeasureFollowUp = RemeasureFollowUp()
    fileprivate var lastHostGeomKey = ""
    private var langModelStorage: UserLangModel?
    private var langModel: UserLangModel {
        if let m = langModelStorage { return m }
        let m = Self.hermetic ? UserLangModel(appGroup: nil) : UserLangModel()
        m.isKnownWord = { VNSuggest.contains($0) }
        m.seedIfEmpty(unigrams: SeedData.unigrams, bigrams: SeedData.bigrams)
        m.onReady = { [weak self] in self?.updateSuggestions() }
        langModelStorage = m
        return m
    }
    private var lastWord: String?         // từ liền trước trong câu (context bigram)
    private var lastWord2: String?        // từ trước nữa (context trigram)
    private var learnEnabled = true
    private var wordSwipeSnapshot: (context: String?, composed: String)?
    private var wordSwipeRestore: (text: String, tail: String)?
    private var textToolUndo: TextTools.Undo?
    private var translateNotice: (text: String, opensApp: Bool)?
    private var translateTask: Task<Void, Never>?
    private var ai: AIAssist?
    fileprivate var probeReady = false
    fileprivate var probeKeys = 0
    fileprivate var probeHostEvents = 0
    fileprivate var probePrev: TouchLogAlerts.Probe?
    private var filterSensitive = true
    private var swipeSetting = false
    private var swipe: SwipeTyping?
    private var swipeSuggest: (current: String, alts: [String], english: Set<String>)?
    private var swipeRevisable: SwipeTyping.Revisable?
    private var swipeReviseUndo: SwipeTyping.Revision?
    fileprivate typealias Learned = (word: String, receipt: UserLangModel.Learned?, prev1: String?, prev2: String?)
    private var swipeTyped: (rev: SwipeRevise.Typed, learned: Learned?)?
    private var swipeTypedUndo: (edit: SwipeRevise.TypedEdit, newLearned: Learned?, sentenceBreak: Bool)?
    private var swipeEnglishSetting = true
    private var swipeFutoSetting = false
    private var smartTouchSetting = true
    private var sentenceContext: SentenceContext?
    private var autoCorrectSetting = false
    private var shortcutsInAddressBarSetting = false
    private var templatesSendLabelSetting = false
    private var autoCorrectActive = false
    private var correctionHintActive = false
    private var acMemo: (raw: String, fix: String?)?
    private var wordTouches: [AutoCorrect.Touch] = []
    private var wordTouchesOk = false
    private var pendingTouch: AutoCorrect.Touch?
    private static let rejectedKey = "autoCorrectRejected"
    private lazy var autoCorrectRejected = AutoCorrect.Rejected.decode(
        Self.hermetic ? nil : UserDefaults.standard.string(forKey: Self.rejectedKey))
    private var shownCorrection: (raw: String, fix: String?)?
    private var lexiconWords: Set<String> = []
    private lazy var supplementaryLexicon = SupplementaryLexiconCache { [weak self] done in
        guard let self else { return }
        self.requestSupplementaryLexicon { lex in
            done(lex.entries.prefix(5000).map { (input: $0.userInput, text: $0.documentText) })
        }
    }
    private lazy var systemReplacements = SystemTextReplacementLoader(cache: supplementaryLexicon)
    private var lastLearned: Learned?
    private var recentEnglish: [String] = []
    private var langRecent: [String] = []
    private let clip = ClipboardFeature()
    private var clipPanel: ClipboardPanel?
    private var addTonesUndo: AddTones.Plan?
    private var suggestionSnap: String?
    private var addTonesDismissed: String?
    private var addTonesCache: (before: String, plan: AddTones.Plan?)?
    private var spaceFlickSetting = false
    private var keyCommandsSetting = false
    private var language: KeyboardLanguage = .vi
    private var literalOverride = LiteralFieldOverride()

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        FrameTrace.controllersCreated += 1
        if FrameTrace.isEnabled { beginAppearTrace(FrameTrace.controllersCreated == 1 ? .cold : .warm) }
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }

    private var appearTrace: OSSignpostIntervalState?
    private var tracedHeight: CGFloat = -1
    private enum AppearKind { case cold, warm, reshow }
    private func beginAppearTrace(_ kind: AppearKind) {
        let s = FrameTrace.signposter
        switch kind {
        case .cold: appearTrace = s.beginInterval("appear", id: s.makeSignpostID(), "cold")
        case .warm: appearTrace = s.beginInterval("appear", id: s.makeSignpostID(), "warm")
        case .reshow: appearTrace = s.beginInterval("appear", id: s.makeSignpostID(), "reshow")
        }
        s.emitEvent("vc.init")
    }
    private func traceLayout() {
        let s = FrameTrace.signposter
        let h = view.bounds.height
        if h != tracedHeight {
            tracedHeight = h
            let w = Int(view.bounds.width), hh = Int(h)
            s.emitEvent("height", "\(w)x\(hh)")
        }
        if let st = appearTrace, h > 0, let kb = keyboard, !kb.isTornDown, kb.firstFrameReady {   // phím hoặc ảnh lưới phím
            appearTrace = nil
            FrameTrace.endAtCommit("appear", st)
        }
    }

    override func viewDidLoad() {
        FrameTrace.event("viewDidLoad")
        StartupPrewarm.start()   // nền: SF Symbols / phông của phím — song song với dựng UIKit
        super.viewDidLoad()
        observeThemeChanges()
        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: Self, _: UITraitCollection) in
                vc.keyboard?.updateDark(vc.presentationDark)
            }
        }
        registerObservers()
        noteViewDidLoad()
        StartupTrace.span("installKeyboard") { installKeyboard() }
    }

    private func noteViewDidLoad() {
        let now = CACurrentMediaTime()
        let first = Self.processStart == 0
        if first { Self.processStart = now }
        loadedAt = now
        Self.controllersLoaded += 1
        TouchLog.loadSetting()
        TouchLog.write(ShowTraceFormat.viewDidLoad(processFirst: first, sinceProcess: now - Self.processStart,
                                                   controllers: Self.controllersLoaded))
    }

    private func noteConfigure(reason: String, reinstalled: Bool) {
        Self.processShows += 1
        controllerShows += 1
        guard TouchLog.enabled else { return }
        TouchLog.write(ShowTraceFormat.configure(
            reason: reason, processShow: Self.processShows, controllerShow: controllerShows,
            reinstalled: reinstalled, sinceLoad: CACurrentMediaTime() - loadedAt,
            viewHeight: viewIfLoaded?.bounds.height ?? 0))
    }

    private func hostAnimFlags() -> String {
        func a(_ l: CALayer?) -> Bool { !(l?.animationKeys()?.isEmpty ?? true) }
        return ShowTraceFormat.animFlags(view: a(view.layer), superview: a(view.superview?.layer),
                                         window: a(view.window?.layer))
    }

    private func installKeyboard() {
        keyboard = KeyboardView(
            needsGlobe: false,
            inputController: self,     // globe key addTarget thẳng vào handleInputModeList
            deferInitialBuild: true,   // configureForAppearance dựng MỘT lần với kiểu cuối
            onKey: { [weak self] key in self?.handle(key) }
        )
        keyboard.primesLastHeight = true
        keyboard.primedScreen = UIScreen.main.bounds.size
        keyboard.applyPrimedHeight()
        keyboard.onDeleteWord = { [weak self] in self?.deleteWordBackward() }
        wireWordSwipe()
        wireSwipeTyping()
        keyboard.moleWordPrefix = { [weak self] in self?.bridge.composedWord ?? "" }
        #if DEBUG
        Self.debugKeyboardInstalls += 1
        #endif
        keyboard.onTemplate = { [weak self] label, text in self?.insertTemplate(label: label, text) }
        keyboard.onPanelInsert = { [weak self] s in self?.panelInsert(s) }
        keyboard.onQuickAction = { [weak self] a in self?.performQuickAction(a) }
        keyboard.onOpenWeb = { [weak self] url in self?.openExternal(url) }
        keyboard.onGifPick = { [weak self] url in self?.copyGif(url) }
        keyboard.panelFullAccess = { [weak self] in self?.hasFullAccess ?? false }
        keyboard.panelTypedText = { [weak self] in self?.panelTypedText() ?? "" }
        keyboard.onOpenTemplates = { [weak self] in self?.openTemplatesInApp() }
        keyboard.onAddTemplate = { [weak self] in self?.addTemplateFromKeyboard() }
        keyboard.onTextTool = { [weak self] in self?.applyTextTool($0) }
        keyboard.onTranslate = { [weak self] in self?.applyTranslate() }
        keyboard.onTranslateTo = { [weak self] lang in self?.applyTranslate(to: lang) }
        keyboard.onAddTones = { [weak self] in self?.applyAddTonesTool() }
        keyboard.onOneHandChange = { side in
            UserDefaults.standard.set(side.rawValue, forKey: OneHand.key)
            if side != .off { UserDefaults.standard.set(side.rawValue, forKey: OneHand.lastSideKey) }
        }
        keyboard.onOpenClipboard = { [weak self] in self?.toggleClipboardPanel() }
        keyboard.onKeypadPaste = { [weak self] in self?.pasteIntoKeypad() }
        keyboard.onPasteOfferVisible = { [weak self] on in
            guard let self else { return }
            if on { self.pasteOnce.displayed(self.pasteSeenChange) } else { self.pasteOnce.ended() }
        }
        keyboard.onSpaceFlick = { [weak self] in self?.toggleLanguage() }
        wireKeyCommands()
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = KeyboardView.touchableClear(dark: presentationDark)
        keyboard.onTouchFillDark = { [weak self] dark in
            guard let v = self?.view else { return }
            let c = KeyboardView.touchableClear(dark: dark)
            if v.backgroundColor != c { v.backgroundColor = c }
        }
        view.addSubview(keyboard)
        keyboardEdges = [
            keyboard.leftAnchor.constraint(equalTo: view.leftAnchor),
            keyboard.rightAnchor.constraint(equalTo: view.rightAnchor),
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ]
        NSLayoutConstraint.activate(keyboardEdges)
    }
    private var keyboardEdges: [NSLayoutConstraint] = []

    private lazy var mirrored = MirroredProxy { [unowned self] in self.textDocumentProxy }
    private var textProxy: UITextDocumentProxy { mirrored }

    #if DEBUG
    var debugProxy: UITextDocumentProxy?
    override var textDocumentProxy: UITextDocumentProxy { debugProxy ?? super.textDocumentProxy }
    var debugKeyboard: KeyboardView { keyboard }
    static var debugHermetic = false
    var debugHostFill: HostFill { hostFill }
    static var debugKeyboardInstalls = 0
    func debugHandle(_ key: KeyboardView.Key) { handle(key) }
    var debugSentenceContext: SentenceContext? { sentenceContext }
    var debugTouchContext: TouchContext? { sentenceContext?.current(prev: lastWord, prev2: lastWord2) }
    func debugTouchPrior() -> ((Character) -> Float?)? { smartTouchPrior() }
    func debugSwipe(first: Character, path: SwipePath) {
        handle(.letter(first))
        swipeBegan()
        swipeEnded(path, .lower)
    }
    var debugSwipeLayout: SwipeLayout? { keyboard.swipeLayout() }
    func debugCycleThroughNumbers() { keyboard.debugCycleThroughNumbers() }
    func debugAcceptSuggestion(_ item: String) { acceptSuggestion(item) }
    var debugPasteboard: PasteboardSource?
    var debugFullAccess: Bool?
    override var hasFullAccess: Bool { debugFullAccess ?? super.hasFullAccess }
    nonisolated(unsafe) static var debugIdiom: UIUserInterfaceIdiom?
    nonisolated(unsafe) static var debugNeedsSwitchKey: Bool?
    #endif

    private var deviceIdiom: UIUserInterfaceIdiom {
        #if DEBUG
        if let i = Self.debugIdiom { return i }
        #endif
        return UIDevice.current.userInterfaceIdiom
    }
    private var realNeedsSwitchKey: Bool {
        #if DEBUG
        if let v = Self.debugNeedsSwitchKey { return v }
        #endif
        return needsInputModeSwitchKey
    }
    #if DEBUG
    var debugClipTexts: [String] { clip.items(now: Date().timeIntervalSince1970).map(\.text) }
    func debugToggleClipboardPanel() { toggleClipboardPanel() }
    var debugClipboardPanelOpen: Bool { clipPanel != nil }
    var debugClipPanel: ClipboardPanel? { clipPanel }
    func debugAddTemplate() { addTemplateFromKeyboard() }
    var debugBarNotice: String? { translateNotice?.text }
    var debugAIActive: Bool { ai != nil }
    func debugUpdateSuggestions() { updateSuggestions() }
    func debugViewDidAppear() { viewDidAppear(false) }
    var debugSuggestionPasses = 0
    var debugClipboardButtonVisible: Bool { keyboard.debugClipboardButtonVisible }
    var debugLangModelLoaded: Bool { langModelStorage != nil }
    var debugSwipeLayoutPushed: Bool { swipe?.layout != nil }
    #endif

    fileprivate var pasteboard: PasteboardSource {
        #if DEBUG
        if let p = debugPasteboard { return p }
        #endif
        return UIPasteboard.general
    }
    private var appliedFullAccess = false
    private var hapticSetting = false

    #if DEBUG
    private var perfWillStart: CFTimeInterval = 0
    #endif

    override func viewWillAppear(_ animated: Bool) {
        #if DEBUG
        perfWillStart = CACurrentMediaTime()
        KeyboardView.perfFullBuilds = 0; KeyboardView.perfCacheSwaps = 0
        defer {
            NSLog("VTKB perf willAppear body %.2f ms",
                  (CACurrentMediaTime() - perfWillStart) * 1000)
        }
        #endif
        super.viewWillAppear(animated)
        StartupTrace.event("viewWillAppear")
        if FrameTrace.isEnabled {
            if appearTrace == nil, keyboard?.isTornDown ?? true { beginAppearTrace(.reshow) }
            FrameTrace.event("viewWillAppear")
        }
        appearance.willAppear()
        willAppearAt = CACurrentMediaTime()
        StartupTrace.span("willAppear") { configureForAppearance(reason: "willAppear") }
        armSettleGuard()
    }

    private var appearance = AppearanceCycle()
    private var themeReload: DispatchWorkItem?

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                Unmanaged.passUnretained(self).toOpaque())
    }

    private func observeThemeChanges() {
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let vc = Unmanaged<KeyboardViewController>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async { [weak vc] in vc?.scheduleThemeReload() }
            },
            ThemeSettings.changedNotification as CFString, nil, .deliverImmediately)
    }

    private func scheduleThemeReload() {
        themeReload?.cancel()   // kéo thanh trượt bắn nhiều lần: chỉ nạp lần cuối
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.view.window != nil, self.keyboard?.isTornDown == false else { return }
            self.configureForAppearance(reason: "theme")
        }
        themeReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        revealContent(force: true)   // chạm lúc còn giữ ẩn (chờ chiều cao): hiện ngay
        if healIfShownTornDown("touch") { return }
        super.touchesBegan(touches, with: event)
    }

    @discardableResult
    private func healIfShownTornDown(_ reason: String) -> Bool {
        guard isViewLoaded,
              AppearanceCycle.needsHeal(tornDown: keyboard?.isTornDown ?? true, inWindow: view.window != nil)
        else { return false }
        TouchLog.write("appear: touched while torn down (\(reason)) → rebuild")
        appearance.healed()
        configureForAppearance(reason: "heal")
        view.setNeedsLayout()
        view.layoutIfNeeded()
        return true
    }
    #if DEBUG
    func debugTouchRoot() { healIfShownTornDown("touch") }
    #endif

    private let postFrame = PostFrameWork()
    fileprivate(set) var warmupsDeferred = false
    fileprivate func afterFirstFrame(_ work: @escaping () -> Void) {
        if warmupsDeferred { postFrame.schedule(work) } else { work() }
    }
    #if DEBUG
    var debugPostFramePending: Bool { postFrame.isPending }
    #endif

    private func appearanceLayoutHint() -> KeyboardView.LayoutHint {
        let screen = view.window?.windowScene?.screen.bounds.size ?? UIScreen.main.bounds.size
        let w = view.bounds.width > 0 ? view.bounds.width : screen.width
        return KeyboardView.LayoutHint(width: w, screen: screen.width > 0 ? screen : nil)
    }

    private func configureForAppearance(reason: String) {
        let reinstalled = keyboard.isTornDown
        if reinstalled { installKeyboard() }
        warmupsDeferred = true
        postFrame.schedule { [weak self] in self?.warmupsDeferred = false }
        keyboard.beginBatch()
        let hint = appearanceLayoutHint()
        keyboard.layoutHint = hint
        if let g = KeyLayout.preFrameGlobeGuess(remembered: GlobeMemory.remembered(),
                                                phone: deviceIdiom == .phone, screen: hint.screen) {
            keyboard.setNeedsGlobe(g)
        }
        L10n.reload()   // ngôn ngữ giao diện app (uiLanguage) — một lần mỗi lần hiện
        TouchLog.loadSetting()
        noteConfigure(reason: reason, reinstalled: reinstalled)
        hostFill.reset(); keyboard.hostFillExtra = 0; lastHostGeomKey = ""
        hostOversize.reset(); keyboard.heightNudge = 0; remeasureFollowUp.reset()
        let settings = KeyboardSettings.load()
        bridge = EngineBridge(settings: settings)  // fresh settings + buffer
        externalChangePending = false
        mirrored.invalidateMirror()               // ô / host mới: chưa biết chữ trước con trỏ
        lastKeyWasEmailTrigger = false
        restoreUndo = nil; undoOfferActive = false
        textToolUndo = nil
        keyboard.textToolsEnabled = settings.textToolsActive()   // Plus + công tắc người dùng
        translateTask?.cancel(); translateTask = nil; translateNotice = nil
        ai?.close(); ai = settings.aiProofread && PlusGate.isUnlocked(.aiProofread) ? makeAIAssist() : nil
        keyboard.translateChipLabel = TranslateText.isSupportedOS && PlusGate.isUnlocked(.translate)
            ? L("Dịch ↔ %@", TranslatePrefs.displayName(TranslatePrefs.target(UserDefaultsProvider.shared)))
            : nil
        keyboard.translateExtraChips = keyboard.translateChipLabel == nil ? []
            : TranslatePrefs.extraTargets(UserDefaultsProvider.shared).map {
                (L("Dịch ↔ %@", TranslatePrefs.displayName($0)), $0)
            }
        postFrame.schedule { [weak self] in self?.checkExternalDictEdit() }
        clip.load(from: UserDefaultsProvider.shared)
        pasteOnce.reload(offeredID: Self.loadPasteOffered())
        learnWordsSetting = settings.learnWords
        learnEnabled = settings.learnWords && !clip.incognito   // refreshFieldTraits tinh chỉnh theo ô
        suggestAnywaySetting = settings.suggestInNoSuggestFields
        appliedFullAccess = hasFullAccess
        keyboard.setClipboardButton(visible: clip.historyEnabled && appliedFullAccess)
        keyboard.keypadPasteEnabled = appliedFullAccess
        keyboard.templateAddEnabled = appliedFullAccess   // ghi App Group "userTemplates" cần Toàn quyền
        filterSensitive = settings.filterSensitive
        SwipeVocab.filterSensitive = settings.filterSensitive   // gõ vuốt theo cùng công tắc
        SwipeVocab.teencode = settings.teencode && !settings.vniMode   // er → ẻ (nét Telex)
        if settings.swipeTyping {
            if SwipeVocab.setShortcuts(bridge.effectiveShortcuts) { swipe?.refreshVocab() }
            bridge.onShortcutsChanged = { [weak self] in   // + Thay thế văn bản iOS
                if SwipeVocab.setShortcuts($0) { self?.swipe?.refreshVocab() }
            }
        }
        showSuggestionsSetting = settings.showSuggestions
        keepToolStripSetting = KeepToolStrip.load(UserDefaultsProvider.shared)
        autoCapitalizeSetting = settings.autoCapitalize
        autoSpaceSetting = settings.autoSpaceAfterPunct
        autoSpacePunct = nil; autoSpaceUnderLetter = nil
        swipeSetting = settings.swipeTyping
        swipeEnglishSetting = settings.swipeEnglish
        swipeFutoSetting = settings.swipeFuto
        smartTouchSetting = settings.smartTouch
        autoCorrectSetting = settings.autoCorrect && !settings.vniMode
        wordTouches.removeAll(); wordTouchesOk = false; pendingTouch = nil; shownCorrection = nil
        let wantsLexicon = autoCorrectSetting
        postFrame.schedule { [weak self] in
            guard let self else { return }
            StartupTrace.span("lexicons") {
                if wantsLexicon { self.loadSupplementaryLexicon() }
                self.loadSystemTextReplacements(settings)
            }
        }
        keyboard.letterPrior = smartTouchSetting ? { [weak self] in self?.smartTouchPrior() } : nil
        keyboard.spaceGapEndsWord = smartTouchSetting ? { [weak self] in self?.smartTouchEndsWord($0) ?? false } : nil
        if smartTouchSetting { afterFirstFrame { TelexKeyPrior.warmUpInBackground() } }
        if smartTouchSetting, !settings.vniMode, showSuggestionsSetting || swipeSetting, AppFlavor.vietnameseInput {
            if sentenceContext == nil {
                sentenceContext = SentenceContext(background: { Self.suggestQueue.async(execute: $0) },
                                                  main: { DispatchQueue.main.async(execute: $0) },
                                                  model: {
                    guard let trie = TelexKeyPrior.sharedIfReady?.trie, let lm = SyllableLM.shared else { return nil }
                    return (lm, trie)
                })
            }
        } else { sentenceContext = nil }
        afterFirstFrame { EngineWarmUp.runOnceInBackground(settings) }
        if !swipeSetting { swipe = nil }              // tắt ⇒ bỏ template (RAM)
        addTonesSetting = settings.addTonesChip && PlusGate.isUnlocked(.sentenceDiacritics)
        numberChipsSetting = settings.numberChips
        phraseSetting = settings.phraseSuggestions
        properNamesSetting = settings.properNameSuggestions
        rawKeysSetting = settings.rawKeysSuggestion
        shortcutsInAddressBarSetting = settings.shortcutsInAddressBar
        templatesSendLabelSetting = settings.templatesSendLabel
        mathResultsSetting = settings.mathResults
        mathArmed = false; mathChip = nil
        emojiSuggestSetting = settings.emojiSuggest
        slotWant = SuggestionCount.resolved(settings.suggestionCount)
        pasteButtonSetting = settings.pasteButton
        spaceFlickSetting = settings.spaceSwipeLanguage && AppFlavor.vietnameseInput
        keyCommandsSetting = settings.swipeKeyCommands
        if let req = UserDefaultsProvider.shared?.string(forKey: KeyboardLanguageRequest.key),
           let lang = KeyboardLanguageRequest.pending(
            request: req, applied: UserDefaults.standard.string(forKey: KeyboardLanguageRequest.appliedKey)) {
            UserDefaults.standard.set(lang, forKey: KeyboardLanguage.storageKey)
            UserDefaults.standard.set(req, forKey: KeyboardLanguageRequest.appliedKey)
        }
        language = KeyboardLanguage.effective(
            stored: UserDefaults.standard.string(forKey: KeyboardLanguage.storageKey),
            flickEnabled: spaceFlickSetting)
        if language == .en { bridge.setEnglish(true, proxy: Proxy(p: textProxy)); warmUpEnglish() }
        keyboard.configureSpaceFlick(enabled: spaceFlickSetting, language: language)
        keyboard.trackpadSpeed = settings.trackpadSpeed
        keyboard.doubleSpacePeriodEnabled = settings.doubleSpacePeriod   // "Bấm cách 2 lần ra dấu chấm" (#216)
        keyboard.configureKeyAlternates(numbers: settings.longPressNumbers, symbols: settings.longPressSymbols,
                                        holdShift: settings.holdShiftSymbols,
                                        flickDown: settings.flickDownAlternates)
        postFrame.schedule { [weak self] in StartupTrace.span("warmUpData") { self?.warmUpData() } }
        swipeSuggest = nil
        recentEnglish = []; langRecent = []
        addTonesUndo = nil; addTonesDismissed = nil; addTonesCache = nil
        suggestionSnap = nil
        StartupTrace.span("fieldTraits") { refreshFieldTraits(force: true) }
        applyOneHandSetting()
        StartupTrace.span("buildKeys") { keyboard.endBatch() }
        TouchLog.session(header: TouchLogFormat.liveHeader(settings: settings, fullAccess: hasFullAccess),
                         fullAccess: hasFullAccess, traits: fieldTraits?.logDescription ?? "")
        logHostGeometry("willAppear")
        hapticSetting = settings.hapticFeedback
        KeyboardView.hapticsEnabled = settings.hapticFeedback && appliedFullAccess
        KeyHaptics.log = { TouchLog.write($0) }
        KeyHaptics.shared.setStrength(settings.hapticStrength)
        KeyHaptics.shared.resetFailures()   // lần hiện mới: thử Core Haptics lại dù lần trước lỗi
        if KeyboardView.hapticsEnabled { afterFirstFrame { KeyHaptics.shared.prepare() } }
        StartupTrace.span("keySound") { applyKeySound(settings) }
        applySwipeSound(settings)
        postFrame.schedule { [weak self] in StartupTrace.span("reportStatus") { self?.reportStatusToApp() } }
        keyboard.onShiftChange = { [weak self] in self?.shiftChanged() }
        keyboard.onSuggestion = { [weak self] item in
            guard let self else { return }
            if let ai = self.ai, ai.handleTap(item) { return }
            if item == KeyboardView.toolUndoToken { self.undoTextTool(); return }
            if item == KeyboardView.translateNoticeToken { self.tapTranslateNotice(); return }
            if let c = self.emailChips.first(where: { $0.label == item }) { self.acceptEmailChip(c); return }
            if self.urlChips.contains(where: { $0.label == item }) { self.acceptURLChip(item); return }
            self.textToolUndo = nil
            if item == KeyboardView.restoreToken { self.restoreWordSwipe() }
            else if item.hasPrefix(KeyboardView.clipTokenPrefix) {
                self.insertClip(String(item.dropFirst(KeyboardView.clipTokenPrefix.count)), chip: true)
            }
            else if item == KeyboardView.addTonesToken { self.applyAddTones() }
            else if item == KeyboardView.undoTonesToken { self.undoAddTones() }
            else if item == KeyboardView.undoReviseToken { self.undoSwipeRevision() }
            else if item == KeyboardView.undoAutoCorrectToken { self.revertAutoCorrect() }
            else if item.hasPrefix(KeyboardView.keepTypedPrefix) {
                self.keepTyped(String(item.dropFirst(KeyboardView.keepTypedPrefix.count)))
            }
            else if item == KeyboardView.retroOfferToken { self.retroChip(apply: true) }
            else if item == KeyboardView.undoRetroToken { self.retroChip(apply: false) }
            else if self.acceptSwipeAlternative(item) { return }
            else { self.acceptSuggestion(item) }
        }
        keyboard.autoShiftProbe = { [weak self] in
            guard let self else { return nil }
            return FieldPolicy.autoShift(
                enabled: self.autoCapitalizeSetting,
                autocap: vtSafe(nil) { self.textProxy.autocapitalizationType ?? nil },
                before: { self.textProxy.documentContextBeforeInput ?? "" })
        }
        keyboard.contextBeforeProbe = { [weak self] in self?.textProxy.documentContextBeforeInput?.last }
        updateAutoShift()
        postFrame.schedule { [weak self] in StartupTrace.span("suggestions") { self?.updateSuggestions() } }
        keyboard.showLanguageBadge()   // "KeyK" thoáng trên spacebar như stock
        keyboard.markConfigured()
    }

    private var seenDictResetAt: Double?
    private func checkExternalDictEdit() {
        let v = UserDefaults(suiteName: AppFlavor.appGroup)?.double(forKey: "userlmResetAt") ?? 0
        if let seen = seenDictResetAt, seen != v {
            langModelStorage?.reloadAfterExternalEdit()
            ctxCacheKey = nil
        }
        seenDictResetAt = v
    }

    private static var reportedFullAccess: Bool?
    private static var lastHeartbeatAttempt: TimeInterval = 0
    private func reportStatusToApp() {
        let fa = hasFullAccess
        let now = Date().timeIntervalSince1970
        let heartbeatDue = now - Self.lastHeartbeatAttempt > 3600
        guard Self.reportedFullAccess != fa || heartbeatDue else { return }
        guard let group = UserDefaults(suiteName: AppFlavor.appGroup) else { return }
        if Self.reportedFullAccess != fa {
            if group.object(forKey: "kbFullAccess") as? Bool != fa {
                group.set(fa, forKey: "kbFullAccess")
            }
            Self.reportedFullAccess = fa
        }
        if heartbeatDue {
            Self.lastHeartbeatAttempt = now
            if now - group.double(forKey: "kbLastSeen") > 3600 {
                group.set(now, forKey: "kbLastSeen")
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        probeField("disappear")
        probeReady = false
        #if DEBUG
        let perfStart = CACurrentMediaTime()
        defer {
            NSLog("VTKB perf willDisappear body %.2f ms", (CACurrentMediaTime() - perfStart) * 1000)
        }
        #endif
        KeystrokeCounter.flush()                 // số phím đã gõ → App Group (tắt ⇒ không làm gì)
        super.viewWillDisappear(animated)
        appearance.willDisappear()
        postFrame.cancel(); warmupsDeferred = false
        revealContent(force: true)
        pasteOnce.ended()   // ẩn bàn phím: lời mời dán đang hiện coi như đã bỏ qua
        literalOverride.fieldLeft()   // #218: Tiếng Việt chọn tay ở ô OTP chỉ sống tới khi bàn phím ẩn
        closeClipboardPanel()
        ai?.close()
        learnSettledSwipe()
        swipe?.releaseFuto()  // FUTO Swipe (thử nghiệm): nhả ~2.5 MB khi ẩn
        KeySound.shared.shutdown()   // âm phím riêng: dừng engine khi ẩn (dựng lại lần hiện sau)
        SwipeSound.existing?.shutdown() // âm thanh nét vuốt: nhả engine + vòng lặp khi ẩn
        langModelStorage?.saveNow()   // extension có thể bị kill ngay sau disappear
    }

    static func customKeySoundActive(setting: Bool, style: String, fullAccess: Bool) -> Bool {
        setting && fullAccess && KeySoundStyle.needsEngine(style)
    }

    static func systemKeyClickActive(setting: Bool, style: String, fullAccess: Bool) -> Bool {
        setting && !customKeySoundActive(setting: setting, style: style, fullAccess: fullAccess)
    }

    private func applyKeySound(_ settings: KeyboardSettings) {
        let on = Self.customKeySoundActive(setting: settings.keySound, style: settings.keySoundStyle, fullAccess: hasFullAccess)
        KeyboardView.customSoundEnabled = on
        KeyboardView.systemClickEnabled = Self.systemKeyClickActive(setting: settings.keySound, style: settings.keySoundStyle,
                                                                    fullAccess: hasFullAccess)
        let instrument = KeyInstrument.of(settings.keySoundStyle)
        KeyboardView.pianoEnabled = on && instrument != nil
        KeyboardView.pianoMap = instrument?.map ?? .piano
        KeyboardView.pianoPedal = PianoPedal()
        KeyboardView.chordProgression = ChordProgression(count: instrument?.map.progression.count ?? 0)
        KeySound.shared.setVolume(percent: settings.keySoundVolume)
        KeySound.shared.setStyle(settings.keySoundStyle)
        if on && settings.keySoundVolume > 0 { afterFirstFrame { KeySound.shared.prepare() } } else { KeySound.shared.shutdown() }
    }

    static func swipeSoundStyle(setting: SwipeSoundStyle, swipeOn: Bool, fullAccess: Bool, plus: Bool,
                                lowPower: Bool, volumePercent: Int) -> SwipeSoundStyle {
        guard swipeOn, fullAccess else { return .none }
        return SwipeSoundPolicy.active(setting: setting, plus: plus, lowPower: lowPower, volumePercent: volumePercent)
    }

    private func applySwipeSound(_ settings: KeyboardSettings) {
        let setting = SwipeSoundStyle.load(UserDefaultsProvider.shared)
        let style = Self.swipeSoundStyle(setting: setting, swipeOn: swipeSetting, fullAccess: hasFullAccess,
                                         plus: SwipeSoundGate.allows(setting),
                                         lowPower: setting.isPlus && ProcessInfo.processInfo.isLowPowerModeEnabled,
                                         volumePercent: settings.keySoundVolume)
        guard style != .none else {
            KeyboardView.swipeSound = nil
            SwipeSound.existing?.shutdown()
            return
        }
        KeyboardView.swipeSound = SwipeSound.shared
        SwipeSound.shared.configure(style: style, volumePercent: settings.keySoundVolume,
                                    instrument: KeyInstrument.of(settings.keySoundStyle) ?? .dantranh)
        if style.needsLayout, let l = keyboard?.swipeLayout() {
            SwipeSound.shared.setLayout(centers: l.centers, keyWidth: l.keyWidth)
        }
    }

    private func warmUpData() {
        let wantsLM = showSuggestionsSetting || swipeSetting || addTonesSetting
        if wantsLM { _ = langModel }
        if showSuggestionsSetting || autoCorrectSetting || addTonesSetting { SwipeEnglish.warmUp() }
        let swipeOn = swipeSetting
        if (showSuggestionsSetting || swipeOn) && AppFlavor.vietnameseInput {
            let phrases = showSuggestionsSetting && phraseSetting
            Self.suggestQueue.async {
                _ = SyllableLM.shared
                if swipeOn { _ = SwipeLexicon.forms }
                if phrases { SeedPairs.warm() }
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard appearance.didDisappear() else {
            TouchLog.write("appear: late didDisappear while showing → keep view")
            return
        }
        willAppearAt = nil
        TouchLog.write("life didDisappear view=\(viewIfLoaded?.bounds.height ?? 0)")
        swipeSuggest = nil
        addTonesCache = nil
        sentenceContext?.reset()
        tearDownKeyboard()
    }

    private func tearDownKeyboard() {
        postFrame.cancel(); warmupsDeferred = false
        revealContent(force: true)
        closeClipboardPanel()
        NSLayoutConstraint.deactivate(keyboardEdges)
        keyboardEdges = []
        keyboard?.tearDown()
        KeyboardView.stripSubviews(of: view)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        langModelStorage?.saveNow()
        closeClipboardPanel()
        addTonesCache = nil
        keyboard?.dropCaches()
        Wallpaper.queue.async { Wallpaper.dropCache() }
        let visible = view.window != nil
        Self.purgeStaticCaches(visible: visible, activeBuddy: keyboard?.buddy?.character)
        keyboard?.spotlight?.purgeAtlasIfOffscreen()
        if !visible { swipe = nil }
        if !visible { KeySound.shared.shutdown() }
        if visible { SwipeSound.existing?.releaseIfIdle() } else { SwipeSound.existing?.shutdown() }
    }

    static func purgeStaticCaches(visible: Bool, activeBuddy: BuddyCharacter?) {
        if !visible { ThemeAssetLoader.dropCache() }
        BuddyView.purgeAtlasCache(keeping: visible ? activeBuddy : nil)
        SwipeVocab.purge(keepActive: visible)
        KeySound.shared.releaseSustainBank()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            keyboard?.updateDark(presentationDark)
        }
    }

    private func updateAutoShift(fromHost: Bool = false) {
        if !autoCapitalizeSetting, autoShiftOn { autoShiftOn = false; keyboard.setAutoShift(false) }
        var ctx: String?
        guard let auto = FieldPolicy.autoShift(
            enabled: autoCapitalizeSetting,
            autocap: vtSafe(nil) { self.textProxy.autocapitalizationType ?? nil },
            before: { let b = textProxy.documentContextBeforeInput ?? ""; ctx = b; return b }) else {
            autoShiftContext = nil
            return
        }
        if fromHost, FieldPolicy.hostEchoKeepsHandShift(byHand: keyboard.shiftTouchedByHand,
                                                        before: ctx, decidedOn: autoShiftContext) { return }
        autoShiftContext = ctx
        autoShiftOn = auto
        keyboard.setAutoShift(auto)
    }
    private var autoShiftContext: String?

    private var fieldTraits: FieldTraits?
    private var showSuggestionsSetting = true
    private var keepToolStripSetting = KeepToolStrip.defaultValue
    private var toolStripActive = false
    private var toolStripChipShown = false
    private var autoCapitalizeSetting = true
    private var autoSpaceSetting = false
    private var autoSpacePunct: Character?
    private var autoSpaceUnderLetter: Character?

    private func autoSpaceStillThere(_ p: Character) -> Bool {
        (textProxy.documentContextBeforeInput ?? "").hasSuffix(String(p) + " ")
    }

    private func removeAutoSpace() {
        let was = applyingEdit
        applyingEdit = true
        textProxy.deleteBackward()
        applyingEdit = was
    }

    private func applyAutoSpace(after s: String, carry: Bool) {
        guard autoSpaceSetting, s.count == 1, let c = s.first,
              carry || AutoSpace.triggers.contains(c) else { return }
        guard fieldTraits?.allowsAutoSpace ?? true, !bridge.passthrough,
              vtSafe(false, { (self.textProxy as UITextInputTraits).isSecureTextEntry == true }) != true else { return }
        if !carry {
            guard AutoSpace.shouldAdd(punct: s, before: textProxy.documentContextBeforeInput ?? "",
                                      after: textProxy.documentContextAfterInput) else { return }
        }
        textProxy.insertText(" ")
        autoSpacePunct = c
    }

    private var traitsRetryPending = false
    private func refreshFieldTraits(force forced: Bool = false) {
        let force = forced || (keyboard.map { $0.suggestionsShownState != suggestionsActive } ?? false)
        let p = textProxy
        var read: FieldTraits?
        if let e = VTCatchException({
            read = FieldTraits(
                keyboardType: p.keyboardType ?? .default,
                returnKeyType: p.returnKeyType ?? .default,
                appearance: p.keyboardAppearance ?? .default,
                autocorrection: p.autocorrectionType ?? .default,
                contentType: p.textContentType ?? nil,
                secure: (p as UITextInputTraits).isSecureTextEntry == true)
        }) {
            TouchLog.write("traits: UIKit exception \(e.name.rawValue) — thử lại sau")
            if !traitsRetryPending {
                traitsRetryPending = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.traitsRetryPending = false
                    self?.refreshFieldTraits(force: force)
                }
            }
            return
        }
        guard let t = read else { return }
        let old = fieldTraits
        guard force || FieldTraits.needsReconfigure(old: old, new: t) else { return }
        fieldTraits = t
        if old != t { sentenceContext?.reset() }
        if !force { TouchLog.traits(t.logDescription); pasteOnce.ended() }   // đổi ô
        if old != t, literalOverride.active {
            literalOverride.fieldLeft()
            bridge.reset()
            bridge.setEnglish(language == .en, proxy: Proxy(p: textProxy))
        }
        let telexLiteral = literalOverride.telexLiteral(t)
        if bridge.passthrough != telexLiteral || bridge.emailField != t.tokenGuarded {
            bridge.reset()
            bridge.passthrough = telexLiteral
            bridge.emailField = t.tokenGuarded
        }
        let shownLanguage = literalOverride.shownLanguage(global: language, traits: t)
        if keyboard.spaceLanguage != shownLanguage {
            keyboard.configureSpaceFlick(enabled: spaceFlickSetting, language: shownLanguage)
        }
        bridge.reachBackAllowed = t.keyboardType != .webSearch && !t.tokenGuarded
        bridge.shortcutsAllowed = FieldPolicy.shortcutsAllowed(webSearch: t.keyboardType == .webSearch, tokenGuarded: t.tokenGuarded,
                                                               inAddressBar: shortcutsInAddressBarSetting)
        let ac = autoCorrectSetting && AutoCorrect.fieldAllows(t)
        if force || ac != autoCorrectActive {
            autoCorrectActive = ac
            bridge.autoCorrector = ac ? { [weak self] raw in self?.autoCorrection(raw) } : nil
        }
        keyboard.batchConfigure {
            keyboard.configureReturnKey(type: t.returnKeyType)
            keyboard.applyAppearance(t.appearance, style: presentationStyle)
            let pad = UIDevice.current.userInterfaceIdiom == .pad
            let keypad = t.keypadStyle(isPad: pad)
            if force || old?.inputKind != t.inputKind || old?.keypadStyle(isPad: pad) != keypad {
                keyboard.configureInputKind(t.inputKind, keypad: keypad)
            }
        }
        let mode = StripMode.of(showSuggestions: showSuggestionsSetting, traits: t,
                                incognito: clip.incognito, suggestAnyway: suggestAnywaySetting)
        learnEnabled = StripMode.learns(learnWords: learnWordsSetting, traits: t, incognito: clip.incognito)
        lowercaseSuggestions = t.lowercaseSuggestions
        let active = mode.shown
        let modeChanged = mode != stripMode
        stripMode = mode
        let hint = active && mode == .full && !bridge.vniMode && AutoCorrect.fieldAllows(t)
        if force || hint != correctionHintActive || (ac || hint) != (keyboard.onLetterTouch != nil) {
            correctionHintActive = hint
            keyboard.onLetterTouch = ac || hint
                ? { [weak self] dx, dy in self?.pendingTouch = AutoCorrect.Touch(dx: dx, dy: dy) } : nil
        }
        let tools = KeepToolStrip.toolsOnly(
            showSuggestions: showSuggestionsSetting, keep: keepToolStripSetting,
            blankField: keepToolStripSetting && !showSuggestionsSetting
                && StripMode.of(showSuggestions: true, traits: t, incognito: clip.incognito,
                                suggestAnyway: suggestAnywaySetting) == .blank)
        if force || active != suggestionsActive || modeChanged || tools != toolStripActive {
            suggestionsActive = active
            toolStripActive = tools
            toolStripChipShown = false   // setSuggestionsEnabled bỏ chip của dải cũ
            keyboard.setSuggestionsEnabled(active, reserveStrip: KeepToolStrip.reservesStrip(
                showSuggestions: showSuggestionsSetting, keep: keepToolStripSetting), toolStrip: tools)
            if !force, active { updateSuggestions() }
        }
        updateSwipeEnabled()
    }

    private var externalChangePending = false

    @discardableResult
    private func syncComposition(_ event: String) -> CompositionSync.Verdict {
        externalChangePending = false
        let ctx = mirrored.hostReported()
        if TouchLog.enabled, mirrored.hostLagging { TouchLog.write("echo: stale own state (\(event)) → keep") }
        let composed = bridge.composedWord
        var selected: String?
        if #available(iOS 16.0, *) { selected = textProxy.selectedText }
        let verdict = CompositionSync.verdict(context: ctx, composed: composed, selectedText: selected)
        if TouchLog.enabled {
            let d = CompositionSync.diagnostic(context: ctx, composed: composed)
            TouchLog.sync("\(event) \(verdict)", ctxLen: d.len, suffix: d.suffix,
                          composingLen: composed.count)
        }
        if verdict != .keep {
            bridge.reset(); lastWord = nil; lastWord2 = nil
            langRecent = []
            restoreUndo = nil; undoOfferActive = false
            swipeTyped = nil; swipeTypedUndo = nil
        }
        if let u = addTonesUndo, !CompositionSync.keepsUndo(context: ctx, result: u.replacement, selectedText: selected) {
            addTonesUndo = nil
        }
        if let u = textToolUndo, !CompositionSync.keepsUndo(context: ctx, result: u.result, selectedText: selected) {
            textToolUndo = nil
            if toolStripChipShown { refreshToolStripChip() }
        }
        if let s = suggestionSnap, !CompositionSync.keepsUndo(context: ctx, result: s, selectedText: selected) {
            suggestionSnap = nil
        }
        return verdict
    }

    private var hostChangeIsOwnEcho: Bool { bridge.isComposing }

    private func scheduleContextRefresh() {
        suggestionGen += 1
        let gen = suggestionGen
        DispatchQueue.main.async { [weak self] in
            guard let self, gen == self.suggestionGen else { return }
            self.updateAutoShift(fromHost: true)
        }
        guard suggestionsActive else { return }
        suggestDebounceGen = gen
        suggestDebounce.schedule(after: 0.03)
    }

    override func textWillChange(_ textInput: UITextInput?) {
        TouchLog.host("textWillChange", applyingEdit: applyingEdit, composing: bridge.isComposing)
        if TouchLog.enabled { probeHostEvents += 1 }
        if !applyingEdit, !trackpadActive { externalChangePending = true }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        TouchLog.host("textDidChange", applyingEdit: applyingEdit, composing: bridge.isComposing)
        if TouchLog.enabled { probeHostEvents += 1 }
        guard !applyingEdit, !trackpadActive else { return }
        if externalChangePending { syncComposition("textDidChange") }
        if hostChangeIsOwnEcho { return }
        refreshFieldTraits()
        scheduleContextRefresh()
    }

    override func selectionWillChange(_ textInput: UITextInput?) {
        if !applyingEdit, !trackpadActive { externalChangePending = true }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        TouchLog.host("selectionDidChange", applyingEdit: applyingEdit, composing: bridge.isComposing)
        if TouchLog.enabled { probeHostEvents += 1 }
        guard !applyingEdit, !trackpadActive else { return }
        if externalChangePending { syncComposition("selectionDidChange") }
        if hostChangeIsOwnEcho { return }
        refreshFieldTraits()
        if ai != nil { scheduleContextRefresh() }   // vùng chọn đổi ⇒ chip ✨ (chỉ khi bật)
    }

    private func applyOneHandSetting() {
        let std = UserDefaults.standard
        let group = UserDefaultsProvider.shared?.string(forKey: OneHand.key)
        let seen = std.string(forKey: OneHand.seenGroupKey)
        let side = OneHand.resolve(group: group, seenGroup: seen, local: std.string(forKey: OneHand.key))
        if group != seen {
            std.set(group, forKey: OneHand.seenGroupKey)
            std.set(side.rawValue, forKey: OneHand.key)
        }
        if let last = std.string(forKey: OneHand.lastSideKey).flatMap(OneHandSide.init(rawValue:)), last != .off {
            keyboard.lastOneHandSide = last
        }
        keyboard.configureOneHand(side)
    }

    private var applyingEdit = false

    private struct Proxy: TextProxyLike {
        let p: UITextDocumentProxy
        var lineBreak: LineBreakTap? = nil
        final class LineBreakTap {
            var last: String?
        }
        func insertText(_ text: String) {
            if let lb = lineBreak {
                if text == "\n" {
                    var plain = self
                    plain.lineBreak = nil
                    let plan = LineBreak.insert(proxy: plain, justInserted: lb.last)
                    if case .carry(let c) = plan { TouchLog.write("lineBreak: kèm \(c.count) ký tự") }
                    else { TouchLog.write("lineBreak: \\n trơn") }
                    lb.last = nil
                    return
                }
                lb.last = text
            }
            p.insertText(text)
        }
        func deleteBackward() { lineBreak?.last = nil; p.deleteBackward() }
        var isSecure: Bool { vtSafe(false) { (p as UITextInputTraits).isSecureTextEntry == true } }
        var contextBeforeInput: String? { p.documentContextBeforeInput }
        var contextAfterInput: String? { p.documentContextAfterInput }
        var hasSelection: Bool {
            if #available(iOS 16.0, *) { return p.selectedText?.isEmpty == false }
            return false
        }
        func moveCaret(by utf16Offset: Int) -> Bool {
            lineBreak?.last = nil
            p.adjustTextPosition(byCharacterOffset: utf16Offset)
            return true
        }
    }

    private func canDeleteBefore(_ expected: String, what: String) -> Bool {
        let ok = CompositionSync.canDelete(expected.count, expected: expected,
                                           context: { textProxy.documentContextBeforeInput })
        if !ok { TouchLog.write("failsafe: \(what) expectedLen=\(expected.count) → skip delete") }
        return ok
    }

    private func handle(_ key: KeyboardView.Key) {
        FrameTrace.untilCommit("key")      // Instruments: phím → commit khung có kết quả
        let touch = pendingTouch           // điểm chạm của phím chữ này (tự sửa), dùng một lần
        pendingTouch = nil
        if case .backspace = key, addTonesUndo != nil, !bridge.isComposing, swipeSuggest == nil {
            suggestionSnap = nil
            undoAddTones()
            return
        }
        addTonesUndo = nil
        ai?.keyPressed()
        var proxy = Proxy(p: textProxy)
        if externalChangePending, !trackpadActive { syncComposition("key") }
        let snap = suggestionSnap          // chỉ phím NGAY sau khi nhận gợi ý (sync đã bỏ nếu con trỏ dời)
        suggestionSnap = nil
        if let ins = snap, case .text(let s) = key,
           AutoSpace.snapsSuggestionSpace(s, before: textProxy.documentContextBeforeInput, inserted: ins) {
            removeAutoSpace()
            bridge.forgetLastCommit()
            restoreUndo = nil; undoOfferActive = false
        }
        var autoSpaceCarry = false
        let underLetter = autoSpaceUnderLetter
        autoSpaceUnderLetter = nil
        if let p = autoSpacePunct {
            autoSpacePunct = nil
            if autoSpaceStillThere(p) {
                switch key {
                case .space, .doubleSpacePeriod:
                    return                                // đã có dấu cách: nuốt, không thành 2
                case .backspace:
                    removeAutoSpace()                     // ⌫ chỉ xoá dấu cách tự thêm
                    lastInsertWasSpace = false
                    suggestionGen += 1
                    let gen = suggestionGen
                    DispatchQueue.main.async { [weak self] in
                        guard let self, gen == self.suggestionGen else { return }
                        self.updateAutoShift()
                        if self.suggestionsActive { self.updateSuggestions() }
                    }
                    return
                case .newline, .lineBreak:
                    removeAutoSpace()
                case .text(let s):
                    switch AutoSpace.reaction(toText: s) {
                    case .keep: break
                    case .remove: removeAutoSpace()
                    case .carry: removeAutoSpace(); autoSpaceCarry = true
                    }
                case .letter:
                    autoSpaceUnderLetter = p
                default: break
                }
            }
        }
        if translateNotice != nil || translateTask != nil {   // phím kế: bỏ thông báo + lượt dịch đang chờ
            translateTask?.cancel(); translateTask = nil; translateNotice = nil
        }
        if textToolUndo != nil {               // ⌫ ngay sau công cụ văn bản = hoàn tác
            if case .backspace = key { undoTextTool(); return }
            textToolUndo = nil
        }
        if toolStripChipShown { refreshToolStripChip() }   // thanh công cụ: chip phản hồi mất ở phím kế
        wordSwipeRestore = nil                 // ô "Khôi phục" chỉ sống tới phím kế
        learnSettledSwipe()                    // từ vuốt chốt bởi phím trước — giờ mới chắc
        let openAccepted = bridge.openWordAccepted   // từ vuốt chọn trên bar → weight 2
        var typedWait = swipeTyped
        swipeTyped = nil
        swipeTypedUndo = nil
        if let w = typedWait, w.learned == nil, let l = lastLearned, l.word == w.rev.word {
            typedWait = (w.rev, l)             // dấu cách treo: từ vuốt vừa được học ở trên
        }
        let typedArm = typedArmCandidate(key)
        let composingBefore = bridge.isComposing
        var typedCommit: (word: String, boundary: String)?
        applyingEdit = true
        let t0 = TouchLog.enabled ? CACurrentMediaTime() : 0
        defer {
            applyingEdit = false
            if TouchLog.enabled {
                let kind: String
                var char: String?
                switch key {
                case .letter(let c): kind = "letter"; char = String(c)
                case .text(let t): kind = "text"; char = t
                case .space: kind = "space"
                case .doubleSpacePeriod: kind = "doubleSpace"
                case .backspace: kind = "backspace"
                case .newline: kind = "newline"
                case .lineBreak: kind = "lineBreak"
                case .moveCursor: kind = "cursor"
                case .moveLine: kind = "line"
                case .clearField: kind = "clear"
                case .replaceLastLetter(let t): kind = "flick"; char = t
                }
                TouchLog.key(kind: kind, composing: bridge.isComposing,
                             lagMs: (CACurrentMediaTime() - t0) * 1000, char: char)
                let composed = bridge.composedWord
                let d = CompositionSync.diagnostic(
                    context: textProxy.documentContextBeforeInput, composed: composed)
                TouchLog.sync("after-\(kind)", ctxLen: d.len, suffix: d.suffix,
                              composingLen: composed.count)
                probeKeys += 1
                if probeKeys % 10 == 1 { probeField("keys=\(probeKeys)") }
            }
        }
        switch key {
        case .letter(let ch):
            let fresh = !bridge.isComposing
            let fxBefore = fxComposeBefore()
            bridge.letter(ch, proxy: proxy)
            if let c = bridge.continued { resumeContext(before: c.before, word: c.word) }
            if let fxBefore { fxComposeDiff(fxBefore, typed: String(ch)) }
            restoreUndo = nil; undoOfferActive = false
            if autoCorrectActive || correctionHintActive { noteTouch(fresh: fresh, touch) }
        case .replaceLastLetter(let s):
            if !bridge.undoLastLetter(proxy: proxy) { bridge.backspace(proxy: proxy) }
            if let q = underLetter, autoSpaceSetting {
                let r = AutoSpace.reaction(toText: s)
                if r != .keep, autoSpaceStillThere(q) { removeAutoSpace(); autoSpaceCarry = r == .carry }
            }
            let fxBefore = fxComposeBefore()
            if let d = Self.singleDigit(s), bridge.vniDigit(d, proxy: proxy) {
                if let fxBefore { fxComposeDiff(fxBefore, typed: s) }
            } else {
                let sb = bridge.symbolBoundary(s, proxy: proxy)
                fxCheer(word: sb, symbol: s)
                commitAndLearn(sb, accepted: openAccepted)
                lastWord = nil; lastWord2 = nil
                applyAutoSpace(after: s, carry: autoSpaceCarry)
            }
            restoreUndo = nil; undoOfferActive = false
        case .text(let s):                            // numbers, symbols
            let fxBefore = fxComposeBefore()
            if !keyboard.keypadShown, !keyboard.literalTextInFlight,
               let d = Self.singleDigit(s), bridge.vniDigit(d, proxy: proxy) {
                if let fxBefore { fxComposeDiff(fxBefore, typed: s) }
            } else {
                let final = bridge.symbolBoundary(s, proxy: proxy)
                if let fxBefore { fxComposeDiff(fxBefore, typed: s) }
                fxWordBoundary(final, prev: lastWord)
                fxCheer(word: final, symbol: s)
                keyboard?.buddy?.emojiInserted(s)
                commitAndLearn(final, accepted: openAccepted)
                lastWord = nil; lastWord2 = nil            // dấu câu/ký hiệu = ngắt câu
                typedCommit = (final, s)
                applyAutoSpace(after: s, carry: autoSpaceCarry)
            }
            restoreUndo = nil; undoOfferActive = false
        case .space:
            let composedBefore = bridge.composedWord
            let committed = bridge.boundary(" ", proxy: proxy)
            restoreUndo = (!composedBefore.isEmpty && committed != composedBefore
                           && !bridge.expandedAtLastBoundary)
                ? (raw: committed, composed: composedBefore) : nil
            undoOfferActive = false
            fxWordBoundary(committed, prev: lastWord)
            fxCheer(word: committed, end: true)
            commitAndLearn(committed, accepted: openAccepted)
            typedCommit = (committed, " ")
        case .doubleSpacePeriod:
            let ctx = textProxy.documentContextBeforeInput ?? ""
            if TypingHeuristics.doubleSpaceMakesPeriod(context: ctx, lastWasSpace: lastInsertWasSpace) {
                textProxy.deleteBackward()
                textProxy.insertText(". ")
                bridge.forgetLastCommit()         // space đã thành ". " → ⌫ không mở lại từ
                lastWord = nil; lastWord2 = nil
                fxCheer(word: "", symbol: ".")
            } else {
                let w = bridge.boundary(" ", proxy: proxy)
                fxCheer(word: w, end: true)
                commitAndLearn(w, accepted: openAccepted)
            }
            restoreUndo = nil; undoOfferActive = false
        case .moveCursor(let delta):
            bridge.reset()                        // caret moved → composition gone
            cheer.reset()
            lastWord = nil; lastWord2 = nil
            restoreUndo = nil; undoOfferActive = false
            if trackpadActive {
                _ = trackpadContext.resolve(before: textProxy.documentContextBeforeInput ?? "",
                                            after: textProxy.documentContextAfterInput ?? "")
                trackpadContext.moved(by: delta)
            }
            textProxy.adjustTextPosition(byCharacterOffset: delta)
        case .moveLine(let lines):
            bridge.reset()
            lastWord = nil; lastWord2 = nil
            restoreUndo = nil; undoOfferActive = false
            let ctx = trackpadContext.resolve(before: textProxy.documentContextBeforeInput ?? "",
                                              after: textProxy.documentContextAfterInput ?? "")
            if trackpadCharsPerLine == 0 { trackpadCharsPerLine = estimateCharsPerLine() }
            if let off = VerticalMove.offset(before: ctx.before, after: ctx.after, lines: lines,
                                             charsPerLine: trackpadCharsPerLine), off != 0 {
                trackpadContext.moved(by: off)
                textProxy.adjustTextPosition(byCharacterOffset: off)
            }
            if !trackpadActive { trackpadContext.reset() }
        case .newline, .lineBreak:
            if case .lineBreak = key { proxy.lineBreak = Proxy.LineBreakTap() }
            let final = bridge.boundary("\n", proxy: proxy)
            proxy.lineBreak = nil
            fxCheer(word: final, end: true)
            commitAndLearn(final, accepted: openAccepted)
            lastWord = nil; lastWord2 = nil
            typedCommit = (final, "\n")
            restoreUndo = nil; undoOfferActive = false
        case .clearField:
            clearAllText()
            bridge.reset(); lastWord = nil; lastWord2 = nil
            restoreUndo = nil; undoOfferActive = false
        case .backspace:
            if !bridge.isComposing, lastInsertWasSpace, restoreUndo != nil {
                undoOfferActive = true
            } else {
                restoreUndo = nil; undoOfferActive = false
            }
            wordTouchesOk = false
            let acUndo = bridge.autoCorrectUndo
            if bridge.backspace(proxy: proxy) {
                lastWord = lastWord2; lastWord2 = nil
            }
            if !bridge.isComposing {
                let (p1, p2) = proxy.contextBeforeInput.map { CompositionSync.contextAtCaret($0) } ?? (nil, nil)
                lastWord = p1.flatMap { UserLangModel.learnable($0) ? $0 : nil }
                lastWord2 = lastWord == nil ? nil : p2.flatMap { UserLangModel.learnable($0) ? $0 : nil }
                prepareTouchContext()
            }
            if let orig = bridge.revertedAutoCorrect {
                bridge.revertedAutoCorrect = nil
                autoCorrectReverted(orig, fixed: acUndo?.fixed)
            }
            if bridge.revertedRetro {             // ⌫ ngay sau tự sửa ngược = "Khôi phục"
                bridge.revertedRetro = false
                restoreUndo = nil; undoOfferActive = false
            }
        }
        if let a = typedArm {
            if case .letter = key, !bridge.isSwipeWordOpen, bridge.isComposing { swipeTyped = (a, nil) }
            if case .space = key, typedCommit?.word == a.word {
                swipeTyped = (a, lastLearned.flatMap { $0.word == a.word ? $0 : nil })
            }
        } else if let w = typedWait {
            if let c = typedCommit {
                if composingBefore, !bridge.englishMode {
                    reviseTypedSwipe(w, typed: c.word, boundary: c.boundary, proxy: proxy)
                }
            } else if bridge.isComposing {
                switch key {
                case .letter: swipeTyped = w
                case .backspace where composingBefore: swipeTyped = w
                case .text: if composingBefore { swipeTyped = w }     // VNI: số mang dấu trong từ
                default: break
                }
            }
        }
        switch key {
        case .text(let s), .replaceLastLetter(let s):
            numberSpaces = s.first.map { $0.isNumber || "=+-*/×÷:%().,".contains($0) } == true ? 0 : 99
        case .space, .doubleSpacePeriod: numberSpaces += 1
        case .backspace: numberSpaces = 0
        case .letter: break
        default: numberSpaces = 99
        }
        switch key {
        case .space, .doubleSpacePeriod: lastInsertWasSpace = true
        default: lastInsertWasSpace = false
        }
        if case .text(let s) = key, s == "@" || s == "." {
            lastKeyWasEmailTrigger = true
        } else {
            lastKeyWasEmailTrigger = false
        }
        mathArmed = false
        if mathResultsSetting, fieldTraits?.allowsMathResults != false {
            switch key {
            case .text(let s), .replaceLastLetter(let s): mathArmed = s.last.map { $0.isASCII && ($0.isNumber || "=)%".contains($0)) } == true
            case .backspace: mathArmed = true
            default: break
            }
        }
        let needsAutoShift: Bool
        switch key {
        case .space, .newline, .lineBreak, .doubleSpacePeriod, .backspace, .moveCursor, .moveLine, .clearField: needsAutoShift = true
        default: needsAutoShift = autoSpacePunct != nil      // ". " tự thêm ⇒ viết hoa chữ kế
        }
        if !needsAutoShift { autoShiftContext = nil }       // chữ đã đổi mà không quyết định lại
        suggestionGen += 1
        let gen = suggestionGen
        if trackpadActive { return }
        if needsAutoShift {
            DispatchQueue.main.async { [weak self] in
                guard let self, gen == self.suggestionGen else { return }
                self.updateAutoShift()
            }
        }
        guard suggestionsActive else { return }
        suggestDebounceGen = gen
        suggestDebounce.schedule(after: 0.03)
    }

    private func noteTouch(fresh: Bool, _ touch: AutoCorrect.Touch?) {
        acMemo = nil; shownCorrection = nil
        if fresh { wordTouches.removeAll(keepingCapacity: true); wordTouchesOk = true }
        if let touch { if wordTouchesOk { wordTouches.append(touch) } } else { wordTouchesOk = false }
        if wordTouches.count != bridge.rawWord.count { wordTouchesOk = false }   // nạp lại từ cũ, phím ngoài engine…
    }

    private func autoCorrection(_ raw: String) -> String? {
        guard wordTouchesOk, wordTouches.count == raw.count else { return nil }
        if suggestionsActive, correctionHintActive, let s = shownCorrection, s.raw == raw { return s.fix }
        return correctionDecision(raw, plan: nil)
    }

    private func correctionDecision(_ raw: String, plan: AutoCorrect.Plan?) -> String? {
        guard wordTouchesOk, wordTouches.count == raw.count else { return nil }
        if let m = acMemo, m.raw == raw { return m.fix }
        let b = bridge
        let pl = plan.flatMap { $0.raw == raw ? $0 : nil }
            ?? AutoCorrect.plan(raw: raw, compose: { b.composeTrial($0) },
                                frequency: { VNSuggest.frequency(of: $0) },
                                hasCompletion: { !VNSuggest.matches($0, poolLimit: 1).isEmpty })
        let fix = pl.flatMap {
            AutoCorrect.decide($0, touches: wordTouches, isKnown: { [self] w in
                autoCorrectRejected.contains(w) || lexiconWords.contains(w)
                    || langModel.isUserWord(w) || (SwipeEnglish.containsIfLoaded(w) ?? true)
                    || EnglishContextLookup.opensEnglishRun(w)
            })
        }
        acMemo = (raw, fix)
        return fix
    }

    private func keepTyped(_ typed: String) {
        if autoCorrectRejected.add(typed) {
            UserDefaults.standard.set(autoCorrectRejected.encode(), forKey: Self.rejectedKey)
        }
        acMemo = nil
        acceptSuggestion(typed)
    }

    private func retroChip(apply: Bool) {
        applyingEdit = true
        let proxy = Proxy(p: textProxy)
        _ = apply ? bridge.applyRetroOffer(proxy: proxy) : bridge.revertRetro(proxy: proxy)
        applyingEdit = false
        bridge.revertedRetro = false
        restoreUndo = nil; undoOfferActive = false
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }

    private func revertAutoCorrect() {
        let fixed = bridge.autoCorrectUndo?.fixed
        applyingEdit = true
        let ok = bridge.revertAutoCorrect(proxy: Proxy(p: textProxy))
        applyingEdit = false
        if ok, let orig = bridge.revertedAutoCorrect {
            bridge.revertedAutoCorrect = nil
            autoCorrectReverted(orig, fixed: fixed)
        }
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }

    private func autoCorrectReverted(_ original: String, fixed: String?) {
        if autoCorrectRejected.add(original) {
            UserDefaults.standard.set(autoCorrectRejected.encode(), forKey: Self.rejectedKey)
        }
        acMemo = nil
        if let l = lastLearned, l.word == fixed {
            if let r = l.receipt { langModel.retract(r) }
            lastWord = l.prev1; lastWord2 = l.prev2
        }
        lastLearned = nil
        commitAndLearn(original)
    }

    private static var hermetic: Bool {
        #if DEBUG
        debugHermetic
        #else
        false
        #endif
    }

    private func loadSupplementaryLexicon() {
        guard lexiconWords.isEmpty, !Self.hermetic else { return }
        supplementaryLexicon.get { [weak self] pairs in
            var words: Set<String> = []
            for e in pairs {
                for s in [e.input, e.text] {
                    for w in s.lowercased().split(whereSeparator: { !$0.isLetter }) where w.count >= 2 {
                        words.insert(String(w))
                    }
                }
            }
            self?.lexiconWords = words
        }
    }

    private func loadSystemTextReplacements(_ settings: KeyboardSettings) {
        systemReplacements.load(settings: settings, bridge: { [weak self] in self?.bridge }) { [weak self] entries in
            guard let self else { return }
            TouchLog.write("system text replacement: \(entries.count)")
            if self.hasFullAccess {
                SystemTextReplacement.writeSnapshot(.init(entries), to: UserDefaultsProvider.shared)
            }
        }
    }

    private static func singleDigit(_ s: String) -> Character? {
        guard s.count == 1, let c = s.first, c.isASCII, c.isNumber else { return nil }
        return c
    }

    private var suggestionGen = 0
    private lazy var suggestDebounce: MainDebouncer = {
        let d = MainDebouncer()
        d.action = { [weak self] in
            guard let self, self.suggestDebounceGen == self.suggestionGen else { return }
            self.updateSuggestions()
        }
        return d
    }()
    private var suggestDebounceGen = 0
    private var addTonesSetting = false
    private var numberChipsSetting = true
    private var phraseSetting = false
    private var properNamesSetting = true
    private var rawKeysSetting = true
    private var shownNames: [String: ProperNames.Match] = [:]
    private var mathResultsSetting = true
    private var emojiSuggestSetting = true
    private var slotWant = SuggestionCount.autoSlots
    private var pasteButtonSetting = true
    private var trackpadActive = false
    private var trackpadContext = TrackpadContext()
    private var trackpadCharsPerLine = 0
    private var trackpadAdvance: (UIContentSizeCategory, Double)?
    private var suggestReq = 0
    private static let suggestQueue = DispatchQueue(label: "com.vstar.keyk.suggest",
                                                    qos: .userInitiated)
    private var lastInsertWasSpace = false
    private var autoShiftOn = false
    private var suggestionsActive = true
    private var stripMode = StripMode.full
    private var urlChips: [URLChips.Chip] = []
    private var suggestAnywaySetting = true
    private var learnWordsSetting = true
    private var lowercaseSuggestions = false
    private var lastKeyWasEmailTrigger = false
    private var numberSpaces = 99
    private var numberChip: NumberChip?
    private var mathArmed = false
    private var mathChip: NumberChip?
    private var emailChips: [EmailDomains.Chip] = []
    private var restoreUndo: (raw: String, composed: String)?
    private var undoOfferActive = false
    private var ctxCacheKey: String?
    private var ctxCache: Set<String> = []

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    private var presentationStyle: UIUserInterfaceStyle {
        let v = isViewLoaded ? view.traitCollection.userInterfaceStyle : .unspecified
        return v == .unspecified ? traitCollection.userInterfaceStyle : v
    }
    private var presentationDark: Bool {
        AppearancePolicy.presentationDark(fieldAppearance: fieldTraits?.appearance, viewStyle: presentationStyle,
                                          controllerStyle: traitCollection.userInterfaceStyle)
    }

    override func viewDidAppear(_ animated: Bool) {
        if TouchLog.enabled {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.probeReady = true; self.probeKeys = 0; self.probePrev = nil; self.probeHostEvents = 0
                self.probeField("appear")
            }
        }
        #if DEBUG
        let perfDidStart = CACurrentMediaTime()
        defer {
            let now = CACurrentMediaTime()
            NSLog("VTKB perf didAppear body %.2f ms, will→did %.1f ms, fullBuilds=%d cacheSwaps=%d",
                  (now - perfDidStart) * 1000, (now - perfWillStart) * 1000,
                  KeyboardView.perfFullBuilds, KeyboardView.perfCacheSwaps)
        }
        #endif
        super.viewDidAppear(animated)
        if TouchLog.enabled {   // #223: didAppear trước/sau khung cao bất thường?
            TouchLog.write(ShowTraceFormat.didAppear(
                sinceWillAppear: willAppearAt.map { CACurrentMediaTime() - $0 }, viewHeight: view.bounds.height))
        }
        StartupTrace.event("viewDidAppear")
        FrameTrace.event("viewDidAppear")
        StartupTrace.span("didAppear") { didAppearBody() }
    }

    private func didAppearBody() {
        postFrame.flush()   // thường đã chạy (sau khung đầu); chưa thì chạy nốt trước khi đối chiếu
        KeyboardView.releaseSystemTouchDelays(for: view)
        if appearance.didAppear(tornDown: keyboard?.isTornDown ?? true) {
            TouchLog.write("appear: didAppear without config (torn=\(keyboard?.isTornDown == true ? 1 : 0)) → configure")
            configureForAppearance(reason: "didAppear")
        }
        refreshFieldTraits()
        keyboard?.updateDark(presentationDark)
        let globe = realNeedsSwitchKey
        keyboard?.setNeedsGlobe(globe)
        GlobeMemory.record(globe)        // đoán trước khung đầu của lần hiện sau
        refreshFullAccessIfChanged()
        pushSwipeLayout(prepare: true)   // frame phím đã thật → dựng template ở nền
        keyboard?.scheduleSnapshotCapture()
        let pasteBefore = pasteCached
        pasteCheckedAt = .distantPast
        if suggestionsActive,
           bridge.composedWord.isEmpty, pasteOffer() != pasteBefore {
            updateSuggestions()
        }
        DispatchQueue.global(qos: .utility).async {
            if let mb = Self.memoryFootprintMB() { NSLog("VTKB mem: %.1f MB", mb) }
        }
        #if DEBUG
        dumpGeometry("didAppear")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.dumpGeometry("didAppear+1.5s")
        }
        #endif
    }

    #if DEBUG
    private func dumpGeometry(_ tag: String) {
        let log = OSLog(subsystem: "com.vstar.keyk.keyboard.geom", category: "geom")
        let w = view.window
        let inWindow = w.map { view.convert(view.bounds, to: $0) } ?? .zero
        os_log("[%{public}@] view.bounds=%{public}@ inWindow=%{public}@ window.bounds=%{public}@",
               log: log, type: .default, tag,
               NSCoder.string(for: view.bounds), NSCoder.string(for: inWindow),
               NSCoder.string(for: w?.bounds ?? .zero))
        os_log("[%{public}@] safeArea=%{public}@ additional=%{public}@ kbFrame=%{public}@ kbSafe=%{public}@",
               log: log, type: .default, tag,
               NSCoder.string(for: view.safeAreaInsets), NSCoder.string(for: additionalSafeAreaInsets),
               NSCoder.string(for: keyboard?.frame ?? .zero),
               NSCoder.string(for: keyboard?.safeAreaInsets ?? .zero))
        var chain: [String] = []
        var v: UIView? = view
        while let cur = v {
            chain.append("\(type(of: cur))\(NSCoder.string(for: cur.frame)) sa=\(NSCoder.string(for: cur.safeAreaInsets))")
            v = cur.superview
        }
        os_log("[%{public}@] chain: %{public}@", log: log, type: .default, tag,
               chain.joined(separator: " > "))
    }
    #endif

    nonisolated private static func memoryFootprintMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<Int32>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        return Double(info.phys_footprint) / 1_048_576
    }

    private func insertTemplate(label: String, _ s: String) {
        if s.hasPrefix("https://"), let url = URL(string: s) {
            if Self.dynamicLinks.contains(s) { rawInsert(s); return }
            DynamicPhraseFetch.start(url) { [weak self] result in
                KeyboardViewController.dynamicLinks.note(s, result)
                if case let .text(body) = result { self?.rawInsert(body) } else { self?.rawInsert(s) }
            }
            return
        }
        rawInsert(TemplateSend.text(label: label, text: s, sendLabel: templatesSendLabelSetting))
    }

    private static var dynamicLinks = DynamicLinkMemory()

    private func rawInsert(_ s: String) {
        addTonesUndo = nil
        suggestionSnap = nil
        applyingEdit = true
        defer { applyingEdit = false }
        let composed = bridge.composedWord
        if canDeleteBefore(composed, what: "template") {
            for _ in 0..<composed.count { textProxy.deleteBackward() }
        }
        textProxy.insertText(s)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }

    private func panelInsert(_ s: String) {
        addTonesUndo = nil
        suggestionSnap = nil
        applyingEdit = true
        defer { applyingEdit = false }
        textProxy.insertText(s)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        updateAutoShift()
        updateSuggestions()
    }

    private var panelFieldIsSecure: Bool {
        let p = textProxy
        return vtSafe(false) { (p as UITextInputTraits).isSecureTextEntry == true }
    }

    private func panelTypedText() -> String {
        guard !panelFieldIsSecure, let before = textProxy.documentContextBeforeInput else { return "" }
        let line = before.split(separator: "\n").last.map(String.init) ?? ""
        return line.split(separator: " ").suffix(4).joined(separator: " ")
    }

    private func performQuickAction(_ action: QuickAction) {
        let p = textProxy
        switch action {
        case .paste:
            guard hasFullAccess else { showTranslateNotice(L("Cần bật Toàn quyền để dán")); return }
            guard let s = pasteboard.string, !s.isEmpty else { showTranslateNotice(L("Chưa có gì để dán")); return }
            panelInsert(s)
        case .copy:
            guard hasFullAccess else { showTranslateNotice(L("Cần bật Toàn quyền để sao chép")); return }
            guard !panelFieldIsSecure else { return }
            let selected = vtSafe(nil) { p.selectedText } ?? ""
            let text = selected.isEmpty
                ? (p.documentContextBeforeInput ?? "") + (p.documentContextAfterInput ?? "")
                : selected
            guard !text.isEmpty else { showTranslateNotice(L("Chưa có chữ để chép")); return }
            UIPasteboard.general.string = text
            showTranslateNotice(selected.isEmpty ? L("Đã chép đoạn quanh con trỏ") : L("Đã sao chép"))
        case .cut:
            guard hasFullAccess else { showTranslateNotice(L("Cần bật Toàn quyền để cắt")); return }
            guard !panelFieldIsSecure else { return }
            guard let selected = vtSafe(nil, { p.selectedText }), !selected.isEmpty else {
                showTranslateNotice(L("Bôi đen chữ cần cắt trước")); return
            }
            guard selected.count <= 500 else { showTranslateNotice(L("Đoạn quá dài, hãy cắt bằng menu của app")); return }
            UIPasteboard.general.string = selected
            applyingEdit = true
            p.deleteBackward()
            applyingEdit = false
            bridge.reset()
        case .history:
            guard hasFullAccess else {
                showTranslateNotice(L("Bật Toàn quyền cho bàn phím trong Cài đặt để dùng Lịch sử")); return
            }
            // bấm Lịch sử lần đầu = bật tính năng lưu clipboard
            if !clip.historyEnabled {
                UserDefaults(suiteName: AppFlavor.appGroup)?.set(true, forKey: ClipboardFeature.historyKey)
                clip.load(from: UserDefaultsProvider.shared)
                keyboard.setClipboardButton(visible: clip.historyEnabled)
            }
            toggleClipboardPanel()
        case .left, .right:
            bridge.reset()
            p.adjustTextPosition(byCharacterOffset: action == .left ? -1 : 1)
        case .deleteWord:
            deleteWordBackward()
        case .newline:
            panelInsert("\n")
        }
    }

    private func copyGif(_ url: URL) {
        guard hasFullAccess else { return }
        showTranslateNotice(L("Đang tải GIF…"))
        GiphyAPI.session.dataTask(with: url) { [weak self] data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                guard let self else { return }
                guard ok, let data else { self.showTranslateNotice(L("Không tải được GIF")); return }
                UIPasteboard.general.setData(data, forPasteboardType: "com.compuserve.gif")
                self.showTranslateNotice(L("Đã chép GIF, giữ ô chat rồi chọn Dán"))
            }
        }.resume()
    }

    private func clearAllText() {
        let p = textProxy
        CompositionSync.moveToEnd(contextAfter: { p.documentContextAfterInput },
                                  adjust: { p.adjustTextPosition(byCharacterOffset: $0) })
        CompositionSync.clearBefore(context: { p.documentContextBeforeInput },
                                    deleteBackward: { p.deleteBackward() })
    }

    fileprivate var templatesSettingEnabled: Bool {
        let d = UserDefaultsProvider.shared
        return d?.object(forKey: "templatesEnabled") == nil || d?.bool(forKey: "templatesEnabled") == true
    }

    private func addTemplateFromKeyboard() {
        let p = textProxy
        let secure = vtSafe(false) { (p as UITextInputTraits).isSecureTextEntry == true }
        let selection: String? = secure ? nil : vtSafe(nil) { p.selectedText }
        let src = QuickTemplate.source(selection: selection) {
            guard !secure else { return nil }
            return QuickTemplate.newestClip(self.clip.items(now: Date().timeIntervalSince1970)
                .map { (text: $0.text, at: $0.at, sensitive: $0.sensitive) })
        }
        saveQuickTemplate(src)
    }

    fileprivate func saveQuickTemplate(_ source: String?) {
        guard hasFullAccess, let d = UserDefaultsProvider.shared else { return }
        DynamicSnippets.migrateIfNeeded(d)
        let stored = d.array(forKey: DynamicSnippets.storeKey) as? [[String: String]]
        if d.object(forKey: DynamicSnippets.storeKey) != nil, stored == nil { return }   // dữ liệu lạ: không đè
        let current = QuickTemplate.current(stored: stored, defaults: KeyboardView.defaultTemplates)
        let r = QuickTemplate.add(current, source: source)
        if let list = r.list {
            d.set(list, forKey: DynamicSnippets.storeKey)
            keyboard?.templatesChanged()
        }
        showTranslateNotice(r.message)
    }

    private func openTemplatesInApp(_ host: String = "maucau") {
        guard let url = URL(string: "\(AppFlavor.urlScheme)://\(host)") else { return }
        openExternal(url)
    }

    private func openExternal(_ url: URL) {
        let sel = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let r = responder {
            if let app = r as? UIApplication {
                app.open(url, options: [:], completionHandler: nil)
                return
            }
            if r.responds(to: sel) {
                r.perform(sel, with: url)
                return
            }
            responder = r.next
        }
        extensionContext?.open(url)   // đường chính thống, một số iOS chấp nhận
    }

    private func deleteWordBackward() {
        applyingEdit = true
        defer { applyingEdit = false }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        let before = textProxy.documentContextBeforeInput ?? ""
        guard !before.isEmpty else { return }
        let count = WordDelete.charsToDelete(context: before, words: 1)
        for _ in 0..<max(count, 1) { textProxy.deleteBackward() }
        updateAutoShift()
        updateSuggestions()
    }

    private var cheer = CheerWords.Matcher()

    private func fxWordBoundary(_ word: String, prev: String?) {
        if let b = keyboard?.buddy, !word.isEmpty { b.wordCommitted(word, prev: prev, prev2: lastWord2) }
        guard let fx = keyboard?.keyEffects, fx.wantsBoundaryWord, !word.isEmpty else { return }
        if let table = fx.themeFx?.keywords, let i = table.lookup(word: word, prev: prev) { fx.queueThemeKeyword(i) }
        guard fx.effect.needsBoundaryWord else { return }
        if fx.effect == .keyword {
            guard swipeCombo.boundary(word) else { return }   // từ vuốt đã nổ lúc vuốt: không nổ lần hai
            if let k = KeywordBursts.lookup(word: word, prev: prev) { fx.queueKeyword(k) }   // Từ khoá: pháo đỏ / lì xì…
            return
        }
        if fx.effect == .reps {   // Rep (Gym): "gym", "tập", "beast mode"… ⇒ BEAST MODE
            if RepsFx.isKeyword(word: word, prev: prev, prev2: lastWord2) { fx.queueBeastMode() }
            return
        }
        if fx.effect == .rainbowburst {   // Tự hào: "love is love", "tự hào", "pride", "yêu là yêu" ⇒ cờ + tim
            if PrideKeywords.matches(word: word, prev: prev, prev2: lastWord2) { fx.queuePride() }
            return
        }
        guard let e = EmojiWords.lookup(word: word, prev: prev) else { return }
        fx.queueEmoji(e)
    }

    private var swipeCombo = SwipeKeywordCombo()

    private func fxSwipeKeyword(_ word: String, path: SwipePath) {
        guard let fx = keyboard?.keyEffects, fx.effect == .keyword, path.count > 0, bridge.isSwipeWordOpen else { return }
        guard let k = swipeCombo.swiped(word, prev: lastWord) else { return }
        fx.queueKeyword(k)
        let j = path.count - 1
        fx.emit(at: CGPoint(x: CGFloat(path.xs[j]), y: CGFloat(path.ys[j]) + TouchGeometry.yOffset))
    }

    private func fxCheer(word: String, symbol: String? = nil, end: Bool = false) {
        guard let fx = keyboard?.keyEffects, fx.effect == .goal else { return }
        if cheer.feed(word: word, symbol: symbol, end: end) { fx.queueCheer() }
    }

    private func fxComposeBefore() -> String? {
        guard let fx = keyboard?.keyEffects, fx.effect.needsComposeDiff else { return nil }
        return bridge.composedWord
    }

    private func fxComposeDiff(_ before: String, typed: String) {
        guard let fx = keyboard?.keyEffects else { return }
        let after = bridge.composedWord
        switch fx.effect {
        case .tone: if let t = ToneMarks.detect(before: before, after: after) { fx.queueTone(t) }
        case .letters: if let g = FlyingLetters.glyph(before: before, after: after, typed: typed) { fx.queueLetter(g) }
        case .tokens: if let g = FlyingLetters.glyph(before: before, after: after, typed: typed) { fx.queueToken(g) }
        default: break
        }
    }

    private func resumeContext(before: String, word: String) {
        let (p1, p2) = CompositionSync.contextBefore(before, word: word)
        lastWord = p1.flatMap { UserLangModel.learnable($0) ? $0 : nil }
        lastWord2 = lastWord == nil ? nil : p2.flatMap { UserLangModel.learnable($0) ? $0 : nil }
        prepareTouchContext()
    }

    private func commitAndLearn(_ word: String, accepted: Bool = false) {
        guard !word.isEmpty else { return }
        swipeCombo.reset()
        let parts = ShortcutLearning.words(word)
        if parts.count != 1 || parts.first != word {
            for p in parts { commitAndLearn(p, accepted: accepted) }
            if parts.isEmpty { lastWord = nil; lastWord2 = nil }
            return
        }
        let receipt = learnEnabled ? langModel.record(word: word, after: lastWord, prev2: lastWord2,
                                                      weight: accepted ? 2 : 1,
                                                      caseEvidence: casingEvidence(word)) : nil
        lastLearned = (word, receipt, lastWord, lastWord2)
        if UserLangModel.learnable(word) {
            lastWord2 = lastWord
            lastWord = word
            if swipe != nil, swipeEnglishSetting {   // tắt vuốt / vuốt tiếng Anh ⇒ 0 chi phí
                langRecent.append(word)
                if langRecent.count > SwipeLangContext.window { langRecent.removeFirst() }
            }
        } else {
            lastWord = nil; lastWord2 = nil
        }
        prepareTouchContext()
    }

    private func casingEvidence(_ word: String) -> Bool {
        guard DisplayCase.casingEvidence(word, prev: lastWord) else { return false }
        guard word.contains(where: { $0.isUppercase }) else { return true }
        let autocap = vtSafe(nil) { self.textProxy.autocapitalizationType ?? nil }
        return autocap != .words && autocap != .allCharacters
    }

    private static let emailSuffixes = ["gmail.com", "yahoo.com", "outlook.com"]
    private static let domainTLDs = ["com", "vn", "net"]

    private var suggestionShift: SuggestionCase.Shift {
        let s = keyboard?.suggestionShift ?? .off
        return lowercaseSuggestions && s == .once ? .off : s
    }
    private var barShift: SuggestionCase.Shift = .off
    private var shiftRefreshQueued = false

    private func caseForContext(_ w: String, typed: String = "") -> String {
        let base = lowercaseSuggestions ? w.lowercased() : w
        return SuggestionCase.display(base, shift: suggestionShift, typed: typed)
    }

    private func displayCase(_ w: String, after prev: String? = nil) -> String {
        lowercaseSuggestions ? w.lowercased() : properCase(w, after: prev)
    }

    private func withLearnedPhrases(composed: String, pool: [VNSuggest.Match],
                                    fixed: [PhraseSuggest.Phrase]) -> [PhraseSuggest.Phrase] {
        guard phraseSetting, !bridge.englishMode, composed.count >= PhraseSuggest.minTyped else { return fixed }
        let limit = max(PhraseSuggest.limit(forSlots: slotWant), fixed.count)
        guard limit > 0, let seed = SeedPairs.ifLoaded else { return fixed }
        let fs = filterSensitive
        let learned = LearnedPhrases.build(
            LearnedPhrases.heads(composed, pool: pool.prefix(LearnedPhrases.maxHeads).map(\.word)),
            src: langModel.learnedSource(seed: seed), limit: limit, prev: lastWord, prev2: lastWord2,
            allowed: { w, a, p2 in !SensitiveWords.filter([w], after: a, prev2: p2, enabled: fs).isEmpty })
        return LearnedPhrases.combine(learned, fixed: fixed, limit: limit)
    }

    private func withNextPhrases(_ next: [String], prev: String) -> [String] {
        guard phraseSetting, !next.isEmpty, PhraseSuggest.limit(forSlots: slotWant) > 0,
              let seed = SeedPairs.ifLoaded, let lm = SyllableLM.shared else { return next }
        let fs = filterSensitive
        let allowed: (String, String?, String?) -> Bool = { w, a, p2 in
            !SensitiveWords.filter([w], after: a, prev2: p2, enabled: fs).isEmpty
        }
        var out = next
        var changed = false
        var src: LearnedPhrases.Source?
        for i in next.indices {
            guard let parts = PhraseSuggest.nextParts(next[i], prev: prev, allowed: allowed, lm: lm) else { continue }
            let s = src ?? langModel.learnedSource(seed: seed)
            src = s
            guard PhraseSuggest.nextPersonalOK(parts, prev: prev, src: s) else { continue }
            let text = phraseDisplay(PhraseSuggest.Phrase(parts: parts, score: 0), composed: "")
            let key = text.lowercased()
            if out.indices.contains(where: { $0 != i && out[$0].lowercased() == key }) { continue }
            out[i] = text
            changed = true
        }
        if changed { shownNames = [:] }
        return out
    }

    private func placeWithPhrases(_ set: inout KeyboardView.SuggestionSet, words: [String],
                                  phrases: [PhraseSuggest.Phrase], composed: String,
                                  names: [ProperNames.Match] = [], wordLimit: Int? = nil) {
        let shownPhrases = phrases.map { phraseDisplay($0, composed: composed) }
        let strongNames = names.filter(\.strong).map { caseForContext($0.name, typed: composed) }
        let weakNames = names.filter { !$0.strong }.map { caseForContext($0.name, typed: composed) }
        let shown = ProperNames.place(words.prefix(wordLimit ?? max(slotWant, 2)).map { caseForContext(displayCase($0, after: lastWord), typed: composed) },
                                      front: strongNames + shownPhrases, back: weakNames)
        set.word = shown.first
        set.word2 = shown.dropFirst().first
        let wordSlots = set.literal == nil ? slotWant : slotWant - 1
        if wordSlots > 2 { set.moreWords = Array(shown.dropFirst(2).prefix(wordSlots - 2)) }
    }

    private func phraseDisplay(_ p: PhraseSuggest.Phrase, composed: String) -> String {
        let lm = langModel
        return caseForContext(lowercaseSuggestions ? p.text
                              : PhraseSuggest.properCase(p.parts, after: lastWord) { DisplayCase.resolve($0, after: $1, learned: { lm.learnedCase($0) }) },
                              typed: composed)
    }

    private func properCase(_ w: String, after prev: String? = nil) -> String {
        let lm = langModel
        return DisplayCase.resolve(w, after: prev, learned: { lm.learnedCase($0) })
    }

    private func shiftChanged() {
        guard !shiftRefreshQueued else { return }
        shiftRefreshQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.shiftRefreshQueued = false
            guard !self.applyingEdit, self.suggestionsActive else { return }
            let s = self.suggestionShift
            guard s != self.barShift else { return }
            if !self.bridge.composedWord.isEmpty, s != .capsLock, self.barShift != .capsLock {
                self.barShift = s
                return
            }
            self.updateSuggestions()
        }
    }

    private func padWords(_ base: [String], need: Int, typed: String = "", afterWord: Bool = false) -> [String] {
        guard base.count < need else { return Array(base.prefix(need)) }
        if afterWord, let prev = lastWord, !SuggestRank.padsWithTopWords(prev, english: bridge.englishMode,
                                                                         isEnglish: { SwipeEnglish.containsIfLoaded($0) ?? false }) {
            let p2 = lastWord2, fs = filterSensitive
            return SuggestRank.englishNextFill(base, table: EnglishNext.next(after: prev), need: need, typed: typed,
                                               filter: { SensitiveWords.filter($0, after: prev, prev2: p2, enabled: fs) },
                                               display: { caseForContext(properCase($0), typed: typed) })
        }
        let top = bridge.englishMode ? (SwipeEnglish.topIfLoaded ?? []) : langModel.topWords(limit: need + 12)
        let candidates = SensitiveWords.filter(top, after: lastWord, prev2: lastWord2, enabled: filterSensitive)
            .map { caseForContext(properCase($0), typed: typed) }
        return SuggestionFill.pad(base, with: candidates, need: need, excluding: typed)
    }

    private func refreshToolStripChip() {
        guard toolStripActive, translateNotice != nil || textToolUndo != nil || toolStripChipShown else { return }
        let chip = KeepToolStrip.chip(toolStrip: true, composing: !bridge.composedWord.isEmpty,
                                      notice: translateNotice?.text, toolUndo: textToolUndo != nil)
        toolStripChipShown = chip != nil
        var set: KeyboardView.SuggestionSet?
        switch chip {
        case .notice(let t)?:
            var s = KeyboardView.SuggestionSet()
            s.actionLabel = t; s.actionPayload = KeyboardView.translateNoticeToken
            set = s
        case .toolUndo?:
            var s = KeyboardView.SuggestionSet()
            s.restoreLabel = L("\u{21A9}\u{FE0E} Hoàn tác"); s.restorePayload = KeyboardView.toolUndoToken
            set = s
        case nil: set = nil
        }
        keyboard.showToolStripChip(set)
    }

    private func updateSuggestions() {
        #if DEBUG
        debugSuggestionPasses += 1
        #endif
        suggestReq += 1                  // lượt mới → kết quả nền cũ (nếu có) bỏ
        barShift = suggestionShift
        guard suggestionsActive else {
            if toolStripActive { refreshToolStripChip() }   // chỉ chip phản hồi, không tính gợi ý
            return
        }
        let composed = bridge.composedWord
        var set = KeyboardView.SuggestionSet()
        numberChip = nil; mathChip = nil; emailChips = []; urlChips = []
        if stripMode == .tools {
            showToolsOnly(composing: !composed.isEmpty)
            return
        }
        if fieldTraits?.wantsURLChips == true {
            let p = textProxy
            let before = p.documentContextBeforeInput ?? "", after = p.documentContextAfterInput ?? ""
            if StripMode.prefersURLChips(before: before, after: after),
               !URLChips.chips(before: before, after: after).isEmpty {
                showToolsOnly(composing: !composed.isEmpty)
                return
            }
        }
        if fieldTraits?.inputKind == .email {
            emailChips = textProxy.documentContextBeforeInput
                .map { EmailDomains.chips(before: $0) } ?? []
            keyboard.showSuggestions(.init(nextWords: emailChips.map(\.label)))
            return
        }
        if let s = swipeSuggest {
            if bridge.isSwipeWordOpen, composed == s.current {
                keyboard.hidePasteCard()
                set.nextWords = s.alts
                if let u = swipeReviseUndo {
                    set.actionLabel = "\u{21A9}\u{FE0E} \(u.old)"
                    set.actionPayload = KeyboardView.undoReviseToken
                }
                keyboard.showSuggestions(set)
                return
            }
            swipeSuggest = nil
            swipeReviseUndo = nil
        }
        if composed.isEmpty, undoOfferActive, let u = restoreUndo {
            set.literal = u.composed
        }
        if composed.isEmpty, wordSwipeRestore != nil { set.restoreLabel = L("\u{21A9}\u{FE0E} Khôi phục") }
        if composed.isEmpty, textToolUndo != nil {
            set.restoreLabel = L("\u{21A9}\u{FE0E} Hoàn tác")
            set.restorePayload = KeyboardView.toolUndoToken
        }
        if composed.isEmpty, lastKeyWasEmailTrigger,
           let before = textProxy.documentContextBeforeInput,
           let last = before.split(separator: " ").last {
            if last.hasSuffix("@"), last.count > 1 {
                keyboard.showSuggestions(.init(nextWords: Self.emailSuffixes))
                return
            }
            if last.hasSuffix("."), last.count > 1,
               last.dropLast().allSatisfy({ $0.isLetter || $0.isNumber }) {
                keyboard.showSuggestions(.init(nextWords: Self.domainTLDs))
                return
            }
        }
        if !composed.isEmpty {
            keyboard.hidePasteCard()
            let req = suggestReq, gen = suggestionGen, b = bridge
            let raw = b.rawWord, predicted = b.predictedCommit, wantFix = b.autoFixAdjacent
            let prev = lastWord, prev2 = lastWord2, english = b.englishMode
            let wantPlan = correctionHintActive && wordTouchesOk && !english
            let phraseLimit = phraseSetting && !english ? PhraseSuggest.limit(forSlots: slotWant) : 0
            let phraseWide = PhraseSuggest.wideLimit(forSlots: slotWant)
            let slots = slotWant
            let namesOn = properNamesSetting && !english
            let fs = filterSensitive
            Self.suggestQueue.async { [weak self] in
                let pool = english ? SwipeEnglish.completions(composed, limit: 24)
                    : VNSuggest.matches(composed, poolLimit: 24, excluding: composed.lowercased())
                let fix = !english && pool.isEmpty && wantFix
                    ? AdjacentKeyFixer.lexiconCorrection(raw: raw, bridge: b) : nil
                let slip = fix == nil && wantFix ? AdjacentKeyFixer.lexiconToneSlip(raw: raw, bridge: b) : nil
                let pmi = english ? nil : SuggestRank.inlinePmi(pool, prev: prev, prev2: prev2)
                let en = english || !EnglishAssist.eligible(raw: raw) ? nil
                    : EnglishAssist.suggest(raw: raw, composed: composed, pool: pool,
                                            typedFreq: VNSuggest.frequency(of: composed))
                let plan = wantPlan && pool.isEmpty
                    ? AutoCorrect.plan(raw: raw, compose: { b.composeTrial($0) },
                                       frequency: { VNSuggest.frequency(of: $0) },
                                       hasCompletion: { !VNSuggest.matches($0, poolLimit: 1).isEmpty })
                    : nil
                if phraseLimit > 0 { SeedPairs.warm() }   // bảng seed cho cụm tự học (main đọc ifLoaded)
                let phrases = phraseLimit == 0 ? [] : PhraseSuggest.build(
                    composed, pool: pool, prev: prev, limit: phraseLimit, wide: phraseWide, prev2: prev2,
                    allowed: { w, a, p2 in !SensitiveWords.filter([w], after: a, prev2: p2, enabled: fs).isEmpty })
                let fill = phraseLimit == 0 || pool.count + phrases.count >= slots ? [] : PhraseSuggest.fill(
                    composed, pool: pool, prev: prev, limit: slots, prev2: prev2,
                    allowed: { w, a, p2 in !SensitiveWords.filter([w], after: a, prev2: p2, enabled: fs).isEmpty })
                let names = namesOn ? ProperNames.lookup(composed, prev: prev, prev2: prev2) : []
                DispatchQueue.main.async {
                    guard let self, req == self.suggestReq, gen == self.suggestionGen,
                          self.bridge === b, b.composedWord == composed,
                          self.suggestionsActive
                    else { return }
                    self.showComposingSuggestions(composed: composed, raw: raw, predicted: predicted,
                                                  pool: pool, pmi: pmi, fix: fix, slip: slip, english: en,
                                                  plan: plan, phrases: phrases, fill: fill, names: names)
                }
            }
            return
        } else if bridge.englishMode {
            let personal = lastWord.map { langModel.nextWords(after: $0, prev2: lastWord2, limit: 12) } ?? []
            let en = SensitiveWords.filter(personal.filter { SwipeEnglish.containsIfLoaded($0.lowercased()) ?? false },
                                           after: lastWord, prev2: lastWord2, enabled: filterSensitive).prefix(slotWant)
            set.nextWords = padWords(en.map { caseForContext($0) }, need: slotWant, afterWord: true)
        } else if let prev = lastWord {
            let p2 = lastWord2, lm = langModel, fs = filterSensitive
            let personal = SensitiveWords.filter(lm.nextWords(after: prev, prev2: p2, limit: 6), after: prev, prev2: p2, enabled: fs)
            let chain = SensitiveWords.filter(SensitiveWords.chain(after: prev, prev2: p2), after: prev, prev2: p2, enabled: fs)
            let next = SuggestRank.nextFill(prev, prev2: p2, personal: personal,
                                            triCount: { w in p2.map { lm.trigramCount($0, prev, w) } ?? 0 },
                                            filter: { SensitiveWords.filter($0, after: prev, prev2: p2, enabled: fs) },
                                            need: slotWant, chain: chain)
            set.nextWords = withNextPhrases(padWords(next.map { caseForContext(properCase($0, after: prev)) }, need: slotWant, afterWord: true),
                                            prev: prev)
        } else {
            let top = SensitiveWords.filter(langModel.topWords(limit: max(6, slotWant + 3)),
                                            enabled: filterSensitive)
                .prefix(slotWant).map { caseForContext(properCase($0)) }
            set.nextWords = padWords(Array(top), need: slotWant)
        }
        set.number = refreshNumberChip(idle: composed.isEmpty)
        set.math = refreshMathChip()
        if composed.isEmpty, pasteOffer() {
            set.paste = pasteButtonSetting; set.pasteIsImage = pasteIsImage
            let chips = fieldClipChips()
            set.clipChips = chips.map { ($0.label, KeyboardView.clipTokenPrefix + $0.value) }
        }
        if composed.isEmpty, set.literal == nil, !bridge.englishMode || addTonesUndo != nil {
            if addTonesUndo != nil {
                set.actionLabel = L("\u{21A9}\u{FE0E} Hoàn tác"); set.actionPayload = KeyboardView.undoTonesToken
                set.paste = false; set.clipChips = []
            } else if addTonesPlan() != nil {
                set.actionLabel = L("Thêm dấu"); set.actionPayload = KeyboardView.addTonesToken
            }
        }
        if composed.isEmpty, let u = bridge.autoCorrectUndo {
            set.actionLabel = "\u{21A9}\u{FE0E} \(u.original)"; set.actionPayload = KeyboardView.undoAutoCorrectToken
            set.literal = nil; set.paste = false; set.clipChips = []
        }
        if composed.isEmpty, let c = bridge.retroOffer {
            set.actionLabel = EngineBridge.retroLabel(c, context: textProxy.documentContextBeforeInput)
            set.actionPayload = KeyboardView.retroOfferToken
            set.literal = nil; set.paste = false; set.clipChips = []
        } else if composed.isEmpty, bridge.retroUndoAvailable {
            set.actionLabel = RetroEnglishUI.undoChipLabel; set.actionPayload = KeyboardView.undoRetroToken
            set.literal = nil; set.paste = false; set.clipChips = []
        }
        if composed.isEmpty, let u = swipeTypedUndo {
            set.actionLabel = "\u{21A9}\u{FE0E} \(u.edit.old)"; set.actionPayload = KeyboardView.undoReviseToken
            set.literal = nil; set.paste = false; set.clipChips = []
        }
        if composed.isEmpty, let n = translateNotice {
            set.actionLabel = n.text; set.actionPayload = KeyboardView.translateNoticeToken
            set.literal = nil; set.paste = false; set.clipChips = []
        }
        if composed.isEmpty, translateNotice == nil, let ai { ai.decorate(&set) }   // Apple Intelligence (tắt ⇒ nil)
        keyboard.showSuggestions(set)
    }

    private func refreshNumberChip(idle: Bool = false) -> String? {
        numberChip = nil
        if idle, numberChipsSetting, LunarDate.mayTrigger(lastWord),
           let before = textProxy.documentContextBeforeInput,
           let c = LunarDate.chip(before: before) {
            numberChip = c
            return c.display
        }
        guard numberChipsSetting, numberSpaces <= 1,
              let before = textProxy.documentContextBeforeInput else { return nil }
        numberChip = NumberChips.chip(before: before)
        if numberChip == nil, !NumberChips.digitNearCaret(before) { numberSpaces = 99 }
        return numberChip?.display
    }

    private func refreshMathChip() -> String? {
        mathChip = nil
        guard mathArmed, let before = textProxy.documentContextBeforeInput else { return nil }
        mathChip = MathResults.chipAtCaret(before: before)
        return mathChip?.display
    }

    private func showComposingSuggestions(composed: String, raw: String, predicted: String,
                                          pool: [VNSuggest.Match], pmi: [Float]?, fix: String?,
                                          slip: String? = nil, english: EnglishAssist.Result? = nil,
                                          plan: AutoCorrect.Plan? = nil,
                                          phrases fixedPhrases: [PhraseSuggest.Phrase] = [],
                                          fill: [PhraseSuggest.Phrase] = [],
                                          names: [ProperNames.Match] = []) {
        var set = KeyboardView.SuggestionSet()
        let phrases = withLearnedPhrases(composed: composed, pool: pool, fixed: fixedPhrases)
        shownNames = [:]
        for m in names where !m.context.isEmpty { shownNames[caseForContext(m.name, typed: composed).lowercased()] = m }
        set.literal = SuggestionSlots.literalSlot(composed: composed, raw: raw, predicted: predicted, rawKeys: rawKeysSetting)
        let wordSlots = set.literal == nil ? slotWant : slotWant - 1
        let manualHits = langModel.manualCompletions(composed)
        let pool = manualHits.isEmpty ? pool : {
            let low = Set(manualHits.map { $0.lowercased() })
            return manualHits.map { VNSuggest.Match(word: $0, freq: 255) } + pool.filter { !low.contains($0.word.lowercased()) }
        }()
        if !pool.isEmpty {
            let ctxKey = (lastWord ?? "") + "\u{1}" + (lastWord2 ?? "") + (filterSensitive ? "\u{1}" : "")
            if ctxKey != ctxCacheKey {
                let fs = filterSensitive, p2 = lastWord2
                ctxCache = lastWord.map {
                    Set(CuratedPairs.withNext(
                        SensitiveWords.dropPairs(SensitiveWords.chain(after: $0, prev2: p2)
                                                    + langModel.nextWords(after: $0, prev2: p2, limit: 24),
                                                 after: $0, prev2: p2, enabled: fs),
                        after: $0, prev2: p2))
                } ?? []
                ctxCacheKey = ctxKey
            }
            let lm = langModel
            let ranked = SensitiveWords.filter(
                SuggestRank.rankInline(pool, pmi: pmi, typedLen: composed.count,
                                       count: { lm.count(of: $0) }, ctx: ctxCache),
                after: lastWord, prev2: lastWord2, enabled: filterSensitive)
            let words = EnglishAssist.merge(vietnamese: ranked, english: englishWords(english))
            if phrases.isEmpty && names.isEmpty {
                set.word = words.first.map { caseForContext(displayCase($0, after: lastWord), typed: composed) }
                set.word2 = words.dropFirst().first.map { caseForContext(displayCase($0, after: lastWord), typed: composed) }
                if wordSlots > 2 {
                    set.moreWords = words.dropFirst(2).prefix(wordSlots - 2)
                        .map { caseForContext(displayCase($0, after: lastWord), typed: composed) }
                }
            } else {
                placeWithPhrases(&set, words: words, phrases: phrases, composed: composed, names: names)
            }
        } else if fix != nil || english != nil || !phrases.isEmpty || !names.isEmpty {
            let words = EnglishAssist.merge(vietnamese: fix.map { [$0] } ?? [], english: englishWords(english))
            placeWithPhrases(&set, words: words, phrases: phrases, composed: composed, names: names)
        }
        let slip = slip.map { caseForContext($0, typed: composed) }
        if let slip, slip != set.word {
            if set.word == nil { set.word = slip } else { set.word2 = slip }
        }
        set.number = refreshNumberChip()
        set.math = refreshMathChip()
        var emojis: [String] = []
        if emojiSuggestSetting {
            if let prev = lastWord {
                emojis = EmojiSuggest.emojis(for: prev.lowercased() + " " + composed.lowercased())
            }
            if emojis.isEmpty { emojis = EmojiSuggest.emojis(for: composed) }
            if emojis.isEmpty, raw != composed { emojis = EmojiSuggest.emojis(for: raw.lowercased()) }
            if emojis.isEmpty { emojis = EmojiSearch.typing(prev: lastWord, composed: composed, raw: raw) }
        }
        set.emojis = emojis
        if emojis.isEmpty, wordSlots > 0, slotWant > 1 || set.literal == nil {
            var base = [set.word, set.word2].compactMap { $0 } + set.moreWords
            if base.count < wordSlots, !fill.isEmpty {
                base = PhraseSuggest.appendFill(base, fill: fill.map { phraseDisplay($0, composed: composed) }, need: wordSlots)
            }
            let words = padWords(base, need: wordSlots, typed: composed)
            set.word = words.first
            set.word2 = words.count > 1 ? words[1] : nil
            set.moreWords = Array(words.dropFirst(2))
        }
        var shown: String?
        if let plan, let fix = correctionDecision(raw, plan: plan),
           let original = bridge.autoCorrectPreview(fix, context: textProxy.documentContextBeforeInput) {
            CorrectionHint.apply(&set, typed: original, fix: fix, need: slotWant - 1)
            if set.correction { shown = fix }
        }
        shownCorrection = (raw, shown)
        if let preview = bridge.shortcutPreview, !preview.contains("\n"), set.word != preview {
            if set.word != nil, let w2 = set.word2, !set.moreWords.isEmpty { set.moreWords.insert(w2, at: 0) }
            set.word2 = set.word ?? set.word2
            set.word = preview
        }
        keyboard.showSuggestions(set)
    }

    private func englishWords(_ r: EnglishAssist.Result?) -> EnglishAssist.Result? {
        EnglishAssist.filtered(r, after: lastWord, prev2: lastWord2, enabled: filterSensitive)
    }

    private var pasteSeenChange = -1
    private var pasteLogKey = ""
    private var pasteSeenAt = Date.distantPast
    private var pasteUsedChange = -1
    private var pasteCheckedAt = Date.distantPast
    private var pasteCached = false
    private var pasteIsImage = false
    private lazy var pasteOnce = PasteOfferOnce(offeredID: Self.loadPasteOffered()) { id in
        let d = UserDefaults.standard
        d.set(id, forKey: Self.pasteOfferedKey)
        d.set(Self.bootEpoch(), forKey: Self.pasteOfferedBootKey)
    }
    private static let pasteOfferedKey = "pasteOfferedChange"
    private static let pasteOfferedBootKey = "pasteOfferedBoot"
    private static func bootEpoch() -> Double {
        Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
    }
    private static func loadPasteOffered() -> Int? {
        let d = UserDefaults.standard
        guard d.object(forKey: pasteOfferedKey) != nil,
              abs(d.double(forKey: pasteOfferedBootKey) - bootEpoch()) < 120 else { return nil }
        return d.integer(forKey: pasteOfferedKey)
    }
    private func pasteOffer() -> Bool {
        guard pasteButtonSetting || clip.historyEnabled else { return false }
        guard hasFullAccess else { TouchLog.write("paste: no Full Access"); return false }
        let now = Date()
        if now.timeIntervalSince(pasteCheckedAt) >= 2 {
            pasteCheckedAt = now
            refreshPasteState(now: now)
        }
        if let last = textProxy.documentContextBeforeInput?.last,
           !last.isWhitespace { return false }
        return pasteCached && pasteOnce.canOffer(pasteSeenChange)
    }

    private func refreshPasteState(now: Date) {
        let pb = pasteboard
        let cc = pb.changeCount
        let has = pb.hasStrings
        if cc != pasteSeenChange {
            pasteSeenChange = cc; pasteSeenAt = now
            if has, cc != pasteUsedChange { autoCaptureClipboard(pb, change: cc) }
        }
        pasteIsImage = false
        pasteCached = cc != pasteUsedChange && has
            && now.timeIntervalSince(pasteSeenAt) < 180
            && pasteOnce.canOffer(cc)
        if TouchLog.enabled {
            let key = "\(cc)/\(pasteUsedChange)/\(has ? 1 : 0)/\(pasteCached ? 1 : 0)"
            if key != pasteLogKey {
                pasteLogKey = key
                TouchLog.write(String(format: "paste: cc=%d used=%d has=%d age=%.0fs → %d",
                                      cc, pasteUsedChange, has ? 1 : 0,
                                      now.timeIntervalSince(pasteSeenAt), pasteCached ? 1 : 0))
            }
        }
    }

    private func refreshFullAccessIfChanged() {
        let fa = hasFullAccess
        guard fa != appliedFullAccess else { return }
        TouchLog.write("fullAccess willAppear=\(appliedFullAccess ? 1 : 0) didAppear=\(fa ? 1 : 0)")
        appliedFullAccess = fa
        keyboard?.setClipboardButton(visible: clip.historyEnabled && fa)
        keyboard?.keypadPasteEnabled = fa
        keyboard?.templateAddEnabled = fa
        KeyboardView.hapticsEnabled = hapticSetting && fa
        if fa { reportStatusToApp() }
    }

    @discardableResult
    fileprivate func pasteFromClipboard() -> String? {
        let pb = pasteboard
        let t0 = CACurrentMediaTime()
        let str = pb.string
        let noPrompt = str != nil && CACurrentMediaTime() - t0 < 0.25
        UserDefaults(suiteName: AppFlavor.appGroup)?.set(noPrompt, forKey: "pasteNoPrompt")
        var pasted: String?
        if let s = str, !s.isEmpty {
            textProxy.insertText(s)
            clip.captured(s, change: pb.changeCount, now: Date().timeIntervalSince1970,
                          secureField: fieldTraits?.secure == true,
                          concealed: Self.isConcealed(pb))
            pasted = s
        }
        pasteUsedChange = pb.changeCount
        pasteOnce.used(pasteUsedChange)
        pasteCached = false
        bridge.reset(); lastWord = nil; lastWord2 = nil
        return pasted
    }

    private func pasteIntoKeypad() {
        guard let style = fieldTraits?.keypadStyle(isPad: UIDevice.current.userInterfaceIdiom == .pad) else { return }
        applyingEdit = true
        defer { applyingEdit = false }
        let pb = pasteboard
        let s = NumericKeypad.cleanPaste(pb.string, style: style)
        if !s.isEmpty { textProxy.insertText(s) }
        if TouchLog.enabled { TouchLog.write("keypadPaste inserted=\(s.count)") }
        pasteUsedChange = pb.changeCount
        pasteOnce.used(pasteUsedChange)
        pasteCached = false
        bridge.reset(); lastWord = nil; lastWord2 = nil
        updateSuggestions()
    }

    private func acceptSuggestion(_ item: String) {
        applyingEdit = true
        defer { applyingEdit = false }
        learnSettledSwipe()
        addTonesUndo = nil
        suggestionSnap = nil
        swipeTyped = nil; swipeTypedUndo = nil
        if item == KeyboardView.pasteImageToken {       // chỉ hướng dẫn → ẩn thẻ
            pasteUsedChange = pasteboard.changeCount
            pasteOnce.used(pasteUsedChange)
            pasteCached = false
            KeyboardView.clickModifier()
            updateSuggestions()
            return
        }
        if item == KeyboardView.pasteToken {
            pasteFromClipboard()
            KeyboardView.clickModifier()
            updateSuggestions()
            return
        }
        if item == KeyboardView.numberToken {
            acceptNumberChip()
            return
        }
        if item == KeyboardView.mathToken {
            acceptMathChip()
            return
        }
        if undoOfferActive, let u = restoreUndo, item == u.composed,
           bridge.composedWord.isEmpty {
            guard canDeleteBefore(u.raw, what: "undo-restore") else {
                restoreUndo = nil; undoOfferActive = false
                bridge.reset(); lastWord = nil; lastWord2 = nil
                updateSuggestions()
                return
            }
            for _ in 0..<u.raw.count { textProxy.deleteBackward() }
            textProxy.insertText(u.composed + " ")
            suggestionSnap = u.composed + " "
            restoreUndo = nil; undoOfferActive = false
            bridge.reset()
            commitAndLearn(u.composed, accepted: true)
            KeyboardView.clickModifier()
            updateAutoShift()
            updateSuggestions()
            return
        }
        restoreUndo = nil; undoOfferActive = false
        let isFragment = item.contains(".") || item.contains("@")   // gmail.com, com…
        let isWord = !isFragment && item.first?.isLetter == true
        if let m = shownNames[item.lowercased()] {
            shownNames = [:]
            if isWord && acceptProperName(item, m) { return }
            if isWord {
                acceptSuggestion(item.split(separator: " ").dropFirst(m.context.count).joined(separator: " "))
                return
            }
        }
        let composed = bridge.composedWord
        guard canDeleteBefore(composed, what: "suggestion") else {
            bridge.reset(); lastWord = nil; lastWord2 = nil
            updateAutoShift()
            updateSuggestions()
            return
        }
        for _ in 0..<composed.count { textProxy.deleteBackward() }
        let lead = isWord && composed.isEmpty
            && SwipeSpacing.needsLeadingSpace(before: textProxy.documentContextBeforeInput)
        let inserted = !isWord ? item : lead ? " " + item + " " : item + " "
        textProxy.insertText(inserted)
        if isWord { suggestionSnap = item + " " }
        keyboard?.buddy?.emojiInserted(item)
        bridge.reset()
        if isWord { commitAndLearn(item, accepted: true) } else { lastWord = nil; lastWord2 = nil }
        keyboard.releaseOneShotShift()     // như gõ một chữ: Shift một-lần nhả, Caps giữ
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func acceptProperName(_ item: String, _ m: ProperNames.Match) -> Bool {
        let composed = bridge.composedWord
        guard !composed.isEmpty, let before = textProxy.documentContextBeforeInput else { return false }
        let want = (m.context + [composed]).joined(separator: " ")
        guard before.count >= want.count else { return false }
        let tail = String(before.suffix(want.count))
        guard tail.lowercased() == want.lowercased(), canDeleteBefore(tail, what: "proper-name") else { return false }
        for _ in 0..<tail.count { textProxy.deleteBackward() }
        textProxy.insertText(item + " ")
        suggestionSnap = item + " "
        bridge.reset()
        for p in item.split(separator: " ").dropFirst(m.context.count) { commitAndLearn(String(p), accepted: true) }
        keyboard.releaseOneShotShift()
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
        return true
    }
}

extension KeyboardViewController {
    fileprivate func smartTouchPrior() -> ((Character) -> Float?)? {
        guard smartTouchFieldOk else { return nil }
        return TelexKeyPrior.sharedIfReady?.forTyping(
            bridge.rawWord, vniMode: bridge.vniMode,
            context: bridge.englishMode ? nil : sentenceContext?.current(prev: lastWord, prev2: lastWord2))
    }

    fileprivate func prepareTouchContext() {
        guard let s = sentenceContext, smartTouchFieldOk, !bridge.englishMode else { return }
        s.update(prev: lastWord, prev2: lastWord2)
    }

    private var smartTouchFieldOk: Bool {
        guard smartTouchSetting, let t = fieldTraits else { return false }
        return !t.passthrough && !t.secure && t.inputKind.isFreeText && !bridge.passthrough
    }

    fileprivate func smartTouchEndsWord(_ key: Character) -> Bool {
        guard smartTouchFieldOk, !bridge.isSwipeWordOpen, let prior = TelexKeyPrior.sharedIfReady else { return false }
        return SpaceGap.endsWord(bridge.rawWord, key: key,
                                 mode: bridge.englishMode ? .english : bridge.vniMode ? .vni : .telex, trie: prior.trie)
    }
}

extension KeyboardViewController {
    fileprivate func acceptEmailChip(_ c: EmailDomains.Chip) {
        applyingEdit = true
        defer {
            applyingEdit = false
            KeyboardView.clickModifier()
            updateSuggestions()
        }
        let before = textProxy.documentContextBeforeInput ?? ""
        guard EmailDomains.chips(before: before, limit: EmailDomains.providers.count).contains(c) else {
            TouchLog.write("failsafe: email chip context mismatch → skip")
            return
        }
        _ = bridge.boundary(c.insert, proxy: Proxy(p: textProxy))
        bridge.reset()
        lastWord = nil; lastWord2 = nil
    }

    fileprivate func showToolsOnly(composing: Bool) {
        var set = KeyboardView.SuggestionSet()
        if composing {
            keyboard.hidePasteCard()
        } else if pasteOffer() {
            set.paste = pasteButtonSetting; set.pasteIsImage = pasteIsImage
            let chips = fieldClipChips()
            set.clipChips = chips.map { ($0.label, KeyboardView.clipTokenPrefix + $0.value) }
        }
        if fieldTraits?.wantsURLChips == true {
            let p = textProxy
            urlChips = URLChips.chips(before: p.documentContextBeforeInput ?? "",
                                      after: p.documentContextAfterInput ?? "")
            set.nextWords = urlChips.map(\.label)
        }
        keyboard.showSuggestions(set)
    }

    fileprivate func acceptURLChip(_ label: String) {
        applyingEdit = true
        defer {
            applyingEdit = false
            KeyboardView.clickModifier()
            updateSuggestions()
        }
        let p = textProxy
        let now = URLChips.chips(before: p.documentContextBeforeInput ?? "",
                                 after: p.documentContextAfterInput ?? "")
        guard let c = now.first(where: { $0.label == label }) else {
            TouchLog.write("failsafe: url chip context mismatch → skip")
            return
        }
        p.insertText(c.insert)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
    }

    fileprivate func acceptNumberChip() {
        defer {
            KeyboardView.clickModifier()
            updateAutoShift()
            updateSuggestions()
        }
        guard let c = numberChip else { return }
        numberChip = nil
        let before = textProxy.documentContextBeforeInput ?? ""
        guard before.hasSuffix(c.replace) else {
            TouchLog.write("failsafe: number chip context mismatch → skip")
            return
        }
        for _ in 0..<c.replace.count { textProxy.deleteBackward() }
        textProxy.insertText(c.insert)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        numberSpaces = 0            // kết quả mới cũng là số → chip kế trong chuỗi (tiền → chữ)
    }
}

extension KeyboardViewController {
    fileprivate func acceptMathChip() {
        defer {
            KeyboardView.clickModifier()
            updateAutoShift()
            updateSuggestions()
        }
        guard let c = mathChip else { return }
        mathChip = nil; mathArmed = false
        let before = textProxy.documentContextBeforeInput ?? ""
        guard MathResults.chipAtCaret(before: before) == c else {
            TouchLog.write("failsafe: math chip context mismatch → skip")
            return
        }
        textProxy.insertText(c.insert)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        numberSpaces = 0            // kết quả là số → chip số (đọc chữ) có thể theo sau
    }
}

extension UIPasteboard: PasteboardSource {}

extension KeyboardViewController {
    fileprivate static func isConcealed(_ pb: PasteboardSource) -> Bool {
        pb.types.contains { $0 == "org.nspasteboard.ConcealedType" || $0.hasPrefix("com.agilebits") }
    }

    fileprivate func autoCaptureClipboard(_ pb: PasteboardSource, change: Int) {
        guard clip.autoSave else { return }
        let group = UserDefaultsProvider.shared
        let secure = fieldTraits?.secure == true
        let concealed = clip.historyEnabled ? Self.isConcealed(pb) : false
        guard clip.shouldAutoRead(fullAccess: hasFullAccess,
                                  noPrompt: group?.bool(forKey: "pasteNoPrompt") == true,
                                  secureField: secure, concealed: concealed) else { return }
        let t0 = CACurrentMediaTime()
        let str = pb.string
        if CACurrentMediaTime() - t0 >= 0.25 {
            UserDefaults(suiteName: AppFlavor.appGroup)?.set(false, forKey: "pasteNoPrompt")
        }
        guard let s = str else { return }
        clip.captured(s, change: change, now: Date().timeIntervalSince1970,
                      secureField: secure, concealed: concealed)
        if clipPanel != nil { reloadClipboardPanel() }
    }

    fileprivate func insertClip(_ text: String, chip: Bool) {
        guard !text.isEmpty else { return }
        applyingEdit = true
        defer { applyingEdit = false }
        learnSettledSwipe()
        textProxy.insertText(text)
        if chip { pasteUsedChange = pasteSeenChange; pasteOnce.used(pasteSeenChange); pasteCached = false }
        bridge.reset(); lastWord = nil; lastWord2 = nil
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }

    fileprivate func toggleClipboardPanel() {
        if clipPanel != nil { closeClipboardPanel(); return }
        captureClipboardForPanel()
        let p = ClipboardPanel()
        p.onPaste = { [weak self] t in self?.insertClip(t, chip: false); self?.closeClipboardPanel() }
        p.onTogglePin = { [weak self] t in
            guard let self else { return }
            if self.clip.togglePin(t) { self.reloadClipboardPanel(); return }
            let limit = self.clip.pinLimit() ?? 0
            self.reloadClipboardPanel(notice: L("Tối đa %1$@ mục ghim — %2$@ Plus ghim không giới hạn.", limit, AppFlavor.displayName))
        }
        p.onDelete = { [weak self] t in self?.clip.remove(t); self?.reloadClipboardPanel() }
        if templatesSettingEnabled, hasFullAccess {
            p.onSaveTemplate = { [weak self] t in
                self?.saveQuickTemplate(QuickTemplate.clipSource(text: t, sensitive: false))
            }
        }
        p.onClearAll = { [weak self] in self?.clip.clearUnpinned(); self?.reloadClipboardPanel() }
        p.onClose = { [weak self] in self?.closeClipboardPanel() }
        p.frame = keyboard.keyAreaFrame   // KeyboardView.layoutOverlayPanel bám vùng phím mỗi lượt layout
        keyboard.addSubview(p)
        keyboard.overlayPanel = p
        clipPanel = p
        reloadClipboardPanel()
        keyboard.setNeedsLayout()
    }

    private func captureClipboardForPanel() {
        guard clip.historyEnabled, hasFullAccess else { return }
        let pb = pasteboard
        let cc = pb.changeCount
        guard clip.known?.change != cc, pb.hasStrings else { return }
        let secure = fieldTraits?.secure == true
        let concealed = Self.isConcealed(pb)
        guard clip.canRecord(secureField: secure, concealed: concealed) else { return }
        let t0 = CACurrentMediaTime()
        let str = pb.string
        let noPrompt = str != nil && CACurrentMediaTime() - t0 < 0.25
        UserDefaults(suiteName: AppFlavor.appGroup)?.set(noPrompt, forKey: "pasteNoPrompt")
        guard let s = str else { return }
        clip.captured(s, change: cc, now: Date().timeIntervalSince1970, secureField: secure, concealed: concealed)
        pasteSeenChange = cc; pasteSeenAt = Date()
    }

    fileprivate func reloadClipboardPanel(notice: String? = nil) {
        guard let p = clipPanel else { return }
        p.frame = keyboard.keyAreaFrame
        p.reload(items: clip.items(now: Date().timeIntervalSince1970),
                 dark: keyboard.isDarkAppearance, incognito: clip.incognito, notice: notice,
                 compact: keyboard.clipboardToggleOnStrip)
    }

    fileprivate func closeClipboardPanel() {
        guard let p = clipPanel else { return }
        p.removeFromSuperview()
        clipPanel = nil
        keyboard?.overlayPanel = nil
        keyboard?.setNeedsLayout()
    }
}

extension KeyboardViewController {
    private final class CommandHost: KeyCommandHost {
        let p: UITextDocumentProxy
        init(_ p: UITextDocumentProxy) { self.p = p }
        var selectedText: String? { p.selectedText }
        func insertText(_ text: String) { p.insertText(text) }
        func deleteBackward() { p.deleteBackward() }
    }
    private final class SystemClipboard: KeyCommandClipboard {
        var string: String? {
            get { UIPasteboard.general.string }
            set { UIPasteboard.general.string = newValue }
        }
    }

    fileprivate func wireKeyCommands() {
        keyboard.keyCommandHasSelection = { [weak self] in
            guard let self else { return false }
            return self.textProxy.selectedText?.isEmpty == false
        }
        keyboard.keyCommandLabel = { [weak self] cmd in
            guard let self else { return L(cmd.viLabel) }
            let sel = cmd == .paste ? nil : self.textProxy.selectedText
            let blocked = KeyCommandRunner.precheck(cmd, selectedText: sel, fullAccess: self.hasFullAccess)
            return L(blocked.flatMap(KeyCommandRunner.hint) ?? cmd.viLabel)
        }
        keyboard.onKeyCommand = { [weak self] cmd, deferred in self?.runKeyCommand(cmd, letterDeferred: deferred) }
    }

    fileprivate func runKeyCommand(_ cmd: KeyCommand, letterDeferred: Bool) {
        if externalChangePending { syncComposition("keycmd") }
        applyingEdit = true
        defer { applyingEdit = false }
        let proxy = Proxy(p: textProxy)
        if !letterDeferred, !bridge.undoLastLetter(proxy: proxy) { bridge.backspace(proxy: proxy) }
        learnSettledSwipe()
        bridge.reset(); lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        swipeTyped = nil; swipeTypedUndo = nil
        let outcome = KeyCommandRunner.run(cmd, host: CommandHost(textProxy), clipboard: SystemClipboard(),
                                           fullAccess: hasFullAccess,
                                           paste: { [weak self] in self?.pasteFromClipboard() })
        if TouchLog.enabled { TouchLog.write("keycmd \(cmd.rawValue) → \(KeyCommandRunner.logKind(outcome))") }   // không ghi nội dung
        switch outcome {
        case .copied:
            keyboard.flashKeyCommandHint(L("Đã sao chép"))
        case .cut, .pasted:
            break
        default:
            if let h = KeyCommandRunner.hint(outcome) { keyboard.flashKeyCommandHint(L(h)) }
        }
        KeyboardView.clickModifier()
        updateAutoShift()
        updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func wireSwipeTyping() {
        keyboard.onSwipeBegan = { [weak self] in self?.swipeBegan() }
        keyboard.onSwipeEnded = { [weak self] path, sc in self?.swipeEnded(path, sc) }
    }

    fileprivate func registerObservers() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(voiceOverChanged),
            name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(memoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    @objc fileprivate func memoryWarning() { swipe?.releaseFuto() }

    @objc fileprivate func voiceOverChanged() { updateSwipeEnabled() }

    fileprivate func updateSwipeEnabled() {
        guard let keyboard else { return }
        let on = SwipePolicy.enabled(setting: swipeSetting,
                                     isPad: UIDevice.current.userInterfaceIdiom == .pad,
                                     traits: fieldTraits,
                                     voiceOver: UIAccessibility.isVoiceOverRunning)
        keyboard.swipeEnabled = on
        keyboard.altAccessibility = UIAccessibility.isVoiceOverRunning
        let keyCmds = KeyCommandPolicy.enabled(setting: keyCommandsSetting, traits: fieldTraits,
                                               voiceOver: UIAccessibility.isVoiceOverRunning)
        keyboard.keyCommandsEnabled = keyCmds
        bridge.letterUndoEnabled = UIDevice.current.userInterfaceIdiom == .pad
            || keyboard.altHoldActive || keyCmds
        if on, swipe == nil { swipe = SwipeTyping() }
        afterFirstFrame { [weak self] in
            guard let self, let swipe = self.swipe else { return }
            if on { self.pushSwipeLayout(prepare: true) }
            if on, self.swipeEnglishSetting { swipe.preloadEnglish() }
            if on || swipe.futoActive { swipe.setFuto(enabled: on && self.swipeFutoSetting) }
        }
    }

    fileprivate func pushSwipeLayout(prepare: Bool) {
        guard keyboard?.swipeEnabled == true, let swipe,
              let l = keyboard.swipeLayout() else { return }
        swipe.setLayout(l, prepare: prepare)
        SwipeSound.existing?.setLayout(centers: l.centers, keyWidth: l.keyWidth)   // âm nét vuốt dò phím (trùng ⇒ no-op)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        StartupTrace.event("didLayout")
        if FrameTrace.isEnabled { traceLayout() }
        if !warmupsDeferred { pushSwipeLayout(prepare: true) }   // trước khung đầu: postFrame đẩy
        keyboard?.updateDark(presentationDark)
        checkHostOversize()
        checkHostFill()
    }

    private func checkHostOversize() {
        guard let kb = keyboard, !kb.isTornDown else { return }
        guard appearance.showing else { return }
        if TouchLog.enabled,
           let line = remeasureFollowUp.observe(now: CACurrentMediaTime(), viewHeight: view.bounds.height) {
            TouchLog.write(line)
        }
        let animating = UIView.inheritedAnimationDuration > 0
            || !(view.layer.animationKeys()?.isEmpty ?? true)
        switch hostOversize.observe(requested: kb.requestedHeight, viewHeight: view.bounds.height,
                                    inWindow: view.window != nil, animating: animating) {
        case .none: break
        case .wait:
            if TouchLog.enabled {
                TouchLog.write("oversize wait view=\(view.bounds.height) req=\(kb.requestedHeight) "
                               + "inherit=\(UIView.inheritedAnimationDuration) \(hostAnimFlags())")
            }
            scheduleHostFillRecheck()
        case .remeasure:
            TouchLog.write("oversize view=\(view.bounds.height) req=\(kb.requestedHeight) → remeasure "
                           + hostAnimFlags())
            if TouchLog.enabled { remeasureFollowUp.arm(now: CACurrentMediaTime(), viewHeight: view.bounds.height) }
            parent?.systemLayoutFittingSizeDidChange(forChildContentContainer: self)
            view.setNeedsUpdateConstraints()
            scheduleHostFillRecheck()   // lượt sau: còn dư ⇒ .bump
        case .bump:
            TouchLog.write("oversize view=\(view.bounds.height) req=\(kb.requestedHeight) → bump")
            let px = 1 / max(view.traitCollection.displayScale, 1)
            kb.heightNudge = px
            DispatchQueue.main.async { [weak self] in
                guard let kb = self?.keyboard, !kb.isTornDown else { return }
                kb.heightNudge = 0
            }
        }
    }

    private static let hostFillEligible = UIDevice.current.userInterfaceIdiom == .phone
        && ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26

    private func hostAllocatedHeight() -> CGFloat? {
        guard let v = viewIfLoaded else { return nil }
        var candidates: [CGFloat] = []
        if let s = v.superview, let a = HostFill.allocated(viewFrame: v.frame, container: s.bounds) {
            candidates.append(a)
        }
        if let w = v.window,
           let a = HostFill.allocated(viewFrame: v.convert(v.bounds, to: w), container: w.bounds) {
            candidates.append(a)
        }
        return candidates.filter { $0 - v.bounds.height <= HostFill.maxExtra }.max()
    }

    private func checkHostFill() {
        guard let kb = keyboard, !kb.isTornDown else { return }
        if TouchLog.enabled { logHostGeometry("layout") }
        guard Self.hostFillEligible, kb.paintsBackdrop else { revealContent(force: true); return }
        let animating = UIView.inheritedAnimationDuration > 0
            || !(view.layer.animationKeys()?.isEmpty ?? true)
        let decision = hostFill.observe(base: kb.baseRequestedHeight, viewHeight: view.bounds.height,
                                        allocated: hostAllocatedHeight(), width: view.bounds.width,
                                        animating: animating)
        switch decision {
        case .none: break
        case .wait: scheduleHostFillRecheck()
        case .apply(let x):
            kb.hostFillExtra = x
            TouchLog.write("hostFill extra=\(x) locked=\(hostFill.locked)")
        }
        if settleGuard.shouldReveal(decision: decision, base: kb.baseRequestedHeight, extra: hostFill.extra,
                                    viewHeight: view.bounds.height, inWindow: view.window != nil,
                                    now: CACurrentMediaTime()) {
            showContent()
        }
    }

    private func armSettleGuard() {
        guard Self.hostFillEligible, let kb = keyboard, !kb.isTornDown, kb.paintsBackdrop else { return }
        let now = CACurrentMediaTime()
        settleGuard.arm(now: now)
        settleArmedAt = now
        kb.alpha = 0
        view.setNeedsLayout()   // chắc chắn có lượt layout đánh giá (controller hiện lại không xé)
        DispatchQueue.main.asyncAfter(deadline: .now() + HeightSettleGuard.cap) { [weak self] in
            guard let self, self.settleGuard.reveal(now: CACurrentMediaTime()) else { return }
            TouchLog.write("settle: cap reached → show")
            self.showContent()
        }
    }

    private func revealContent(force: Bool) {
        if settleGuard.reveal(now: CACurrentMediaTime(), force: force) { showContent() }
    }

    private func showContent() {
        guard let kb = keyboard, kb.alpha < 1 else { return }
        if CACurrentMediaTime() - settleArmedAt < 0.05 {
            kb.alpha = 1
        } else {
            UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                kb.alpha = 1
            }
        }
    }
    #if DEBUG
    var debugContentHeld: Bool { settleGuard.hidden }
    #endif

    private func scheduleHostFillRecheck() {
        guard !hostFillRecheckScheduled else { return }
        hostFillRecheckScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.hostFillRecheckScheduled = false
            self.viewIfLoaded?.setNeedsLayout()
        }
    }

    private func logHostGeometry(_ tag: String) {
        guard TouchLog.enabled, let v = viewIfLoaded, let kb = keyboard else { return }
        let r = NSCoder.string(for:) as (CGRect) -> String
        let ins = NSCoder.string(for:) as (UIEdgeInsets) -> String
        var chain: [String] = []
        var a = v.superview
        while let s = a, chain.count < 4 {
            chain.append("\(type(of: s)):\(r(s.bounds))")
            a = s.superview
        }
        let w = v.window
        let inWin = w.map { r(v.convert(v.bounds, to: $0)) } ?? "-"
        let winOnScreen = w.flatMap { win in
            win.windowScene.map { r(win.convert(win.bounds, to: $0.screen.coordinateSpace)) }
        } ?? "-"
        let screen = w?.windowScene.map { r($0.screen.bounds) } ?? "-"
        let t = v.traitCollection
        let alloc = hostAllocatedHeight()
        let band = alloc.map { String(format: "%.1f", $0 - v.bounds.height) } ?? "-"
        let body = "view=\(r(v.bounds)) inSuper=\(r(v.frame)) super=[\(chain.joined(separator: " > "))] "
            + "window=\(w.map { r($0.bounds) } ?? "-") inWin=\(inWin) winOnScreen=\(winOnScreen) screen=\(screen) "
            + "inputView=\(inputView.map { r($0.frame) } ?? "-") kb=\(r(kb.frame)) req=\(kb.heightRequestInfo) "
            + "safe=\(ins(v.safeAreaInsets)) winSafe=\(w.map { ins($0.safeAreaInsets) } ?? "-") "
            + "trait=style\(t.userInterfaceStyle.rawValue)/h\(t.horizontalSizeClass.rawValue)"
            + "/v\(t.verticalSizeClass.rawValue)/x\(t.displayScale) "
            + "alloc=\(alloc.map { "\($0)" } ?? "-") band=\(band) fillLocked=\(hostFill.locked) "
            + "backdrop=\(kb.paintsBackdrop) host=\(parent.map { String(describing: type(of: $0)) } ?? "-")"
        guard body != lastHostGeomKey else { return }
        lastHostGeomKey = body
        TouchLog.write("hostgeom[\(tag)] " + body)
    }

    private func isRecentEnglish(_ w: String?) -> Bool {
        guard let w else { return false }
        return recentEnglish.contains(w.lowercased())
    }

    private func noteRecentEnglish(_ w: String) {
        recentEnglish.append(w.lowercased())
        if recentEnglish.count > 4 { recentEnglish.removeFirst() }
    }

    fileprivate func toggleLanguage() {
        guard spaceFlickSetting else { return }
        if externalChangePending { syncComposition("flick") }
        applyingEdit = true
        defer { applyingEdit = false }
        learnSettledSwipe()
        let accepted = bridge.openWordAccepted
        let target = literalOverride.shownLanguage(global: language, traits: fieldTraits).toggled
        let fieldOnly = literalOverride.choose(target, in: fieldTraits)
        if !fieldOnly {
            language = target
            UserDefaults.standard.set(language.rawValue, forKey: KeyboardLanguage.storageKey)
        }
        let engineLanguage = literalOverride.engineLanguage(global: language, traits: fieldTraits)
        if fieldOnly, let t = fieldTraits {
            let p = Proxy(p: textProxy)
            let final = bridge.isComposing ? bridge.boundary("", proxy: p, expand: false) : ""
            bridge.reset()
            bridge.passthrough = literalOverride.telexLiteral(t)
            bridge.setEnglish(engineLanguage == .en, proxy: p)
            commitAndLearn(final, accepted: accepted)
            TouchLog.write("lang flick: OTP field → \(literalOverride.active ? "telex" : "literal")")
        } else {
            commitAndLearn(bridge.flickLanguage(toEnglish: language == .en,
                                                convertWord: keyboard.spaceFlickConvertsWord,
                                                proxy: Proxy(p: textProxy)),
                           accepted: accepted)
        }
        if engineLanguage == .en { warmUpEnglish() }
        keyboard.spaceLanguage = literalOverride.shownLanguage(global: language, traits: fieldTraits)
        swipeSuggest = nil
        restoreUndo = nil; undoOfferActive = false
        suggestionGen += 1
        updateSuggestions()
    }

    fileprivate func warmUpEnglish() {
        SwipeEnglish.warmUp()
    }

    fileprivate func learnSettledSwipe() {
        if let s = bridge.takeSettledCommit() { commitAndLearn(s.word, accepted: s.accepted) }
    }

    fileprivate func swipeBegan() {
        guard swipe != nil else { return }
        pushSwipeLayout(prepare: false)
        if externalChangePending { syncComposition("swipe") }
        restoreUndo = nil; undoOfferActive = false
        swipeSuggest = nil
        swipeReviseUndo = nil
        swipeTyped = nil; swipeTypedUndo = nil
    }

    fileprivate func swipeEnded(_ path: SwipePath, _ sc: SwipeCase) {
        guard let swipe else { return }
        if externalChangePending { syncComposition("swipe") }
        wordSwipeRestore = nil
        learnSettledSwipe()
        applyingEdit = true
        defer { applyingEdit = false }
        let composing = bridge.isComposing
        let prev = composing ? bridge.predictedCommit : lastWord
        let prev2 = composing ? lastWord : lastWord2
        let ctx = prev.map { langModel.nextWords(after: $0, prev2: prev2, limit: 24) } ?? []
        let lm = langModel
        let englishOnly = bridge.englishMode
        let english: SwipeEnglishPrior? = englishOnly ? SwipeLangContext.onlyEnglishPrior
            : swipeEnglishSetting ? SwipeLangContext.prior(SwipeLangContext.kinds(
                composing: composing, pending: prev,
                pendingEnglish: bridge.isLiteralSwipeWordOpen || isRecentEnglish(prev),
                recent: langRecent, english: { self.isRecentEnglish($0) })) : nil
        let previous = swipeRevisable.flatMap { r -> SwipeTyping.Revisable? in
            bridge.isSwipeWordOpen && bridge.isFreshSwipeWord && !bridge.openWordAccepted
                && !bridge.isLiteralSwipeWordOpen && bridge.composedWord == r.word ? r : nil
        }
        let previousLiteral = bridge.isLiteralSwipeWordOpen && bridge.isFreshSwipeWord && !bridge.openWordAccepted
            ? bridge.composedWord : nil
        swipeRevisable = nil
        swipeReviseUndo = nil
        let out = swipe.finish(path, case: sc, contextWords: ctx, count: { lm.count(of: $0) },
                               prev: prev, prev2: prev2, english: english, englishOnly: englishOnly,
                               previous: previous,
                               previousLiteral: previousLiteral,
                               nextWords: { lm.nextWords(after: $0, prev2: $1, limit: 24) },
                               learnedCase: { lm.learnedCase($0) }, properNouns: !lowercaseSuggestions,
                               bridge: bridge, proxy: Proxy(p: textProxy))
        if let out {
            if let c = out.committed { commitAndLearn(c.word, accepted: c.accepted) }
            keyboard.swipeCommitted()          // "Pháo hoa cuối nét" (kiểu khác: 0 việc)
            fxSwipeKeyword(out.word, path: path)   // "Từ khoá" theo từ vuốt (kiểu khác: một phép so sánh)
            swipeReviseUndo = out.revised
            if !out.scored.isEmpty, bridge.isSwipeWordOpen {
                swipeRevisable = SwipeTyping.Revisable(word: out.word, scored: out.scored, sc: sc)
            }
            if out.english { noteRecentEnglish(out.word) }
            let alts = SensitiveWords.filter(out.alternatives, after: prev, prev2: prev2, enabled: filterSensitive)
            swipeSuggest = alts.isEmpty || !bridge.isSwipeWordOpen ? nil
                : (out.word, alts, out.englishAlternatives)
            KeyboardView.clickLetter()
        }
        lastInsertWasSpace = false
        lastKeyWasEmailTrigger = false
        restoreUndo = nil; undoOfferActive = false
        suggestionGen += 1
        updateAutoShift()
        updateSuggestions()
    }

    fileprivate func acceptSwipeAlternative(_ item: String) -> Bool {
        guard let s = swipeSuggest, s.alts.contains(item) else { return false }
        applyingEdit = true
        defer { applyingEdit = false }
        let wasEnglish = bridge.isLiteralSwipeWordOpen
        let itemEnglish = s.english.contains(item)
        guard bridge.replaceSwipeWord(with: item, literal: itemEnglish,
                                      proxy: Proxy(p: textProxy)) else {
            swipeSuggest = nil
            return false
        }
        if itemEnglish { noteRecentEnglish(item) }
        swipeRevisable = nil                  // user đã chọn: cú vuốt kế không sửa lại từ này
        var english = s.english
        english.remove(item)
        if wasEnglish { english.insert(s.current) }
        swipeSuggest = (item, [s.current] + s.alts.filter { $0 != item }, english)
        KeyboardView.clickModifier()
        suggestionGen += 1
        updateSuggestions()
        return true
    }
}

extension KeyboardViewController {
    fileprivate func undoSwipeRevision() {
        if let t = swipeTypedUndo {
            swipeTypedUndo = nil
            undoTypedRevision(t)
            return
        }
        guard let u = swipeReviseUndo else { return }
        swipeReviseUndo = nil
        applyingEdit = true
        defer { applyingEdit = false }
        swipeRevisable = nil                  // như Android: ứng viên từ đang mở chấm theo từ mới
        if bridge.restoreRevisedWord(old: u.old, new: u.new, proxy: Proxy(p: textProxy)),
           lastWord == u.new {
            if let l = lastLearned, l.word == u.new {
                if let r = l.receipt { langModel.retract(r) }
                lastWord = l.prev1; lastWord2 = l.prev2
            } else {
                lastWord = lastWord2; lastWord2 = nil
            }
            commitAndLearn(u.old, accepted: true)
            KeyboardView.clickModifier()
        }
        suggestionGen += 1
        updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func typedArmCandidate(_ key: KeyboardView.Key) -> SwipeRevise.Typed? {
        guard let r = swipeRevisable else { return nil }
        switch key {
        case .letter, .space: break
        default: return nil
        }
        guard bridge.isSwipeWordOpen, bridge.isFreshSwipeWord, !bridge.openWordAccepted,
              !bridge.isLiteralSwipeWordOpen, !bridge.englishMode, bridge.composedWord == r.word else { return nil }
        return SwipeRevise.Typed(word: r.word, scored: r.scored, sc: r.sc, prev: lastWord)
    }

    fileprivate func reviseTypedSwipe(_ w: (rev: SwipeRevise.Typed, learned: Learned?), typed: String,
                                      boundary: String, proxy: TextProxyLike) {
        let lm = langModel
        guard let e = SwipeRevise.reviseTyped(w.rev, typed: typed, boundary: boundary,
                                              before: proxy.contextBeforeInput,
                                              learnedCase: lowercaseSuggestions ? nil : { lm.learnedCase($0) }),
              SwipeRevise.apply(e, proxy: proxy) else { return }
        let sentenceBreak = boundary != " "
        let newLearned = relearnPair(before: w.learned, first: e.new, typed: typed)
        if sentenceBreak { lastWord = nil; lastWord2 = nil }
        swipeTypedUndo = (e, newLearned, sentenceBreak)
        TouchLog.write("swipe: sửa từ vuốt trước theo từ gõ (\(e.old.count)→\(e.new.count) ký tự)")
    }

    private func relearnPair(before: Learned?, first: String, typed: String, accepted: Bool = false) -> Learned? {
        if let l = lastLearned, l.word == typed, let r = l.receipt { langModel.retract(r) }
        if let b = before {
            if let r = b.receipt { langModel.retract(r) }
            lastWord = b.prev1; lastWord2 = b.prev2
        } else {
            lastWord = nil; lastWord2 = nil
        }
        commitAndLearn(first, accepted: accepted)
        let firstLearned = lastLearned
        commitAndLearn(typed)
        return firstLearned
    }

    fileprivate func undoTypedRevision(_ u: (edit: SwipeRevise.TypedEdit, newLearned: Learned?, sentenceBreak: Bool)) {
        applyingEdit = true
        defer { applyingEdit = false }
        if SwipeRevise.apply(u.edit, undo: true, proxy: Proxy(p: textProxy)) {
            _ = relearnPair(before: u.newLearned, first: u.edit.old, typed: u.edit.typed, accepted: true)
            if u.sentenceBreak { lastWord = nil; lastWord2 = nil }
            KeyboardView.clickModifier()
        }
        suggestionGen += 1
        updateSuggestions()
    }
}

extension KeyboardViewController: UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

extension KeyboardViewController {
    fileprivate func wireWordSwipe() {
        keyboard.onBackspaceTouchDown = { [weak self] in
            guard let self else { return }
            self.wordSwipeSnapshot = (self.textProxy.documentContextBeforeInput,
                                      self.bridge.composedWord)
        }
        keyboard.wordSwipeLimit = { [weak self] in
            guard let snap = self?.wordSwipeSnapshot, let ctx = snap.context else { return 0 }
            return WordDelete.availableWords(context: ctx)
        }
        keyboard.onWordSwipeEnd = { [weak self] n in self?.commitWordSwipe(n) }
        keyboard.onTrackpad = { [weak self] on in self?.trackpadChanged(on) }
    }

    fileprivate func trackpadChanged(_ on: Bool) {
        trackpadActive = on
        trackpadContext.reset()
        trackpadCharsPerLine = 0              // đo lại khi cần (xoay / đổi cỡ chữ)
        guard !on else { return }
        externalChangePending = false      // đổi selection trong lúc kéo là của mình
        updateAutoShift()
        updateSuggestions()
    }

    private func estimateCharsPerLine() -> Int {
        let category = traitCollection.preferredContentSizeCategory
        let advance: Double
        if let a = trackpadAdvance, a.0 == category { advance = a.1 }
        else {
            let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
            let w = (VerticalMove.sample as NSString).size(withAttributes: [.font: font]).width
            advance = VerticalMove.avgAdvance(sampleWidth: Double(w))
            trackpadAdvance = (category, advance)
        }
        return VerticalMove.charsPerLine(fieldWidth: Double(view.bounds.width) - VerticalMove.fieldInset,
                                         avgAdvance: advance)
    }

    fileprivate func commitWordSwipe(_ words: Int) {
        guard let snap = wordSwipeSnapshot else { return }
        wordSwipeSnapshot = nil
        addTonesUndo = nil
        applyingEdit = true
        defer { applyingEdit = false }
        let current = textProxy.documentContextBeforeInput
        guard let plan = WordDelete.plan(snapshot: snap.context, composed: snap.composed,
                                         current: current, words: words) else {
            TouchLog.write("failsafe: word-swipe words=\(words) ctx=\(current == nil ? "nil" : "mismatch") → skip")
            return
        }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        for _ in 0..<plan.deleteNow { textProxy.deleteBackward() }
        if !plan.reinsert.isEmpty { textProxy.insertText(plan.reinsert) }
        wordSwipeRestore = plan.removed.isEmpty ? nil
            : (text: plan.removed, tail: WordDelete.restoreTail(plan.remaining))
        if TouchLog.enabled {
            TouchLog.write("word-swipe words=\(words) del=\(plan.deleteNow) reins=\(plan.reinsert.count) removed=\(plan.removed.count)")
        }
        updateAutoShift(); updateSuggestions()
    }

    fileprivate func restoreWordSwipe() {
        guard let r = wordSwipeRestore else { return }
        wordSwipeRestore = nil
        applyingEdit = true
        defer { applyingEdit = false }
        guard WordDelete.canRestore(context: textProxy.documentContextBeforeInput,
                                    tail: r.tail) else {
            TouchLog.write("failsafe: word-swipe restore context moved → skip")
            updateAutoShift(); updateSuggestions()
            return
        }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        textProxy.insertText(r.text)
        KeyboardView.clickModifier()
        updateAutoShift(); updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func applyTextTool(_ tool: TextTool) {
        guard keyboard.textToolsEnabled else { return }   // Plus + công tắc (viewWillAppear)
        suggestionSnap = nil
        applyingEdit = true
        defer { applyingEdit = false }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        wordSwipeRestore = nil
        textToolUndo = nil
        var selected: String?
        if #available(iOS 16.0, *) { selected = textProxy.selectedText }
        let outcome = TextToolRunner.apply(tool, proxy: Proxy(p: textProxy), selectedText: selected)
        switch outcome {
        case .applied(let u): textToolUndo = u
        case .failsafe: TouchLog.write("failsafe: text tool \(tool.rawValue) context mismatch/NFD → skip")
        case .unchanged, .noSource: break
        }
        updateAutoShift(); updateSuggestions()
    }

    fileprivate func applyAddTonesTool() {
        guard keyboard.textToolsEnabled, PlusGate.isUnlocked(.sentenceDiacritics) else { return }
        suggestionSnap = nil
        applyingEdit = true
        defer { applyingEdit = false }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        wordSwipeRestore = nil
        textToolUndo = nil
        addTonesCache = nil
        var selected: String?
        if #available(iOS 16.0, *) { selected = textProxy.selectedText }
        let lm = langModel
        let fs = filterSensitive
        let personal = AddTones.Personal(count: { lm.count(of: $0) },
                                         pair: { fs && SensitiveWords.isPair($0, $1) ? 0 : lm.bigramCount($0, $1) })
        switch TextToolRunner.addTones(proxy: Proxy(p: textProxy), selectedText: selected, personal: personal) {
        case .applied(let u): textToolUndo = u
        case .failsafe: TouchLog.write("failsafe: add tones button context mismatch/NFD → skip")
        case .unchanged, .noSource: break
        }
        updateAutoShift(); updateSuggestions()
    }

    fileprivate func undoTextTool() {
        guard let u = textToolUndo else { return }
        textToolUndo = nil
        applyingEdit = true
        defer { applyingEdit = false }
        if !TextToolRunner.undo(u, proxy: Proxy(p: textProxy)) {
            TouchLog.write("failsafe: text tool undo context moved → skip")
        }
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        KeyboardView.clickModifier()
        updateAutoShift(); updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func applyTranslate(to override: String? = nil) {
        guard #available(iOS 26.0, *), PlusGate.isUnlocked(.translate) else { return }
        translateTask?.cancel(); translateTask = nil
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        wordSwipeRestore = nil
        textToolUndo = nil
        let selected = textProxy.selectedText
        let before = textProxy.documentContextBeforeInput
        guard let src = TextTools.source(selected: selected, before: before) else {
            showTranslateNotice(L("Chọn hoặc gõ chữ cần dịch"))
            return
        }
        let partial = TranslateText.coversOnlyPart(isSelection: src.isSelection, source: src.text, before: before,
                                                   after: src.isSelection ? nil : textProxy.documentContextAfterInput)
        let target = override.map(TranslatePrefs.normalized) ?? TranslatePrefs.target(UserDefaultsProvider.shared)
        showTranslateNotice(L("Đang dịch…"))
        translateTask = Task { @MainActor [weak self] in
            let core = TranslateText.splitWhitespace(src.text).core
            let result: Result<String, TranslateFailure>
            if let pair = TranslateDirection.resolve(detected: TranslateText.detect(core, target: target), target: target) {
                result = await Self.translateMaybeAI(core, pair: pair)
            } else {
                result = .failure(.unknownLanguage)
            }
            guard !Task.isCancelled, let self else { return }
            self.finishTranslate(result.map { TranslateText.rewrap(original: src.text, translated: $0) }, src: src,
                                 partial: partial)
        }
    }

    @available(iOS 26.0, *)
    private static func translateMaybeAI(_ text: String, pair: TranslateDirection.Pair) async -> Result<String, TranslateFailure> {
        if TranslatePrefs.useAI(UserDefaultsProvider.shared), text.count <= AITranslate.maxChars,
           AIAssistLoader.status() == .available {
            let t0 = CACurrentMediaTime()
            let r = await AIAssistLoader.run(kind: 3, instructions: AITranslate.instructions,
                                             prompt: AITranslate.prompt(text, source: pair.source, target: pair.target),
                                             timeout: AITranslate.timeout)
            if case .success(let s) = r, let ok = AITranslate.validate(s, source: text, target: pair.target) {
                TouchLog.write(String(format: "translate ai ok %.0fms", (CACurrentMediaTime() - t0) * 1000))
                return .success(ok)
            }
            TouchLog.write("translate ai → apple translation")
        }
        return await OnDeviceTranslator.translate(text, pair: pair)
    }

    private func finishTranslate(_ r: Result<String, TranslateFailure>, src: TextTools.Source, partial: Bool = false) {
        translateTask = nil
        translateNotice = nil
        switch r {
        case .success(let out):
            applyingEdit = true
            defer { applyingEdit = false }
            var selected: String?
            if #available(iOS 16.0, *) { selected = textProxy.selectedText }
            switch TextToolRunner.replace(src, with: out, proxy: Proxy(p: textProxy),
                                          strict: true, currentSelection: selected) {
            case .applied(let u):
                textToolUndo = u
                if partial { showTranslateNotice(Self.translatePartialNotice, refresh: false) }
            case .failsafe:
                TouchLog.write("failsafe: translate context changed while waiting → skip")
                showTranslateNotice(L("Chữ đã đổi — bấm Dịch lại"), refresh: false)
            case .unchanged, .noSource: break
            }
            bridge.reset()
            lastWord = nil; lastWord2 = nil
        case .failure(.notInstalled):
            showTranslateNotice(L("Mở app %@ để tải gói dịch", AppFlavor.displayName), opensApp: true, refresh: false)
        case .failure(.unsupported):
            showTranslateNotice(L("Máy chưa dịch được cặp ngôn ngữ này"), opensApp: true, refresh: false)
        case .failure(.unknownLanguage):
            showTranslateNotice(L("Không nhận ra ngôn ngữ"), refresh: false)
        case .failure(.failed):
            showTranslateNotice(L("Không dịch được"), refresh: false)
        }
        updateAutoShift(); updateSuggestions()
    }

    static var translatePartialNotice: String { L("Chỉ dịch đoạn đang gõ — chọn hết văn bản để dịch toàn bộ") }

    private func showTranslateNotice(_ text: String, opensApp: Bool = false, refresh: Bool = true) {
        translateNotice = (text, opensApp)
        if refresh { updateSuggestions() }
    }

    fileprivate func tapTranslateNotice() {
        let opens = translateNotice?.opensApp == true
        translateNotice = nil
        if opens { openTemplatesInApp("dich") }   // app mở trang Dịch trên máy (cần Toàn quyền)
        updateSuggestions()
    }
}

extension KeyboardViewController {
    fileprivate func probeField(_ event: String) {
        guard TouchLog.enabled, probeReady else { return }
        let p = textProxy
        var sel = 0
        if #available(iOS 16.0, *) { sel = vtSafe(0) { p.selectedText?.count ?? 0 } }
        let now = TouchLogAlerts.Probe(
            doc: mirrored.documentID.map { String($0.uuidString.prefix(4)) } ?? "?",
            ctxLen: vtSafe(-1) { p.documentContextBeforeInput?.count ?? -1 },
            afterLen: vtSafe(-1) { p.documentContextAfterInput?.count ?? -1 },
            hasText: vtSafe(false) { p.hasText },
            selLen: sel)
        TouchLog.write("probe \(event) " + TouchLogAlerts.describe(now) + " host=\(probeHostEvents)")
        for a in TouchLogAlerts.anomalies(prev: probePrev, now: now, hostEvents: probeHostEvents) {
            TouchLog.write(TouchLogAlerts.mark + " " + a)
        }
        probePrev = now; probeHostEvents = 0
    }
}

extension KeyboardViewController {
    fileprivate func fieldClipChips() -> [ClipChip] {
        var chips = clip.chips(currentChange: pasteSeenChange, usedChange: pasteUsedChange)
        let pref = fieldTraits?.preferredClipKind
        if pref == .address, let ai, !chips.contains(where: { $0.kind == .address }),
           let text = clip.chipSource(currentChange: pasteSeenChange, usedChange: pasteUsedChange),
           let a = ai.clipAddress(text: text, change: pasteSeenChange) {
            chips.append(ClipChip(kind: .address, value: a, label: L("Dán địa chỉ")))
        }
        return ClipDetect.prioritize(chips, for: pref)
    }

    fileprivate func makeAIAssist() -> AIAssist? {
        guard #available(iOS 26.0, *) else { return nil }
        return AIAssist(host: .init(
            proxy: { [unowned self] in self.textProxy },
            keyboard: { [weak self] in self?.keyboard },
            edit: { [weak self] body in
                guard let self else { return }
                self.applyingEdit = true
                defer { self.applyingEdit = false }
                self.bridge.reset()
                self.lastWord = nil; self.lastWord2 = nil
                self.restoreUndo = nil; self.undoOfferActive = false
                self.wordSwipeRestore = nil; self.textToolUndo = nil
                body()
            },
            refresh: { [weak self] in
                guard let self else { return }
                self.updateAutoShift(); self.updateSuggestions()
            },
            redraw: { [weak self] in self?.updateSuggestions() }))
    }
}

extension KeyboardViewController {
    fileprivate func addTonesPlan() -> AddTones.Plan? {
        guard addTonesSetting, bridge.composedWord.isEmpty,
              let before = textProxy.documentContextBeforeInput, !before.isEmpty else { return nil }
        if let c = addTonesCache, c.before == before { return c.plan }
        let lm = langModel
        let fs = filterSensitive
        let personal = AddTones.Personal(count: { lm.count(of: $0) },
                                         pair: { fs && SensitiveWords.isPair($0, $1) ? 0 : lm.bigramCount($0, $1) })
        var plan = AddTones.plan(before, personal: personal)
        if plan?.original == addTonesDismissed { plan = nil }
        addTonesCache = (before, plan)
        return plan
    }

    fileprivate func applyAddTones() {
        addTonesCache = nil
        suggestionSnap = nil
        guard let plan = addTonesPlan() else { updateSuggestions(); return }
        addTonesCache = nil
        applyingEdit = true
        defer { applyingEdit = false }
        guard canDeleteBefore(plan.original, what: "add-tones") else { updateSuggestions(); return }
        for _ in 0..<plan.original.count { textProxy.deleteBackward() }
        textProxy.insertText(plan.replacement)
        bridge.reset()
        lastWord = nil; lastWord2 = nil
        restoreUndo = nil; undoOfferActive = false
        addTonesUndo = plan
        KeyboardView.clickModifier()
        updateAutoShift(); updateSuggestions()
    }

    fileprivate func undoAddTones() {
        guard let u = addTonesUndo else { return }
        addTonesUndo = nil
        addTonesCache = nil
        applyingEdit = true
        defer { applyingEdit = false }
        if textProxy.documentContextBeforeInput?.hasSuffix(u.replacement) == true {
            for _ in 0..<u.replacement.count { textProxy.deleteBackward() }
            textProxy.insertText(u.original)
            addTonesDismissed = u.original
            bridge.reset()
            lastWord = nil; lastWord2 = nil
            restoreUndo = nil; undoOfferActive = false
            KeyboardView.clickModifier()
        }
        updateAutoShift(); updateSuggestions()
    }
}

@inline(__always)
func vtSafe<T>(_ fallback: T, _ read: () -> T) -> T {
    var value = fallback
    if VTCatchException({ value = read() }) != nil { return fallback }
    return value
}

@MainActor
final class DynamicPhraseFetch {
    private var state = DynamicFetch()
    private var data = Data()
    private var loading: Task<Void, Never>?
    private var transfer: URLSessionTask?
    private let done: @MainActor (DynamicInsert) -> Void

    private init(done: @escaping @MainActor (DynamicInsert) -> Void) { self.done = done }

    static func start(_ url: URL, session: URLSession = .shared, timeout: TimeInterval = DynamicSnippets.fetchTimeout,
                      done: @escaping @MainActor (DynamicInsert) -> Void) {
        let run = DynamicPhraseFetch(done: done)
        let request = URLRequest(url: url, timeoutInterval: timeout)
        run.loading = Task.detached(priority: .userInitiated) { await load(request, session: session, into: run) }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { _ = run.step(.deadline) }
    }

    nonisolated private static func load(_ request: URLRequest, session: URLSession, into run: DynamicPhraseFetch) async {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            defer { bytes.task.cancel() }
            let wanted = await run.headers(response, transfer: bytes.task)
            guard wanted > 0 else { return }
            var body = Data()
            for try await byte in bytes {
                body.append(byte)
                if body.count >= wanted { break }
            }
            await run.received(body)
        } catch {
            _ = await run.step(.failed)
        }
    }

    private func headers(_ response: URLResponse, transfer: URLSessionTask) -> Int {
        self.transfer = transfer
        let http = response as? HTTPURLResponse
        _ = step(.headers(status: http?.statusCode, contentType: http?.value(forHTTPHeaderField: "Content-Type")))
        return state.room
    }

    private func received(_ body: Data) {
        data = body
        if step(.bytes(body.count)) { _ = step(.finished) }
    }

    private func step(_ event: DynamicFetch.Event) -> Bool {
        switch state.handle(event) {
        case .proceed: return true
        case .ignored: return false
        case let .done(outcome, cancel):
            if cancel { transfer?.cancel(); loading?.cancel() }
            done(DynamicSnippets.insert(outcome, data: data))
            return false
        }
    }
}

enum ProxyDocumentID {
    static func read(_ proxy: AnyObject) -> UUID? {
        guard let o = proxy as? NSObject else { return nil }
        var id: UUID?
        if VTCatchException({ id = o.value(forKey: "documentIdentifier") as? UUID }) != nil { return nil }
        return id
    }
}

final class MirroredProxy: NSObject, UITextDocumentProxy {
    private let base: () -> UITextDocumentProxy
    private(set) var mirror = HostMirror()
    var now: () -> Double = { CACurrentMediaTime() }

    init(base: @escaping () -> UITextDocumentProxy) { self.base = base }

    func hostReported() -> String? {
        mirror.hostReported(base().documentContextBeforeInput, now: now())
    }
    var hostLagging: Bool { mirror.lagging }
    func invalidateMirror() { mirror.invalidate() }

    var documentContextBeforeInput: String? {
        mirror.override(now: now()) ?? base().documentContextBeforeInput
    }
    var documentContextAfterInput: String? { base().documentContextAfterInput }
    var selectedText: String? { base().selectedText }
    var documentInputMode: UITextInputMode? { base().documentInputMode }
    var documentID: UUID? { ProxyDocumentID.read(base()) }
    var documentIdentifier: UUID { documentID ?? UUID() }
    var hasText: Bool { base().hasText }

    func insertText(_ text: String) {
        let p = base()
        mirror.willEdit(read: { p.documentContextBeforeInput })
        p.insertText(text)
        mirror.inserted(text, now: now())
    }

    func deleteBackward() {
        let p = base()
        mirror.willEdit(read: { p.documentContextBeforeInput })
        p.deleteBackward()
        mirror.deletedBackward(now: now())
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        mirror.invalidate()
        base().adjustTextPosition(byCharacterOffset: offset)
    }

    func setMarkedText(_ markedText: String, selectedRange: NSRange) {
        mirror.invalidate()
        base().setMarkedText(markedText, selectedRange: selectedRange)
    }

    func unmarkText() {
        mirror.invalidate()
        base().unmarkText()
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || (base() as AnyObject).responds(to: aSelector)
    }
    override func forwardingTarget(for aSelector: Selector!) -> Any? { base() }
}
