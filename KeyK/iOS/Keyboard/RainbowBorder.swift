import UIKit

enum RainbowBorder {
    static let period = 4.0
    static let idleAfter = 1.2
    static let lineWidth = 1.5
    static let decelTime = 1.0
    static let accelTime = 0.4
    static let fadeOutTime = 1.0
    static let fadeInTime = 0.2
    static let restAlpha = 0.58
    static let stripPeriods = 2.0
    static let hues: [UInt32] = [0xFF3B30, 0xFF9500, 0xFFCC00, 0x34C759, 0x00C7BE, 0x007AFF, 0xAF52DE, 0xFF3B30]

    static func stops(_ hues: [UInt32] = RainbowBorder.hues) -> [(color: UInt32, location: Double)] {
        let n = hues.count - 1
        var out: [(color: UInt32, location: Double)] = []
        for cycle in 0..<2 {
            for i in 0..<n { out.append((hues[i], (Double(cycle) + Double(i) / Double(n)) / 2)) }
        }
        out.append((hues[n], 1))
        return out
    }

    static func wrap(_ x: Double) -> Double {
        let v = x - x.rounded(.down)
        return v >= 1 ? 0 : v
    }

    static func offset(from: Double, elapsed: Double) -> Double { wrap(from + elapsed / period) }

    static func coverage(offset: Double) -> ClosedRange<Double> { -offset...(stripPeriods - offset) }

    static func keyframes(_ m: RainbowMotion, from t: Double, to end: Double, fps: Double = 60) -> (values: [Double], times: [Double]) {
        let dur = end - t
        guard dur > 0 else { return ([m.offset(at: t)], [0]) }
        let n = max(1, Int((dur * fps).rounded(.up)))
        var values: [Double] = [], times: [Double] = []
        var prev = m.travelled(at: t)
        values.append(wrap(prev)); times.append(0)
        for i in 1...n {
            let k = Double(i) / Double(n)
            let u = m.travelled(at: t + dur * k)
            let boundary = prev.rounded(.down) + 1
            if u >= boundary, u > prev {
                let kb = (Double(i - 1) + (boundary - prev) / (u - prev)) / Double(n)
                values.append(1); times.append(kb)
                values.append(0); times.append(kb)
            }
            values.append(wrap(u)); times.append(k)
            prev = u
        }
        return (values, times)
    }
}

enum AuroraFx {
    static let border: [(color: UInt32, location: Double)] = [(0x8B5CF6, 0), (0x22D3EE, 0.55), (0xF472B6, 1)]
    static let borderAlpha = 0.85
    static let lineWidth = 1.0
    static let bandHeight = 56.0
    static let band: [(color: UInt32, location: Double)] = [(0x7C3AED, 0), (0x22D3EE, 0.4), (0xA855F7, 0.7), (0x06B6D4, 1)]
    static let bandAlpha = 0.32
    static func stops(_ colors: [UInt32]) -> [(color: UInt32, location: Double)] {
        guard colors.count > 1 else { return colors.map { ($0, 0) } + colors.map { ($0, 1) } }
        return colors.enumerated().map { ($0.element, Double($0.offset) / Double(colors.count - 1)) }
    }
    static func bandOpacity(_ y: Double) -> Double {
        guard y >= 0, y < bandHeight else { return 0 }
        let f = 1 - y / bandHeight
        return bandAlpha * f * f
    }
}

enum HueFlow {
    static let period = 12.0
    static let minCycle = 8.0
    static let idleAfter = 1.5
    static let accelTime = 0.8
    static let decelTime = 1.5
    static let fadeInTime = 0.6
    static let fadeOutTime = 1.5
    static let borderRest = 0.55
    static let borderActive = 0.9
    static let fillAlpha = 0.5
    static let fillHues: [UInt32] = [0x4C1D95, 0x312E81, 0x134E4A, 0x1E3A8A, 0x701A75, 0x4C1D95]
    static func fillStops() -> [(color: UInt32, location: Double)] { RainbowBorder.stops(fillHues) }

