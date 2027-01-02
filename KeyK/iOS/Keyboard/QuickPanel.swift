import UIKit

enum QuickPanelTab: Int, CaseIterable {
    case actions, snippets, symbols, art, gif

    var title: String {
        switch self {
        case .actions: return L("Nhanh")
        case .snippets: return L("Mẫu")
        case .symbols: return L("Ký tự")
        case .art: return L("Hình")
        case .gif: return L("Tìm GIF")
        }
    }
}

enum QuickAction: String, CaseIterable {
    case paste = "qa:paste", copy = "qa:copy", cut = "qa:cut", history = "qa:history"
    case left = "qa:left", right = "qa:right", deleteWord = "qa:deleteWord", newline = "qa:newline"

    var item: PanelItem {
        switch self {
        case .paste: return PanelItem(id: rawValue, title: L("Dán"), icon: "doc.on.clipboard")
        case .copy: return PanelItem(id: rawValue, title: L("Sao chép"), icon: "doc.on.doc")
        case .cut: return PanelItem(id: rawValue, title: L("Cắt"), icon: "scissors")
        case .history: return PanelItem(id: rawValue, title: L("Lịch sử"), icon: "clock.arrow.circlepath")
        case .left: return PanelItem(id: rawValue, title: L("Sang trái"), icon: "arrow.left")
        case .right: return PanelItem(id: rawValue, title: L("Sang phải"), icon: "arrow.right")
        case .deleteWord: return PanelItem(id: rawValue, title: L("Xoá từ"), icon: "delete.left")
        case .newline: return PanelItem(id: rawValue, title: L("Xuống dòng"), icon: "return")
        }
    }
}

struct PanelItem {
    let id: String
    let title: String
    var icon: String? = nil
}

enum PanelData {
    private static let symbolText = """
        ♥ ♡ ❣ ❤ ★ ☆ ✦ ✧ ✩ ✪ ✿ ❀ ❁ ✾ ❄ ❅ ☀ ☁ ☂ ☃ ☾ ☽ ⚡ ♪ ♫ ♬ ♩
        ✓ ✔ ✗ ✘ ☑ ☐ • ◦ ● ○ ◉ ◎ ■ □ ▪ ▫ ▲ △ ▼ ▽ ◆ ◇
        → ← ↑ ↓ ↔ ↕ ⇒ ⇐ ⇔ ➜ ➤ ↳ ↪ « » ‹ › “ ” ‘ ’ … – — ·
        ° ± × ÷ ≈ ≠ ≤ ≥ ∞ √ ∑ π µ % ‰ ₫ $ € £ ¥ ₩ ฿ © ® ™ § ¶ † № ℃ ½ ¼ ¾
        【 】 「 」 『 』 〖 〗 《 》 ꧁ ꧂ ツ ッ シ ϟ ۞ ۩
        """
    static let symbols: [PanelItem] = symbolText
        .split(whereSeparator: { $0.isWhitespace })
        .map { PanelItem(id: String($0), title: String($0)) }

    private static func line(_ s: String) -> PanelItem { PanelItem(id: s, title: s) }

    static let art: [PanelItem] = [
        PanelItem(id: " /\\_/\\\n( o.o )\n > ^ <", title: "🐱 \(L("Mèo"))"),
        PanelItem(id: "(\\_/)\n( •.•)\n/ >♥", title: "🐰 \(L("Thỏ"))"),
        PanelItem(id: "ʕ •ᴥ• ʔ\n/ >🍯", title: "🐻 \(L("Gấu"))"),
        PanelItem(id: "  ♥♥   ♥♥\n♥    ♥    ♥\n♥         ♥\n  ♥     ♥\n    ♥ ♥\n     ♥", title: "❤️ \(L("Tim lớn"))"),
        PanelItem(id: "✿❀✿❀✿❀✿\n  \(L("Chúc mừng"))\n✿❀✿❀✿❀✿", title: "🌸 \(L("Khung hoa"))"),
        PanelItem(id: "⋆｡°✩ ⋆⁺｡˚⋆˙‧₊✩₊‧˙⋆˚｡⁺⋆", title: "✨ \(L("Dải sao"))"),
        line("(｡♥‿♥｡)"), line("(づ｡◕‿‿◕｡)づ"), line("(っ˘з(˘⌣˘ )"),
        line("ʕ•ᴥ•ʔ"), line("(=^･ω･^=)"), line("ฅ^•ﻌ•^ฅ"),
        line("U・ᴥ・U"), line("(・⊝・)"), line("><(((º>"),
        line("(◕‿◕✿)"), line("(≧◡≦)"), line("٩(◕‿◕｡)۶"),
        line("(╥﹏╥)"), line("(っ˘̩╭╮˘̩)っ"), line("(¬_¬)"),
        line("(╬ Ò﹏Ó)"), line("¯\\_(ツ)_/¯"), line("(－_－) zzZ"),
        line("♡( ◡‿◡ )"), line("ღゝ◡╹)ノ♡"), line("✧*。٩(ˊᗜˋ*)و✧*。"),
        line("(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧"), line("ᕙ(⇀‸↼)ᕗ"), line("@}-,-'--"),
    ]
}

