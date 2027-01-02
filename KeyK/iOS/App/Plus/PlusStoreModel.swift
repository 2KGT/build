import CryptoKit
import Foundation

struct PlusEntitlement: Equatable {
    let productID: String
    let revoked: Bool
}

struct PlusProduct: Identifiable, Equatable {
    let id: String
    let displayName: String
    let displayPrice: String
    var isTip: Bool { PlusConfig.tipProductIDs.contains(id) }
}

enum PlusPurchaseOutcome: Equatable {
    case success(productID: String)
    case pending        // Ask to Buy / chờ duyệt
    case cancelled
}

protocol PlusStoreBackend: AnyObject {
    func loadProducts(ids: [String]) async throws -> [PlusProduct]
    func currentEntitlements() async -> [PlusEntitlement]
    func purchase(productID: String) async throws -> PlusPurchaseOutcome
    func sync() async throws
    func observeUpdates(_ handler: @escaping @Sendable () async -> Void)
}

enum PlusEntitlementLogic {
    static func isEntitled(_ entitlements: [PlusEntitlement],
                           plusID: String = PlusConfig.plusProductID) -> Bool {
        entitlements.contains { $0.productID == plusID && !$0.revoked }
    }
}

@MainActor
final class PlusStoreModel: ObservableObject {
    @Published private(set) var plusProduct: PlusProduct?
    @Published private(set) var tipProducts: [PlusProduct] = []
    @Published private(set) var purchased: Bool
    @Published private(set) var busyProductID: String?
    @Published private(set) var isRestoring = false
    @Published var message: String?
    @Published var offerAddTones = false

    private let backend: PlusStoreBackend
    private let writeFlag: (Bool) -> Void
    private let onboarding: PlusOnboarding

    init(backend: PlusStoreBackend,
         initialPurchased: Bool = PlusGate.purchased,
         writeFlag: @escaping (Bool) -> Void = { PlusGate.setPurchased($0) },
         onboardingDefaults: UserDefaults? = UserDefaults(suiteName: PlusConfig.appGroup)) {
        self.backend = backend
        self.purchased = initialPurchased
        self.writeFlag = writeFlag
        self.onboarding = PlusOnboarding(defaults: onboardingDefaults)
        backend.observeUpdates { [weak self] in await self?.refreshEntitlements() }
    }

    var isPlus: Bool {
        PlusGate.codeUnlocked || PlusGate.resolve(purchased: purchased, debugOverride: PlusGate.debugOverride,
                         allowDebugOverride: PlusGate.allowsDebugOverride)
    }

    func redeem(code: String) {
        objectWillChange.send()
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hash = SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
        guard PlusConfig.unlockCodeHashes.contains(hash) else {
            message = L("Mã không đúng.")
            return
        }
        PlusGate.setCodeUnlocked()
        message = L("Đã mở khoá toàn bộ chức năng Plus vĩnh viễn.")
        if onboarding.shouldOfferAddTones {
            onboarding.markOffered()
            offerAddTones = true
        }
    }

    func loadProducts() async {
        do {
            let all = try await backend.loadProducts(ids: PlusConfig.allProductIDs)
            plusProduct = all.first { $0.id == PlusConfig.plusProductID }
            tipProducts = PlusConfig.tipProductIDs.compactMap { id in all.first { $0.id == id } }
        } catch {
            message = L("Không tải được sản phẩm từ App Store. Kiểm tra kết nối mạng rồi thử lại.")
        }
    }

    func refreshEntitlements() async {
        let ents = await backend.currentEntitlements()
        apply(PlusEntitlementLogic.isEntitled(ents))
    }

    func buy(_ productID: String) async {
        guard busyProductID == nil else { return }
        busyProductID = productID
        defer { busyProductID = nil }
        do {
            switch try await backend.purchase(productID: productID) {
            case .success(let id):
                if id == PlusConfig.plusProductID {
                    await refreshEntitlements()
                    message = purchased ? L("Đã mở khoá KeyK Plus. Cảm ơn bạn!") : nil
                    offerOnboardingIfNeeded()
                } else {
                    message = L("Cảm ơn bạn đã ủng hộ KeyK! ❤️")
                }
            case .pending:
                message = L("Giao dịch đang chờ duyệt. Plus sẽ tự mở khi được chấp thuận.")
            case .cancelled:
                break
            }
        } catch {
            message = L("Giao dịch không thành công. Bạn chưa bị trừ tiền.")
        }
    }

    func restore() async {
        isRestoring = true
        defer { isRestoring = false }
        do { try await backend.sync() } catch {
            message = L("Không kết nối được App Store để khôi phục.")
            return
        }
        await refreshEntitlements()
        message = purchased ? L("Đã khôi phục KeyK Plus.") : L("Không tìm thấy giao dịch Plus nào với Apple ID này.")
        offerOnboardingIfNeeded()
    }

    private func offerOnboardingIfNeeded() {
        guard purchased, onboarding.shouldOfferAddTones else { return }
        onboarding.markOffered()
        offerAddTones = true
    }

    func acceptAddTonesOffer() {
        onboarding.enableAddTones()
        offerAddTones = false
    }

    private func apply(_ entitled: Bool) {
        purchased = entitled
        writeFlag(entitled)
    }
}
