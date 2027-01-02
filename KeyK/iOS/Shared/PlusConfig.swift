import Foundation

enum PlusConfig {
    static let paywallEnabled = true

    static let plusPriceHint = AppFlavor.plusPriceHint

    static let plusProductID = AppFlavor.plusProductID

    static let tipProductIDs = AppFlavor.tipProductIDs

    static var allProductIDs: [String] { [plusProductID] + tipProductIDs }

    static let appGroup = AppFlavor.appGroup

    static let unlockedKey = "plusUnlocked"
    static let codeUnlockedKey = "plusCodeUnlocked"
    static let unlockCodeHashes: Set<String> = [
        "873eb8fddd3c8bfc624d7c8494b725f8a1419931ab8d61ec7b7b89b6879d0758",
    ]
    static let debugOverrideKey = "plusDebugOverride"

    static let freePinnedClipLimit = 5
}

enum PlusFeature: String, CaseIterable, Identifiable {
    case premiumThemes
    case sentenceDiacritics
    case advancedClipboard
    case iCloudSync
    case textTools
    case translate
    case aiProofread
    case thanksBadge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .premiumThemes: return L("Theme cao cấp & ảnh nền")
        case .sentenceDiacritics: return L("Thêm dấu")
        case .advancedClipboard: return L("Clipboard nâng cao")
        case .iCloudSync: return L("Đồng bộ iCloud")
        case .textTools: return L("Công cụ văn bản")
        case .translate: return L("Dịch trên máy")
        case .aiProofread: return L("Sửa lỗi bằng Apple Intelligence")
        case .thanksBadge: return L("Huy hiệu cảm ơn")
        }
    }

    var detail: String {
        switch self {
        case .premiumThemes: return L("Thêm bộ màu bàn phím và đặt ảnh riêng làm nền.")
        case .sentenceDiacritics: return L("Gõ không dấu cả câu, một chạm thêm dấu.")
        case .advancedClipboard: return L("Ghim không giới hạn, chip tách số tài khoản, số điện thoại, mã OTP.")
        case .iCloudSync: return L("Cài đặt, gõ tắt và từ đã học theo bạn sang máy khác.")
        case .textTools: return L("Đổi HOA/thường, hoa đầu từ/đầu câu, xoá dấu tiếng Việt.")
        case .translate: return L("Dịch giữa tiếng Việt và ngôn ngữ bạn chọn ngay trên máy — chữ không gửi đi đâu.")
        case .aiProofread: return L("Sửa chính tả, dấu tiếng Việt, ngữ pháp cho đoạn đang chọn; gợi ý từ thay thế — chạy ngay trên máy, chữ không gửi đi đâu.")
        case .thanksBadge: return L("Dấu ★ nhỏ trong app — lời cảm ơn vì đã ủng hộ.")
        }
    }

    var howTo: String {
        switch self {
        case .premiumThemes: return L("Cách dùng: Tính Năng → Giao diện → chọn theme hoặc ảnh nền.")
        case .sentenceDiacritics: return L("Cách dùng: gõ không dấu cả câu (hom nay troi dep), gõ dấu cách rồi chạm chip “Thêm dấu” ở đầu thanh gợi ý. Cần bật chip bên dưới. Hoặc chạm “Thêm dấu” trong thẻ Công cụ (☰).")
        case .advancedClipboard: return L("Cách dùng: bật Lịch sử clipboard (Tính Năng → Riêng tư & sao lưu), chạm nút clipboard trên thanh gợi ý. Copy STK/SĐT/OTP → chip “Dán …” hiện trên thanh gợi ý.")
        case .iCloudSync: return L("Cách dùng: Tính Năng → Riêng tư & sao lưu → bật Đồng bộ iCloud.")
        case .textTools: return L("Cách dùng: chạm ☰ trên thanh gợi ý → thẻ “Công cụ”. Áp lên đoạn đang chọn hoặc câu trước con trỏ.")
        case .translate: return L("Cách dùng: chạm ☰ trên thanh gợi ý → thẻ “Công cụ” → “Dịch ↔ …”. Chọn ngôn ngữ và tải gói dịch ngay bên dưới (cần iOS 26).")
        case .aiProofread: return L("Cách dùng: bật công tắc bên dưới, rồi chọn vài từ trong ô gõ → chip “✨ Sửa lỗi” trên thanh gợi ý. Chọn một từ → gợi ý từ thay thế.")
        case .thanksBadge: return L("Tự hiện sau khi mua.")
        }
    }

    var settingKey: String? {
        switch self {
        case .sentenceDiacritics: return PlusOnboarding.addTonesKey
        case .textTools: return Self.textToolsKey
        case .aiProofread: return Self.aiProofreadKey
        default: return nil
        }
    }
    static let textToolsKey = "textToolsEnabled"
    static let aiProofreadKey = "aiProofread"

    var settingDefault: Bool { self == .textTools }

    var settingTitle: String {
        switch self {
        case .textTools: return L("Công cụ văn bản")
        case .aiProofread: return L("Sửa lỗi bằng Apple Intelligence")
        default: return L("Thêm dấu")
        }
    }
    var settingSubtitle: String? {
        switch self {
        case .textTools: return L("Thẻ Công cụ trong bảng ☰: đổi HOA/thường, thêm/xoá dấu, dịch…")
        case .aiProofread: return L("Tắt mặc định. Chỉ chạy khi bạn chọn chữ.")
        default: return nil
        }
    }

    var isAvailableOnDevice: Bool {
        if self == .translate {
            if #available(iOS 26.0, *) { return true }
            return false
        }
        if self == .aiProofread { return AISettingUI.current.isShown }
        return true
    }

    var systemImage: String {
        switch self {
        case .premiumThemes: return "paintpalette"
        case .sentenceDiacritics: return "textformat.abc"
        case .advancedClipboard: return "doc.on.clipboard"
        case .iCloudSync: return "icloud"
        case .textTools: return "wand.and.stars"
        case .translate: return "character.bubble"
        case .aiProofread: return "apple.intelligence"
        case .thanksBadge: return "star"
        }
    }
}

