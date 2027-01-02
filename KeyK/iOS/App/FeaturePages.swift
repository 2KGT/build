import SwiftUI
import UIKit
import UniformTypeIdentifiers

private let featureDefaults = UserDefaults(suiteName: AppFlavor.appGroup)

extension FeaturePage {
    var icon: String {
        switch self {
        case .suaLoi: return "checkmark.seal"
        case .goVuot: return "hand.draw"
        case .goTat: return "arrow.right.square"
        case .mauCau: return "text.quote"
        case .phim: return "keyboard"
        case .giaoDien: return "paintpalette"
        case .riengTu: return "lock"
        case .nangCao: return "wrench.and.screwdriver"
        }
    }
    var color: Color {
        switch self {
        case .suaLoi: return .green
        case .goVuot: return .purple
        case .goTat: return .teal
        case .mauCau: return .orange
        case .phim: return .gray
        case .giaoDien: return .pink
        case .riengTu: return .indigo
        case .nangCao: return .brown
        }
    }
    var guideURL: URL? { nil }

    @ViewBuilder var destination: some View {
        switch self {
        case .suaLoi: SuaLoiPage()
        case .goVuot: GoVuotPage()
        case .goTat: GoTatPage()
        case .mauCau: MauCauPage()
        case .phim: PhimPage()
        case .giaoDien: ThemeSettingsView()
        case .riengTu: FeaturePageList(page: .riengTu) { RiengTuSection(); SaoLuuSection() }
        case .nangCao: FeaturePageList(page: .nangCao) { DebugSection() }
        }
    }
}

extension SettingsIndexEntry.Condition {
    var isMet: Bool {
        switch self {
        case .always: return true
        case .phoneOnly: return UIDevice.current.userInterfaceIdiom == .phone
        case .addTones: return PlusGate.isUnlocked(.sentenceDiacritics)
        case .aiProofread: return PlusGate.isUnlocked(.aiProofread) && PlusFeature.aiProofread.isAvailableOnDevice
        case .textTools: return PlusGate.isUnlocked(.textTools)
        case .translate: return PlusFeature.translate.isAvailableOnDevice && PlusGate.isUnlocked(.translate)
        case .iCloud: return ICloudSync.isUnlocked()
        }
    }
}

struct ExperimentalBadge: View {
    var text: String = L("Thử nghiệm")
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(Color.purple.opacity(0.15)))
            .foregroundStyle(.purple)
    }
}

func experimentalToggle(_ title: String, _ caption: String, isOn: Binding<Bool>,
                        badge: String = L("Thử nghiệm")) -> some View {
    Toggle(isOn: isOn) {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) { Text(title); ExperimentalBadge(text: badge) }
            Text(caption).font(.footnote).foregroundStyle(.secondary)
        }
    }
    .tint(.green)
}

func dependentToggle(_ title: String, _ caption: String, isOn: Binding<Bool>,
                     reason: String?, experimental: Bool = false) -> some View {
    Toggle(isOn: isOn) {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) { Text(title); if experimental { ExperimentalBadge() } }
            Text(caption).font(.footnote).foregroundStyle(.secondary)
            if let reason {
                Label(L(reason), systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    .tint(.green)
    .disabled(reason != nil)
}

struct SubPageRow: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
        }
    }
}

func settingTitle(_ title: String, _ caption: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(caption).font(.footnote).foregroundStyle(.secondary)
    }
}

struct FeatureIcon: View {
    let page: FeaturePage
    var body: some View {
        Image(systemName: page.icon)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(page.color))
    }
}

struct GuideLinkSection: View {
    let page: FeaturePage
    var body: some View {
        Section {
            if let url = page.guideURL {
                Link(destination: url) {
                    Label(L("Tìm hiểu thêm trong Hướng dẫn"), systemImage: "book")
                }
            }
        } footer: {
            Text(L("Cài đặt áp dụng ngay lần mở bàn phím kế tiếp."))
        }
    }
}

struct FeaturePageList<Content: View>: View {
    let page: FeaturePage
    @ViewBuilder var content: Content
    var body: some View {
        List {
            content
            GuideLinkSection(page: page)
        }
        .navigationTitle(page.title)
        .navigationBarTitleDisplayMode(.inline)
        .bottomBarScrollMargin()
    }
}

@ViewBuilder func searchDestination(_ location: SettingsLocation) -> some View {
    switch location {
    case .page(let p): p.destination
    case .feedback: FeedbackPage()
    case .typingAdvanced: TypingAdvancedPage()
    case .mixedAdvanced(let m): MixedAdvancedPage(highlight: m)
    case .mixed: EmptyView()
    }
}

struct TinhNangSections: View {
    @State private var query = ""
    @State private var shortcutCount = ShortcutStore.load().count
    @State private var theme = ThemeSettings.load(featureDefaults)

