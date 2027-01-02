import Foundation

enum KeystrokeCounter {
    static let totalKey = "keystrokeTotal"
    static let todayKey = "keystrokeToday"
    static let dayKey = "keystrokeDay"

    private static var pending = 0

    @inline(__always) static func tick() {
        if AppFlavor.countsKeystrokes { pending &+= 1 }
    }

    static func flush(_ d: UserDefaults? = UserDefaults(suiteName: AppFlavor.appGroup), now: Date = Date()) {
        guard pending > 0, let d else { return }
        let n = pending
        pending = 0
        d.set(d.integer(forKey: totalKey) + n, forKey: totalKey)
        let day = dayNumber(now)
        let today = d.integer(forKey: dayKey) == day ? d.integer(forKey: todayKey) : 0
        d.set(today + n, forKey: todayKey)
        d.set(day, forKey: dayKey)
    }

    static func total(_ d: UserDefaults? = UserDefaults(suiteName: AppFlavor.appGroup)) -> Int {
        d?.integer(forKey: totalKey) ?? 0
    }

    static func today(_ d: UserDefaults? = UserDefaults(suiteName: AppFlavor.appGroup), now: Date = Date()) -> Int {
        guard let d, d.integer(forKey: dayKey) == dayNumber(now) else { return 0 }
        return d.integer(forKey: todayKey)
    }

    static func dayNumber(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    #if DEBUG
    static var debugPending: Int { pending }
    static func debugAdd(_ n: Int) { pending += n }
    static func debugReset() { pending = 0 }
    #endif
}

// MARK: - Xu & tủ đồ của thú
import UIKit
import CoreImage

enum Wardrobe {
    static let d = UserDefaults(suiteName: AppFlavor.appGroup) ?? .standard
    static var coins: Int { d.bool(forKey: PlusConfig.codeUnlockedKey) ? 999_999 : d.integer(forKey: "coins") }   // mã riêng: đầy xu
    static func earn() { d.set(min(d.integer(forKey: "coins") + 1, 999_999), forKey: "coins") }   // mỗi lần gõ +1 xu
    static var water: Bool { d.bool(forKey: "waterArm") }
    static func worn(_ slot: String) -> String { d.string(forKey: "wear." + slot) ?? "" }
    static func owned(_ id: String) -> Bool { d.stringArray(forKey: "owned")?.contains(id) ?? false }
    /// Mua (nếu chưa có) rồi mặc. false = chưa đủ xu.
    static func wear(_ slot: String, _ id: String, price: Int) -> Bool {
        if price > 0 && !owned(id) {
            guard coins >= price else { return false }
            d.set(coins - price, forKey: "coins")
            d.set((d.stringArray(forKey: "owned") ?? []) + [id], forKey: "owned")
        }
        d.set(id, forKey: "wear." + slot); return true
    }
    /// Đổi màu bộ lông (xoay tông màu của tấm ảnh thú).
    static func tint(_ image: CGImage) -> CGImage {
        guard let angle = Double(worn("fur")), angle != 0 else { return image }
        let out = CIImage(cgImage: image).applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: angle])
        return CIContext().createCGImage(out, from: out.extent) ?? image
    }
    /// Đội mũ, đeo phụ kiện lên thú.
    static func dress(_ view: UIView) {
        view.subviews.filter { $0.tag == 771 }.forEach { $0.removeFromSuperview() }
        for (slot, y, size) in [("hat", 0.28, 0.34), ("acc", 0.62, 0.3)] where !worn(slot).isEmpty {
            let l = UILabel()
            l.tag = 771; l.text = worn(slot); l.textAlignment = .center
            l.font = .systemFont(ofSize: 80); l.adjustsFontSizeToFitWidth = true; l.baselineAdjustment = .alignCenters
            l.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(l)
            NSLayoutConstraint.activate([
                l.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                NSLayoutConstraint(item: l, attribute: .centerY, relatedBy: .equal, toItem: view, attribute: .bottom, multiplier: y, constant: 0),
                l.widthAnchor.constraint(equalTo: view.heightAnchor, multiplier: size),
                l.heightAnchor.constraint(equalTo: l.widthAnchor)])
        }
    }
}
