import SwiftUI
import UIKit

private let pickerDefaults = UserDefaults(suiteName: AppFlavor.appGroup)

struct ThemePickerView: View {
    @Binding var settings: ThemeSettings
    let onChange: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showPlus = false
    @State private var store = CustomThemeStore.load(pickerDefaults)
    @State private var editing: Editing?
    @State private var pasteText: PasteText?
    @State private var toast: String?
    @State private var confirmDelete: String?
    @State private var soundHint = false
    @State private var page = 0
    @State private var previewing = false
    @ObservedObject private var assets = ThemeAssetCenter.shared

    struct Editing: Identifiable { let id = UUID(); let target: ThemeEditTarget; let title: String; let text: String }
    struct PasteText: Identifiable { let id = UUID(); let text: String }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    private var customs: [ThemeSpec] {
        store.values.sorted { ($0.name, $0.id ?? "") < ($1.name, $1.id ?? "") }
    }

    private var pageTitles: [String] { ThemePicker.sections.map { L($0.title) } + [L("Giao diện của bạn")] }

    private func grid<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let cards = content()
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 14) { cards }
                .padding(16)
                .padding(.bottom, previewing ? 360 : 140)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageBar(titles: pageTitles, page: $page).padding(.horizontal, 12).padding(.vertical, 6)
            if !ThemeGate.allowsWallpaper { PlusEntryRow().padding(.horizontal, 16) }
            TabView(selection: $page) {
                ForEach(Array(ThemePicker.sections.enumerated()), id: \.offset) { i, section in
                    grid { ForEach(section.themes, id: \.self) { builtinCard($0) } }.tag(i)
                }
                ScrollView {
                    VStack(spacing: 14) {
                        LazyVGrid(columns: columns, spacing: 14) { ForEach(customs, id: \.id) { customCard($0) } }
                        if ThemeGate.allowsCustom {
                            PasteButton(payloadType: String.self) { items in
                                let text = items.first ?? ""
                                DispatchQueue.main.async {
                                    if text.isEmpty { toast = L("Clipboard không có văn bản.") } else { pasteText = PasteText(text: text) }
                                }
                            }
                            .labelStyle(.titleAndIcon)
                            .buttonBorderShape(.capsule)
                        } else {
                            Button { paste() } label: {
                                HStack(spacing: 6) {
                                    Label(L("Dán giao diện"), systemImage: "doc.on.clipboard")
                                    plusBadge
                                }
                            }
                        }
                        Text(L("Dán JSON giao diện đã chép (Plus). Chỉ đọc clipboard khi bạn bấm, xem trước rồi mới thêm."))
                            .font(.footnote).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 8) { assetStatusSection }
                    }
                    .padding(16)
                    .padding(.bottom, previewing ? 360 : 140)
                }
                .tag(ThemePicker.sections.count)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .overlay(alignment: .bottom) {
            FloatingKeyboardPreview(settings: settings, wallpaper: nil, visible: $previewing)
        }
        .onChange(of: settings) { _ in previewing = true }
        .bottomBarScrollMargin()
        .navigationTitle(L("Chọn giao diện"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showPlus) { PlusView(model: PlusShared.model) }
        .sheet(item: $editing) { e in
            ThemeJSONEditorView(title: e.title, text: e.text) { text in
                let r = ThemeJSONActions.save(text, to: e.target, settings: &settings, store: &store)
                if r.ok { persist(); offerAssets(for: e.target) }
                return r.issues
            }
        }
        .sheet(item: $pasteText) { p in
            ThemePastePreview(text: p.text) { spec in
                switch ThemeJSONActions.commitPaste(spec, store: &store) {
                case .failure(let e): return e
                case .success(let id):
                    if let s = store[id], let next = ThemePicker.select(custom: s, in: settings) { settings = next; applyExtras() }
                    persist()
                    offerAssets(for: .custom(id))
                    return nil
                }
            }
        }
        .alert(L("Xoá giao diện này?"), isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button(L("Xoá"), role: .destructive) {
                if let id = confirmDelete { ThemeJSONActions.delete(id, settings: &settings, store: &store); persist() }
                confirmDelete = nil
            }
            Button(L("Huỷ"), role: .cancel) { confirmDelete = nil }
        }
        .alert(L("Tải tệp giao diện?"), isPresented: assets.binding("picker")) {
            Button(L("Tải")) { if let r = assets.pending { assets.accept(r) } }
            Button(L("Để sau"), role: .cancel) { assets.pending = nil }
        } message: { Text(assets.pending?.prompt ?? "") }
        .onAppear { ThemeAssetCenter.collectGarbage(pickerDefaults) }
        .overlay(alignment: .bottom) {
            if soundHint && toast == nil { soundHintBar }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast).font(.footnote).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(.thinMaterial))
                    .padding(.bottom, 100)   // trên thanh tab nổi
                    .task { try? await Task.sleep(nanoseconds: 1_600_000_000); self.toast = nil }
            }
        }
    }

    private func persist() {
        CustomThemeStore.save(store, pickerDefaults)
        onChange()
        ThemeAssetCenter.collectGarbage(pickerDefaults)
    }

    private func assetSpec(_ t: ThemeEditTarget) -> ThemeAssetSpec {
        switch t {
        case .builtin(let b): return settings.effectiveStyle(for: b).assets
        case .custom(let id): return store[id].map { settings.effectiveStyle(id: id, typography: $0.typography).assets } ?? .init()
        }
    }

    private func offerAssets(for t: ThemeEditTarget) { assets.offer(assetSpec(t)) }

    @ViewBuilder private var assetStatusSection: some View {
        let t: ThemeEditTarget = settings.custom.flatMap { $0.id }.map { .custom($0) } ?? .builtin(settings.theme)
        let spec = assetSpec(t)
        if !spec.isEmpty {
            let errs = assets.errors(for: spec)
            let warns = assets.storedWarnings(spec)
            let missing = assets.missing(spec)
            Group {
                Text(L("Tệp của giao diện")).font(.headline)
                if assets.busy { HStack { ProgressView(); Text(L("Đang tải tệp giao diện…")) } }
                ForEach(Array(errs.enumerated()), id: \.offset) { _, e in
                    Label(ThemeAssetURL.host(e.0) + ": " + e.1.message, systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red).font(.footnote)
                }
                ForEach(Array(Set(warns.map(\.rawValue)).sorted()), id: \.self) { w in
                    Label(ThemeAssetWarning(rawValue: w)?.message ?? w, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange).font(.footnote)
                }
                if !missing.isEmpty, !assets.busy {
                    Button { offerAssets(for: t) } label: {
                        Label(L("Tải %@ tệp còn thiếu", missing.count), systemImage: "arrow.down.circle")
                    }
                } else if missing.isEmpty, errs.isEmpty {
                    Label(L("Đã có đủ tệp của giao diện này."), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.footnote)
                }
                Text(L("Phông / ảnh chỉ tải khi bạn đồng ý, lưu trên máy. Thiếu tệp thì bàn phím dùng màu và phông mặc định."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func paste() { showPlus = true }

    private func copy(_ t: ThemeEditTarget) {
        guard let text = ThemeJSONActions.copyText(t, settings: settings, store: store) else { return }
        UIPasteboard.general.string = text
        toast = L("Đã chép JSON giao diện.")
    }

    private func edit(_ t: ThemeEditTarget, title: String) {
        guard ThemeGate.allowsCustom else { showPlus = true; return }
        guard let text = ThemeJSONActions.copyText(t, settings: settings, store: store) else { return }
        editing = Editing(target: t, title: title, text: text)
    }

    @ViewBuilder private func menu(_ t: ThemeEditTarget, title: String) -> some View {
        Menu {
            Button { copy(t) } label: { Label(L("Chép JSON"), systemImage: "doc.on.doc") }
            Button { edit(t, title: title) } label: {
                Label(ThemeGate.allowsCustom ? L("Sửa") : L("Sửa") + " · Plus", systemImage: "curlybraces")
            }
            switch t {
            case .builtin(let b):
                if settings.keyStyles[b.rawValue] != nil {
                    Button(role: .destructive) {
                        guard ThemeGate.allowsAdvanced else { showPlus = true; return }
                        ThemeJSONActions.reset(b, settings: &settings); onChange()
                    } label: { Label(L("Đặt lại mặc định"), systemImage: "arrow.uturn.backward") }
                }
            case .custom(let id):
                Button(role: .destructive) {
                    guard ThemeGate.allowsCustom else { showPlus = true; return }
                    confirmDelete = id
                } label: { Label(L("Xoá"), systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.body).foregroundStyle(.secondary)
                .frame(width: 28, height: 24).contentShape(Rectangle())
        }
        .accessibilityLabel(L("Tuỳ chọn giao diện %@", title))
    }

    private func builtinCard(_ t: KeyboardTheme) -> some View {
        let selected = settings.custom == nil && settings.theme == t
        let locked = !ThemeGate.allows(t)
        return cardBody(palette: settings.cardPalette(for: t, systemDark: scheme == .dark), style: settings.effectiveStyle(for: t),
                        title: t.title, selected: selected, locked: locked, showPlus: t.isPlus && locked,
                        badge: ThemePicker.badge(t), menu: menu(.builtin(t), title: t.title)) {
            switch ThemePicker.tap(t, in: settings) {
            case .select(let next): settings = next; onChange(); applyExtras()
            case .openPlus: showPlus = true
            }
        }
    }

    private func customCard(_ c: ThemeSpec) -> some View {
        let id = c.id ?? ""
        let selected = settings.custom?.id == id
        let locked = !ThemeGate.allowsCustom
        return cardBody(palette: settings.cardPalette(custom: c, systemDark: scheme == .dark),
                        style: settings.effectiveStyle(id: id, typography: c.typography),
                        title: c.name, selected: selected, locked: locked, showPlus: locked,
                        badge: ThemePicker.badge(custom: c), menu: menu(.custom(id), title: c.name)) {
            if let next = ThemePicker.select(custom: c, in: settings) {
                settings = next; onChange(); applyExtras(); offerAssets(for: .custom(id))
            }
            else { showPlus = true }
        }
    }

    private func cardBody<M: View>(palette: KeyboardPalette, style: KeyStyle, title: String, selected: Bool, locked: Bool,
                                   showPlus: Bool, badge: String?, menu: M, tap: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button(action: tap) {
                ThemePreview(palette: palette, wallpaper: nil, dim: 0, large: false, keyStyle: style)
                    .frame(height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.white, Color.accentColor).font(.title3).padding(4)
                        }
                    }
                    .opacity(locked ? 0.5 : 1)
                    .overlay(alignment: .topLeading) {
                        if let badge { interactiveBadge(badge).padding(5) }
                    }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(title + (badge.map { " · " + $0 } ?? "") + (selected ? L(", đang chọn") : "")
                                + (locked ? " · Plus" : ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(spacing: 4) {
                Text(title).font(.footnote).lineLimit(1)
                if showPlus { plusBadge }
                Spacer(minLength: 0)
                menu
            }
            .foregroundStyle(.primary)
        }
    }

    private func applyExtras() {
        soundHint = ThemeExtras.applyOnSelect(settings.effectiveKeyStyle, to: pickerDefaults).soundHint
        ThemeExtras.applyBuddyOnSelect(settings.selectedSpec?.buddy, to: pickerDefaults)
    }

    private var soundHintBar: some View {
        HStack(spacing: 10) {
            Text(ThemeExtras.hintText).font(.footnote).fixedSize(horizontal: false, vertical: true)
            Button(L("Bật")) {
                pickerDefaults?.set(true, forKey: ThemeExtras.soundOnKey)
                soundHint = false
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16).fill(.thinMaterial))
        .padding(.horizontal, 16)
        .padding(.bottom, 100)   // trên thanh tab nổi
        .task { try? await Task.sleep(nanoseconds: 6_000_000_000); soundHint = false }
    }

    private func interactiveBadge(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.bold)).lineLimit(1)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill(Color.purple.opacity(0.85)))
            .foregroundStyle(.white)
    }

    private var plusBadge: some View {
        Text("Plus").font(.caption2.weight(.bold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill(Color.orange.opacity(0.85)))
            .foregroundStyle(.white)
    }
}