final class PanelGridView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let items: [PanelItem]
    private let cols: Int
    private let cellHeight: CGFloat
    private let fill: UIColor
    private let ink: UIColor
    private let onTap: (String) -> Void

    init(items: [PanelItem], cols: Int, cellHeight: CGFloat, fill: UIColor, ink: UIColor,
         onTap: @escaping (String) -> Void) {
        self.items = items
        self.cols = cols
        self.cellHeight = cellHeight
        self.fill = fill
        self.ink = ink
        self.onTap = onTap
        super.init(frame: .zero)
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 6
        layout.minimumLineSpacing = 6
        layout.sectionInset = UIEdgeInsets(top: 4, left: 6, bottom: 6, right: 6)
        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.disableKeyboardEdgeEffects()
        cv.dataSource = self
        cv.delegate = self
        cv.register(Cell.self, forCellWithReuseIdentifier: "c")
        cv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(cv)
    }
    required init?(coder: NSCoder) { fatalError() }

    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { items.count }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "c", for: ip) as! Cell
        c.set(items[ip.item], fill: fill, ink: ink)
        return c
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt ip: IndexPath) -> CGSize {
        let w = (cv.bounds.width - 12 - CGFloat(cols - 1) * 6) / CGFloat(cols)
        return CGSize(width: max(1, w.rounded(.down)), height: cellHeight)
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        KeyboardView.clickModifier()
        onTap(items[ip.item].id)
    }

    private final class Cell: UICollectionViewCell, TouchLogNaming {
        func touchLogName(for view: UIView) -> TouchLogName? { "panel-cell" }
        private let icon = UIImageView()
        private let label = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            contentView.layer.cornerRadius = 8
            icon.contentMode = .scaleAspectFit
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            let stack = UIStackView(arrangedSubviews: [icon, label])
            stack.axis = .vertical
            stack.alignment = .fill
            stack.spacing = 2
            stack.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                stack.leftAnchor.constraint(equalTo: contentView.leftAnchor, constant: 3),
                stack.rightAnchor.constraint(equalTo: contentView.rightAnchor, constant: -3),
                icon.heightAnchor.constraint(equalToConstant: 18),
            ])
        }
        required init?(coder: NSCoder) { fatalError() }

        override var isHighlighted: Bool {
            didSet { contentView.alpha = isHighlighted ? 0.5 : 1 }
        }

        func set(_ item: PanelItem, fill: UIColor, ink: UIColor) {
            icon.image = item.icon.flatMap { UIImage(systemName: $0) }
            icon.isHidden = item.icon == nil
            icon.tintColor = ink
            label.text = item.title
            label.font = .systemFont(ofSize: item.icon == nil ? 17 : 11)
            label.textColor = ink
            contentView.backgroundColor = fill
            accessibilityLabel = item.title
            isAccessibilityElement = true
        }
    }
}

struct GifResult {
    let still: URL
    let full: URL
}

