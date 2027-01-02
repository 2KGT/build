import SwiftUI
import UIKit
import Combine
import UniformTypeIdentifiers

@main
struct KeyKApp: App {
    init() {
        OnboardingFlow.migrate(UserDefaults(suiteName: AppFlavor.appGroup), settingKeys: Self.onboardingSettingKeys)
        KeySoundMigration.migrateIfNeeded(UserDefaults(suiteName: AppFlavor.appGroup),
                                          markers: Self.onboardingSettingKeys.union(OnboardingFlow.appLaunchMarkers)
                                            .union(KeyGeometry.StockSize.userStateKeys))
        if let g = UserDefaults(suiteName: AppFlavor.appGroup), !g.bool(forKey: "fastTelexOn") {
            g.set(false, forKey: "simpleTelex")
            g.set(true, forKey: "quickTelex")
            g.set(true, forKey: "fastTelexOn")
        }
        AIAvailability.probe = { IntelligenceEngine.status() }
        let screen = UIScreen.main.bounds.size
        KeyGeometry.RowAdjust.migrateIfNeeded(UserDefaults(suiteName: AppFlavor.appGroup),
                                              pad: UIDevice.current.userInterfaceIdiom == .pad,
                                              portraitWidth: min(screen.width, screen.height),
                                              extraStateKeys: BackupSettings.all.map(\.key) + KeyStyleStore.legacyKeys)
        ThemeSettings.migrateStored(UserDefaults(suiteName: AppFlavor.appGroup))
        ThemeSettings.refreshCustom(UserDefaults(suiteName: AppFlavor.appGroup))   // Giao diện JSON
        DispatchQueue.global(qos: .utility).async {
            ThemeAssetStore.collectGarbage(dir: ThemeAssetStore.defaultDir, referenced: ThemeAssetStore.referencedKeys(
                specs: Array(CustomThemeStore.load(UserDefaults(suiteName: AppFlavor.appGroup)).values),
                styles: Array(KeyStyleStore.parse(UserDefaults(suiteName: AppFlavor.appGroup)?
                    .string(forKey: KeyStyleStore.key)).values)))
        }
        EmojiAtlasBuilder.ensureFresh()
        #if DEBUG
        let g = UserDefaults(suiteName: AppFlavor.appGroup)
        NSLog("DBG kbFullAccess=%d kbLastSeen=%f",
              g?.bool(forKey: "kbFullAccess") ?? false ? 1 : 0,
              g?.double(forKey: "kbLastSeen") ?? -1)
        #endif
    }
    var body: some Scene {
        WindowGroup { RootView() }
    }

    static var onboardingSettingKeys: Set<String> {
        Set(BackupSettings.all.map(\.key)).union(BackupStore.localKey.values).union(KeyStyleStore.legacyKeys)
            .union(KeyGeometry.StockSize.userStateKeys).union([BackupStore.templatesKey, BackupStore.shortcutsKey])
    }
}

let accentBlue = Color(UIColor { trait in
    trait.userInterfaceStyle == .dark
        ? UIColor(red: 0.30, green: 0.52, blue: 1.00, alpha: 1)
        : UIColor(red: 0.02, green: 0.32, blue: 0.84, alpha: 1)
})

func isKeyboardEnabled() -> Bool {
    UITextInputMode.activeInputModes.contains {
        ($0.value(forKey: "identifier") as? String)?
            .hasPrefix(AppFlavor.keyboardBundleID) == true
    }
}

