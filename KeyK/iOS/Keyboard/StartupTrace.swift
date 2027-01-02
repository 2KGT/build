import Foundation
import os
import QuartzCore
import UIKit
import CryptoKit

enum StartupTrace {
    static let signposter = OSSignposter(subsystem: "com.vstar.keyk.keyboard", category: "startup")

    @inline(__always)
    static func span<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        #if DEBUG
        guard recording != nil || signposter.isEnabled else { return try body() }
        let t0 = CACurrentMediaTime()
        let state = signposter.beginInterval(name)
        defer {
            signposter.endInterval(name, state)
            add("\(name)", (CACurrentMediaTime() - t0) * 1000)
        }
        return try body()
        #else
        guard signposter.isEnabled else { return try body() }
        let state = signposter.beginInterval(name)
        defer { signposter.endInterval(name, state) }
        return try body()
        #endif
    }

    static func event(_ name: StaticString) {
        if signposter.isEnabled { signposter.emitEvent(name) }
        #if DEBUG
        if recording != nil { add("\(name)#", 0) }
        #endif
    }

    #if DEBUG
    nonisolated(unsafe) static var recording: [String: Double]?
    nonisolated(unsafe) static var counts: [String: Int] = [:]
    private static func add(_ name: String, _ ms: Double) {
        guard Thread.isMainThread, recording != nil else { return }
        recording![name, default: 0] += ms
        counts[name, default: 0] += 1
    }
    static func reset() { recording = [:]; counts = [:] }
    #endif
}

enum FrameTrace {
    static let signposter = OSSignposter(logHandle: OSLog(subsystem: "com.vstar.keyk.keyboard",
                                                          category: .dynamicTracing))
    @inline(__always) static var isEnabled: Bool { signposter.isEnabled }

    nonisolated(unsafe) private static var open: [(name: StaticString, state: OSSignpostIntervalState)] = []
    nonisolated(unsafe) private static var observer: CFRunLoopObserver?

    @inline(__always)
    static func untilCommit(_ name: StaticString) {
        guard signposter.isEnabled else { return }
        endAtCommit(name, signposter.beginInterval(name, id: signposter.makeSignpostID()))
    }

    static func endAtCommit(_ name: StaticString, _ state: OSSignpostIntervalState) {
        open.append((name, state))
        guard observer == nil else { return }
        let o = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue,
            false, PostFrameWork.observerOrder) { _, _ in committed() }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
        observer = o
    }

    private static func committed() {
        if let o = observer { CFRunLoopObserverInvalidate(o); observer = nil }
        let done = open
        open = []
        for (name, state) in done { signposter.endInterval(name, state) }
    }

    @inline(__always)
    static func event(_ name: StaticString) {
        if signposter.isEnabled { signposter.emitEvent(name) }
    }

    nonisolated(unsafe) static var controllersCreated = 0
}

final class PostFrameWork {
    private var pending: [() -> Void] = []
    private var observer: CFRunLoopObserver?
    private var dispatched = false
    private(set) var generation = 0
    var isPending: Bool { !pending.isEmpty }

    static let observerOrder: CFIndex = 2_000_001

    deinit { if let o = observer { CFRunLoopObserverInvalidate(o) } }

    func schedule(_ work: @escaping () -> Void) {
        pending.append(work)
        guard observer == nil, !dispatched else { return }
        let o = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue,
            false, Self.observerOrder) { [weak self] _, _ in self?.frameCommitted() }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
        observer = o
    }

    private func frameCommitted() {
        removeObserver()
        guard !pending.isEmpty, !dispatched else { return }
        dispatched = true
        let gen = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == gen else { return }
            self.flush()
        }
    }

    func flush() {
        removeObserver()
        dispatched = false
        generation += 1
        let w = pending
        pending = []
        StartupTrace.span("postFrame") { w.forEach { $0() } }
    }

    func cancel() {
        removeObserver()
        dispatched = false
        generation += 1
        pending = []
    }

    private func removeObserver() {
        if let o = observer { CFRunLoopObserverInvalidate(o); observer = nil }
    }
}

enum StartupPrewarm {
    private static let once: Void = {
        DispatchQueue.global(qos: .userInteractive).async { run() }
    }()
    static func start() { _ = once }

    static let symbols = ["shift", "shift.fill", "capslock.fill", "delete.left", "delete.left.fill",
                          "globe", "face.smiling", "return.left", "arrow.right", "line.3.horizontal",
                          "keyboard.onehanded.left", "keyboard.onehanded.right", "doc.on.clipboard"]

    static func run() {
        StartupTrace.signposter.withIntervalSignpost("prewarm") {
            for s in symbols { _ = UIImage(systemName: s) }
            let design = UIFontDescriptor.SystemDesign(rawValue: "NSCTFontUIFontDesignCompact")
            for size in [CGFloat(16), 17, 22, 25] {
                let f = UIFont.systemFont(ofSize: size)
                if let d = f.fontDescriptor.withDesign(design) { _ = UIFont(descriptor: d, size: size) }
            }
            _ = UIFont.systemFont(ofSize: 14, weight: .regular)
            _ = UIImage(named: "SpaceLogo")
        }
    }
}