enum GiphyAPI {
    static func url(query: String, key: String) -> URL? {
        var c = URLComponents(string: "https://api.giphy.com/v1/gifs/search")
        c?.queryItems = [
            URLQueryItem(name: "api_key", value: key),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "18"),
            URLQueryItem(name: "rating", value: "g"),
            URLQueryItem(name: "lang", value: "vi"),
        ]
        return c?.url
    }

    /// KLIPY (API tương thích Tenor v2).
    static func klipyURL(query: String, key: String) -> URL? {
        var c = URLComponents(string: "https://api.klipy.com/v2/search")
        c?.queryItems = [
            URLQueryItem(name: "key", value: key),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "18"),
            URLQueryItem(name: "contentfilter", value: "high"),
            URLQueryItem(name: "locale", value: "vi_VN"),
        ]
        return c?.url
    }

    static func parseKlipy(_ data: Data) -> [GifResult] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["results"] as? [[String: Any]] else { return [] }
        return list.compactMap { entry in
            guard let formats = entry["media_formats"] as? [String: Any] else { return nil }
            func url(_ name: String) -> URL? {
                ((formats[name] as? [String: Any])?["url"] as? String).flatMap(URL.init(string:))
            }
            guard let full = url("tinygif") ?? url("gif") else { return nil }
            return GifResult(still: url("tinygifpreview") ?? url("gifpreview") ?? full, full: full)
        }
    }

    static func parse(_ data: Data) -> [GifResult] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { entry in
            guard let images = entry["images"] as? [String: Any] else { return nil }
            func url(_ name: String) -> URL? {
                ((images[name] as? [String: Any])?["url"] as? String).flatMap(URL.init(string:))
            }
            guard let still = url("fixed_width_small_still") ?? url("fixed_width_still"),
                  let full = url("fixed_width") ?? url("downsized") else { return nil }
            return GifResult(still: still, full: full)
        }
    }

    static let session = URLSession(configuration: .ephemeral)
}

