import UIKit

enum TunnelFx {
    static let pool = 16
    static let ringsPerLevel = [2, 3, 4, 5]
    static let durations = [1.15, 1.05, 0.97, 0.9]
    static let stagger = 0.12
    static let lineWidth = 1.2
    static let glowWidth = 4.0
    static let glowAlpha = 0.22
    static let peakAlpha = 0.85
    static let fadeIn = 0.12
    static let fadeOut = 0.3
    static let inset = 2.0
    static let maxCorner = 22.0
    static let colors: [UInt32] = [0xB48CFF, 0x5EEAD4]

    static func level(_ l: Int) -> Int { Swift.min(Swift.max(l, 0), 3) }
    static func rings(level l: Int) -> Int { ringsPerLevel[level(l)] }
    static func duration(level l: Int) -> Double { durations[level(l)] }
    static func delay(ring i: Int) -> Double { Double(Swift.max(i, 0)) * stagger }
    static func scale(_ u: Double) -> Double {
        let k = Swift.min(Swift.max(u, 0), 1)
        return 1 - k * k
    }
    static func alpha(_ u: Double) -> Double {
        guard u >= 0, u < 1 else { return 0 }
        return peakAlpha * Swift.min(1, u / fadeIn, (1 - u) / fadeOut)
    }
    static func vanish(key: (x: Double, y: Double, w: Double, h: Double)?,
                       bounds b: (x: Double, y: Double, w: Double, h: Double)) -> (x: Double, y: Double) {
        if let k = key, k.w > 0, k.h > 0 { return (k.x + k.w / 2, k.y + k.h / 2) }
        return (b.x + b.w / 2, b.y + b.h / 2)
    }
    static func center(_ c: (x: Double, y: Double), vanish v: (x: Double, y: Double), _ u: Double) -> (x: Double, y: Double) {
        let s = scale(u)
        return (v.x + (c.x - v.x) * s, v.y + (c.y - v.y) * s)
    }
    static func corner(width w: Double, height h: Double) -> Double { Swift.min(maxCorner, Swift.min(w, h) * 0.12) }
    static let samples = 12
    static func uiColor(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

enum FloatFx {
    static let maxOffset = 4.0
    static let maxRotation = 2.0 * Double.pi / 180
    static let idle = 2.0
    static let settle = 0.8

    struct Params: Equatable {
        var ax: Double, ay: Double, rot: Double
        var px: Double, py: Double, pr: Double
    }

    static func params(_ i: Int) -> Params {
        var st = mix(i &* 131 &+ 17)
        func next() -> Double { st = fxStep(st); return fxValue(st) }
        let a = next(), b = next(), c = next(), d = next(), e = next(), f = next(), g = next()
        let sx: Double = g < 0.5 ? -1 : 1
        let sy: Double = (Int(g * 1000) % 2 == 0) ? 1 : -1
        let sr: Double = (Int(g * 1000) / 2 % 2 == 0) ? -1 : 1
        return Params(ax: sx * (1.4 + 0.8 * a), ay: sy * (1.8 + 1.0 * b),
                      rot: sr * (0.8 + 0.8 * c) * Double.pi / 180,
                      px: 3.2 + 1.6 * d, py: 3.0 + 1.6 * e, pr: 3.6 + 1.4 * f)
    }

    static func mix(_ i: Int) -> UInt32 {
        var h = UInt32(truncatingIfNeeded: i) &* 0x9E37_79B9
        h ^= h >> 16; h = h &* 0x85EB_CA6B; h ^= h >> 13; h = h &* 0xC2B2_AE35; h ^= h >> 16
        return h
    }

    static func bob(_ i: Int, _ t: Double) -> (x: Double, y: Double, rot: Double) {
        let p = params(i), w = 2 * Double.pi
        return (p.ax * sin(w * t / p.px), p.ay * sin(w * t / p.py), p.rot * sin(w * t / p.pr))
    }
    static func smooth(_ f: Double) -> Double { let k = Swift.min(Swift.max(f, 0), 1); return k * k * (3 - 2 * k) }
    static func settleFactor(_ dt: Double) -> Double { 1 - smooth(dt / settle) }
    static let samples = 24
}

struct FloatClock {
    private(set) var start: Double?
    private(set) var last = -Double.greatestFiniteMagnitude
    private(set) var settleStart: Double?
    private(set) var frozen = 0.0

    var bobbing: Bool { start != nil }
    var active: Bool { start != nil || settleStart != nil }

    @discardableResult
    mutating func poke(at t: Double) -> Bool {
        last = t
        guard start == nil else { return false }
        start = t
        return true
    }
    @discardableResult
    mutating func update(at t: Double) -> Bool {
        var began = false
        if let s = start, t - last >= FloatFx.idle {
            settleStart = t; frozen = t - s; start = nil; began = true
        }
        if let ss = settleStart, t - ss >= FloatFx.settle { settleStart = nil }
        return began
    }
    func offset(_ i: Int, at t: Double) -> (x: Double, y: Double, rot: Double) {
        var o = (x: 0.0, y: 0.0, rot: 0.0)
        if let s = start { let b = FloatFx.bob(i, t - s); o = b }
        if let ss = settleStart {
            let k = FloatFx.settleFactor(t - ss), f = FloatFx.bob(i, frozen)
            o.x += f.x * k; o.y += f.y * k; o.rot += f.rot * k
        }
        return o
    }
    mutating func stop() { start = nil; settleStart = nil }
}

enum FloatPolicy {
    static func active(effect: KeyEffect, keyMotion: String?, plus: Bool, lowPower: Bool) -> Bool {
        guard plus, !lowPower else { return false }
        return effect == .float || keyMotion == ThemeExtraIds.floatMotion
    }
}

final class TunnelRings {
    private final class Ring {
        let root = CALayer()
        let glow = CAShapeLayer()
        let core = CAShapeLayer()
    }
    private weak var host: CALayer?
    private var rings: [Ring] = []
    private var pool = KeyEffectPool(capacity: TunnelFx.pool)
    private var builtFor: CGSize = .zero
    private var outline: CGPath?
    private var seq = 0
    private var groups: [CAAnimationGroup] = []
    static let animKey = "fx.tunnel"

    init(host: CALayer) {
        self.host = host
        groups = (0...3).map(Self.makeGroup)
    }

    private static func makeGroup(_ level: Int) -> CAAnimationGroup {
        let n = TunnelFx.samples
        let us = (0...n).map { Double($0) / Double(n) }
        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = us.map { max(TunnelFx.scale($0), 0.001) }
        scale.keyTimes = us.map { NSNumber(value: $0) }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        let fu = [0, TunnelFx.fadeIn, 1 - TunnelFx.fadeOut, 0.85, 0.999]
        fade.values = fu.map { TunnelFx.alpha($0) }
        fade.keyTimes = fu.map { NSNumber(value: $0) }
        let g = CAAnimationGroup()
        g.animations = [scale, fade]
        g.duration = TunnelFx.duration(level: level)
        scale.duration = g.duration; fade.duration = g.duration
        g.fillMode = .backwards           // trễ (vòng sau) ⇒ đứng ở mép, vô hình
        g.isRemovedOnCompletion = true    // xong ⇒ gỡ: nghỉ gõ = 0 animation
        return g
    }

    func fire(key r: CGRect, bounds b: CGRect, level: Int, media: CFTimeInterval) {
        guard let host, b.width > 1, b.height > 1 else { return }
        if b.size != builtFor { rebuildOutline(b.size) }
        let v = TunnelFx.vanish(key: (Double(r.minX), Double(r.minY), Double(r.width), Double(r.height)),
                                bounds: (Double(b.minX), Double(b.minY), Double(b.width), Double(b.height)))
        let vp = CGPoint(x: v.x, y: v.y)
        let rel = CGPoint(x: b.midX - vp.x, y: b.midY - vp.y)
        let lv = TunnelFx.level(level)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in 0..<TunnelFx.rings(level: lv) {
            let slot = pool.next()
            let ring: Ring
            if slot < rings.count { ring = rings[slot] } else { ring = makeRing(host); rings.append(ring) }
            seq += 1
            let col = TunnelFx.uiColor(TunnelFx.colors[seq % TunnelFx.colors.count])
            ring.core.strokeColor = col.cgColor
            ring.glow.strokeColor = col.withAlphaComponent(CGFloat(TunnelFx.glowAlpha)).cgColor
            ring.root.position = vp
            ring.core.position = rel
            ring.glow.position = rel
            ring.root.removeAnimation(forKey: Self.animKey)
            let g = groups[lv]
            g.beginTime = ring.root.convertTime(media, from: nil) + TunnelFx.delay(ring: i)
            ring.root.add(g, forKey: Self.animKey)
            ring.root.isHidden = false
        }
        CATransaction.commit()
    }

    private func makeRing(_ host: CALayer) -> Ring {
        let r = Ring()
        r.root.bounds = .zero
        r.root.opacity = 0            // model vô hình — chỉ animation làm hiện
        r.root.isHidden = true
        for (l, w) in [(r.glow, TunnelFx.glowWidth), (r.core, TunnelFx.lineWidth)] {
            l.fillColor = nil
            l.lineWidth = CGFloat(w)
            l.path = outline
            l.bounds = .zero
            r.root.addSublayer(l)
        }
        host.addSublayer(r.root)
        return r
    }

    private func rebuildOutline(_ s: CGSize) {
        builtFor = s
        let w = Double(s.width) - 2 * TunnelFx.inset, h = Double(s.height) - 2 * TunnelFx.inset
        let c = TunnelFx.corner(width: w, height: h)
        outline = CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h),
                         cornerWidth: CGFloat(c), cornerHeight: CGFloat(c), transform: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for r in rings { r.glow.path = outline; r.core.path = outline }
        CATransaction.commit()
    }

    func halt() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for r in rings { r.root.removeAnimation(forKey: Self.animKey); r.root.isHidden = true }
        CATransaction.commit()
    }
    func remove() {
        halt()
        for r in rings { r.root.removeFromSuperlayer() }
        rings.removeAll()
    }