    @AppStorage("liveSpellCheck", store: featureDefaults) private var liveSpellCheck = true
    @AppStorage("vniMode", store: featureDefaults) private var vniMode = false
    @AppStorage("autoCorrect", store: featureDefaults) private var autoCorrect = true
    @AppStorage("showSuggestions", store: featureDefaults) private var showSuggestions = true
    @AppStorage("emojiSuggest", store: featureDefaults) private var emojiSuggest = true
    @AppStorage("swipeTyping", store: featureDefaults) private var swipeTyping = false
    @AppStorage("swipeFuto", store: featureDefaults) private var swipeFuto = false
    @AppStorage(ShortcutFile.enabledKey, store: featureDefaults) private var shortcutsEnabled = true
    @AppStorage("templatesEnabled", store: featureDefaults) private var templatesEnabled = true
    @AppStorage("numberRow", store: featureDefaults) private var numberRow = false
    @AppStorage(KeyGeometry.numberRowFullHeightKey, store: featureDefaults) private var numberRowFullHeight = false
    @AppStorage("swipeKeyCommands", store: featureDefaults) private var swipeKeyCommands = false
    @AppStorage("autoSpaceAfterPunct", store: featureDefaults) private var autoSpaceAfterPunct = false
    @AppStorage("hapticFeedback", store: featureDefaults) private var hapticFeedback = false
    @AppStorage("keySound", store: featureDefaults) private var keySound = false
    @AppStorage(PlusFeature.textToolsKey, store: featureDefaults) private var textToolsEnabled = true
    @AppStorage("oneHandMode", store: featureDefaults) private var oneHandMode = "off"
    @AppStorage(SpaceSideKey.key, store: featureDefaults) private var spaceSideKey = SpaceSideKey.defaultValue.rawValue
    @AppStorage(SymbolReturn.key, store: featureDefaults) private var symbolReturn = SymbolReturn.defaultValue.rawValue
    @AppStorage(EmojiKeyPlacement.key, store: featureDefaults) private var emojiKeyPlacement = EmojiKeyPlacement.defaultValue.rawValue
    @AppStorage(LargeKeys.key, store: featureDefaults) private var largeKeys = LargeKeys.defaultValue
    @AppStorage("clipboardHistory", store: featureDefaults) private var clipboardHistory = false
    @AppStorage("incognitoMode", store: featureDefaults) private var incognitoMode = false
    @AppStorage(ICloudSync.enabledKey, store: featureDefaults) private var iCloudSync = false
    @AppStorage("debugTouchLog", store: featureDefaults) private var debugTouchLog = false
    @AppStorage(L10n.defaultsKey, store: featureDefaults) private var uiLanguage = "vi"

    private static func join(_ parts: [(Bool, String)], none: String) -> String {
        let on = parts.filter(\.0).map(\.1)
        return on.isEmpty ? none : on.joined(separator: " · ")
    }

    private func summary(_ p: FeaturePage) -> String {
        switch p {
        case .suaLoi:
            return Self.join([(liveSpellCheck, L("Kiểm tra chính tả")), (autoCorrect, L("Tự sửa")),
                              (showSuggestions, L("Thanh gợi ý")), (showSuggestions && emojiSuggest, "Emoji")],
                             none: L("Đang tắt"))
        case .goVuot:
            guard swipeTyping else { return L("Đang tắt") }
            return Self.join([(true, L("Bật")), (swipeFuto, "Neural")], none: "")
        case .goTat:
            let st = shortcutsEnabled ? (shortcutCount == 0 ? L("Gõ tắt bật") : L("Gõ tắt: %@ mục", shortcutCount)) : L("Gõ tắt tắt")
            return st
        case .mauCau:
            return templatesEnabled ? L("Mẫu câu bật") : L("Mẫu câu tắt")
        case .phim:
            return Self.join([(numberRow, numberRowFullHeight ? L("Hàng số cao") : L("Hàng số")),
                              (SpaceSideKey.parse(spaceSideKey) != .defaultValue, L("Phím cạnh dấu cách")),
                              (EmojiKeyPlacement.parse(emojiKeyPlacement) != .defaultValue, L("Nút emoji")),
                              (largeKeys && UIDevice.current.userInterfaceIdiom == .phone
                                && LargeKeys.settingVisible(SpaceSideKey.parse(spaceSideKey)), L("Cỡ phím chấm và phẩy")),
                              (swipeKeyCommands, L("Vuốt sao chép/dán")),
                              (autoSpaceAfterPunct, L("Cách sau dấu câu")),
                              (SymbolReturn.parse(symbolReturn) != .defaultValue, L("Về bàn chữ sau ký hiệu")),
                              (hapticFeedback, L("Rung")), (keySound, L("Âm phím")),
                              (oneHandMode != "off", L("Một tay"))], none: L("Mặc định"))
        case .giaoDien:
            let wp = theme.wallpaperActive(fileExists: Wallpaper.url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false)
            return theme.effectiveTheme.title + (wp ? " · " + L("Ảnh nền") : "")
                + (theme.keyboardTransparency > 0 || theme.labelTransparency > 0 ? " · " + L("Trong suốt") : "")
        case .riengTu:
            return (clipboardHistory ? L("Lịch sử clipboard bật") : L("Lịch sử clipboard tắt"))
                + (incognitoMode ? " · " + L("Ẩn danh") : "")
                + (iCloudSync && ICloudSync.isUnlocked() ? " · " + L("Đồng bộ iCloud bật") : "")
        case .nangCao:
            return debugTouchLog ? L("Đang ghi log chạm phím") : L("Log chạm phím cho tester")
        }
    }