final class GifPanelView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let apiKey: String
    private let ink: UIColor
    private let fill: UIColor
    private let typed: String
    private let onPick: (URL) -> Void
    private let klipyKey: String
    private let status = UILabel()
    private var results: [GifResult] = []
    private var task: URLSessionDataTask?
    private var collection: UICollectionView!
    private static let topics = ["Haha", "Yêu", "Chào", "Cảm ơn", "Buồn", "Chúc mừng", "Ngủ ngon", "Ok"]

    init(apiKey: String, fullAccess: Bool, typed: String, fill: UIColor, ink: UIColor,
         onPick: @escaping (URL) -> Void) {
        let saved = UserDefaults(suiteName: AppFlavor.appGroup)?.string(forKey: "giphyKey")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let apiKey = saved.isEmpty ? apiKey : saved
        self.apiKey = apiKey
        self.klipyKey = UserDefaults(suiteName: AppFlavor.appGroup)?.string(forKey: "klipyKey")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        self.fill = fill
        self.ink = ink
        self.onPick = onPick
        super.init(frame: .zero)
        build(fullAccess: fullAccess)
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { task?.cancel() }

    private func build(fullAccess: Bool) {
        status.textAlignment = .center
        status.numberOfLines = 0
        status.font = .systemFont(ofSize: 13)
        status.textColor = ink
        status.translatesAutoresizingMaskIntoConstraints = false

        guard fullAccess else {
            status.text = L("Bật “Cho phép Toàn quyền” cho bàn phím trong Cài đặt để tìm GIF.")
            addSubview(status)
            NSLayoutConstraint.activate([
                status.centerYAnchor.constraint(equalTo: centerYAnchor),
                status.leftAnchor.constraint(equalTo: leftAnchor, constant: 16),
                status.rightAnchor.constraint(equalTo: rightAnchor, constant: -16),
            ])
            return
        }

        let chips = UIStackView()
        chips.spacing = 6
        chips.translatesAutoresizingMaskIntoConstraints = false
        if !typed.isEmpty { chips.addArrangedSubview(chip("🔍 " + typed, query: typed)) }
        for t in Self.topics { chips.addArrangedSubview(chip(t, query: t)) }
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(chips)
        addSubview(scroll)

        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 6
        layout.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.backgroundColor = .clear
        collection.disableKeyboardEdgeEffects()
        collection.dataSource = self
        collection.delegate = self
        collection.register(Cell.self, forCellWithReuseIdentifier: "g")
        collection.translatesAutoresizingMaskIntoConstraints = false
        addSubview(collection)

        let noKey = apiKey.isEmpty && klipyKey.isEmpty
        status.text = noKey ? L("Mở ứng dụng KeyK → Cài đặt → Tìm GIF để dán khoá KLIPY hoặc GIPHY.")
                            : L("Chọn chủ đề để tìm GIF")
        addSubview(status)

        let credit = UILabel()
        credit.text = !klipyKey.isEmpty ? "Powered by KLIPY" : apiKey.isEmpty ? "" : "Powered by GIPHY"
        credit.font = .systemFont(ofSize: 9, weight: .semibold)
        credit.textColor = ink.withAlphaComponent(0.7)
        credit.translatesAutoresizingMaskIntoConstraints = false
        addSubview(credit)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.leftAnchor.constraint(equalTo: leftAnchor),
            scroll.rightAnchor.constraint(equalTo: rightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 30),
            chips.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            chips.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            chips.leftAnchor.constraint(equalTo: scroll.contentLayoutGuide.leftAnchor, constant: 6),
            chips.rightAnchor.constraint(equalTo: scroll.contentLayoutGuide.rightAnchor, constant: -6),
            chips.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            collection.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 4),
            collection.leftAnchor.constraint(equalTo: leftAnchor),
            collection.rightAnchor.constraint(equalTo: rightAnchor),
            collection.bottomAnchor.constraint(equalTo: credit.topAnchor, constant: -1),
            credit.rightAnchor.constraint(equalTo: rightAnchor, constant: -8),
            credit.bottomAnchor.constraint(equalTo: bottomAnchor),
            status.centerXAnchor.constraint(equalTo: collection.centerXAnchor),
            status.centerYAnchor.constraint(equalTo: collection.centerYAnchor),
            status.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -32),
        ])
    }

    private func chip(_ title: String, query: String) -> UIButton {
        let b = UIButton(type: .system)
        var config = UIButton.Configuration.filled()
        config.title = title
        config.baseBackgroundColor = fill
        config.baseForegroundColor = ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
        config.titleLineBreakMode = .byTruncatingTail
        b.configuration = config
        b.addAction(UIAction { [weak self] _ in
            KeyboardView.clickModifier()
            self?.search(query)
        }, for: .touchUpInside)
        b.widthAnchor.constraint(lessThanOrEqualToConstant: 160).isActive = true
        return b
    }

    private func search(_ query: String) {
        let klipy = !klipyKey.isEmpty
        if !klipy && apiKey.isEmpty { return }   // dòng trạng thái đã hướng dẫn dán khoá
        task?.cancel()
        guard let url = klipy ? GiphyAPI.klipyURL(query: query, key: klipyKey)
                              : GiphyAPI.url(query: query, key: apiKey) else { return }
        results = []
        collection.reloadData()
        status.text = L("Đang tìm…")
        task = GiphyAPI.session.dataTask(with: url) { [weak self] data, response, error in
            if (error as NSError?)?.code == NSURLErrorCancelled { return }
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let found = ok ? data.map(klipy ? GiphyAPI.parseKlipy : GiphyAPI.parse) ?? [] : []
            DispatchQueue.main.async {
                guard let self else { return }
                self.results = found
                self.status.text = !ok ? L("Không kết nối được dịch vụ GIF")
                    : found.isEmpty ? L("Không tìm thấy GIF") : nil
                self.collection.reloadData()
            }
        }
        task?.resume()
    }

    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { results.count }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "g", for: ip) as! Cell
        c.load(results[ip.item].still, fill: fill)
        return c
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt ip: IndexPath) -> CGSize {
        let side = max(1, cv.bounds.height)
        return CGSize(width: side, height: side)
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        KeyboardView.clickModifier()
        onPick(results[ip.item].full)
    }

    private final class Cell: UICollectionViewCell, TouchLogNaming {
        func touchLogName(for view: UIView) -> TouchLogName? { "gif-cell" }
        private let image = UIImageView()
        private var task: URLSessionDataTask?
        private var wanted: URL?

        override init(frame: CGRect) {
            super.init(frame: frame)
            image.contentMode = .scaleAspectFill
            image.clipsToBounds = true
            image.layer.cornerRadius = 8
            image.frame = contentView.bounds
            image.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(image)
            isAccessibilityElement = true
            accessibilityLabel = "GIF"
        }
        required init?(coder: NSCoder) { fatalError() }

        override func prepareForReuse() {
            super.prepareForReuse()
            task?.cancel(); task = nil; wanted = nil
            image.image = nil
        }

        func load(_ url: URL, fill: UIColor) {
            wanted = url
            image.backgroundColor = fill
            task = GiphyAPI.session.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let img = UIImage(data: data) else { return }
                DispatchQueue.main.async {
                    guard let self, self.wanted == url else { return }
                    self.image.image = img
                }
            }
            task?.resume()
        }
    }
}
