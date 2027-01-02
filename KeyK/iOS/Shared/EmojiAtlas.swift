import CoreGraphics
import Foundation
import ImageIO
import UIKit

enum EmojiAtlas {
    static let appGroup = AppFlavor.appGroup
    static let format = 1
    static let cols = 8
    static let rowsPerPage = 4

    nonisolated(unsafe) static var rootOverride: URL?

    static var defaultRoot: URL? {
        if let rootOverride { return rootOverride }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("EmojiAtlas", isDirectory: true)
    }

    static func pointSize(pad: Bool) -> CGFloat { pad ? 52 : 34 }

    static func slotPx(pointSize: CGFloat, scale: CGFloat) -> Int { Int((pointSize * scale).rounded(.up)) }

    static var osBuild: String { ProcessInfo.processInfo.operatingSystemVersionString }

    static func expectedKey(scale: CGFloat, pad: Bool) -> EmojiAtlasManifest.Key {
        EmojiAtlasManifest.Key(format: format, os: osBuild, scale: Double(scale),
                               pointSize: Double(pointSize(pad: pad)), dataHash: EmojiData.dataHash)
    }

    static func loadForKeyboard(scale: CGFloat, pad: Bool) -> EmojiAtlasStore? {
        guard let root = defaultRoot else { return nil }
        return EmojiAtlasStore.load(root: root, expected: expectedKey(scale: scale, pad: pad))
    }
}

struct EmojiAtlasManifest: Codable, Equatable {
    struct Key: Equatable {
        var format: Int
        var os: String
        var scale: Double
        var pointSize: Double
        var dataHash: String
    }

    var format: Int
    var os: String
    var scale: Double
    var pointSize: Double
    var dataHash: String
    var slotPx: Int
    var cols: Int
    var pageFiles: [String]
    var pageRows: [Int]
    var count: Int

    var key: Key { Key(format: format, os: os, scale: scale, pointSize: pointSize, dataHash: dataHash) }

    static func staleReason(_ m: EmojiAtlasManifest?, expected k: Key) -> String? {
        guard let m else { return "missing" }
        if m.format != k.format { return "format" }
        if m.os != k.os { return "os" }
        if m.scale != k.scale { return "scale" }
        if m.pointSize != k.pointSize { return "size" }
        if m.dataHash != k.dataHash { return "data" }
        if m.pageFiles.count != m.pageRows.count || m.slotPx <= 0 || m.cols <= 0 { return "corrupt" }
        return nil
    }

    static func read(buildDir: URL) -> EmojiAtlasManifest? {
        guard let d = try? Data(contentsOf: buildDir.appendingPathComponent("manifest.json")) else { return nil }
        return try? JSONDecoder().decode(EmojiAtlasManifest.self, from: d)
    }

    static func currentBuildDir(root: URL) -> URL? {
        guard let s = try? String(contentsOf: root.appendingPathComponent("current"), encoding: .utf8)
        else { return nil }
        let name = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { return nil }
        return root.appendingPathComponent(name, isDirectory: true)
    }
}

struct EmojiAtlasIndex {
    struct Entry { let emoji: String; let page: Int; let slot: Int }

    static func encode(_ entries: [Entry]) -> Data {
        var seen = Set<String>()
        let uniq = entries.filter { seen.insert($0.emoji).inserted }
        let sorted = uniq.map { (Array($0.emoji.utf8), $0.page, $0.slot) }
            .sorted { $0.0.lexicographicallyPrecedes($1.0) }
        var d = Data("VTA1".utf8)
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        u32(sorted.count)
        var off = 0
        for e in sorted { u32(off); off += e.0.count }
        u32(off)
        for e in sorted { u16(e.1); u16(e.2) }
        for e in sorted { d.append(contentsOf: e.0) }
        return d
    }

    let data: Data
    let count: Int
    private let offBase = 8
    private var locBase: Int { offBase + (count + 1) * 4 }
    private var strBase: Int { locBase + count * 4 }

    init?(data: Data) {
        guard data.count >= 12, data.prefix(4).elementsEqual("VTA1".utf8) else { return nil }
        self.data = data
        count = Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
        let need = 8 + (count + 1) * 4 + count * 4
        guard data.count >= need else { return nil }
        let strLen = Int(UInt32(littleEndian: data.withUnsafeBytes {
            $0.loadUnaligned(fromByteOffset: 8 + count * 4, as: UInt32.self) }))
        guard data.count == need + strLen else { return nil }
    }

    func locate(_ emoji: String) -> (page: Int, slot: Int)? {
        var key = emoji
        return key.withUTF8 { q -> (Int, Int)? in
            data.withUnsafeBytes { raw -> (Int, Int)? in
                func u32(_ o: Int) -> Int { Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: o, as: UInt32.self))) }
                func u16(_ o: Int) -> Int { Int(UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: o, as: UInt16.self))) }
                let sb = strBase
                var lo = 0, hi = count - 1
                while lo <= hi {
                    let mid = (lo + hi) / 2
                    let s = sb + u32(offBase + mid * 4), e = sb + u32(offBase + mid * 4 + 4)
                    let n = min(e - s, q.count)
                    var c = n > 0 ? memcmp(raw.baseAddress! + s, q.baseAddress!, n) : 0
                    if c == 0 { c = Int32(clamping: (e - s) - q.count) }
                    if c == 0 { return (u16(locBase + mid * 4), u16(locBase + mid * 4 + 2)) }
                    if c < 0 { lo = mid + 1 } else { hi = mid - 1 }
                }
                return nil
            }
        }
    }
}