    var body: some View {
        Section {
            Picker(selection: Binding(get: { uiLanguage == "en" ? "en" : "vi" },
                                      set: { L10n.apply($0); uiLanguage = $0 })) {
                Text(verbatim: "Tiếng Việt").tag("vi")
                Text(verbatim: "English").tag("en")
            } label: {
                Label { Text(verbatim: "Ngôn ngữ / Language") } icon: {
                    Image(systemName: "globe").foregroundStyle(accentBlue)
                }
            }
        }
        Section {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(L("Tìm cài đặt…"), text: $query)
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(L("Xoá tìm kiếm"))
                }
            }
            .onAppear {
                shortcutCount = ShortcutStore.load().count
                theme = ThemeSettings.load(featureDefaults)
            }
        }

        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            Section(L("Gõ chữ")) {
                ForEach([FeaturePage.suaLoi, .goVuot, .phim]) { link($0) }
            }
            Section(L("Chèn nhanh")) {
                link(.goTat)
                link(.mauCau)
                NavigationLink { GifSettingsPage() } label: {
                    Label("GIF", systemImage: "photo.on.rectangle")
                }
            }
            Section(L("Dữ liệu & riêng tư")) { link(.riengTu) }
            Section(L("Hệ thống")) {
                link(.nangCao)
                NavigationLink { AboutPage() } label: {
                    Label(L("Giới Thiệu"), systemImage: "info.circle")
                }
            }
        } else {
            let hits = SettingsIndex.search(query) { $0.isMet }
            Section {
                if hits.isEmpty {
                    Text(L("Không tìm thấy cài đặt nào.")).foregroundStyle(.secondary)
                }
                ForEach(hits, id: \.self) { e in
                    switch e.location.resolved(vniMode: vniMode) {
                    case .page(let p):
                        NavigationLink { p.destination } label: {
                            row(p, title: e.title, subtitle: e.isPage ? summary(p) : p.title)
                        }
                    case .mixed(let m):
                        Button { MixedTypingFocus.shared.request = m } label: { otherRow(e, chevron: true) }
                            .buttonStyle(.plain)
                    case let loc:
                        NavigationLink { searchDestination(loc) } label: { otherRow(e, chevron: false) }
                    }
                }
            } header: { Text(L("Kết quả")) }
        }
    }

    private func link(_ p: FeaturePage) -> some View {
        NavigationLink { p.destination } label: { row(p, subtitle: summary(p)) }
    }

    private func otherRow(_ e: SettingsIndexEntry, chevron: Bool) -> some View {
        let isTyping: Bool
        switch e.location {
        case .page, .feedback: isTyping = false
        default: isTyping = true
        }
        return HStack(spacing: 12) {
            if isTyping {
                Image(systemName: "keyboard")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 29, height: 29)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.teal))
            } else {
                FeatureIcon(page: .phim)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(e.title)
                Text(e.location.pathKeys.map { L($0) }.joined(separator: " › "))
                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            if chevron {
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }

    private func row(_ p: FeaturePage, title: String? = nil, subtitle: String) -> some View {
        HStack(spacing: 12) {
            FeatureIcon(page: p)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title ?? p.title)
                    if let b = p.badge, title == nil { ExperimentalBadge(text: b) }
                }
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct SuaLoiPage: View {
    @AppStorage("liveSpellCheck", store: featureDefaults) private var liveSpellCheck = true
    @AppStorage("reEditWord", store: featureDefaults) private var reEditWord = true
    @AppStorage("smartTouch", store: featureDefaults) private var smartTouch = true
    @AppStorage("autoCorrect", store: featureDefaults) private var autoCorrect = true
    @AppStorage("autoFixAdjacent", store: featureDefaults) private var autoFixAdjacent = true
    @AppStorage("showSuggestions", store: featureDefaults) private var showSuggestions = true
    @AppStorage("filterSensitive", store: featureDefaults) private var filterSensitive = true
    @AppStorage("emojiSuggest", store: featureDefaults) private var emojiSuggest = true
    @AppStorage("numberChips", store: featureDefaults) private var numberChips = true
    @AppStorage("phraseSuggestions", store: featureDefaults) private var phraseSuggestions = true
    @AppStorage("properNameSuggestions", store: featureDefaults) private var properNameSuggestions = true
    @AppStorage("rawKeysSuggestion", store: featureDefaults) private var rawKeysSuggestion = true
    @AppStorage("mathResults", store: featureDefaults) private var mathResults = true
    @AppStorage("suggestInNoSuggestFields", store: featureDefaults) private var suggestInNoSuggestFields = true
    @AppStorage(KeyboardDismissButton.key, store: featureDefaults) private var keyboardDismissButton = KeyboardDismissButton.defaultValue
    @AppStorage(KeepToolStrip.key, store: featureDefaults) private var keepToolStrip = KeepToolStrip.defaultValue
    @AppStorage("pasteButton", store: featureDefaults) private var pasteButton = true
    @AppStorage("addTonesChip", store: featureDefaults) private var addTonesChip = false
    @AppStorage(PlusFeature.aiProofreadKey, store: featureDefaults) private var aiProofread = false
    @AppStorage("vniMode", store: featureDefaults) private var vniMode = false
    @State private var confirmErase = false
    @State private var erased = false

    private var aiProofreadNote: String {
        var t = L(SettingCaption.aiProofread)
        if !IntelligenceEngine.supportsVietnamese() {
            t += " " + L("Apple Intelligence trên máy này chưa hỗ trợ tiếng Việt — sửa tiếng Việt có thể kém.")
        }
        return t
    }

    var body: some View {
        FeaturePageList(page: .suaLoi) {
            Section {
                settingToggle(L("Kiểm tra chính tả khi gõ"), L(SettingCaption.liveSpellCheck), isOn: $liveSpellCheck)
                settingToggle(L(SettingLabel.reEditWord), L(SettingCaption.reEditWord), isOn: $reEditWord)
            } header: { Text(L("Chính tả")) }
            Section {
                let telexOnly = SettingsDeps.telexOnlyReason(vniMode: vniMode)
                dependentToggle(L("Chọn phím thông minh"), L(SettingCaption.smartTouch), isOn: $smartTouch,
                                reason: nil, experimental: true)
                dependentToggle(L("Tự sửa từ gõ sai"), L(SettingCaption.autoCorrect), isOn: $autoCorrect,
                                reason: telexOnly, experimental: true)
                dependentToggle(L("Gợi ý sửa lỗi chạm trượt"), L(SettingCaption.autoFixAdjacent), isOn: $autoFixAdjacent,
                                reason: SettingsDeps.autoFixAdjacentReason(showSuggestions: showSuggestions))
            } header: { Text(L("Chạm trượt")) } footer: {
                Text(L(SettingCaption.adjacentFooter))
            }
            Section {
                settingToggle(L("Thanh gợi ý"), L(SettingCaption.showSuggestions), isOn: $showSuggestions)
                if KeepToolStrip.settingVisible(showSuggestions: showSuggestions) {
                    settingToggle(L("Giữ thanh công cụ"), L(SettingCaption.keepToolStrip), isOn: $keepToolStrip)
                    if keepToolStrip {
                        settingToggle(L("Nút ẩn bàn phím"), L(SettingCaption.keyboardDismissButton), isOn: $keyboardDismissButton)
                    }
                }
                if showSuggestions {
                    SuggestionCountRow()
                    settingToggle(L("Nút ẩn bàn phím"), L(SettingCaption.keyboardDismissButton), isOn: $keyboardDismissButton)
                    settingToggle(L("Gợi ý cả khi ứng dụng tắt gợi ý"), L(SettingCaption.suggestInNoSuggestFields), isOn: $suggestInNoSuggestFields)
                    settingToggle(L("Gợi ý emoji"), L(SettingCaption.emojiSuggest), isOn: $emojiSuggest)
                    settingToggle(L("Gợi ý cả cụm từ"), L(SettingCaption.phraseSuggestions), isOn: $phraseSuggestions)
                    settingToggle(L("Gợi ý tên riêng"), L(SettingCaption.properNameSuggestions), isOn: $properNameSuggestions)
                    settingToggle(L("Gợi ý chữ gõ thô"), L(SettingCaption.rawKeysSuggestion), isOn: $rawKeysSuggestion)
                    settingToggle(L(SettingLabel.numberChips), L(SettingCaption.numberChips), isOn: $numberChips)
                    settingToggle(L("Hiện kết quả phép tính"), L(SettingCaption.mathResults), isOn: $mathResults)
                    settingToggle(L("Nút Dán"), L(SettingCaption.pasteButton), isOn: $pasteButton)
                    if PlusGate.isUnlocked(.sentenceDiacritics) {
                        settingToggle(L(SettingLabel.addTones), L(SettingCaption.addTones), isOn: $addTonesChip)
                    }
                    let aiUI = AISettingUI.current
                    if PlusGate.isUnlocked(.aiProofread), aiUI.isShown {
                        settingToggle(L("Sửa lỗi bằng Apple Intelligence"),
                                      aiUI.hint.map { aiProofreadNote + "\n" + $0 } ?? aiProofreadNote, isOn: $aiProofread)
                            .disabled(!aiUI.isEnabled)
                    }
                }
                settingToggle(L("Lọc từ nhạy cảm"), L(SettingCaption.filterSensitive), isOn: $filterSensitive)
            } header: { Text(L("Thanh gợi ý")) }
            Section {
                NavigationLink {
                    UserDictView()
                } label: {
                    SubPageRow(title: L("Từ điển cá nhân"), subtitle: L(SettingCaption.userDictionary))
                }
                Button(L("Xoá từ đã học"), role: .destructive) { confirmErase = true }
                    .confirmationDialog(L("Xoá mọi từ bàn phím đã học?"), isPresented: $confirmErase,
                                        titleVisibility: .visible) {
                        Button(L("Xoá từ đã học"), role: .destructive) {
                            UserDictStore.eraseAll()
                            erased = true
                        }
                        Button(L("Huỷ"), role: .cancel) {}
                    } message: {
                        Text(L("Gợi ý sẽ học lại từ đầu. Từ bạn thêm tay trong Từ điển cá nhân cũng bị xoá. Không hoàn tác được."))
                    }
                if erased {
                    Label(L("Đã xoá từ đã học."), systemImage: "checkmark.circle.fill")
                        .font(.footnote).foregroundStyle(.green)
                }
            } header: { Text(L("Từ đã học")) }
        }
    }
}

struct SuggestionCountRow: View {
    @AppStorage(SuggestionCount.key, store: featureDefaults) private var count = SuggestionCount.auto

    private var valueText: String { count <= SuggestionCount.auto ? L("Tự động") : "\(count)" }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Số từ gợi ý"))
                Text(L(SettingCaption.suggestionCount))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                Button { count = SuggestionCount.step(count, by: -1) } label: {
                    Image(systemName: "minus").frame(width: 36, height: 32)
                }
                .disabled(count <= SuggestionCount.auto)
                Text(valueText)
                    .monospacedDigit()
                    .frame(minWidth: 64)
                Button { count = SuggestionCount.step(count, by: 1) } label: {
                    Image(systemName: "plus").frame(width: 36, height: 32)
                }
                .disabled(count >= SuggestionCount.max)
            }
            .buttonStyle(.borderless)   // trong List: hai nút bấm riêng, không ăn cả hàng
            .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Số từ gợi ý"))
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: count = SuggestionCount.step(count, by: 1)
            case .decrement: count = SuggestionCount.step(count, by: -1)
            @unknown default: break
            }
        }
    }
}