enum AppTab: CaseIterable {
    case banPhim, giaoDien, meo, caiDat
    var title: String {
        switch self {
        case .banPhim: return L("Bàn phím")
        case .giaoDien: return L("Giao diện")
        case .meo: return "MeoW"
        case .caiDat: return L("Cài đặt")
        }
    }
    var icon: String {
        switch self {
        case .banPhim: return "keyboard.fill"
        case .giaoDien: return "paintpalette.fill"
        case .meo: return "pawprint.fill"
        case .caiDat: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var keyboardEnabled = isKeyboardEnabled()
    @State private var pasteReady = Self.readPasteReady()
    static func readPasteReady() -> Bool {
        let d = UserDefaults(suiteName: AppFlavor.appGroup)
        return d?.bool(forKey: "kbFullAccess") == true && d?.bool(forKey: "pasteNoPrompt") == true
    }
    @State private var floatTry = false
    @State private var floatTryText = ""
    @FocusState private var floatTryFocused: Bool
    @State private var tab: AppTab = Self.initialTab
    private static var initialTab: AppTab {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "startTab") == "tinhnang" { return .caiDat }
        #endif
        return .banPhim
    }
    @State private var barCollapsed = false
    @State private var showTemplates = false
    @State private var onboarding: OnboardingFlow.Screen?
    @AppStorage(OnboardingFlow.tipKey, store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var mixedTip = false
    @AppStorage("vniMode", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var tipVniMode = false
    @ObservedObject private var tabBarVisibility = TabBarVisibility.shared
    @State private var keyboardShown = false
    @State private var showTranslate = false
    @AppStorage("templatesEnabled", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var templatesEnabled = true
    @AppStorage(L10n.defaultsKey, store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var uiLanguage = "vi"

    private var floatTryBar: some View {
        HStack(alignment: .center, spacing: 4) {
            TextField(L("Thử gõ tại đây…"), text: $floatTryText, axis: .vertical)
                .lineLimit(1...3)
                .focused($floatTryFocused)
                .padding(.vertical, 12)
            Button(L("Xong")) {
                floatTryFocused = false
                floatTry = false
            }
            .font(.headline)
            .padding(.horizontal, 8)
        }
        .padding(.leading, 16).padding(.trailing, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .padding(.horizontal, 12).padding(.bottom, 8)
        .onAppear { DispatchQueue.main.async { floatTryFocused = true } }
    }

    static var versionLine: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let exe = (Bundle.main.executableURL ?? Bundle.main.bundleURL).path
        let date = (try? FileManager.default.attributesOfItem(atPath: exe)[.modificationDate]) as? Date ?? Date()
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"
        return "\(v) · build \(f.string(from: date))"
    }

    var body: some View {
        let _ = L10n.apply(uiLanguage)
        NavigationStack {
            switch tab {
            case .banPhim:
                ScrollViewReader { proxy in
                    List { banPhimTab }
                        .navigationTitle("KeyK")
                        .bottomBarScrollMargin()
                        .collapseBarOnScroll($barCollapsed)
                        .scrollDismissesKeyboard(floatTry ? .never : .immediately)
                        .onAppear { MixedTypingFocus.shared.scrollIfPending(proxy) }
                        .onReceive(MixedTypingFocus.shared.$scrollTick.dropFirst()) { _ in
                            MixedTypingFocus.shared.scrollIfPending(proxy)
                        }
                }
            case .giaoDien:
                ThemeSettingsView().collapseBarOnScroll($barCollapsed)
            case .meo:
                BuddyPickerView()
                    .navigationTitle(tab.title)
                    .collapseBarOnScroll($barCollapsed)
            case .caiDat:
                List { TinhNangSections() }
                    .navigationTitle(tab.title)
                    .bottomBarScrollMargin()
                    .collapseBarOnScroll($barCollapsed)
                    .scrollDismissesKeyboard(.immediately)
            }
        }
        .id("\(tab)|\(uiLanguage)")
        .scrollDismissesKeyboard(floatTry ? .never : .automatic)
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if floatTry {
                    floatTryBar
                } else if !keyboardShown && !tabBarVisibility.hidden {
                    HStack {
                        Spacer()
                        Button {
                            floatTryText = ""
                            floatTry = true
                        } label: {
                            Image(systemName: "keyboard")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(.regularMaterial, in: Capsule())
                                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        }
                        .accessibilityHint(L("Thử gõ tại đây…"))
                        #if DEBUG
                        .onAppear {
                            if UserDefaults.standard.bool(forKey: "focusTryIt") {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { floatTryText = ""; floatTry = true }
                            }
                        }
                        #endif
                    }
                    .padding(.trailing, 14)
                }
                if !keyboardShown && !tabBarVisibility.hidden {
                    FloatingTabBar(selected: $tab)
                        .id(uiLanguage)
                        .offset(y: barCollapsed ? 140 : 0)
                        .allowsHitTesting(!barCollapsed)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                keyboardEnabled = isKeyboardEnabled()
                refreshOnboarding()
                pasteReady = Self.readPasteReady()
                Task { await PlusShared.model.refreshEntitlements() }
                ICloudSync.shared.start()          // tắt ⇒ không làm gì
                EmojiAtlasBuilder.ensureFresh()    // vừa cập nhật iOS ⇒ font emoji có thể đổi
            } else if phase == .background {
                ICloudSync.shared.syncNow()        // đẩy thay đổi vừa sửa lên iCloud
            }
        }
        .onReceive(MixedTypingFocus.shared.$request.compactMap { $0 }) { item in
            MixedTypingFocus.shared.request = nil
            MixedTypingFocus.shared.open(item)
            tab = .banPhim
        }
        #if DEBUG
        .onAppear {
            if let raw = UserDefaults.standard.string(forKey: "mixedTypingOpen"), let item = MixedTypingItem(rawValue: raw) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MixedTypingFocus.shared.request = item }
            }
        }
        #endif
        .onAppear { refreshOnboarding() }
        .fullScreenCover(isPresented: Binding(get: { onboarding != nil }, set: { if !$0 { onboarding = nil } })) {
            OnboardingView(start: onboarding ?? .choose, keyboardEnabled: keyboardEnabled) { onboarding = nil }
        }
        .onChange(of: tab) { _ in barCollapsed = false }
        .onOpenURL { url in
            guard url.scheme == AppFlavor.urlScheme else { return }
            if url.host == "maucau" {
                templatesEnabled = true   // user chủ động mở từ keyboard
                showTemplates = true
            }
            if url.host == "dich" { showTranslate = true }   // chip "thiếu gói dịch" trên bàn phím
        }
        .sheet(isPresented: $showTemplates) {
            NavigationStack {
                MauCauPage()
                    .toolbar { Button(L("Xong")) { showTemplates = false } }
            }
        }
        .sheet(isPresented: $showTranslate) {
            if #available(iOS 26.0, *) {
                NavigationStack { TranslateSettingsView() }
            }
        }
        #if DEBUG
        .fullScreenCover(isPresented: .constant(UserDefaults.standard.bool(forKey: "wallpaperEditorDemo"))) {
            WallpaperEditorView.demo()
        }
        #endif
    }

    private func refreshOnboarding() {
        guard onboarding == nil else { return }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "mixedTipDemo") { mixedTip = true }
        if let demo = UserDefaults.standard.string(forKey: "onboardingDemo") {
            if let p = UserDefaults.standard.string(forKey: "onboardingDemoProfile").flatMap(OnboardingProfile.init(rawValue:)) {
                OnboardingSettings.apply(p, to: UserDefaults(suiteName: AppFlavor.appGroup))
            }
            onboarding = demo == "tryIt" ? .tryIt : .choose
            return
        }
        #endif
        onboarding = OnboardingFlow.screen(UserDefaults(suiteName: AppFlavor.appGroup), keyboardEnabled: keyboardEnabled)
    }

