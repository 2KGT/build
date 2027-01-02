import UIKit
import ImageIO
import UniformTypeIdentifiers
import CoreImage

enum Wallpaper {
    static let fileName = "wallpaper.jpg"
    static let maxEdge = 1080
    static let maxBytes = 400_000
    static let sourceMaxEdge = 2048

    static var url: URL? {
        #if DEBUG
        if let u = debugURLOverride { return u }
        #endif
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppFlavor.appGroup)?
            .appendingPathComponent(fileName)
    }
    #if DEBUG
    nonisolated(unsafe) static var debugURLOverride: URL?
    nonisolated(unsafe) static var debugDecodes = 0
    #endif

    static func downsample(source: CGImageSource, maxPixel: Int) -> CGImage? {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // xoay theo EXIF
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
    }

    static func downsample(data: Data, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData,
                [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return downsample(source: src, maxPixel: maxPixel)
    }

    static func downsample(url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return downsample(source: src, maxPixel: maxPixel)
    }

    static func blurred(_ img: CGImage, radius: Int) -> CGImage {
        guard radius > 0 else { return img }
        let ci = CIImage(cgImage: img).clampedToExtent()
            .applyingGaussianBlur(sigma: Double(radius))
            .cropped(to: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        return CIContext(options: [.useSoftwareRenderer: false])
            .createCGImage(ci, from: ci.extent) ?? img
    }

    static func encodeJPEG(_ img: CGImage, maxBytes: Int = maxBytes) -> Data? {
        var out: Data?
        for q in stride(from: 0.8, through: 0.4, by: -0.1) {
            let data = NSMutableData()
            guard let dst = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(dst, img, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
            guard CGImageDestinationFinalize(dst) else { return nil }
            out = data as Data
            if data.length <= maxBytes { break }
        }
        return out
    }

    static func prepare(original: Data, blur: Int) -> Data? {
        guard let small = downsample(data: original, maxPixel: maxEdge) else { return nil }
        return encodeJPEG(blurred(small, radius: blur))
    }

    static func encodeSource(_ img: CGImage) -> Data? {
        encodeJPEG(img, maxBytes: 1_500_000)
    }

    static func render(source: CGImage, crop: WallpaperCrop?, blur: Int) -> CGImage? {
        var rect = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        if let crop { rect = crop.pixelRect(imageWidth: source.width, imageHeight: source.height) }
        let k = min(1, CGFloat(maxEdge) / max(rect.width, rect.height))
        let w = max(Int((rect.width * k).rounded()), 1), h = max(Int((rect.height * k).rounded()), 1)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
                                      | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        let kx = CGFloat(w) / rect.width, ky = CGFloat(h) / rect.height
        ctx.draw(source, in: CGRect(x: -rect.minX * kx, y: -(CGFloat(source.height) - rect.maxY) * ky,
                                    width: CGFloat(source.width) * kx, height: CGFloat(source.height) * ky))
        guard let cut = ctx.makeImage() else { return nil }
        return blurred(cut, radius: blur)
    }

    static func prepare(source: CGImage, crop: WallpaperCrop?, blur: Int) -> Data? {
        render(source: source, crop: crop, blur: blur).flatMap { encodeJPEG($0) }
    }

    static let suggestionStrip: CGFloat = 34

    static func openStrip(width: CGFloat, pad: Bool, landscape: Bool, stock: Bool,
                          barHeight: SuggestionBarHeight = .defaultValue) -> CGFloat {
        let base = stock
            ? (KeyGeometry.StockSize.openStrip(width: width, landscape: landscape) ?? suggestionStrip)
            : suggestionStrip
        return base + barHeight.delta(landscape: !pad && landscape)
    }

    static func keyboardSize(screenSize: CGSize, pad: Bool, landscape: Bool, rowHeightAdjust: Int,
                             numberRow: Bool, suggestions: Bool, raise: Int = 0,
                             numberRowFullHeight: Bool = false,
                             barHeight: SuggestionBarHeight = .defaultValue) -> CGSize {
        let width = landscape ? max(screenSize.width, screenSize.height) : min(screenSize.width, screenSize.height)
        let base: CGFloat = pad ? (landscape ? 300 : 240) : (landscape ? 162 : KeyGeometry.phonePortraitBase)
        let spec = KeyGeometry.rowSpec(pad: pad, landscape: landscape, unfolded: false, width: width,
                                       base: base, adjust: CGFloat(rowHeightAdjust))
        let strip = openStrip(width: width, pad: pad, landscape: landscape, stock: spec.stock, barHeight: barHeight)
        return CGSize(width: width, height: spec.keyArea(numberRow: numberRow, fullHeight: numberRowFullHeight) + (suggestions ? strip : 0)
                          + CGFloat(KeyGeometry.RowAdjust.clampRaise(raise)))
    }

    static func aspect(_ size: CGSize) -> Double {
        size.width > 0 && size.height > 0 ? Double(size.width / size.height) : 1.4
    }

    static func displayMaxPixel(viewSize: CGSize, scale: CGFloat, imageAspect: CGFloat) -> Int {
        guard viewSize.width > 0, viewSize.height > 0, imageAspect > 0 else { return maxEdge }
        let w = viewSize.width * scale, h = viewSize.height * scale
        let needW = max(w, h * imageAspect)          // bề ngang ảnh cần
        let needH = needW / imageAspect
        return min(maxEdge, Int(ceil(max(needW, needH))))
    }

    static let queue = DispatchQueue(label: "keyk.wallpaper", qos: .userInitiated)
    nonisolated(unsafe) private static var cache: (key: String, image: UIImage)?

    static func loadForKeyboard(version: Double, viewSize: CGSize, scale: CGFloat,
                                stillWanted: () -> Bool = { true }) -> UIImage? {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { cache = nil; return nil }
        guard let src = CGImageSourceCreateWithURL(url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        var aspect: CGFloat = 1
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let pw = props[kCGImagePropertyPixelWidth] as? CGFloat,
           let ph = props[kCGImagePropertyPixelHeight] as? CGFloat, ph > 0 {
            aspect = pw / ph
        }
        let px = displayMaxPixel(viewSize: viewSize, scale: scale, imageAspect: aspect)
        let target = CGSize(width: (viewSize.width * scale).rounded(), height: (viewSize.height * scale).rounded())
        let key = "\(version)|\(px)|\(Int(target.width))x\(Int(target.height))"
        if let c = cache, c.key == key { return c.image }
        guard stillWanted() else { return nil }
        cache = nil                     // nhả ảnh cũ TRƯỚC khi giải ảnh mới
        #if DEBUG
        debugDecodes += 1
        #endif
        guard let full = downsample(source: src, maxPixel: px) else { return nil }
        let cg = aspectFillCrop(full, to: target) ?? full
        let img = UIImage(cgImage: cg, scale: scale, orientation: .up)
        cache = (key, img)
        return img
    }

    static func aspectFillCrop(_ img: CGImage, to size: CGSize) -> CGImage? {
        guard size.width >= 1, size.height >= 1, img.width > 0, img.height > 0 else { return nil }
        var k = max(size.width / CGFloat(img.width), size.height / CGFloat(img.height))
        var target = size
        if k > 1 { target = CGSize(width: size.width / k, height: size.height / k); k = 1 }
        let w = max(Int(target.width.rounded()), 1), h = max(Int(target.height.rounded()), 1)
        if img.width == w, img.height == h { return nil }
        let dw = CGFloat(img.width) * k, dh = CGFloat(img.height) * k
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
                                      | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: (CGFloat(w) - dw) / 2, y: (CGFloat(h) - dh) / 2, width: dw, height: dh))
        return ctx.makeImage()
    }

    static func dropCache() { cache = nil }
    static var hasCache: Bool { cache != nil }

    static func decodeScale(screenScale: CGFloat) -> CGFloat { min(screenScale, 2) }
}

final class SizedDecodeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0

    func next() -> Int {
        lock.lock(); defer { lock.unlock() }
        current += 1
        return current
    }
    func cancel() { _ = next() }
    func isCurrent(_ ticket: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return ticket == current
    }

    enum Verdict: Equatable {
        case apply
        case stale
        case resized
    }
    func verdict(_ ticket: Int, requested: CGSize, current size: CGSize) -> Verdict {
        guard isCurrent(ticket) else { return .stale }
        return requested == size ? .apply : .resized
    }

    static func isInterim(viewHeight: CGFloat, expected: CGFloat) -> Bool {
        expected > 0 && abs(viewHeight - expected) > 1
    }
    static let settleDelay: TimeInterval = 0.2
}