struct GoVuotPage: View {
    @AppStorage("swipeTyping", store: featureDefaults) private var swipeTyping = false
    @AppStorage("swipeEnglish", store: featureDefaults) private var swipeEnglish = true
    @AppStorage("swipeFuto", store: featureDefaults) private var swipeFuto = false
    @AppStorage(SwipeTrailStyle.key, store: featureDefaults) private var swipeTrailRaw = SwipeTrailStyle.defaultValue.rawValue
    @AppStorage(SwipeSoundStyle.key, store: featureDefaults) private var swipeSoundRaw = SwipeSoundStyle.defaultValue.rawValue

    var body: some View {
        let rows = SettingsDeps.swipeRows(swipeTyping: swipeTyping)
        FeaturePageList(page: .goVuot) {
            Section {
                experimentalToggle(L("Gõ vuốt"), L(SettingCaption.swipeTyping), isOn: $swipeTyping, badge: L("Máy học"))
                if rows.contains(.swipeEnglish) {
                    settingToggle(L(SettingLabel.swipeEnglish), L(SettingCaption.swipeEnglish), isOn: $swipeEnglish)
                        .padding(.leading, 12)
                }
                if rows.contains(.neuralModel) {
                    settingToggle(L("Mô hình neural gõ vuốt"), L(SettingCaption.swipeFuto), isOn: $swipeFuto)
                    // Ghi công BẮT BUỘC theo FUTO Model Weights License 1.0 ("visible notice …
                    Text("powered by FUTO Swipe")
                    .font(.caption2).foregroundStyle(.tertiary)
                }
            } footer: {
                Text(L(SettingCaption.swipeFooterIos))
            }
            if rows.contains(.trailEffect) {
                Section {
                    NavigationLink {
                        SwipeTrailPickerView()
                    } label: {
                        HStack(spacing: 6) {
                            Text(L("Hiệu ứng nét vuốt"))
                            if !SwipeTrailGate.allows { SwipeTrailPlusBadge() }
                            Spacer()
                            Text(SwipeTrailStyle.displayed(swipeTrailRaw).title)
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    if rows.contains(.trailSound) {
                        NavigationLink {
                            SwipeSoundPickerView()
                        } label: {
                            HStack(spacing: 6) {
                                Text(L("Âm thanh nét vuốt"))
                                if !SwipeSoundGate.allows { SwipeTrailPlusBadge() }
                                Spacer()
                                Text(SwipeSoundStyle.displayed(swipeSoundRaw).title)
                                    .foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
            if rows.contains(.practice) {
                Section {
                    NavigationLink {
                        SwipePracticeView()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Luyện vuốt"))
                            Text(L(SettingCaption.swipePractice))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

struct GoTatPage: View {
    @AppStorage(PlusFeature.textToolsKey, store: featureDefaults) private var textToolsEnabled = true

    var body: some View {
        FeaturePageList(page: .goTat) {
            ShortcutsSection()
            Section {
                if PlusGate.isUnlocked(.textTools) {
                    settingToggle(L("Công cụ văn bản"), L(SettingCaption.textTools), isOn: $textToolsEnabled)
                }
                if PlusFeature.translate.isAvailableOnDevice, PlusGate.isUnlocked(.translate), #available(iOS 26.0, *) {
                    NavigationLink { TranslateSettingsView() } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Dịch trên máy"))
                            Text(L(SettingCaption.translate))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text(L("Công cụ văn bản")) }
            ShortcutsView()
        }
    }
}

struct PhimPage: View {
    @AppStorage("numberRow", store: featureDefaults) private var numberRow = false
    @AppStorage(KeyGeometry.numberRowFullHeightKey, store: featureDefaults) private var numberRowFullHeight = false
    @AppStorage("longPressNumbers", store: featureDefaults) private var longPressNumbers = true
    @AppStorage("longPressSymbols", store: featureDefaults) private var longPressSymbols = false
    @AppStorage("holdShiftSymbols", store: featureDefaults) private var holdShiftSymbols = true
    @AppStorage("flickDownAlternates", store: featureDefaults) private var flickDownAlternates = false
    @AppStorage(SwipeDownDismiss.key, store: featureDefaults) private var swipeDownDismiss = SwipeDownDismiss.defaultValue
    @AppStorage("swipeKeyCommands", store: featureDefaults) private var swipeKeyCommands = false
    @AppStorage(TrackpadSpeed.key, store: featureDefaults) private var trackpadSpeed = TrackpadSpeed.defaultValue.rawValue
    @AppStorage("autoSpaceAfterPunct", store: featureDefaults) private var autoSpaceAfterPunct = false
    @AppStorage(DoubleSpacePeriod.key, store: featureDefaults) private var doubleSpacePeriod = DoubleSpacePeriod.defaultValue
    @AppStorage("oneHandMode", store: featureDefaults) private var oneHandMode = "off"
    @AppStorage(SpaceSideKey.key, store: featureDefaults) private var spaceSideKey = SpaceSideKey.defaultValue.rawValue
    @AppStorage(SymbolReturn.key, store: featureDefaults) private var symbolReturn = SymbolReturn.defaultValue.rawValue
    @AppStorage(EmojiKeyPlacement.key, store: featureDefaults) private var emojiKeyPlacement = EmojiKeyPlacement.defaultValue.rawValue
    @AppStorage(LargeKeys.key, store: featureDefaults) private var largeKeys = LargeKeys.defaultValue
    @AppStorage("keyPreviewEnabled", store: featureDefaults) private var keyPreview = true
    @AppStorage("hapticFeedback", store: featureDefaults) private var hapticFeedback = false
    @AppStorage("keySound", store: featureDefaults) private var keySound = false

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var body: some View {
        FeaturePageList(page: .phim) {
            Section {
                settingToggle(L("Hàng phím số"), L(SettingCaption.numberRow), isOn: $numberRow)
                if numberRow {
                    settingToggle(L("Hàng số cao bằng hàng chữ"), L(SettingCaption.numberRowFullHeight), isOn: $numberRowFullHeight)
                }
                if isPhone {
                    VStack(alignment: .leading, spacing: 6) {
                        settingTitle(L("Phím cạnh dấu cách"), L(SettingCaption.spaceSideKey))
                        Picker(L("Phím cạnh dấu cách"), selection: Binding(
                            get: { SpaceSideKey.parse(spaceSideKey).rawValue },
                            set: { spaceSideKey = $0 })) {
                            Text(L("Phẩy")).tag(SpaceSideKey.comma.rawValue)
                            Text(L("Chấm")).tag(SpaceSideKey.period.rawValue)
                            Text(L("Cả hai")).tag(SpaceSideKey.both.rawValue)
                            Text("@").tag(SpaceSideKey.at.rawValue)
                            Text(L("Tắt")).tag(SpaceSideKey.off.rawValue)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    if LargeKeys.settingVisible(SpaceSideKey.parse(spaceSideKey)) {
                        settingToggle(L("Cỡ phím chấm và phẩy"), L(SettingCaption.largeKeys), isOn: $largeKeys)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        settingTitle(L("Nút emoji"), L(SettingCaption.emojiKeyPlacement))
                        let translateOK = PlusFeature.translate.isAvailableOnDevice && PlusGate.isUnlocked(.translate)
                        Picker(L("Nút emoji"), selection: Binding(
                            get: { EmojiKeyPlacement.displayed(EmojiKeyPlacement.parse(emojiKeyPlacement),
                                                               translateAvailable: translateOK).rawValue },
                            set: { emojiKeyPlacement = $0 })) {
                            ForEach(EmojiKeyPlacement.choices(translateAvailable: translateOK), id: \.self) { c in
                                Text(L(c.label)).tag(c.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    CustomSymbolsRow()
                    if !numberRow {
                        settingToggle(L("Giữ phím hàng trên để ra số"), L(SettingCaption.longPressNumbers), isOn: $longPressNumbers)
                    }
                    settingToggle(L("Giữ phím hàng 2, 3 để ra ký tự đặc biệt"), L(SettingCaption.longPressSymbols), isOn: $longPressSymbols)
                    settingToggle(L("Giữ Shift để gõ số và ký hiệu"), L(SettingCaption.holdShiftSymbols), isOn: $holdShiftSymbols)
                    if UIDevice.current.userInterfaceIdiom != .pad {
                        settingToggle(L("Vuốt phím xuống để gõ số và ký hiệu"), L(SettingCaption.flickDownAlternates), isOn: $flickDownAlternates)
                    }
                    settingToggle(L("Vuốt xuống để ẩn bàn phím"), L(SettingCaption.swipeDownDismiss), isOn: $swipeDownDismiss)
                }
                settingToggle(L("Tự thêm dấu cách sau dấu câu"), L(SettingCaption.autoSpaceAfterPunct), isOn: $autoSpaceAfterPunct)
                settingToggle(L("Bấm cách 2 lần ra dấu chấm"), L(SettingCaption.doubleSpacePeriod), isOn: $doubleSpacePeriod)
                VStack(alignment: .leading, spacing: 6) {
                    settingTitle(L("Về bàn chữ sau ký hiệu"), L(SettingCaption.symbolReturn))
                    Picker(L("Về bàn chữ sau ký hiệu"), selection: Binding(
                        get: { SymbolReturn.parse(symbolReturn).rawValue },
                        set: { symbolReturn = $0 })) {
                        Text(L("Tự động")).tag(SymbolReturn.auto.rawValue)
                        Text(L("Luôn")).tag(SymbolReturn.always.rawValue)
                        Text(L("Tắt")).tag(SymbolReturn.off.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            } header: { Text(L("Phím")) }
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    settingTitle(L("Độ nhạy con trỏ"), L(SettingCaption.trackpadSpeed))
                    Picker(L("Độ nhạy con trỏ"), selection: Binding(
                        get: { TrackpadSpeed.parse(trackpadSpeed).rawValue },
                        set: { trackpadSpeed = $0 })) {
                        Text(L("Chậm")).tag(TrackpadSpeed.slow.rawValue)
                        Text(L("Vừa")).tag(TrackpadSpeed.medium.rawValue)
                        Text(L("Nhanh")).tag(TrackpadSpeed.fast.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                settingToggle(L("Vuốt phím để sao chép/dán"), L(SettingCaption.swipeKeyCommandsIos), isOn: $swipeKeyCommands)
                if isPhone {
                    VStack(alignment: .leading, spacing: 6) {
                        settingTitle(L("Chế độ một tay"), L(SettingCaption.oneHandIos))
                        Picker(L("Chế độ một tay"), selection: $oneHandMode) {
                            Text(L("Tắt")).tag("off")
                            Text(L("Trái")).tag("left")
                            Text(L("Phải")).tag("right")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                }
            } header: { Text(L("Cử chỉ")) } footer: {
                Text(L(SettingCaption.gesturesFooterIos))
            }
            Section {
                NavigationLink { FeedbackPage() } label: {
                    SubPageRow(title: L(SettingLabel.feedbackPage), subtitle: feedbackSummary)
                }
            }
        }
    }

    private var feedbackSummary: String {
        let on = [(keyPreview, L("Phóng to chữ")), (hapticFeedback, L("Rung")), (keySound, L("Âm phím"))]
            .filter(\.0).map(\.1)
        return on.isEmpty ? L("Rung, âm thanh, phóng to chữ khi bấm") : on.joined(separator: " · ")
    }
}

struct FeedbackPage: View {
    @AppStorage("keyPreviewEnabled", store: featureDefaults) private var keyPreview = true
    @AppStorage("keyPressHighlight", store: featureDefaults) private var keyPressHighlight = true
    @AppStorage("hapticFeedback", store: featureDefaults) private var hapticFeedback = false
    @AppStorage("hapticStrength", store: featureDefaults) private var hapticStrength = KeyHaptics.defaultPercent
    @AppStorage("keySound", store: featureDefaults) private var keySound = false
    @AppStorage("keySoundStyle", store: featureDefaults) private var keySoundStyle = KeySoundStyle.defaultStyle.rawValue
    @State private var hapticThrottle = PreviewThrottle()

    var body: some View {
        List {
            Section {
                settingToggle(L("Phóng to chữ khi bấm"), L(SettingCaption.keyPreview), isOn: $keyPreview)
                settingToggle(L("Phím sẫm khi bấm"), L(SettingCaption.keyPressHighlight), isOn: $keyPressHighlight)
                settingToggle(L("Rung phím"), L(SettingCaption.hapticFeedback), isOn: $hapticFeedback)
                if hapticFeedback {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L("Độ mạnh rung"))
                            Spacer()
                            Text("\(hapticStrength)%").foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: Binding(get: { Double(hapticStrength) },
                                              set: { hapticStrength = Int($0.rounded()); previewHaptic(final: false) }),
                               in: 10...100, step: 5,
                               label: { Text(L("Độ mạnh rung")) },
                               minimumValueLabel: { Text(L("Nhẹ")).font(.caption) },
                               maximumValueLabel: { Text(L("Mạnh")).font(.caption) },
                               onEditingChanged: { editing in if !editing { previewHaptic(final: true) } })
                    }
                    FullAccessNotice(reason: L("Rung phím"))
                }
                settingToggle(L("Âm thanh phím"), L(SettingCaption.keySound), isOn: $keySound)
                if keySound {
                    NavigationLink { KeySoundStylePage() } label: {
                        HStack {
                            Text(L("Âm thanh gõ"))
                            Spacer()
                            Text(L(KeySoundStyle.resolve(keySoundStyle, customAvailable: true).viTitle))
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    if KeySoundStyle.needsEngine(keySoundStyle) {
                        FullAccessNotice(reason: L("Âm thanh phím"))
                    }
                }
            }
        }
        .navigationTitle(L(SettingLabel.feedbackPage))
        .navigationBarTitleDisplayMode(.inline)
        .bottomBarScrollMargin()
    }

    private func previewHaptic(final: Bool) {
        guard hapticThrottle.shouldFire(value: hapticStrength, now: CACurrentMediaTime(), final: final) else { return }
        KeyFeedbackPreview.shared.playHaptic(strength: hapticStrength)
    }
}

struct KeySoundStylePage: View {
    @AppStorage("keySoundVolume", store: featureDefaults) private var keySoundVolume = 50
    @AppStorage("keySoundStyle", store: featureDefaults) private var keySoundStyle = KeySoundStyle.defaultStyle.rawValue
    @State private var volumeThrottle = PreviewThrottle()
    @State private var importing = false
    @State private var styleBeforeImport: String?
    @State private var customDuration: Double?
    @State private var importMessage: String?

    private var current: KeySoundStyle { KeySoundStyle.resolve(keySoundStyle, customAvailable: true) }

    var body: some View {
        List {
            Section {
                ForEach(KeySoundStyle.menuOrder, id: \.rawValue) { st in
                    Button { pickStyle(st.rawValue) } label: {
                        HStack {
                            Text(L(st.viTitle)).foregroundStyle(Color.primary)
                            Spacer()
                            if current == st {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor).font(.body.weight(.semibold))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(current == st ? .isSelected : [])
                }
            } header: {
                Text(L("Chạm một kiểu để chọn và nghe thử."))
            } footer: {
                Text(L(SettingCaption.keySoundStylesIos))
            }
            if current == .custom || customDuration != nil {
                Section { customSoundRow }
            }
            if current.usesEngine {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L("Âm lượng"))
                            Spacer()
                            Text("\(keySoundVolume)%").foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: Binding(get: { Double(keySoundVolume) },
                                              set: { keySoundVolume = Int($0.rounded()); previewSound(final: false) }),
                               in: 0...100, step: 5,
                               label: { Text(L("Âm lượng")) },
                               minimumValueLabel: { Image(systemName: "speaker.fill").font(.caption) },
                               maximumValueLabel: { Image(systemName: "speaker.wave.3.fill").font(.caption) },
                               onEditingChanged: { editing in if !editing { previewSound(final: true) } })
                        Text(L(SettingCaption.keySoundVolumeIos))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    FullAccessNotice(reason: L("Âm thanh phím"))
                }
            }
        }
        .bottomBarScrollMargin()
        .navigationTitle(L("Âm thanh gõ"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { customDuration = KeySoundImport.storedDuration() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            handleImport(result)
        }
        .alert(L("Âm của bạn"), isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button(L("OK"), role: .cancel) { importMessage = nil }
        } message: { Text(importMessage ?? "") }
    }

    private var customSoundRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let d = customDuration {
                Text(L("Âm của bạn: %@ giây", String(format: "%.2f", d))).font(.subheadline)
            } else {
                Text(L("Chưa có âm — chọn một file âm thanh ngắn (m4a, mp3, wav, caf, aiff).")).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                Button(customDuration == nil ? L("Chọn file âm thanh…") : L("Chọn âm khác…")) {
                    styleBeforeImport = keySoundStyle; importing = true
                }
                if customDuration != nil {
                    Button(L("Xoá"), role: .destructive) {
                        KeySoundImport.remove()
                        customDuration = nil
                        if keySoundStyle == KeySoundStyle.custom.rawValue { keySoundStyle = KeySoundStyle.defaultStyle.rawValue }
                    }
                }
            }
            .buttonStyle(.borderless)
            Text(L(SettingCaption.customSound))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func pickStyle(_ raw: String) {
        if raw == KeySoundStyle.custom.rawValue && customDuration == nil {
            styleBeforeImport = keySoundStyle
            keySoundStyle = raw
            importing = true
            return
        }
        keySoundStyle = raw
        KeyFeedbackPreview.shared.playStyle(raw, volume: max(keySoundVolume, 20))
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            do {
                let o = try KeySoundImport.importFile(url)
                customDuration = o.duration
                keySoundStyle = KeySoundStyle.custom.rawValue
                if o.truncated { importMessage = L("Âm dài hơn 0,3 giây nên đã được cắt ngắn.") }
                KeyFeedbackPreview.shared.playStyle(keySoundStyle, volume: max(keySoundVolume, 20))
            } catch {
                importMessage = error.localizedDescription
                revertAfterFailedImport()
            }
        case .failure:
            revertAfterFailedImport()
        }
        styleBeforeImport = nil
    }

    private func revertAfterFailedImport() {
        if customDuration == nil, keySoundStyle == KeySoundStyle.custom.rawValue {
            keySoundStyle = styleBeforeImport ?? KeySoundStyle.defaultStyle.rawValue
        }
    }

    private func previewSound(final: Bool) {
        guard volumeThrottle.shouldFire(value: keySoundVolume, now: CACurrentMediaTime(), final: final) else { return }
        KeyFeedbackPreview.shared.playSound(style: keySoundStyle, volume: keySoundVolume)
    }
}