final class EmojiAtlasStore {
    nonisolated(unsafe) private(set) static var current: EmojiAtlasStore?

    static func load(root: URL, expected: EmojiAtlasManifest.Key) -> EmojiAtlasStore? {
        if let c = current, c.manifest.key == expected, c.root == root { return c }
        current = EmojiAtlasStore(root: root, expected: expected)
        return current
    }

    static func release() {
        current?.dropPages()
        current = nil
    }

    let root: URL
    let dir: URL
    let manifest: EmojiAtlasManifest
    private let index: EmojiAtlasIndex
    static let maxPages = 4
    var prefetchAdjacent = true
    private var inflight = Set<Int>()
    private var pages: [(page: Int, image: CGImage)] = []
    private(set) var pageDecodes = 0

    init?(root: URL, expected: EmojiAtlasManifest.Key) {
        guard let dir = EmojiAtlasManifest.currentBuildDir(root: root),
              let m = EmojiAtlasManifest.read(buildDir: dir),
              EmojiAtlasManifest.staleReason(m, expected: expected) == nil,
              let d = try? Data(contentsOf: dir.appendingPathComponent("index.bin"), options: .alwaysMapped),
              let idx = EmojiAtlasIndex(data: d)
        else { return nil }
        self.root = root
        self.dir = dir
        manifest = m
        index = idx
    }

    var scale: CGFloat { CGFloat(manifest.scale) }
    var pointSize: CGFloat { CGFloat(manifest.pointSize) }
    var sidePoints: CGFloat { CGFloat(manifest.slotPx) / scale }
    func side(forFont f: CGFloat) -> CGFloat { sidePoints * f / pointSize }

    func contains(_ e: String) -> Bool { index.locate(e) != nil }

    func tile(_ e: String) -> CGImage? {
        guard let loc = index.locate(e), let page = pageImage(loc.page) else { return nil }
        return copyTile(page, slot: loc.slot, px: manifest.slotPx)
    }

    private func copyTile(_ page: CGImage, slot: Int, px: Int) -> CGImage? {
        let s = manifest.slotPx
        let r = CGRect(x: (slot % manifest.cols) * s, y: (slot / manifest.cols) * s, width: s, height: s)
        guard px > 0, let crop = page.cropping(to: r),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: page.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(crop, in: CGRect(x: 0, y: 0, width: px, height: px))
        return ctx.makeImage()
    }

    func renderTiles(_ emojis: [String], px: Int) -> [String: CGImage] {
        var byPage: [Int: [(String, Int)]] = [:]
        for e in emojis {
            if let loc = index.locate(e) { byPage[loc.page, default: []].append((e, loc.slot)) }
        }
        var out: [String: CGImage] = [:]
        for (p, items) in byPage.sorted(by: { $0.key < $1.key }) where p >= 0 && p < manifest.pageFiles.count {
            autoreleasepool {
                guard let page = Self.decode(dir.appendingPathComponent(manifest.pageFiles[p])) else { return }
                for (e, slot) in items { out[e] = copyTile(page, slot: slot, px: px) }
            }
        }
        return out
    }

    func tileImage(_ e: String) -> UIImage? {
        tile(e).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    func pageImage(_ p: Int) -> CGImage? {
        if let i = pages.firstIndex(where: { $0.page == p }) {
            let hit = pages.remove(at: i)
            pages.append(hit)
            return hit.image
        }
        guard p >= 0, p < manifest.pageFiles.count,
              let img = Self.decode(dir.appendingPathComponent(manifest.pageFiles[p])) else { return nil }
        pageDecodes += 1
        insert(p, img)
        if prefetchAdjacent { prefetch(p + 1); prefetch(p - 1) }
        return img
    }

    private func insert(_ p: Int, _ img: CGImage) {
        pages.removeAll { $0.page == p }
        pages.append((p, img))
        if pages.count > Self.maxPages { pages.removeFirst(pages.count - Self.maxPages) }
    }

    private func prefetch(_ p: Int) {
        guard p >= 0, p < manifest.pageFiles.count, !inflight.contains(p),
              !pages.contains(where: { $0.page == p }) else { return }
        inflight.insert(p)
        let url = dir.appendingPathComponent(manifest.pageFiles[p])
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let img = Self.decode(url)
            DispatchQueue.main.async {
                guard let self, self.inflight.remove(p) != nil, let img else { return }
                self.pageDecodes += 1
                if !self.pages.contains(where: { $0.page == p }), self.pages.count < Self.maxPages {
                    self.pages.insert((p, img), at: 0)
                } else if !self.pages.contains(where: { $0.page == p }) {
                    self.pages[0] = (p, img)
                }
            }
        }
    }

    static func decode(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    func dropPages() { pages.removeAll(); inflight.removeAll() }
    var cachedPageCount: Int { pages.count }
}
