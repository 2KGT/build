import SwiftUI
import UniformTypeIdentifiers
import UIKit
import PhotosUI
import ImageIO

private let buddyDefaults = UserDefaults(suiteName: AppFlavor.appGroup)

struct BuddyPickerView: View {
    @AppStorage(BuddyCharacter.key, store: buddyDefaults) private var raw = BuddyCharacter.defaultValue.rawValue
    @Environment(\.colorScheme) private var scheme
    @State private var showPlus = false
    @State private var tab = "meow"
    @State private var version = 0
    @State private var short = false
    @State private var importing = false
    @State private var pickingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var choosingSource = false
    @State private var gifError: String?
    @State private var boardPage = 0
    @State private var gifs = GifBuddy.all()
    @State private var hidden = Set(Wardrobe.d.stringArray(forKey: "hiddenItems") ?? [])

    @ViewBuilder private func deleteButton(_ id: String) -> some View {
        Button(role: .destructive) {
            guard PlusGate.isPlus else { showPlus = true; return }
            hidden.insert(id); Wardrobe.d.set(Array(hidden), forKey: "hiddenItems")
        } label: { Label("Xoá", systemImage: "trash") }
    }

    // MARK: - Bảng nhân vật kiểu nhãn dán: vuốt ngang đổi trang, cuộn dọc xem danh sách
    private var pageTitles: [String] { [L("Bạn đồng hành"), L("Hiệu ứng gõ"), L("GIF của tôi")] }
    private static var images: [String: UIImage] = [:]
    private static func cached(_ key: String, _ make: () -> UIImage?) -> UIImage? {
        if let i = images[key] { return i }
        let i = make(); images[key] = i; return i
    }