    @ViewBuilder private var banPhimTab: some View {
        Section {
            OnboardingCard(enabled: keyboardEnabled, pasteReady: pasteReady)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
        if mixedTip, !MixedTypingUI.groupHidden(vniMode: tipVniMode) {
            Section {
                MixedTypingTipCard(onOpen: {
                    mixedTip = false
                    MixedTypingFocus.shared.request = .section
                }, onDismiss: {
                    withAnimation { mixedTip = false }
                })
            }
        }
        QuickSettingsSection()
        KieuGoSection()
        MixedTypingSection()
    }

    static let mit = """
    MIT License
    
    Copyright (c) 2026 Phil Trinh
    
    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:
    
    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.
    
    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """
}

struct MauCauPage: View {
    @State private var selecting = false
    @AppStorage("templatesEnabled", store: UserDefaults(suiteName: AppFlavor.appGroup)) private var enabled = true
    @AppStorage("templatesAsList", store: UserDefaults(suiteName: AppFlavor.appGroup)) private var asList = false
    @AppStorage(TemplateSend.key, store: UserDefaults(suiteName: AppFlavor.appGroup)) private var sendLabel = false

    var body: some View {
        List {
            Section {
                settingToggle(L("Mẫu câu"), L(SettingCaption.templates), isOn: $enabled)
                settingToggle(L("Hiện mẫu câu theo dòng"), L(SettingCaption.templatesAsList), isOn: $asList)
                settingToggle(L("Gửi kèm biểu tượng"), L(SettingCaption.templatesSendLabel), isOn: $sendLabel)
            }
            MauCauSections(selecting: $selecting)
        }
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
        .navigationTitle(L("Mẫu câu"))
        .bottomBarScrollMargin()
    }
}

struct GifSettingsPage: View {
    @AppStorage("klipyKey", store: UserDefaults(suiteName: AppFlavor.appGroup)) private var klipyKey = ""
    @AppStorage("giphyKey", store: UserDefaults(suiteName: AppFlavor.appGroup)) private var giphyKey = ""
    var body: some View {
        List {
            Section {
                TextField(L("Dán khoá KLIPY"), text: $klipyKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link(L("Lấy khoá KLIPY"), destination: URL(string: "https://partner.klipy.com/")!)
            }
            Section {
                TextField(L("Dán khoá GIPHY"), text: $giphyKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link(L("Lấy khoá GIPHY"), destination: URL(string: "https://developers.giphy.com/dashboard/")!)
            } footer: {
                Text(L("Chỉ cần một khoá (ưu tiên KLIPY). GIF được tìm ngay trong bàn phím, cần bật Toàn quyền."))
            }
        }
        .navigationTitle(L("Tìm GIF"))
        .bottomBarScrollMargin()
    }
}

struct AboutPage: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    if let icon = vtAppIcon {
                        Image(uiImage: icon).resizable().scaledToFit()
                            .frame(width: 88, height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    Text("KeyK").font(.title2.bold())
                    Text(L("Bàn phím tiếng Việt gọn, nhẹ, mượt"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section { PlusEntryRow() }
            Section {
                LabeledContent(L("Phiên bản"), value: RootView.versionLine)
                NavigationLink("Giấy phép") {
                    ScrollView {
                        Text("Mã nguồn MIT © Phil Trinh. Dữ liệu: Wikimedia (CC BY-SA 4.0), Tatoeba (CC BY 2.0 FR), OpenSubtitles.org (OPUS), FineWeb-2 (ODC-By).\n\n" + RootView.mit)
                            .font(.footnote).padding()
                    }.navigationTitle("Giấy phép")
                }
            }
        }
        .navigationTitle(L("Giới Thiệu"))
        .bottomBarScrollMargin()
    }
}

final class TabBarVisibility: ObservableObject {
    static let shared = TabBarVisibility()
    @Published var hidden = false
}

extension View {
    func hidesFloatingTabBar() -> some View {
        onAppear { TabBarVisibility.shared.hidden = true }
            .onDisappear { TabBarVisibility.shared.hidden = false }
    }
}

struct FloatingTabBar: View {
    @Binding var selected: AppTab
    var tabs: [AppTab] = AppTab.allCases
    var collapsed = false
    @Namespace private var pillNS

    private var buttons: some View {
        HStack(spacing: 4) {
            ForEach(tabs, id: \.self) { t in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        selected = t
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.icon).font(.title2).frame(height: 30)
                        if !collapsed {
                            Text(t.title).font(.caption2.weight(.semibold))
                                .lineLimit(1).fixedSize()
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, collapsed ? 9 : 6)
                    .foregroundStyle(selected == t ? Color(red: 0.70, green: 0.47, blue: 0.13) : Color.primary)
                    .background {
                        if selected == t {
                            Capsule()
                                .fill(Color.primary.opacity(0.10))
                                .matchedGeometryEffect(id: "pill", in: pillNS)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                buttons.glassEffect(.regular.interactive(), in: Capsule())
            } else {
                buttons
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.55), .white.opacity(0.06)],
                                startPoint: .top, endPoint: .bottom),
                            lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

extension View {
    func bottomBarScrollMargin() -> some View { modifier(DockSpacing()) }

    @ViewBuilder func collapseBarOnScroll(_ collapsed: Binding<Bool>) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { old, new in
                guard abs(new - old) > 3 else { return }
                let want = new > old && new > 40
                if want != collapsed.wrappedValue {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        collapsed.wrappedValue = want
                    }
                }
            }
        } else {
            self
        }
    }

    @ViewBuilder func glassCard(cornerRadius: CGFloat = 18) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular,
                             in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(.quaternary.opacity(0.35),
                            in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }

    @ViewBuilder func prominentGlassButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent).tint(accentBlue)
        } else {
            self.buttonStyle(.borderedProminent).tint(accentBlue)
        }
    }
}