struct PlusOnboarding {
    static let addTonesKey = "addTonesChip"
    static let offeredKey = "plusAddTonesOffered"
    let defaults: UserDefaults?

    var shouldOfferAddTones: Bool {
        guard let d = defaults else { return false }
        return !d.bool(forKey: Self.addTonesKey) && !d.bool(forKey: Self.offeredKey)
    }
    func markOffered() { defaults?.set(true, forKey: Self.offeredKey) }
    func enableAddTones() { defaults?.set(true, forKey: Self.addTonesKey) }
}

enum AIModelState: Int32, Equatable {
    case available = 0, deviceNotEligible = 1, notEnabled = 2, notReady = 3, unsupportedOS = 4
}

enum AIAvailability {
    nonisolated(unsafe) static var probe: (() -> Int32)?
    static var state: AIModelState {
        guard #available(iOS 26.0, *), let raw = probe?() else { return .unsupportedOS }
        return AIModelState(rawValue: raw) ?? .notReady
    }
    static var isAvailable: Bool { state == .available }
}

enum AISettingUI: Equatable {
    case hidden
    case enabled
    case disabled(hint: String)

    static func of(_ s: AIModelState) -> AISettingUI {
        switch s {
        case .available: return .enabled
        case .notEnabled: return .disabled(hint: L("Bật Apple Intelligence trong Cài đặt → Apple Intelligence & Siri"))
        case .notReady: return .disabled(hint: L("Mô hình đang tải, thử lại sau"))
        case .deviceNotEligible, .unsupportedOS: return .hidden
        }
    }

    static var current: AISettingUI { of(AIAvailability.state) }
    var isShown: Bool { self != .hidden }
    var isEnabled: Bool { self == .enabled }
    var hint: String? { if case .disabled(let h) = self { return h }; return nil }
}