struct WallpaperCrop: Equatable {
    var x: Double, y: Double, w: Double, h: Double
    static let maxZoom: Double = 5

    init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }

    init(pixelRect r: CGRect, imageWidth iw: Int, imageHeight ih: Int) {
        let W = Double(max(iw, 1)), H = Double(max(ih, 1))
        self.init(x: Double(r.minX) / W, y: Double(r.minY) / H, w: Double(r.width) / W, h: Double(r.height) / H)
    }

    static func cover(imageWidth iw: Int, imageHeight ih: Int, frameAspect a: Double) -> WallpaperCrop {
        make(imageWidth: iw, imageHeight: ih, frameAspect: a, zoom: 1, centerX: 0.5, centerY: 0.5)
    }

    static func make(imageWidth iw: Int, imageHeight ih: Int, frameAspect a: Double,
                     zoom: Double, centerX: Double, centerY: Double) -> WallpaperCrop {
        let W = Double(max(iw, 1)), H = Double(max(ih, 1))
        let aspect = a > 0 && a.isFinite ? a : 1
        var cw = W, ch = W / aspect           // phủ: chạm hai mép trái-phải…
        if ch > H { ch = H; cw = H * aspect } // …hoặc trên-dưới
        let z = min(max(zoom.isFinite ? zoom : 1, 1), maxZoom)
        let w = cw / z / W, h = ch / z / H
        let cx = min(max(centerX.isFinite ? centerX : 0.5, w / 2), 1 - w / 2)
        let cy = min(max(centerY.isFinite ? centerY : 0.5, h / 2), 1 - h / 2)
        return WallpaperCrop(x: cx - w / 2, y: cy - h / 2, w: w, h: h)
    }

    var centerX: Double { x + w / 2 }
    var centerY: Double { y + h / 2 }

    func aspect(imageWidth iw: Int, imageHeight ih: Int) -> Double {
        (w * Double(iw)) / max(h * Double(ih), 1e-9)
    }

    func zoom(imageWidth iw: Int, imageHeight ih: Int) -> Double {
        let c = Self.cover(imageWidth: iw, imageHeight: ih, frameAspect: aspect(imageWidth: iw, imageHeight: ih))
        return w > 0 ? max(1, c.w / w) : 1
    }

    func refit(imageWidth iw: Int, imageHeight ih: Int, frameAspect a: Double) -> WallpaperCrop {
        Self.make(imageWidth: iw, imageHeight: ih, frameAspect: a, zoom: zoom(imageWidth: iw, imageHeight: ih),
                  centerX: centerX, centerY: centerY)
    }

    func landscape(imageWidth iw: Int, imageHeight ih: Int, aspect a: Double) -> WallpaperCrop {
        let pw = w * Double(iw), ph = h * Double(ih)
        guard pw > 0, ph > 0, a > 0, iw > 0, ih > 0 else { return self }
        var lw = pw, lh = pw / a
        if lh > ph { lh = ph; lw = ph * a }
        let nw = lw / Double(iw), nh = lh / Double(ih)
        return WallpaperCrop(x: centerX - nw / 2, y: centerY - nh / 2, w: nw, h: nh)
    }

    func pixelRect(imageWidth iw: Int, imageHeight ih: Int) -> CGRect {
        let W = Double(iw), H = Double(ih)
        let l = min(max(Int((x * W).rounded()), 0), max(iw - 1, 0))
        let t = min(max(Int((y * H).rounded()), 0), max(ih - 1, 0))
        let r = min(max(Int(((x + w) * W).rounded()), l + 1), iw)
        let b = min(max(Int(((y + h) * H).rounded()), t + 1), ih)
        return CGRect(x: l, y: t, width: r - l, height: b - t)
    }

    var serialized: String {
        [x, y, w, h].map { String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), $0) }
            .joined(separator: ",")
    }

    init?(serialized s: String?) {
        guard let s else { return nil }
        let v = s.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard v.count == 4, v.allSatisfy({ $0.isFinite }) else { return nil }
        let eps = 1e-3
        guard v[2] > 0, v[3] > 0, v[0] >= -eps, v[1] >= -eps,
              v[0] + v[2] <= 1 + eps, v[1] + v[3] <= 1 + eps else { return nil }
        let x = max(0, v[0]), y = max(0, v[1])
        self.init(x: x, y: y, w: min(v[2], 1 - x), h: min(v[3], 1 - y))
    }
}