    #if DEBUG
    var debugRoots: [CALayer] { rings.map(\.root) }
    var debugCores: [CAShapeLayer] { rings.map(\.core) }
    var debugAnimationCount: Int { rings.reduce(0) { $0 + ($1.root.animationKeys()?.count ?? 0) } }
    #endif
}

final class KeyFloat {
    private weak var target: UIView?
    private(set) var clock = FloatClock()
    private var idleScheduled = false
    var now: () -> CFTimeInterval = { CACurrentMediaTime() }
    static let bobKeys = ["fx.float.x", "fx.float.y", "fx.float.r"]
    static let settleKey = "fx.float.settle"
    private let isKey: (UIView) -> Bool

    init(target: UIView, isKey: @escaping (UIView) -> Bool) {
        self.target = target
        self.isKey = isKey
    }

    func keyViews() -> [UIView] {
        var out: [UIView] = []
        func walk(_ v: UIView) {
            if isKey(v) { if !v.isHidden { out.append(v) } } else { v.subviews.forEach(walk) }
        }
        if let target { walk(target) }
        return out
    }

    func poke() {
        let t = now()
        let began = clock.poke(at: t)
        guard let start = clock.start else { return }
        for (i, v) in keyViews().enumerated() where began || v.layer.animation(forKey: Self.bobKeys[0]) == nil {
            attachBob(v.layer, index: i, start: start)
        }
        scheduleIdle()
    }