struct MauCauSections: View {
    private static let store = UserDefaults(suiteName: AppFlavor.appGroup)
    static let bundledDefaults: [TemplateItem] = {
        guard let url = Bundle.main.url(forResource: "ios-mau-cau", withExtension: "yml"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [TemplateItem(label: "👋", text: "Chào buổi sáng")] }
        return parseYAML(text)
    }()

    static func load() -> [TemplateItem] {
        DynamicSnippets.migrateIfNeeded(store)
        guard let raw = store?.array(forKey: "userTemplates") as? [[String: String]] else {
            return bundledDefaults
        }
        return raw.compactMap { e in
            guard let t = e["text"], !t.isEmpty else { return nil }
            return TemplateItem(label: e["label"] ?? "", text: t)
        }
    }

    @State private var templates = MauCauSections.load()
    @State private var newLabel = ""
    @State private var newText = ""
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var notice: String?
    @State private var editingIndex: Int?
    @State private var editLabel = ""
    @State private var editText = ""
    @Binding private var selecting: Bool

    init(selecting: Binding<Bool>) { _selecting = selecting }
    @State private var selected: Set<String> = []
    @State private var confirmDelete = false

    @State private var addNotice: String?
    @State private var addNoticeOK = false

    private func commitEdit() {
        guard let i = editingIndex, templates.indices.contains(i) else { editingIndex = nil; return }
        switch TemplateEdit.update(templates, at: i, label: editLabel, text: editText) {
        case .ok(let items):
            templates = items
            editingIndex = nil
            addNotice = nil
            persist()
        case .rejected(let r):
            addNotice = TemplateEdit.message(r, items: templates); addNoticeOK = false
        }
    }

