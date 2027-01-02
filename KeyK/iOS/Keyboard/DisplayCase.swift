import Foundation

enum DisplayCase {
    static func apply(_ w: String, after prev: String? = nil) -> String {
        if let p = prev?.lowercased(), chains[p]?.contains(w) == true {
            return w.prefix(1).uppercased() + w.dropFirst()
        }
        return proper[w] ?? w
    }

    static let chains: [String: Set<String>] = [
        "hà": ["nội", "nam", "tĩnh", "giang"],
        "đà": ["nẵng", "lạt"],
        "nha": ["trang"],
        "phú": ["quốc", "thọ", "yên"],
        "sài": ["gòn"],
        "hồ": ["chí"], "chí": ["minh"],
        "việt": ["nam"],
        "cần": ["thơ"],
        "hải": ["phòng", "dương"],
        "hạ": ["long"],
        "quy": ["nhơn"],
        "vũng": ["tàu"],
        "biên": ["hòa"],
        "bình": ["dương", "định", "thuận"],
        "thanh": ["hóa"],
        "hội": ["an"],
        "quảng": ["ninh", "nam", "ngãi", "bình", "trị"],
        "nghệ": ["an"],
        "lâm": ["đồng"],
        "đồng": ["nai", "tháp"],
        "long": ["an"],
        "tây": ["ninh"],
        "hàn": ["quốc"],
        "trung": ["quốc"],
        "nhật": ["bản"],
        "thái": ["lan", "nguyên"],
        "đài": ["loan"],
        "bắc": ["ninh", "giang", "kinh"],
        "nam": ["định"],
        "ninh": ["bình", "thuận"],
        "kiên": ["giang"],
        "cà": ["mau"],
        "sóc": ["trăng"],
        "bến": ["tre"],
        "vĩnh": ["long", "phúc"],
        "lào": ["cai"],
        "điện": ["biên"],
        "yên": ["bái"],
        "hưng": ["yên"],
        "new": ["york"], "san": ["francisco"], "hong": ["kong"],
        "gen": ["z"],
        "chụp": ["x"],   // chụp X quang
        "nguyễn": ["văn", "thị", "đức", "minh", "ngọc", "hữu", "xuân", "thùy", "kim", "hồng", "quốc", "đình"],
        "trần": ["văn", "thị", "đức", "minh", "ngọc", "quốc"],
        "lê": ["văn", "thị", "đức", "minh", "ngọc", "hữu"],
        "phạm": ["văn", "thị", "minh", "ngọc"],
        "hoàng": ["văn", "thị", "minh", "anh"],
        "vũ": ["văn", "thị", "minh"],
        "đặng": ["văn", "thị"],
        "bùi": ["văn", "thị"],
        "đỗ": ["văn", "thị"],
        "ngô": ["văn", "thị"],
        "dương": ["văn", "thị"],
        "trịnh": ["văn", "thị", "xuân"],
        "văn": ["hùng", "tuấn", "dũng", "sơn", "nam", "long", "hải", "minh"],
        "thị": ["hương", "lan", "thu", "ngọc", "hồng", "phương", "hà", "linh"],
    ]