    private func attachBob(_ l: CALayer, index i: Int, start: CFTimeInterval) {
        let p = FloatFx.params(i)
        let n = FloatFx.samples
        func anim(_ path: String, _ amp: Double, _ period: Double) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: path)
            a.isAdditive = true
            a.values = (0...n).map { amp * sin(2 * Double.pi * Double($0) / Double(n)) }
            a.keyTimes = (0...n).map { NSNumber(value: Double($0) / Double(n)) }
            a.calculationMode = .cubic
            a.duration = period
            a.repeatCount = .infinity
            a.beginTime = l.convertTime(start, from: nil)
            a.isRemovedOnCompletion = false
            return a
        }
        l.add(anim("position.x", p.ax, p.px), forKey: Self.bobKeys[0])
        l.add(anim("position.y", p.ay, p.py), forKey: Self.bobKeys[1])
        l.add(anim("transform.rotation.z", p.rot, p.pr), forKey: Self.bobKeys[2])
    }

    private func scheduleIdle() {
        guard !idleScheduled else { return }
        idleScheduled = true
        let wait = Swift.max(0.05, FloatFx.idle - (now() - clock.last))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.idleCheck() }
    }

    func idleCheck() {
        idleScheduled = false
        let t = now()
        if clock.update(at: t) { settle(at: t) } else if clock.bobbing { scheduleIdle() }
    }

    private func settle(at t: CFTimeInterval) {
        let n = 8
        for (i, v) in keyViews().enumerated() {
            let l = v.layer
            guard l.animation(forKey: Self.bobKeys[0]) != nil else { continue }
            for k in Self.bobKeys { l.removeAnimation(forKey: k) }
            let f = FloatFx.bob(i, clock.frozen)
            let ks = (0...n).map { Double($0) / Double(n) }
            func anim(_ path: String, _ v0: Double) -> CAKeyframeAnimation {
                let a = CAKeyframeAnimation(keyPath: path)
                a.isAdditive = true
                a.values = ks.map { v0 * FloatFx.settleFactor($0 * FloatFx.settle) }
                a.keyTimes = ks.map { NSNumber(value: $0) }
                return a
            }
            let g = CAAnimationGroup()
            g.animations = [anim("position.x", f.x), anim("position.y", f.y), anim("transform.rotation.z", f.rot)]
            g.duration = FloatFx.settle
            g.animations?.forEach { $0.duration = FloatFx.settle }
            g.beginTime = l.convertTime(t, from: nil)
            g.isRemovedOnCompletion = true
            l.add(g, forKey: Self.settleKey)
        }
    }

    func halt() {
        clock.stop()
        for v in keyViews() {
            for k in Self.bobKeys { v.layer.removeAnimation(forKey: k) }
            v.layer.removeAnimation(forKey: Self.settleKey)
        }
    }

    #if DEBUG
    var debugAnimationCount: Int {
        keyViews().reduce(0) { n, v in
            n + (Self.bobKeys + [Self.settleKey]).filter { v.layer.animation(forKey: $0) != nil }.count
        }
    }
    var debugIdleScheduled: Bool { idleScheduled }
    #endif
}