    static func luminance(_ rgb: UInt32) -> Double {
        func lin(_ v: UInt32) -> Double {
            let c = Double(v & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(rgb >> 16) + 0.7152 * lin(rgb >> 8) + 0.0722 * lin(rgb)
    }
    static var maxLuminanceStep: Double {
        zip(fillHues, fillHues.dropFirst()).map { abs(luminance($0) - luminance($1)) }.max() ?? 0
    }
    static var transitionsPerSecond: Double { Double(fillHues.count - 1) / period }

    static let rippleLevel = 2
    static let rippleGap = 0.9
    static let rippleRings = 3
    static let rippleStagger = 0.3
    static let rippleLife = 1.6
    static let rippleRadius = 110.0
    static let ripplePeak = 0.35
    static let rippleWidth = 2.0
    static let ripplePool = 2
    static func rippleRadius(_ dt: Double, ring: Int) -> Double {
        let t = dt - Double(ring) * rippleStagger
        guard t > 0 else { return 0 }
        let u = min(1, t / rippleLife), v = 1 - u
        return rippleRadius * (1 - v * v * v)
    }
    static func rippleAlpha(_ dt: Double, ring: Int) -> Double {
        let t = dt - Double(ring) * rippleStagger
        guard t > 0, t < rippleLife else { return 0 }
        let u = t / rippleLife
        return ripplePeak * min(1, t / 0.15) * (1 - u) * (1 - u)
    }
    static var rippleLifetime: Double { Double(rippleRings - 1) * rippleStagger + rippleLife }
    static func rippleColor(ring: Int, seed: Int) -> UInt32 {
        let n = RainbowBorder.hues.count - 1
        return RainbowBorder.hues[((seed + ring) * 2 % n + n) % n]
    }
    struct RippleGate {
        private(set) var last = -Double.greatestFiniteMagnitude
        private(set) var fired = 0
        mutating func trigger(level: Int, at t: Double) -> Bool {
            guard level >= HueFlow.rippleLevel, t - last >= HueFlow.rippleGap else { return false }
            last = t; fired += 1
            return true
        }
    }
}

struct RainbowTuning: Equatable {
    var period: Double
    var idleAfter: Double
    var accelTime: Double
    var decelTime: Double
    var fadeInTime: Double
    var fadeOutTime: Double
    var restAlpha: Double
    var activeAlpha: Double
    var fullSpeed: Double { 1 / period }

    static let rainbow = RainbowTuning(period: RainbowBorder.period, idleAfter: RainbowBorder.idleAfter,
                                       accelTime: RainbowBorder.accelTime, decelTime: RainbowBorder.decelTime,
                                       fadeInTime: RainbowBorder.fadeInTime, fadeOutTime: RainbowBorder.fadeOutTime,
                                       restAlpha: RainbowBorder.restAlpha, activeAlpha: 1)
    static let hueflowBorder = RainbowTuning(period: HueFlow.period, idleAfter: HueFlow.idleAfter, accelTime: HueFlow.accelTime,
                                             decelTime: HueFlow.decelTime, fadeInTime: HueFlow.fadeInTime,
                                             fadeOutTime: HueFlow.fadeOutTime, restAlpha: HueFlow.borderRest,
                                             activeAlpha: HueFlow.borderActive)
    static let hueflowFill = RainbowTuning(period: HueFlow.period, idleAfter: HueFlow.idleAfter, accelTime: HueFlow.accelTime,
                                           decelTime: HueFlow.decelTime, fadeInTime: 0, fadeOutTime: 0,
                                           restAlpha: HueFlow.fillAlpha, activeAlpha: HueFlow.fillAlpha)
}

struct RainbowMotion: Equatable {
    var t0 = 0.0
    var x0 = 0.0
    var v0 = 0.0
    var v1 = 0.0
    var ramp = 0.0

    static let fullSpeed = 1 / RainbowBorder.period
    var rampEnd: Double { t0 + ramp }

    func travelled(at t: Double) -> Double {
        let tau = max(0, t - t0)
        if tau < ramp { return x0 + v0 * tau + (v1 - v0) * tau * tau / (2 * ramp) }
        return x0 + (v0 + v1) * ramp / 2 + v1 * (tau - ramp)
    }
    func velocity(at t: Double) -> Double {
        let tau = max(0, t - t0)
        return tau < ramp ? v0 + (v1 - v0) * tau / ramp : v1
    }
    func offset(at t: Double) -> Double { RainbowBorder.wrap(travelled(at: t)) }

    static func rest(at x: Double) -> RainbowMotion { RainbowMotion(x0: RainbowBorder.wrap(x)) }

    func resumed(at t: Double, _ k: RainbowTuning = .rainbow) -> RainbowMotion {
        let v = velocity(at: t)
        return RainbowMotion(t0: t, x0: offset(at: t), v0: v, v1: k.fullSpeed,
                             ramp: k.accelTime * max(0, 1 - v / k.fullSpeed))
    }
    func settled(at t: Double, _ k: RainbowTuning = .rainbow) -> RainbowMotion {
        let v = velocity(at: t)
        return RainbowMotion(t0: t, x0: offset(at: t), v0: v, v1: 0, ramp: k.decelTime * v / k.fullSpeed)
    }
}

struct RainbowFade: Equatable {
    var t0 = 0.0
    var from = RainbowBorder.restAlpha
    var to = RainbowBorder.restAlpha
    var duration = 0.0

    var end: Double { t0 + duration }
    func alpha(at t: Double) -> Double {
        guard duration > 0, t < end else { return to }
        let u = max(0, (t - t0) / duration)
        return from + (to - from) * u * u * (3 - 2 * u)
    }
    func toward(_ a: Double, at t: Double, duration d: Double) -> RainbowFade {
        RainbowFade(t0: t, from: alpha(at: t), to: a, duration: d)
    }
}

struct RainbowClock {
    var idleAfter = RainbowBorder.idleAfter
    private(set) var running = false
    private(set) var lastInput = -Double.infinity

    mutating func poke(at t: Double) -> Bool {
        lastInput = t
        if running { return false }
        running = true
        return true
    }
    func idleRemaining(at t: Double) -> Double { idleAfter - (t - lastInput) }
    mutating func stop() { running = false }
}

final class RainbowBorderView: UIView {
    enum Kind { case rainbow, aurora, hueflowBorder, hueflowFill }
    let kind: Kind
    var isAurora: Bool { kind == .aurora }
    var isFill: Bool { kind == .hueflowFill }
    let tuning: RainbowTuning
    let auroraColors: [UInt32]?
    private let strip = CAGradientLayer()
    private let outline = CAShapeLayer()
    private var clock = RainbowClock()
    private var tickScheduled = false
    private var motion = RainbowMotion()
    private var fade = RainbowFade()
    private var laidOutWidth: CGFloat = -1
    private(set) var outlines: [CGRect] = []
    private var radii: [CGFloat] = []
    private static let moveKey = "rgb.move", loopKey = "rgb.loop", fadeKey = "rgb.fade"

    var phase: Double { motion.offset(at: CACurrentMediaTime()) }

    private var combo = ComboMeter()
    private var rippleGate = HueFlow.RippleGate()
    private var ripples: [CALayer] = []
    private var rippleCursor = 0

    init(frame: CGRect = .zero, aurora: Bool = false, kind: Kind? = nil, colors: [UInt32]? = nil) {
        let k = kind ?? (aurora ? .aurora : .rainbow)
        self.kind = k
        tuning = k == .hueflowBorder ? .hueflowBorder : k == .hueflowFill ? .hueflowFill : .rainbow
        auroraColors = k == .aurora ? colors : nil
        super.init(frame: frame)
        let aurora = k == .aurora
        clock.idleAfter = tuning.idleAfter
        fade = RainbowFade(from: tuning.restAlpha, to: tuning.restAlpha)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
        isOpaque = false
        let st = aurora ? (auroraColors.map(AuroraFx.stops) ?? AuroraFx.border) : isFill ? HueFlow.fillStops() : RainbowBorder.stops()
        strip.colors = st.map { UIColor(rgbHex: $0.color).cgColor }
        strip.locations = st.map { NSNumber(value: $0.location) }
        strip.startPoint = CGPoint(x: 0, y: 0.5)
        strip.endPoint = CGPoint(x: 1, y: 0.5)
        strip.anchorPoint = .zero
        strip.opacity = Float(aurora ? AuroraFx.borderAlpha : tuning.restAlpha)
        outline.fillColor = nil
        outline.strokeColor = UIColor.black.cgColor
        outline.lineWidth = CGFloat(aurora ? AuroraFx.lineWidth : RainbowBorder.lineWidth)
        layer.addSublayer(strip)
        if !isFill { layer.mask = outline }   // nền "hueflow": cả mặt, không mặt nạ
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        outline.frame = bounds
        strip.bounds = CGRect(x: 0, y: 0, width: bounds.width * CGFloat(isAurora ? 1 : RainbowBorder.stripPeriods), height: bounds.height)
        strip.position = .zero
        if isAurora { CATransaction.commit(); return }   // tĩnh: không animation nào
        if bounds.width != laidOutWidth {
            laidOutWidth = bounds.width
            installMotion(at: CACurrentMediaTime())
        }
        CATransaction.commit()
    }

    func setKeys(_ frames: [CGRect], radii: [CGFloat]) {
        guard frames != outlines || radii != self.radii else { return }
        outlines = frames; self.radii = radii
        let p = CGMutablePath()
        let h = outline.lineWidth / 2
        for (f, r) in zip(frames, radii) where f.width > 2 * h && f.height > 2 * h {
            let rr = max(0, min(r - h, min(f.width, f.height) / 2 - h))
            p.addRoundedRect(in: f.insetBy(dx: h, dy: h), cornerWidth: rr, cornerHeight: rr)
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        outline.path = p
        CATransaction.commit()
    }

    func poke() {
        #if DEBUG
        let t0 = CACurrentMediaTime()
        defer { Self.debugCost += CACurrentMediaTime() - t0 }
        #endif
        if isAurora { return }
        let now = CACurrentMediaTime()
        if clock.poke(at: now) {
            motion = motion.resumed(at: now, tuning)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            installMotion(at: now)
            fadeStrip(to: tuning.activeAlpha, duration: tuning.fadeInTime, at: now)
            CATransaction.commit()
        }
        scheduleTick(after: clock.idleRemaining(at: now))
    }

    func poke(at p: CGPoint?) {
        poke()
        guard isFill else { return }
        let now = CACurrentMediaTime()
        let level = combo.press(at: now)
        guard let p, rippleGate.trigger(level: level, at: now), window != nil || Self.drawsOffscreen else { return }
        fireRipple(at: p, now: now)
    }

    private func fireRipple(at p: CGPoint, now: CFTimeInterval) {
        let slot = rippleCursor % HueFlow.ripplePool
        rippleCursor += 1
        let root: CALayer
        if slot < ripples.count { root = ripples[slot] } else { root = makeRipple(); ripples.append(root) }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (i, l) in (root.sublayers ?? []).enumerated() {
            (l as? CAShapeLayer)?.strokeColor = UIColor(rgbHex: HueFlow.rippleColor(ring: i, seed: rippleGate.fired)).cgColor
        }
        root.position = p
        root.beginTime = layer.convertTime(now, from: nil)
        root.isHidden = false
        CATransaction.commit()
    }

    private func makeRipple() -> CALayer {
        let root = CALayer()
        root.bounds = .zero
        root.isHidden = true
        let r = CGFloat(HueFlow.rippleRadius)
        let path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        let steps = 16
        for ring in 0..<HueFlow.rippleRings {
            let l = CAShapeLayer()
            l.path = path
            l.fillColor = nil
            l.lineWidth = CGFloat(HueFlow.rippleWidth)
            l.opacity = 0
            let life = HueFlow.rippleLife, start = Double(ring) * HueFlow.rippleStagger
            func at(_ k: Int) -> Double { start + life * Double(k) / Double(steps) * 0.9999 }
            let times = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
            let sc = CAKeyframeAnimation(keyPath: "transform.scale")
            sc.values = (0...steps).map { max(0.001, HueFlow.rippleRadius(at($0), ring: ring) / HueFlow.rippleRadius) }
            sc.keyTimes = times
            let op = CAKeyframeAnimation(keyPath: "opacity")
            op.values = (0...steps).map { HueFlow.rippleAlpha(at($0), ring: ring) }
            op.keyTimes = times
            let lw = CAKeyframeAnimation(keyPath: "lineWidth")
            lw.values = (0...steps).map { HueFlow.rippleWidth * HueFlow.rippleRadius / max(4, HueFlow.rippleRadius(at($0), ring: ring)) }
            lw.keyTimes = times
            let g = CAAnimationGroup()
            g.animations = [sc, op, lw]
            g.duration = life
            g.beginTime = 1e-3 + start
            g.fillMode = .removed
            g.isRemovedOnCompletion = false
            l.add(g, forKey: "fx")
            root.addSublayer(l)
        }
        layer.addSublayer(root)
        return root
    }

    func halt() {
        if isAurora { return }
        let now = CACurrentMediaTime()
        clock.stop()
        motion = .rest(at: motion.offset(at: now))
        fade = RainbowFade(from: tuning.restAlpha, to: tuning.restAlpha)
        combo.reset()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for r in ripples { r.isHidden = true }
        strip.removeAllAnimations()
        strip.opacity = Float(fade.to)
        applyOffset(motion.x0)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { halt() }
    }

    private func scheduleTick(after s: Double) {
        guard !tickScheduled else { return }
        tickScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.05, s)) { [weak self] in
            guard let self else { return }
            self.tickScheduled = false
            self.tick(at: CACurrentMediaTime())
        }
    }

    private func tick(at now: Double) {
        if clock.running {
            let left = clock.idleRemaining(at: now)
            if left > 0 { dropFinished(at: now); scheduleTick(after: left); return }
            settle(at: now)
        }
        let done = max(motion.rampEnd, fade.end)
        if now < done { scheduleTick(after: done - now + 0.02); return }
        dropFinished(at: now)
    }

    private func dropFinished(at now: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if now >= motion.rampEnd { strip.removeAnimation(forKey: Self.moveKey) }
        if now >= fade.end { strip.removeAnimation(forKey: Self.fadeKey) }
        CATransaction.commit()
    }

    private func settle(at now: Double) {
        clock.stop()
        motion = motion.settled(at: now, tuning)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        installMotion(at: now)
        fadeStrip(to: tuning.restAlpha, duration: tuning.fadeOutTime, at: now)
        CATransaction.commit()
    }

    private func applyOffset(_ x: Double) {
        strip.setAffineTransform(CGAffineTransform(translationX: -CGFloat(x) * bounds.width, y: 0))
    }

    #if DEBUG
    nonisolated(unsafe) static var drawsOffscreen = false
    var debugRipples: [CALayer] { ripples }
    var debugRippleFired: Int { rippleGate.fired }
    #else
    static let drawsOffscreen = false
    #endif

    private func installMotion(at now: Double) {
        strip.removeAnimation(forKey: Self.moveKey)
        strip.removeAnimation(forKey: Self.loopKey)
        let end = motion.rampEnd
        let entry = motion.offset(at: max(now, end))
        applyOffset(entry)
        let w = Double(bounds.width)
        guard w > 0 else { return }
        if now < end {
            let (vals, times) = RainbowBorder.keyframes(motion, from: now, to: end)
            let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
            a.values = vals.map { -$0 * w }
            a.keyTimes = times.map { NSNumber(value: $0) }
            a.calculationMode = .linear
            a.beginTime = strip.convertTime(now, from: nil)
            a.duration = end - now
            strip.add(a, forKey: Self.moveKey)
        }
        if motion.v1 > 0 {
            let a = CABasicAnimation(keyPath: "transform.translation.x")
            a.fromValue = 0.0
            a.toValue = -w
            a.duration = tuning.period
            a.repeatCount = .infinity
            a.timingFunction = CAMediaTimingFunction(name: .linear)
            a.timeOffset = entry * tuning.period
            if end > now { a.beginTime = strip.convertTime(end, from: nil) }
            a.isRemovedOnCompletion = false
            strip.add(a, forKey: Self.loopKey)
        }
    }

    private func fadeStrip(to a: Double, duration: Double, at now: Double) {
        guard duration > 0, abs(fade.alpha(at: now) - a) > 1e-9 else { return }   // nền "hueflow": độ đậm không đổi
        fade = fade.toward(a, at: now, duration: duration)
        strip.opacity = Float(a)
        let an = CABasicAnimation(keyPath: "opacity")
        an.fromValue = Float(fade.from)
        an.toValue = Float(a)
        an.duration = duration
        an.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        strip.add(an, forKey: Self.fadeKey)
    }

    #if DEBUG
    nonisolated(unsafe) static var debugCost: CFTimeInterval = 0
    var debugRunning: Bool { clock.running }
    var debugAnimationCount: Int { strip.animationKeys()?.count ?? 0 }
    var debugAnimationKeys: Set<String> { Set(strip.animationKeys() ?? []) }
    var debugMaskPath: CGPath? { outline.path }
    var debugStrip: CAGradientLayer { strip }
    var debugMotion: RainbowMotion { motion }
    var debugFade: RainbowFade { fade }
    func debugSetIdle(_ s: Double) { clock.idleAfter = s }
    func debugSetPhase(_ x: Double) { halt(); motion = .rest(at: x); applyOffset(motion.x0) }
    func debugSettleNow() { if clock.running { settle(at: CACurrentMediaTime()) } }
    var debugTranslationValues: [Double] {
        var out = [Double(strip.affineTransform().tx)]
        if let a = strip.animation(forKey: Self.moveKey) as? CAKeyframeAnimation {
            out += (a.values ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }
        }
        if let a = strip.animation(forKey: Self.loopKey) as? CABasicAnimation {
            out += [a.fromValue, a.toValue].compactMap { ($0 as? NSNumber)?.doubleValue }
        }
        return out
    }
    var debugLoopTimeOffset: Double? { strip.animation(forKey: Self.loopKey)?.timeOffset }
    func debugDraw(in c: CGContext) {
        guard let path = outline.path, bounds.width > 0 else { return }
        c.saveGState()
        c.setAlpha(CGFloat(isAurora ? AuroraFx.borderAlpha : fade.alpha(at: CACurrentMediaTime())))
        if !isFill {
            c.addPath(path.copy(strokingWithWidth: outline.lineWidth, lineCap: .butt, lineJoin: .miter, miterLimit: 10))
            c.clip()
        }
        let st = isAurora ? (auroraColors.map(AuroraFx.stops) ?? AuroraFx.border) : isFill ? HueFlow.fillStops() : RainbowBorder.stops()
        let cols = st.map { UIColor(rgbHex: $0.color).cgColor } as CFArray
        let locs = st.map { CGFloat($0.location) }
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: locs) {
            let x0 = isAurora ? 0 : -CGFloat(phase) * bounds.width
            let span = isAurora ? 1 : CGFloat(RainbowBorder.stripPeriods)
            c.drawLinearGradient(g, start: CGPoint(x: x0, y: 0),
                                 end: CGPoint(x: x0 + span * bounds.width, y: 0), options: [])
        }
        c.restoreGState()
    }
    #endif
}

private extension UIColor {
    convenience init(rgbHex v: UInt32) {
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