    static let proper: [String: String] = [
        "senprints": "SenPrints", "printik": "Printik",
        "apple": "Apple", "iphone": "iPhone", "ipad": "iPad", "macbook": "MacBook",
        "samsung": "Samsung", "google": "Google", "facebook": "Facebook",
        "youtube": "YouTube", "tiktok": "TikTok", "zalo": "Zalo",
        "shopee": "Shopee", "lazada": "Lazada", "grab": "Grab",
        "momo": "MoMo", "vnpay": "VNPay", "vietcombank": "Vietcombank",
        "techcombank": "Techcombank", "viettel": "Viettel", "vingroup": "Vingroup",
        "vinfast": "VinFast", "vietjet": "Vietjet", "fpt": "FPT",
        "arsenal": "Arsenal", "liverpool": "Liverpool", "chelsea": "Chelsea",
        "manchester": "Manchester", "bitcoin": "Bitcoin", "ethereum": "Ethereum",
        "binance": "Binance", "usdt": "USDT", "usd": "USD", "vnđ": "VNĐ", "vnd": "VND",
        "netflix": "Netflix", "spotify": "Spotify",
        "github": "GitHub", "claude": "Claude", "chatgpt": "ChatGPT",
        "tesla": "Tesla", "openai": "OpenAI", "anthropic": "Anthropic",
        "yahoo": "Yahoo", "hotmail": "Hotmail",
        "gemini": "Gemini", "grok": "Grok", "ubuntu": "Ubuntu", "copilot": "Copilot",
        "docker": "Docker", "kubernetes": "Kubernetes", "javascript": "JavaScript", "typescript": "TypeScript", "llm": "LLM",
        "nft": "NFT", "etf": "ETF", "ipo": "IPO", "defi": "DeFi",
        "cloudflare": "Cloudflare", "golang": "Golang", "vpn": "VPN", "kotlin": "Kotlin", "panadol": "Panadol", "phil": "Phil", "covid": "Covid",
        "windows": "Windows", "macos": "macOS", "ios": "iOS",
        "android": "Android", "linux": "Linux", "chrome": "Chrome",
        "safari": "Safari", "excel": "Excel", "word": "Word",
        "wifi": "WiFi", "gmail": "Gmail", "outlook": "Outlook",
        "singapore": "Singapore", "dubai": "Dubai", "london": "London",
        "tokyo": "Tokyo", "sydney": "Sydney", "canada": "Canada",
        "houston": "Houston", "seattle": "Seattle", "miami": "Miami",
        "dallas": "Dallas", "austin": "Austin", "texas": "Texas",
        "california": "California", "washington": "Washington",
        "york": "York", "francisco": "Francisco", "paris": "Paris",
        "bangkok": "Bangkok", "seoul": "Seoul",
        "saigon": "Saigon", "hanoi": "Hanoi", "vietnam": "Vietnam", "america": "America", "europe": "Europe",
        "asia": "Asia", "africa": "Africa", "japan": "Japan", "korea": "Korea", "china": "China",
        "india": "India", "france": "France", "germany": "Germany", "england": "England", "britain": "Britain",
        "australia": "Australia", "thailand": "Thailand", "malaysia": "Malaysia", "indonesia": "Indonesia", "philippines": "Philippines",
        "taiwan": "Taiwan", "russia": "Russia", "italy": "Italy", "spain": "Spain", "mexico": "Mexico",
        "brazil": "Brazil", "egypt": "Egypt", "israel": "Israel", "iran": "Iran", "iraq": "Iraq",
        "ukraine": "Ukraine", "poland": "Poland", "sweden": "Sweden", "norway": "Norway", "denmark": "Denmark",
        "finland": "Finland", "ireland": "Ireland", "scotland": "Scotland", "netherlands": "Netherlands", "switzerland": "Switzerland",
        "austria": "Austria", "belgium": "Belgium", "portugal": "Portugal", "greece": "Greece", "cambodia": "Cambodia",
        "laos": "Laos", "myanmar": "Myanmar", "beijing": "Beijing", "shanghai": "Shanghai", "berlin": "Berlin",
        "rome": "Rome", "moscow": "Moscow", "madrid": "Madrid", "amsterdam": "Amsterdam", "vienna": "Vienna",
        "boston": "Boston", "chicago": "Chicago", "vegas": "Vegas", "hollywood": "Hollywood", "manhattan": "Manhattan",
        "brooklyn": "Brooklyn", "florida": "Florida", "hawaii": "Hawaii", "alaska": "Alaska", "ohio": "Ohio",
        "michigan": "Michigan", "virginia": "Virginia", "oregon": "Oregon", "arizona": "Arizona", "colorado": "Colorado",
        "toronto": "Toronto", "vancouver": "Vancouver", "melbourne": "Melbourne", "taipei": "Taipei", "jakarta": "Jakarta",
        "manila": "Manila", "delhi": "Delhi", "mumbai": "Mumbai", "istanbul": "Istanbul", "cairo": "Cairo",
        "jerusalem": "Jerusalem", "munich": "Munich", "milan": "Milan", "barcelona": "Barcelona", "oxford": "Oxford",
        "cambridge": "Cambridge", "harvard": "Harvard", "microsoft": "Microsoft", "amazon": "Amazon", "twitter": "Twitter",
        "instagram": "Instagram", "whatsapp": "WhatsApp", "telegram": "Telegram", "intel": "Intel", "sony": "Sony",
        "toyota": "Toyota", "honda": "Honda", "nokia": "Nokia", "nike": "Nike", "disney": "Disney",
        "wikipedia": "Wikipedia", "python": "Python", "java": "Java",
        "huế": "Huế",
        "nguyễn": "Nguyễn", "trịnh": "Trịnh", "đặng": "Đặng", "bùi": "Bùi",
    ]
}

extension DisplayCase {
    static func resolve(_ w: String, after prev: String? = nil, learned: ((String) -> String?)? = nil) -> String {
        if w.contains(where: { $0.isUppercase }) { return w }
        if let learned, let l = learned(w) { return l }
        return apply(w, after: prev)
    }

    static func casingEvidence(_ word: String, prev: String?) -> Bool {
        guard let p = prev, !p.isEmpty else { return false }
        return chains[p.lowercased()]?.contains(word.lowercased()) != true
    }

    static func chainCapitalizes(_ next: String, after prev: String) -> Bool {
        chains[prev.lowercased()]?.contains(next) == true
    }
}

enum SuggestionCase: Equatable {
    case asIs, capitalized, upper

    enum Shift: Equatable { case off, once, capsLock }

    static func mode(shift: Shift, typed: String) -> SuggestionCase {
        if shift == .capsLock { return .upper }
        var letters = 0, upper = 0
        var firstUpper = false
        for ch in typed where ch.isLetter {
            if ch.isUppercase { upper += 1; if letters == 0 { firstUpper = true } }
            letters += 1
        }
        if letters == 0 { return shift == .once ? .capitalized : .asIs }
        if letters >= 2, upper == letters { return .upper }
        return firstUpper ? .capitalized : .asIs
    }

    func apply(_ w: String) -> String {
        guard self != .asIs, let f = w.first, f.isLetter else { return w }
        switch self {
        case .asIs: return w
        case .upper: return w.uppercased()
        case .capitalized:
            if w.contains(where: { $0.isUppercase }) { return w }
            return f.uppercased() + w.dropFirst()
        }
    }

    static func display(_ w: String, shift: Shift, typed: String = "") -> String {
        mode(shift: shift, typed: typed).apply(w)
    }
}