    private var effectCells: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(TypingMascot.allCases.filter { $0 != .gif && $0 != .off && !hidden.contains($0.rawValue) }, id: \.self) { m in
                if m == .buddy {
                    cell(m.rawValue) { Image(systemName: "hand.point.up.left").font(.title).modifier(Bob()) } label: { "Bạn vươn tay" }
                } else {
                    cell(m.rawValue) {
                        if let img = Self.cached(m.rawValue, { m.blinking(side: 40) }) {
                            AnimatedImage(image: img).frame(width: 40, height: 40).modifier(Bob())
                        }
                    } label: { m.title }
                    .contextMenu { deleteButton(m.rawValue) }
                }
            }
        }
    }

    @ViewBuilder private var gifCells: some View {
        if gifs.isEmpty {
            Text("Chưa có GIF. Bấm “Thêm GIF” bên dưới.").font(.footnote).foregroundStyle(.secondary).padding(.top, 40)
        } else {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(gifs, id: \.self) { name in
                    cell("gif:" + name) {
                        if let img = Self.cached(name, { GifBuddy.image(name) }) {
                            AnimatedImage(image: img).frame(width: 60, height: 42)
                                .modifier(Bob())
                        }
                    } label: { "GIF" }
                    .contextMenu {
                        Button(role: .destructive) {
                            GifBuddy.remove(name); gifs = GifBuddy.all()
                            if fx == "gif:" + name { fx = TypingMascot.buddy.rawValue }
                        } label: { Label("Xoá", systemImage: "trash") }
                    }
                }
            }
        }
    }

    private func buddyCells(palette: KeyboardPalette, season: BuddySeason?) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(BuddyCharacter.offered.filter { $0 != .off && !hidden.contains($0.rawValue) }, id: \.self) { c in
                tile(c, palette: palette, season: season, style: styles[c, default: .defaultValue].resolved(for: c),
                     play: plays[c, default: 0])
                    .contextMenu { deleteButton(c.rawValue) }
            }
        }
    }

    private func board(palette: KeyboardPalette, season: BuddySeason?) -> some View {
        VStack(spacing: 8) {
            PageBar(titles: pageTitles, page: $boardPage)
            TabView(selection: $boardPage) {
                ScrollView { buddyCells(palette: palette, season: season).padding(4) }.tag(0)
                ScrollView { effectCells.padding(4) }.tag(1)
                ScrollView { gifCells.padding(4) }.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 360)
            Divider()
            HStack {
                Button {
                    if boardPage == 0 { raw = BuddyCharacter.off.rawValue } else { fx = TypingMascot.off.rawValue }
                } label: {
                    Label(boardPage == 0 ? L("Tắt nhân vật") : L("Tắt hiệu ứng"), systemImage: "nosign")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .tint((boardPage == 0 ? current == .off : fx == TypingMascot.off.rawValue) ? .accentColor : .secondary)
                Button { choosingSource = true } label: {
                    Label("Thêm GIF", systemImage: "plus.circle.fill").frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func addGif(_ data: Data?) {
        guard GifBuddy.folder != nil else {
            gifError = L("Không truy cập được App Group. Hãy ký lại ứng dụng kèm App Group rồi thử lại."); return
        }
        guard let data, let name = GifBuddy.add(data: data) else {
            gifError = L("Chỉ nhận tệp GIF nhỏ hơn 8 MB."); return
        }
        gifs = GifBuddy.all()
        fx = "gif:" + name
        boardPage = 2
    }

    private func cell<Icon: View>(_ id: String, @ViewBuilder icon: () -> Icon, label: () -> String) -> some View {
        let selected = (fx.isEmpty ? TypingMascot.current(buddyDefaults).rawValue : fx) == id
        return Button { fx = id } label: {
            VStack(spacing: 4) { icon().frame(height: 42); Text(label()).font(.caption).lineLimit(1) }
                .frame(maxWidth: .infinity).padding(6)
                .background(selected ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.borderless)
    }

    private var items: [(id: String, icon: String, price: Int)] {
        switch tab {
        case "fur": return [("0", "⚪️", 0), ("0.6", "🟡", 120), ("1.2", "🟢", 150), ("1.8", "🩵", 150), ("2.4", "🟣", 150), ("3.14", "🔵", 200), ("3.8", "💜", 200), ("4.5", "🟠", 200), ("5.4", "🩷", 250)]
        case "hat": return [("", "✖️", 0), ("🎀", "🎀", 50), ("🌸", "🌸", 80), ("🎩", "🎩", 100), ("🧢", "🧢", 100), ("👒", "👒", 120), ("🎓", "🎓", 150), ("⛑️", "⛑️", 150), ("🪖", "🪖", 180), ("🍄", "🍄", 200), ("👑", "👑", 300)]
        default: return [("", "✖️", 0), ("🧣", "🧣", 90), ("👓", "👓", 100), ("🕶️", "🕶️", 120), ("🥽", "🥽", 120), ("👔", "👔", 130), ("🎒", "🎒", 150), ("🎸", "🎸", 200), ("🏅", "🏅", 250), ("💎", "💎", 400)]
        }
    }

    private var wardrobe: some View {
        Section {
            LazyVGrid(columns: columns) {
                ForEach(items.filter { !hidden.contains(tab + ":" + $0.id) }, id: \.id) { item in
                    Button {
                        short = !Wardrobe.wear(tab, item.id, price: item.price)
                        version += 1
                    } label: {
                        VStack {
                            Text(item.icon).font(.largeTitle)
                            Text(item.price == 0 || Wardrobe.owned(item.id) ? "Đã có" : "🪙 \(item.price)").font(.caption)
                        }
                        .frame(maxWidth: .infinity).padding(8)
                        .background(Wardrobe.worn(tab) == item.id ? Color.yellow.opacity(0.35) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.borderless)
                    .contextMenu { if item.price > 0 { deleteButton(tab + ":" + item.id) } }
                }
            }.id("\(tab)-\(version)")
            if short { Text("Chưa đủ xu, gõ thêm nhé.").foregroundStyle(.secondary) }
        }
    }
    @AppStorage(TypingMascot.key, store: buddyDefaults) private var fx = ""
    @AppStorage("buddyBothSides", store: buddyDefaults) private var bothSides = false
    @State private var plays: [BuddyCharacter: Int] = [:]
    @State private var styles: [BuddyCharacter: BuddyStyle] =
        Dictionary(uniqueKeysWithValues: BuddyCharacter.allCases.map { ($0, BuddyStyle.load(buddyDefaults, $0)) })
    @State private var names: [BuddyCharacter: String] =
        Dictionary(uniqueKeysWithValues: BuddyCharacter.allCases.map { ($0, buddyDefaults?.string(forKey: BuddyName.key($0)) ?? "") })
    @AppStorage(BuddyBirthday.monthKey, store: buddyDefaults) private var birthdayMonth = 0
    @AppStorage(BuddyBirthday.dayKey, store: buddyDefaults) private var birthdayDay = 0

    @AppStorage(BuddyPlacement.sizeKey, store: buddyDefaults) private var size = BuddyPlacement.defaultSize
    @AppStorage(BuddyPlacement.padRightKey, store: buddyDefaults) private var padRight = 0
    @AppStorage(BuddyPlacement.padTopKey, store: buddyDefaults) private var padTop = 0

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    private var current: BuddyCharacter { BuddyCharacter.parse(raw) }

    var body: some View {
        let theme = ThemeSettings.load(buddyDefaults)
        let palette = theme.palette(systemDark: scheme == .dark, wallpaperActive: false)
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        let season = BuddySeason.resolve(themeID: theme.effectiveTheme.rawValue,
                                         year: today.year ?? 0, month: today.month ?? 0, day: today.day ?? 0)
        let styles = self.styles, plays = self.plays
        List {
            if !BuddyGate.allows {
                Section { PlusEntryRow() }
            }
            Section {
                if current != .off {
                    DressedBuddy(character: current, style: styles[current, default: .defaultValue].resolved(for: current), bar: palette.buddyBar)
                        .id("\(raw)-\(version)").frame(height: 150)
                }
                LabeledContent("Xu (gõ 1 phím = 1 xu)", value: "🪙 \(Wardrobe.coins)")
                Picker("", selection: $tab) {
                    Text("MeoW").tag("meow"); Text("Bộ lông").tag("fur"); Text("Mũ").tag("hat"); Text("Phụ kiện").tag("acc")
                }.pickerStyle(.segmented)
            } header: { Text("Phòng đồ") }
            if tab != "meow" { wardrobe } else {
            Section {
                board(palette: palette, season: season)
            } footer: {
                Text("Vuốt trái/phải để sang trang, cuộn lên/xuống để xem thêm. Nhấn giữ một ô để xoá.")
            }
            if current != .off && BuddyGate.allows(current) {
                if current.isRigged { Section {
                    TextField(L("Đặt tên"), text: Binding(
                        get: { names[current, default: ""] },
                        set: { let v = BuddyName.clean($0); names[current] = v; buddyDefaults?.set(v, forKey: BuddyName.key(current)) }))
                        .textInputAutocapitalization(.words)
                } header: { Text(L("Đặt tên") + " · " + current.title) } }
                if current == .ai {
                    Section { Text(L("Mắt AI nhìn theo phím bạn gõ, gõ nhanh thì sáng rực; ngừng gõ thì thở chậm vài nhịp rồi lim dim. Hợp với giao diện AI và hiệu ứng Token AI.")).foregroundStyle(.secondary) }
                } else if BuddyStyle.isChoosable(current) {
                    Section {
                        Picker(L("Kiểu vẽ"), selection: Binding(
                            get: { styles[current, default: .defaultValue] },
                            set: { setStyle($0, for: current) })) {
                            ForEach(BuddyStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    } header: {
                        Text(L("Kiểu vẽ") + " · " + current.title)
                    } footer: {
                        Text(L("Hoạt hình: hình vẽ sẵn, giữ nguyên quanh năm. Vẽ nét: mặc trang phục mùa lễ (Tết, Trung Thu, Halloween, Giáng sinh) và có thêm điệu nhảy."))
                    }
                } else {
                    Section { Text(L("Chỉ có kiểu Vẽ nét")).foregroundStyle(.secondary) }
                }
                Section {
                    Stepper(value: $size, in: BuddyPlacement.sizeRange) {
                        valueRow(L("Cỡ"), "\(size)")
                    }
                    Stepper(value: $padRight, in: BuddyPlacement.padRange, step: BuddyPlacement.padStep) {
                        valueRow(L("Lề phải"), "\(padRight) pt")
                    }
                    Stepper(value: $padTop, in: BuddyPlacement.padRange, step: BuddyPlacement.padStep) {
                        valueRow(L("Lề trên"), "\(padTop) pt")
                    }
                    Button(L("Mặc định")) {
                        size = BuddyPlacement.defaultSize; padRight = 0; padTop = 0
                    }
                    .disabled(size == BuddyPlacement.defaultSize && padRight == 0 && padTop == 0)
                } header: {
                    Text(L("Vị trí & cỡ"))
                } footer: {
                    Text(L("Chung cho mọi nhân vật. Lề phải dương: dời sang trái; lề trên dương: dời xuống. Bàn phím áp dụng lần hiện kế."))
                }
            }
            Section {
                Toggle("Thêm bạn ở hai bên", isOn: $bothSides)
            } footer: { Text("Bạn đồng hành xuất hiện ở cả hai đầu thanh gợi ý.") }
            Section {
                Toggle(L("Sinh nhật của bạn"), isOn: Binding(
                    get: { birthdayMonth > 0 && birthdayDay > 0 },
                    set: { if $0 { birthdayMonth = 1; birthdayDay = 1 } else { birthdayMonth = 0; birthdayDay = 0 } }))
                if birthdayMonth > 0 {
                    Picker(L("Tháng"), selection: $birthdayMonth) {
                        ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker(L("Ngày"), selection: $birthdayDay) {
                        ForEach(1...([31,29,31,30,31,30,31,31,30,31,30,31][birthdayMonth - 1]), id: \.self) {
                            Text("\($0)").tag($0)
                        }
                    }
                    .onChange(of: birthdayMonth) { v in
                        if (1...12).contains(v) { birthdayDay = min(birthdayDay, [31,29,31,30,31,30,31,31,30,31,30,31][v - 1]) }
                    }
                }
            } footer: { Text(L("Chỉ lưu trên thiết bị và trong bản sao lưu.")) }
            }
            if !hidden.isEmpty {
                Section { Button("Khôi phục mục đã xoá") { hidden = []; Wardrobe.d.removeObject(forKey: "hiddenItems") } }
            }
        }
        .confirmationDialog(L("Thêm GIF"), isPresented: $choosingSource, titleVisibility: .visible) {
            Button(L("Từ Thư viện ảnh")) { pickingPhoto = true }
            Button(L("Từ ứng dụng Tệp")) { importing = true }
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $photo, matching: .images,
                      preferredItemEncoding: .current)
        .onChange(of: photo) { item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run { photo = nil; addGif(data) }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.gif]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            addGif(try? Data(contentsOf: url))
        }
        .alert(gifError ?? "", isPresented: Binding(get: { gifError != nil }, set: { if !$0 { gifError = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .bottomBarScrollMargin()
        .navigationTitle(L("Bạn đồng hành"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showPlus) { PlusView(model: PlusShared.model) }
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func tile(_ c: BuddyCharacter, palette: KeyboardPalette, season: BuddySeason?, style: BuddyStyle,
                      play: Int) -> some View {
        let locked = !BuddyGate.allows(c)
        let selected = current == c
        return VStack(spacing: 6) {
            Button { tap(c, locked: locked) } label: {
                BuddyPreview(character: c, style: style, season: season, palette: palette, play: play)
                    .overlay(Color.clear.contentShape(Rectangle()))
                    .frame(height: 96)
                    .background(selected ? Color.yellow.opacity(0.22) : Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selected ? Color.primary : Color.clear, lineWidth: 2))
                    .overlay(alignment: .topLeading) {
                        if locked { Image(systemName: "lock.fill").foregroundStyle(.secondary).padding(8) }
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.white, Color.green).font(.body).padding(4)
                        }
                    }
                    .opacity(locked ? 0.5 : 1)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(c.title + (selected ? L(", đang chọn") : "") + (locked ? " · Plus" : ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(spacing: 4) {
                Text(names[c].flatMap { $0.isEmpty ? nil : $0 } ?? c.title).font(.footnote).lineLimit(1)
                if locked { plusBadge }
                Spacer(minLength: 0)
            }
        }
    }

    private func tap(_ c: BuddyCharacter, locked: Bool) {
        if locked { showPlus = true; return }
        raw = c.rawValue
        if ![TypingMascot.off.rawValue, TypingMascot.buddy.rawValue, ""].contains(fx) { fx = TypingMascot.buddy.rawValue }   // chọn bạn mới thì bạn đó phải hiện
        plays[c, default: 0] += 1
    }

    private func setStyle(_ s: BuddyStyle, for c: BuddyCharacter) {
        styles[c] = s
        buddyDefaults?.set(s.rawValue, forKey: BuddyStyle.key(c))
        plays[c, default: 0] += 1
    }

    private var plusBadge: some View {
        Text("Plus").font(.caption2.weight(.bold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill(Color.orange.opacity(0.85)))
            .foregroundStyle(.white)
    }
}

struct BuddyPreview: UIViewRepresentable {
    let character: BuddyCharacter
    let style: BuddyStyle
    let season: BuddySeason?
    let palette: KeyboardPalette
    let play: Int

    func makeUIView(context: Context) -> BuddyPreviewView { BuddyPreviewView() }
    func updateUIView(_ v: BuddyPreviewView, context: Context) {
        v.update(character: character, style: style, season: season, palette: palette, play: play)
    }
}

final class BuddyPreviewView: UIView {
    private var buddy: BuddyView?
    private var eye: AIEyeView?
    private let off = UILabel()
    private var lastPlay = -1
    private var demo: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        off.text = "—"
        off.textAlignment = .center
        off.font = .systemFont(ofSize: 28, weight: .light)
        addSubview(off)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { demo?.invalidate() }

    func update(character: BuddyCharacter, style: BuddyStyle, season: BuddySeason?, palette: KeyboardPalette, play: Int) {
        backgroundColor = palette.background?.ui ?? (palette.isDark ? UIColor(white: 0.16, alpha: 1)
                                                                    : UIColor(red: 0.82, green: 0.84, blue: 0.87, alpha: 1))
        off.textColor = palette.barInk.ui.withAlphaComponent(0.5)
        off.isHidden = character != .off
        if character == .off { demo?.invalidate(); buddy?.removeFromSuperview(); buddy = nil; eye?.removeFromSuperview(); eye = nil; return }
        if character == .ai {
            buddy?.halt(); buddy?.removeFromSuperview(); buddy = nil
            if eye == nil { let e = AIEyeView(lowPower: false); addSubview(e); eye = e; setNeedsLayout() }
            if play != lastPlay || demo?.isValid != true { lastPlay = play; startDemo() }
            return
        }
        eye?.removeFromSuperview(); eye = nil
        if buddy?.character != character || buddy?.artStyle != style || buddy?.season != season {
            buddy?.halt(); buddy?.removeFromSuperview()
            let b = BuddyView(character: character, bar: palette.buddyBar, lowPower: false, framing: .full,
                              season: season, artStyle: style)
            b.maxFigureHeight = 88
            addSubview(b)
            buddy = b
            setNeedsLayout()
        }
        buddy?.setBar(palette.buddyBar)
        if play != lastPlay || demo?.isValid != true { lastPlay = play; startDemo() }
    }

    private func startDemo() {
        demo?.invalidate()
        var n = 0
        let t = Timer(timeInterval: 0.22, repeats: true) { [weak self] t in
            n += 1
            self?.buddy?.keyPressed()
            if let self, let e = self.eye {   // Mắt AI: nhìn lần lượt các "phím" quanh ô
                let a = Double(n) * 0.9
                e.keyPressed(at: CGPoint(x: e.center.x + CGFloat(cos(a)) * 60, y: e.center.y + CGFloat(sin(a)) * 40 + 20))
            }
        }
        RunLoop.main.add(t, forMode: .common)
        demo = t
    }

    // Luôn động khi đang hiện trên màn hình; rời màn hình thì dừng để đỡ pin.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { demo?.invalidate() } else if off.isHidden { startDemo() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        off.frame = bounds
        buddy?.frame = bounds.insetBy(dx: 4, dy: 4)
        eye?.frame = bounds.insetBy(dx: 12, dy: 12)
    }
}

// MARK: - Phòng đồ
private struct DressedBuddy: UIViewRepresentable {
    let character: BuddyCharacter, style: BuddyStyle, bar: UInt32
    func makeUIView(context: Context) -> BuddyView {
        BuddyView(character: character, bar: bar, lowPower: true, framing: .full, season: nil, artStyle: style)
    }
    func updateUIView(_ v: BuddyView, context: Context) { Wardrobe.dress(v) }
}