    private func commitAdd() {
        endEditing()
        switch TemplateEdit.add(templates, label: newLabel, text: newText) {
        case .ok(let items):
            templates = items
            addNotice = L("Đã thêm mẫu câu (dòng %@).", items.count); addNoticeOK = true
            newLabel = ""; newText = ""
            persist()
        case .rejected(let r):
            addNotice = TemplateEdit.message(r, items: templates); addNoticeOK = false
        }
    }

    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func persist() {
        Self.store?.set(templates.map { ["label": $0.label, "text": $0.text] },
                        forKey: "userTemplates")
    }

    var body: some View {
        addSection
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                let fresh = Self.load()
                if fresh != templates { templates = fresh }
            }
        importExportSection.disabled(selecting)
        listSection
        Section {
            FullAccessNotice(reason: L("Mẫu câu động"))
        } header: { Text(L("Mẫu câu động (https://)")) } footer: {
            Text(L("Mẫu có nội dung bắt đầu bằng https:// sẽ fetch dữ liệu NGAY LÚC BẤM và chèn kết quả (tối đa 1000 bytes) — ví dụ 🌐 IP chèn địa chỉ IP hiện tại. Chưa cấp Toàn quyền thì bàn phím không có mạng, bấm sẽ chèn chính URL."))
        }
    }

    private func apply(_ items: [TemplateItem]) {
        templates = items
        selected = TemplateEdit.pruned(items, selected: selected)
        if items.isEmpty { selecting = false }
        persist()
    }

    @ViewBuilder private var editToolbar: some View {
        if !selecting {
            Button {
                editingIndex = nil; selected = []; confirmDelete = false; selecting = true
            } label: {
                HStack {
                    Text(L("Chọn nhiều để xoá hoặc đổi thứ tự")).font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Text(L("Sửa"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
        } else {
            let n = selected.count
            let allSelected = !templates.isEmpty && Set(templates.map(\.id)).isSubset(of: selected)
            HStack {
                Button(allSelected ? L("Bỏ chọn hết") : L("Chọn tất cả")) {
                    selected = TemplateEdit.toggleAll(templates, selected: selected); confirmDelete = false
                }
                .buttonStyle(.borderless)
                Spacer()
                Button(L("Xong")) { selecting = false; selected = []; confirmDelete = false }
                    .buttonStyle(.borderless).fontWeight(.semibold)
            }
            HStack {
                Button(L("Lên đầu")) {
                    apply(TemplateEdit.movedToTop(templates, selected: selected)); confirmDelete = false
                }
                .buttonStyle(.borderless).disabled(n == 0)
                Spacer()
                Button(L("Xoá %@ mục", n), role: .destructive) { confirmDelete = true }
                    .buttonStyle(.borderless).disabled(n == 0)
            }
            if confirmDelete && n > 0 {
                HStack {
                    Text(L("Xoá %@ mẫu câu đã chọn?", n))
                    Spacer()
                    Button(L("Xoá"), role: .destructive) {
                        apply(TemplateEdit.removing(templates, selected: selected))
                        selected = []; confirmDelete = false
                    }
                    .buttonStyle(.borderless)
                    Button(L("Huỷ")) { confirmDelete = false }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                }
                .listRowBackground(Color.red.opacity(0.08))
            }
        }
    }

    private func selectRow(_ t: TemplateItem, at i: Int) -> some View {
        let on = selected.contains(t.id)
        return HStack(spacing: 10) {
            Button {
                if on { selected.remove(t.id) } else { selected.insert(t.id) }
                confirmDelete = false
            } label: {
                HStack {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    Text(t.label.isEmpty ? "💬" : t.label).frame(minWidth: 30)
                    Text(t.text).foregroundStyle(.primary).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityAddTraits(on ? .isSelected : [])
            Button { move(t, by: -1) } label: { Image(systemName: "arrow.up") }
                .buttonStyle(.borderless).disabled(i == 0)
                .accessibilityLabel(L("Lên một dòng"))
            Button { move(t, by: 1) } label: { Image(systemName: "arrow.down") }
                .buttonStyle(.borderless).disabled(i == templates.count - 1)
                .accessibilityLabel(L("Xuống một dòng"))
        }
    }

    private func move(_ t: TemplateItem, by delta: Int) {
        guard let at = templates.firstIndex(where: { $0.id == t.id }) else { return }
        apply(TemplateEdit.moved(templates, from: at, to: at + delta))
    }

    private var listSection: some View {
        Section {
            if !templates.isEmpty { editToolbar }
            ForEach(Array(templates.enumerated()), id: \.element.id) { i, t in
                if selecting {
                    selectRow(t, at: i)
                } else if editingIndex == i {
                    VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        TextField("👋", text: $editLabel)
                            .frame(width: 44)
                            .multilineTextAlignment(.center)
                        Divider()
                        TextField(L("Mẫu câu"), text: $editText, axis: .vertical)
                            .lineLimit(1...4)
                        Button { endEditing(); commitEdit() } label: {
                            Image(systemName: "checkmark.circle.fill").font(.title3)
                        }
                        .buttonStyle(.borderless)
                        Button { editingIndex = nil; addNotice = nil } label: {
                            Image(systemName: "xmark.circle").font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                    }
                    if let addNotice, !addNoticeOK {
                        Text(addNotice).font(.footnote).foregroundStyle(.orange)
                    }
                    }
                } else {
                    Button {
                        editLabel = t.label; editText = t.text; editingIndex = i; addNotice = nil
                    } label: {
                        HStack {
                            Text(t.label.isEmpty ? "💬" : t.label).frame(minWidth: 30)
                            Text(t.text).foregroundStyle(.primary)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onDelete { offsets in
                templates.remove(atOffsets: offsets)
                persist()
            }
            .onMove(perform: selecting ? { from, to in
                apply(TemplateEdit.moved(templates, fromOffsets: from, toOffset: to))
            } : nil)
            .deleteDisabled(selecting)
            if templates.isEmpty {
                Text(L("Chưa có mẫu câu nào.")).foregroundStyle(.secondary)
            }
        } header: { Text(L("Mẫu câu (%@)", templates.count)) } footer: {
            if selecting {
                Text(L("Chạm dòng để chọn; kéo ≡ hoặc ↑ ↓ đổi thứ tự. Thứ tự này cũng là thứ tự trên bàn phím."))
            } else {
                Text(L("Bấm ☰ trên bàn phím để chèn nhanh. Chạm một dòng để sửa, vuốt trái để xoá. Label (emoji/chữ ngắn) giúp bubble trên bàn phím gọn hơn."))
            }
        }
    }

    private var addSection: some View {
        Section {
            HStack {
                TextField("👋", text: $newLabel)
                    .frame(width: 44)
                    .multilineTextAlignment(.center)
                Divider()
                TextField(L("Thêm mẫu câu…"), text: $newText, axis: .vertical)
                    .lineLimit(1...3)
                Button { commitAdd() } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                .buttonStyle(.borderless)
                .accessibilityLabel(L("Thêm mẫu câu"))
            }
        } header: { Text(L("Thêm mới")) } footer: {
            if let addNotice {
                Text(addNotice).foregroundStyle(addNoticeOK ? Color.secondary : Color.orange)
            } else {
                Text(L("Ô nhỏ bên trái là label (không bắt buộc)."))
            }
        }
    }

    private var importExportSection: some View {
        Section {
            Button {
                showImporter = true
            } label: { Label("Import…", systemImage: "square.and.arrow.down") }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.yaml, .plainText, .text, .data]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                    notice = L("Không đọc được file.")
                    return
                }
                let imported = Self.parseYAML(text)
                let before = templates.count
                for item in imported
                where !templates.contains(where: { $0.text == item.text }) {
                    templates.append(item)
                }
                persist()
                let added = templates.count - before
                notice = L("Đã thêm %@/%@ mẫu", added, imported.count)
                    + (imported.count > added ? L(" (trùng bị bỏ qua).") : ".")
            }
            Button {
                showExporter = true
            } label: { Label("Export ra YAML…", systemImage: "square.and.arrow.up") }
            .fileExporter(isPresented: $showExporter,
                          document: TemplatesDocument(text: Self.exportYAML(templates)),
                          contentType: .yaml,
                          defaultFilename: "keyk-mau-cau") { result in
                if case .success = result { notice = L("Đã export %@ mẫu.", templates.count) }
            }
            if let notice {
                Text(notice).font(.footnote).foregroundStyle(.secondary)
            }
        } footer: {
            Text(L("YAML phẳng, mỗi dòng “- \"👋 | Chào buổi sáng\"” (label | câu) hoặc “- \"câu\"”. Import gộp thêm, không thay thế."))
        }
    }

    static func parseYAML(_ text: String) -> [TemplateItem] { TemplateEdit.parseYAML(text) }
    static func exportYAML(_ items: [TemplateItem]) -> String { TemplateEdit.exportYAML(items) }
}

struct TemplatesDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.yaml, .plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

let vtAppIcon: UIImage? = {
    guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
          let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
          let files = primary["CFBundleIconFiles"] as? [String],
          let name = files.last else { return nil }
    return UIImage(named: name)
}()

struct OnboardingCard: View {
    let enabled: Bool
    var pasteReady = false

    @ViewBuilder private var hero: some View {
        if let icon = vtAppIcon {
            Image(uiImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            Text("⌨️").font(.system(size: 52))
        }
    }

    @ViewBuilder private var pasteSetup: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Muốn dán nhanh: bật Toàn quyền và chọn “Cho phép” dán."))
                .font(.footnote).foregroundStyle(.secondary)
            Button(L("Mở Cài đặt KeyK")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    var body: some View {
        VStack(spacing: 14) {
            if enabled {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2).foregroundStyle(Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Bàn phím đã bật")).font(.headline)
                        Text(L("Bấm nút bàn phím ở góc dưới để thử."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                if !pasteReady { pasteSetup }
            } else {
                hero
                Text(L("Bật bàn phím KeyK")).font(.title3.bold())
                Text(L("Cài đặt → Bàn phím → Thêm bàn phím → KeyK. Khi gõ, bấm 🌐 để chuyển."))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text(L("Mở Cài đặt")).font(.headline).frame(maxWidth: .infinity)
                }
                .prominentGlassButton()
                if !pasteReady { pasteSetup }
            }
        }
        .padding(enabled ? 14 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .padding(.vertical, 6)
    }
}

struct FullAccessNotice: View {
    var reason: String
    @State private var state = FullAccessNotice.check()

    static func check() -> (granted: Bool, kbSeen: Bool) {
        guard let g = UserDefaults(suiteName: AppFlavor.appGroup) else {
            return (false, false)
        }
        return (g.bool(forKey: "kbFullAccess"),
                g.double(forKey: "kbLastSeen") > 0)
    }

    var body: some View {
        Group {
            if state.granted {
                Label {
                    Text(L("Đã cấp Toàn quyền Truy cập."))
                        .font(.footnote).foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            } else {
                notice
                if !state.kbSeen {
                    Text(L("Nếu đã bật rồi: mở bàn phím KeyK một lần (gõ ở app bất kỳ) để app nhận trạng thái quyền."))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .onAppear { state = Self.check() }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.willEnterForegroundNotification)) { _ in
            state = Self.check()
        }
    }

    private var notice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(L("%@ cần Toàn quyền Truy cập. Bật trong Cài đặt → Bàn phím → Cho phép Toàn quyền Truy cập. KeyK không thu thập dữ liệu.", reason))
                    .font(.footnote).foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text(L("Mở Cài đặt để cấp Toàn quyền"))
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.borderless)
            .tint(accentBlue)
        }
    }
}

func settingToggle(_ title: String, _ caption: String, isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(caption).font(.footnote).foregroundStyle(.secondary)
        }
    }
    .tint(.green)   // giữ màu toggle hệ thống — .tint(accentBlue) ở TabView lan xuống
}

struct KieuGoSection: View {
    @AppStorage("vniMode", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var vniMode = false
    @AppStorage("numberRow", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var numberRow = false
    @AppStorage("autoCapitalize", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var autoCapitalize = true

    var body: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Kiểu gõ"))
                    if vniMode {
                        Text(L(SettingCaption.vni)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Picker(L("Kiểu gõ"), selection: Binding(
                    get: { vniMode ? "vni" : "telex" },
                    set: { v in
                        let vni = v == "vni"
                        if vni, !vniMode { numberRow = true }
                        vniMode = vni
                    })) {
                    Text("Telex").tag("telex")
                    Text("VNI").tag("vni")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            settingToggle(L(SettingLabel.autoCapitalize), L(SettingCaption.autoCapitalize), isOn: $autoCapitalize)
            NavigationLink { TypingAdvancedPage() } label: {
                SubPageRow(title: L(SettingLabel.typingAdvanced), subtitle: L(SettingLabel.typingAdvancedSubtitle))
            }
        } header: { Text(L("Kiểu gõ")) } footer: {
            Text(L("Cài đặt áp dụng ngay lần mở bàn phím kế tiếp."))
        }
    }
}

struct TypingAdvancedPage: View {
    @AppStorage("freeMarking", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var freeMarking = true
    @AppStorage("simpleTelex", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var simpleTelex = false
    @AppStorage("quickTelex", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var quickTelex = true
    @AppStorage("consonantShorthand", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var consonantShorthand = false
    @AppStorage("modernTone", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var modernTone = false
    @AppStorage("teencode", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var teencode = false
    @AppStorage("autoCircumflex", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var autoCircumflex = false
    @AppStorage("vniMode", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var vniMode = false

    var body: some View {
        let rows = SettingsDeps.typingAdvancedRows(vniMode: vniMode)
        List {
            Section {
                ForEach(rows, id: \.self) { r in
                    switch r {
                    case .simpleTelex:
                        settingToggle(L(SettingLabel.simpleTelex), L(SettingCaption.simpleTelex), isOn: $simpleTelex)
                    case .freeMarking:
                        settingToggle(L(SettingLabel.freeMarking), L(SettingCaption.freeMarking), isOn: $freeMarking)
                    case .quickTelex:
                        settingToggle(L(SettingLabel.quickTelex), L(SettingCaption.quickTelex), isOn: $quickTelex)
                    case .consonantShorthand:
                        settingToggle(L(SettingLabel.consonantShorthand), L(SettingCaption.consonantShorthand),
                                      isOn: $consonantShorthand)
                    case .modernTone:
                        settingToggle(L(SettingLabel.modernTone), L(SettingCaption.modernTone), isOn: $modernTone)
                    case .teencode:
                        settingToggle(L(SettingLabel.teencode), L(SettingCaption.teencode), isOn: $teencode)
                    case .autoCircumflex:
                        settingToggle(L(SettingLabel.autoCircumflex), L(SettingCaption.autoCircumflex), isOn: $autoCircumflex)
                    }
                }
            } footer: {
                Text(L("Cài đặt áp dụng ngay lần mở bàn phím kế tiếp."))
            }
        }
        .navigationTitle(L(SettingLabel.typingAdvanced))
        .navigationBarTitleDisplayMode(.inline)
        .bottomBarScrollMargin()
    }
}

struct DebugSection: View {
    @AppStorage("debugTouchLog", store: UserDefaults(suiteName: AppFlavor.appGroup))
    private var debugTouchLog = false
    @State private var showLog = false
    @State private var logText = ""
    @State private var clearLog = false

    static var logURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppFlavor.appGroup)?
            .appendingPathComponent("touchlog.txt")
    }
    private func reload() {
        logText = Self.logURL.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    var body: some View {
        Section {
            settingToggle(L("Debug mode — ghi log chạm phím"),
                          L(SettingCaption.debugLogIos),
                          isOn: $debugTouchLog)
            if debugTouchLog {
                settingToggle(L("Hiện log (tự copy vào clipboard)"),
                              L(SettingCaption.showLog),
                              isOn: $showLog)
                settingToggle(L("Xoá log"), L(SettingCaption.clearLog), isOn: $clearLog)
                if showLog {
                    Text(logText.isEmpty
                         ? L("Chưa có log. Bật \"Cho phép Toàn quyền\" cho bàn phím KeyK (Cài đặt → Chung → Bàn phím → Bàn phím → KeyK), rồi gõ thử.")
                         : L("%@ dòng — đã copy vào clipboard.\n\n", logText.split(separator: "\n").count) + logText.split(separator: "\n").suffix(80).joined(separator: "\n"))
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        } header: { Text(L("Gỡ lỗi")) }
        .onChange(of: showLog) { on in
            guard on else { return }
            reload()
            if !logText.isEmpty { UIPasteboard.general.string = TouchLogAlerts.alertsFirst(logText) }
        }
        .onChange(of: clearLog) { on in
            guard on else { return }
            if let u = Self.logURL { try? FileManager.default.removeItem(at: u) }
            logText = ""
            clearLog = false
        }
    }
}

struct QuickSettingsSection: View {
    private static let group = UserDefaults(suiteName: AppFlavor.appGroup)
    @AppStorage("keySound", store: group) private var sound = false
    @AppStorage("hapticFeedback", store: group) private var haptic = false
    @AppStorage("keycapsUppercase", store: group) private var caps = false
    @AppStorage("catSkin", store: group) private var catSkin = "off"

    var body: some View {
        Section {
            Toggle(L("Ấn bàn phím"), isOn: $sound)
            Toggle(L("Rung phản hồi"), isOn: $haptic)
            Toggle(L("Bàn phím chữ in"), isOn: $caps)
            Picker(L("Mèo gõ phím"), selection: $catSkin) {
                Text(L("Tắt")).tag("off")
                Text(L("Mèo đen")).tag("black")
                Text(L("Mèo cam")).tag("orange")
                Text(L("Mèo tam thể")).tag("calico")
                Text(L("Mèo Xiêm")).tag("siamese")
            }
            NavigationLink(L("Phản hồi khi chạm")) { FeedbackPage() }
            NavigationLink(L("Phím & cử chỉ")) { PhimPage() }
        } header: { Text(L("Bàn phím")) }
    }
}

private struct DockSpacing: ViewModifier {
    @State private var typing = false
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // chừa chỗ cho dock + nút "Thử gõ"
                Color.clear.frame(height: typing ? 0 : 132).allowsHitTesting(false)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}