enum KeySnapshot {
    static let compiledOn = true
    static let disableKey = "keySnapshotOff"
    static let captureDelay: TimeInterval = 1.2
    static let maxPixels = 4_000_000
    static let schema = "ks1"

    #if DEBUG
    nonisolated(unsafe) static var debugEnabled: Bool?
    nonisolated(unsafe) static var debugVoiceOver: Bool?
    #endif

    static var featureOn: Bool {
        guard compiledOn else { return false }
        #if DEBUG
        if let e = debugEnabled { return e }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return false }
        #endif
        return true
    }

    static var voiceOverRunning: Bool {
        #if DEBUG
        if let v = debugVoiceOver { return v }
        #endif
        return UIAccessibility.isVoiceOverRunning
    }

    static let buildVersion: String = {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] ?? "?")(\(i?["CFBundleVersion"] ?? "?"))"
    }()

    struct Entry: Equatable {
        let hash: String
        let frame: String
        let pixelWidth: Int
        let pixelHeight: Int
        var byteCount: Int { pixelWidth * pixelHeight * 4 }
        var fileName: String { "keysnap-\(hash)-\(frame)-\(pixelWidth)x\(pixelHeight).bgra" }

        static func parse(_ name: String) -> Entry? {
            guard name.hasPrefix("keysnap-"), name.hasSuffix(".bgra") else { return nil }
            let core = name.dropFirst("keysnap-".count).dropLast(".bgra".count)
            let p = core.split(separator: "-", omittingEmptySubsequences: false)
            guard p.count == 3, isHex(p[0]), isHex(p[1]) else { return nil }
            let wh = p[2].split(separator: "x", omittingEmptySubsequences: false)
            guard wh.count == 2, let w = Int(wh[0]), let h = Int(wh[1]), w > 0, h > 0,
                  w * h <= KeySnapshot.maxPixels else { return nil }
            return Entry(hash: String(p[0]), frame: String(p[1]), pixelWidth: w, pixelHeight: h)
        }
        private static func isHex(_ s: Substring) -> Bool {
            !s.isEmpty && s.allSatisfy { $0.isHexDigit && !$0.isUppercase }
        }
    }

    static func themeAllows(keyMotion: String?, keyShape: String?, floatActive: Bool, keyFrameOverlays: Bool) -> Bool {
        keyMotion == nil && keyShape != GlassKeys.shape && !floatActive && !keyFrameOverlays
    }

    static let paletteFieldCount = 26

    static func rgbaKey(_ c: RGBA?) -> String { c.map { "\($0.r),\($0.g),\($0.b),\($0.a)" } ?? "-" }

    static func paletteKey(_ p: KeyboardPalette) -> String {
        func b(_ v: Bool) -> String { v ? "1" : "0" }
        return [rgbaKey(p.background), rgbaKey(p.background2), rgbaKey(p.keyFill), rgbaKey(p.specialFill),
                rgbaKey(p.ink), rgbaKey(p.trail), rgbaKey(p.barInk), rgbaKey(p.balloon), rgbaKey(p.accent),
                rgbaKey(p.accentInk), rgbaKey(p.keyBorder), b(p.isDark), rgbaKey(p.keyLabel), "\(p.surfaceAlpha)",
                b(p.keyLabelPinned), p.surfaceDark.map(b) ?? "-", rgbaKey(p.functionFill), rgbaKey(p.functionInk),
                p.decoration == nil ? "-" : "deco", b(p.rainbowBorder), b(p.auroraBorder), b(p.hueFlow),
                b(p.spaceSoundhole), p.cornerGlyph ?? "-",
                p.auroraColors.map { $0.map { String($0) }.joined(separator: ".") } ?? "-",
                b(p.accentShift)].joined(separator: "|")
    }

    static func digest(_ parts: [String], length: Int = 32) -> String {
        let d = SHA256.hash(data: Data(parts.joined(separator: "\u{1F}").utf8))
        return String(d.map { String(format: "%02x", $0) }.joined().prefix(length))
    }

    static func frameKey(exact: CGRect, scale: CGFloat) -> String {
        func q(_ v: CGFloat) -> Int { Int((v * scale * 64).rounded()) }
        func frac(_ v: CGFloat) -> Int { let p = v * scale; return Int(((p - p.rounded(.down)) * 64).rounded()) }
        return digest(["\(q(exact.width))", "\(q(exact.height))", "\(frac(exact.minX))", "\(frac(exact.minY))",
                       "\(scale)"], length: 16)
    }

    static func pixelSize(_ size: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
    }

    enum Use: Equatable {
        case build
        case pending
        case show(Entry)
    }

    static func decide(enabled: Bool, voiceOver: Bool, eligible: Bool, stored: Entry?,
                       hash: String, frame: String?, pixelSize: (width: Int, height: Int)? = nil) -> Use {
        guard enabled, !voiceOver, eligible, let s = stored, s.hash == hash else { return .build }
        guard let frame else { return .pending }
        guard s.frame == frame else { return .build }
        if let p = pixelSize, p.width != s.pixelWidth || p.height != s.pixelHeight { return .build }
        return .show(s)
    }

    static func shouldCapture(enabled: Bool, voiceOver: Bool, eligible: Bool, interacted: Bool,
                              showing: Bool, keysBuilt: Bool, unstable: Bool,
                              stored: Entry?, entry: Entry) -> Bool {
        enabled && !voiceOver && eligible && !interacted && !showing && keysBuilt && !unstable
            && entry.pixelWidth * entry.pixelHeight <= maxPixels && stored != entry
    }

    enum Store {
        static let queue = DispatchQueue(label: "com.vstar.keyk.keysnap", qos: .utility)
        #if DEBUG
        nonisolated(unsafe) static var debugDirectory: URL?
        #endif
        static var directory: URL? {
            #if DEBUG
            if let d = debugDirectory { return d }
            #endif
            return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("KeySnapshot", isDirectory: true)
        }
        nonisolated(unsafe) private static var listed = false
        nonisolated(unsafe) private static var entry: Entry?
        nonisolated(unsafe) private(set) static var saving = false

        static func current() -> Entry? {
            if !listed {
                listed = true
                entry = directory.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) }?
                    .compactMap(Entry.parse).first
            }
            return entry
        }

        static func resetListing() { listed = false; entry = nil }

        static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
                                             | CGBitmapInfo.byteOrder32Little.rawValue)

        static func load(_ e: Entry) -> (image: CGImage, outlines: [Outline])? {
            guard let dir = directory,
                  let data = try? NSData(contentsOf: dir.appendingPathComponent(e.fileName), options: .alwaysMapped),
                  data.length >= e.byteCount,
                  let outlines = decodeOutlines(data, from: e.byteCount),
                  let provider = CGDataProvider(data: data as CFData),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let image = CGImage(width: e.pixelWidth, height: e.pixelHeight, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: e.pixelWidth * 4, space: space, bitmapInfo: bitmapInfo,
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { entry = nil; return nil }   // tệp mất / hỏng ⇒ coi như chưa có
            return (image, outlines)
        }

        struct Outline: Equatable {
            var rect: CGRect
            var radius: CGFloat
        }

        static func encodeOutlines(_ o: [Outline]) -> Data {
            var f: [Float32] = [Float32(o.count)]
            for k in o { f += [Float32(k.rect.minX), Float32(k.rect.minY), Float32(k.rect.width),
                               Float32(k.rect.height), Float32(k.radius)] }
            return f.withUnsafeBufferPointer { Data(buffer: $0) }
        }

        static func decodeOutlines(_ d: NSData, from offset: Int) -> [Outline]? {
            let tail = d.length - offset
            if tail == 0 { return [] }
            guard tail >= 4, tail % 4 == 0 else { return nil }
            var f = [Float32](repeating: 0, count: tail / 4)
            f.withUnsafeMutableBytes { d.getBytes($0.baseAddress!, range: NSRange(location: offset, length: tail)) }
            let n = Int(f[0])
            guard n >= 0, f.count == 1 + 5 * n else { return nil }
            return (0..<n).map { i in
                let b = 1 + 5 * i
                return Outline(rect: CGRect(x: CGFloat(f[b]), y: CGFloat(f[b + 1]), width: CGFloat(f[b + 2]),
                                            height: CGFloat(f[b + 3])), radius: CGFloat(f[b + 4]))
            }
        }

        static func makeContext(_ e: Entry) -> CGContext? {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CGContext(data: nil, width: e.pixelWidth, height: e.pixelHeight, bitsPerComponent: 8,
                             bytesPerRow: e.pixelWidth * 4, space: space, bitmapInfo: bitmapInfo.rawValue)
        }

        static func save(_ e: Entry, context: CGContext, outlines: [Outline] = [], done: (() -> Void)? = nil) {
            guard !saving, let dir = directory, context.bytesPerRow == e.pixelWidth * 4,
                  context.height == e.pixelHeight else { return }
            saving = true
            queue.async {
                var ok = false
                if let p = context.data {
                    let fm = FileManager.default
                    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    let tmp = dir.appendingPathComponent(".keysnap-tmp")
                    fm.createFile(atPath: tmp.path, contents: nil)
                    if let h = try? FileHandle(forWritingTo: tmp) {
                        let written: Void? = try? {
                            try h.write(contentsOf: Data(bytesNoCopy: p, count: e.byteCount, deallocator: .none))
                            try h.write(contentsOf: encodeOutlines(outlines))
                            try h.close()
                        }()
                        if written != nil {
                            ok = rename(tmp.path, dir.appendingPathComponent(e.fileName).path) == 0
                        }
                    }
                    if !ok { try? fm.removeItem(at: tmp) }
                    if ok {
                        for n in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where n != e.fileName {
                            try? fm.removeItem(at: dir.appendingPathComponent(n))
                        }
                    }
                }
                withExtendedLifetime(context) {}
                DispatchQueue.main.async {
                    saving = false
                    if ok { listed = true; entry = e }
                    done?()
                }
            }
        }

        static func clear() {
            if let dir = directory { try? FileManager.default.removeItem(at: dir) }
            listed = true; entry = nil
        }
    }
}
