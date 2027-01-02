import UIKit
import ImageIO

enum TypingMascot: String, CaseIterable {
    case off, buddy, drop, frog, octopus, cloud, bee, ghost, gif
    static let key = "typingFx"

    static func current(_ d: UserDefaults?) -> TypingMascot {
        if d?.string(forKey: key)?.hasPrefix("gif:") == true { return .gif }
        if let m = d?.string(forKey: key).flatMap(TypingMascot.init(rawValue:)) { return m }
        return (d?.object(forKey: "catPawFx") as? Bool ?? true) ? .buddy : .off
    }

    var title: String {
        switch self {
        case .off: return "Tắt"
        case .buddy: return "Bạn đồng hành vươn tay"
        case .drop: return "Giọt nước"
        case .frog: return "Ếch xanh"
        case .octopus: return "Bạch tuộc"
        case .cloud: return "Mây"
        case .bee: return "Ong"
        case .ghost: return "Ma tím"
        case .gif: return "GIF của bạn"
        }
    }

    var color: UIColor {
        switch self {
        case .off, .buddy, .gif: return .systemPink
        case .drop: return .systemBlue
        case .frog: return .systemGreen
        case .octopus: return UIColor(red: 0.93, green: 0.36, blue: 0.40, alpha: 1)
        case .cloud: return UIColor(red: 0.70, green: 0.77, blue: 0.93, alpha: 1)
        case .bee: return .systemYellow
        case .ghost: return UIColor(red: 0.74, green: 0.62, blue: 0.93, alpha: 1)
        }
    }

    /// Hình tự vẽ bằng CoreGraphics, không cần tệp ảnh.
    /// Mắt mở lâu, thỉnh thoảng chớp.
    func blinking(side: CGFloat = 38) -> UIImage? {
        let open = image(side: side), shut = image(side: side, eyesShut: true)
        return UIImage.animatedImage(with: Array(repeating: open, count: 22) + [shut, shut], duration: 3.2)
    }

    func image(side: CGFloat = 38, eyesShut: Bool = false) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            ctx.cgContext.scaleBy(x: side / 40, y: side / 40)
            func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: UIColor) {
                c.setFill(); UIBezierPath(ovalIn: CGRect(x: x, y: y, width: w, height: h)).fill()
            }
            switch self {
            case .drop:
                let p = UIBezierPath()
                p.move(to: CGPoint(x: 20, y: 2))
                p.addCurve(to: CGPoint(x: 20, y: 38), controlPoint1: CGPoint(x: 42, y: 24), controlPoint2: CGPoint(x: 36, y: 38))
                p.addCurve(to: CGPoint(x: 20, y: 2), controlPoint1: CGPoint(x: 4, y: 38), controlPoint2: CGPoint(x: -2, y: 24))
                color.setFill(); p.fill()
            case .frog:
                oval(6, 4, 12, 12, color); oval(22, 4, 12, 12, color); oval(4, 10, 32, 28, color)
            case .octopus:
                oval(6, 3, 28, 30, color)
                for x in stride(from: CGFloat(4), through: 28, by: 8) { oval(x, 27, 9, 10, color) }
            case .cloud:
                oval(2, 17, 18, 18, color); oval(10, 6, 22, 24, color); oval(22, 17, 16, 18, color); oval(8, 22, 24, 14, color)
            case .bee:
                oval(1, 2, 14, 12, UIColor.systemTeal.withAlphaComponent(0.35)); oval(25, 2, 14, 12, UIColor.systemTeal.withAlphaComponent(0.35))
                oval(5, 8, 30, 30, color)
                UIColor.darkGray.setFill(); UIRectFill(CGRect(x: 9, y: 30, width: 22, height: 3))
            case .ghost:
                oval(8, 3, 24, 24, color)
                color.setFill(); UIRectFill(CGRect(x: 8, y: 15, width: 24, height: 16))
                for x in stride(from: CGFloat(8), to: 32, by: 8) { oval(x, 27, 8, 9, color) }
            case .off, .buddy, .gif:
                oval(6, 6, 28, 28, color)
            }
            if eyesShut {
                UIColor.black.setFill()
                UIRectFill(CGRect(x: 11, y: 20, width: 7, height: 2)); UIRectFill(CGRect(x: 22, y: 20, width: 7, height: 2))
            } else {
                oval(12, 17, 5, 6, .black); oval(23, 17, 5, 6, .black)
                oval(13, 18, 2, 2, .white); oval(24, 18, 2, 2, .white)
            }
            oval(8, 24, 5, 3, UIColor.systemPink.withAlphaComponent(0.6)); oval(27, 24, 5, 3, UIColor.systemPink.withAlphaComponent(0.6))
        }
    }
}

/// Ảnh GIF người dùng thêm, lưu trong App Group để bàn phím đọc được.
enum GifBuddy {
    static var folder: URL? {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppFlavor.appGroup) else { return nil }
        let f = root.appendingPathComponent("gif-buddies", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    static func all() -> [String] {
        (folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []).sorted()
    }

    static func add(_ source: URL) -> Bool {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        guard let folder, let data = try? Data(contentsOf: source), data.count < 3_000_000 else { return false }
        return (try? data.write(to: folder.appendingPathComponent(UUID().uuidString + ".gif"))) != nil
    }

    static func remove(_ name: String) {
        if let folder { try? FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
    }

    /// Thu nhỏ và giới hạn 30 khung để bàn phím không hết bộ nhớ.
    static func image(_ name: String) -> UIImage? {
        guard let url = folder?.appendingPathComponent(name),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 96] as CFDictionary
        let frames = (0..<min(CGImageSourceGetCount(src), 30)).compactMap {
            CGImageSourceCreateThumbnailAtIndex(src, $0, options).map { UIImage(cgImage: $0) }
        }
        return frames.count > 1 ? UIImage.animatedImage(with: frames, duration: Double(frames.count) * 0.08) : frames.first
    }
}
