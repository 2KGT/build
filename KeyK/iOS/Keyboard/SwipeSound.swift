import AVFoundation
import QuartzCore

final class SwipeSound {
    nonisolated(unsafe) private static var instance: SwipeSound?
    static var shared: SwipeSound {
        if let i = instance { return i }
        let i = SwipeSound(); instance = i; return i
    }
    static var existing: SwipeSound? { instance }

    var idleTimeout: TimeInterval = 8

    private static let eventRing = 8

    private let ctl: UnsafeMutablePointer<Double> = {
        let p = UnsafeMutablePointer<Double>.allocate(capacity: 32)
        p.initialize(repeating: 0, count: 32)
        return p
    }()
    private enum C {
        static let target = 0, lastMove = 1, begins = 2, ends = 3, running = 4, lastActive = 5, liftGain = 6, lifts = 7
        static let rate = 8, notes = 9, events = 10
    }

    private var meter = SwipeSoundMeter()
    private var swiping = false
    private(set) var style: SwipeSoundStyle = .none
    private var volumePercent = 0
    private var tracker: SwipeKeyTracker?
    private var layoutCenters: [Float] = []
    private var layoutKeyWidth: Float = 0

    private let queue = DispatchQueue(label: "vt.swipesound", qos: .userInitiated)
    private var engine: AVAudioEngine?
    private var source: AVAudioSourceNode?
    private var builtStyle: SwipeSoundStyle = .none
    private var builtInstrument: KeyInstrument = .dantranh
    private var render: RenderState?
    private var configObserver: NSObjectProtocol?
    private var idleCheckScheduled = false
    private var wantedStyle: SwipeSoundStyle = .none
    private var wantedInstrument: KeyInstrument = .dantranh
    private var wantedGain: Float = 0
    private var starting = false

    private final class RenderState {
        let loop: UnsafeMutableBufferPointer<Float>
        let layer: UnsafeMutableBufferPointer<Float>
        let shot: UnsafeMutableBufferPointer<Float>
        let notes: UnsafeMutableBufferPointer<Float>
        let noteLen: Int, noteCount: Int
        let isNotes: Bool, pitched: Bool
        var pos = 0, lpos = 0
        var spos: Int
        var shotGain = 0.0
        var env: SwipeSoundEnvelope
        var seenBegins = 0.0, seenEnds = 0.0, seenLifts = 0.0, seenNotes = 0.0
        var fpos = 0.0, rate = 1.0
        let glideK = 1 - exp(-1 / (KeySoundSynth.swipeSampleRate * SwipeSoundFx.glideTau))
        let vNote: UnsafeMutablePointer<Int>, vPos: UnsafeMutablePointer<Int>, vGain: UnsafeMutablePointer<Float>
        var nextVoice = 0

        init(_ samples: [Float], layer l: [Float], shot sh: [Float], lifts: Double, notes nb: [Float], noteLen nl: Int,
             notesSeen: Double, style: SwipeSoundStyle) {
            loop = Self.copy(samples); layer = Self.copy(l); shot = Self.copy(sh); notes = Self.copy(nb)
            noteLen = max(1, nl); noteCount = nb.count / max(1, nl)
            isNotes = style.isNotes; pitched = style.followsX
            spos = sh.count
            seenLifts = lifts; seenNotes = notesSeen
            env = SwipeSoundEnvelope(step: 1 / KeySoundSynth.swipeSampleRate, fade: SwipeSoundFx.release(style))
            let v = SwipeSoundFx.noteVoices
            vNote = .allocate(capacity: v); vNote.initialize(repeating: 0, count: v)
            vPos = .allocate(capacity: v); vPos.initialize(repeating: Int.max, count: v)
            vGain = .allocate(capacity: v); vGain.initialize(repeating: 0, count: v)
        }
        private static func copy(_ x: [Float]) -> UnsafeMutableBufferPointer<Float> {
            let b = UnsafeMutableBufferPointer<Float>.allocate(capacity: max(1, x.count))
            _ = b.initialize(from: x)
            return UnsafeMutableBufferPointer(rebasing: b[0..<x.count])
        }
        deinit {
            loop.baseAddress?.deallocate(); layer.baseAddress?.deallocate(); shot.baseAddress?.deallocate()
            notes.baseAddress?.deallocate()
            vNote.deallocate(); vPos.deallocate(); vGain.deallocate()
        }
    }

    func configure(style s: SwipeSoundStyle, volumePercent v: Int, instrument: KeyInstrument = .dantranh) {
        style = s; volumePercent = v
        let g = KeySoundSynth.gain(forPercent: v)
        if s == .none || v <= 0 { shutdown(); return }
        queue.async { [self] in
            wantedStyle = s; wantedInstrument = instrument; wantedGain = g
            engine?.mainMixerNode.outputVolume = g
            if engine != nil, builtStyle != s || (s.isNotes && builtInstrument != instrument) { stopNow(keepWanted: true) }
        }
    }

    func setLayout(centers: [Float], keyWidth: Float) {
        guard centers != layoutCenters || keyWidth != layoutKeyWidth else { return }
        layoutCenters = centers; layoutKeyWidth = keyWidth
        tracker = SwipeKeyTracker(centers: centers, keyWidth: keyWidth)
    }

    func shutdown() {
        swiping = false
        style = .none
        queue.async { [self] in wantedStyle = .none; stopNow(keepWanted: false) }
    }

    func releaseIfIdle() {
        guard !swiping else { return }
        queue.async { [self] in stopNow(keepWanted: true) }
    }

    func begin(x: Double, y: Double, t: TimeInterval) {
        guard style != .none else { return }
        swiping = true
        meter.reset(x: x, y: y, t: t)
        tracker?.reset()
        let now = CACurrentMediaTime()
        ctl[C.target] = 0
        ctl[C.lastMove] = now
        ctl[C.lastActive] = now
        if style.followsX { ctl[C.rate] = fluteRate(x) }   // ghi TRƯỚC bộ đếm begin: render bắt cao độ ngay, không trượt
        ctl[C.begins] += 1
        if style.isNotes { hitKey(x: x, y: y) }
        if ctl[C.running] == 0 { queue.async { [self] in _ = startNow() } }   // nghỉ / chưa dựng: dựng nền (một lần mỗi cú vuốt)
    }

    func move(x: Double, y: Double, t: TimeInterval) {
        guard swiping else { return }
        meter.move(x: x, y: y, t: t)
        ctl[C.target] = meter.gain
        ctl[C.lastMove] = CACurrentMediaTime()
        if style.isNotes { hitKey(x: x, y: y) } else if style.followsX { ctl[C.rate] = fluteRate(x) }
    }

    private func fluteRate(_ x: Double) -> Double {
        guard let tr = tracker else { return 1 }
        return SwipeSoundFx.fluteRate(tr.unitX(x))
    }

    private func hitKey(x: Double, y: Double) {
        guard let k = tracker?.feed(x: x, y: y), k >= 0 else { return }
        let n = ctl[C.notes]
        let i = C.events + 2 * (Int(n) % Self.eventRing)
        ctl[i] = Double(SwipeNoteMap.step(letter: k))
        ctl[i + 1] = SwipeSoundFx.noteVelocity(meter.speed)
        ctl[C.notes] = n + 1
        ctl[C.lastActive] = CACurrentMediaTime()
    }

    func end(liftAt t: TimeInterval? = nil) {
        guard swiping else { return }
        swiping = false
        if let t, style.hasLift {
            let g = SwipeSoundFx.liftGain(meter.recentSpeed(at: t))
            if g > 0 { ctl[C.liftGain] = g; ctl[C.lifts] += 1 }   // độ to ghi TRƯỚC bộ đếm
        }
        ctl[C.ends] += 1
        ctl[C.lastActive] = CACurrentMediaTime()
    }

    @discardableResult
    func startNow() -> Bool {
        dispatchPrecondition(condition: .onQueue(queue))
        guard wantedStyle != .none else { return false }
        let fresh = builtStyle == wantedStyle && (!wantedStyle.isNotes || builtInstrument == wantedInstrument)
        if let e = engine, e.isRunning, fresh { ctl[C.running] = 1; return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
            if engine == nil || !fresh {
                stopNow(keepWanted: true)
                guard let fmt = AVAudioFormat(standardFormatWithSampleRate: KeySoundSynth.swipeSampleRate, channels: 1)
                else { return false }
                let w = wantedStyle, inst = wantedInstrument
                let loop = w == .custom ? SwipeSoundCustom.resolvedLoop(SwipeSoundCustom.load(SwipeSoundCustom.fileURL))
                                        : KeySoundSynth.swipeLoopSamples(w)
                let bank = w.isNotes ? KeySoundSynth.swipeNoteBank(inst).flatMap { $0 } : []
                let st = RenderState(loop, layer: KeySoundSynth.swipeLayerSamples(w), shot: KeySoundSynth.swipeLiftSamples(w),
                                     lifts: ctl[C.lifts], notes: bank, noteLen: KeySoundSynth.swipeNoteLength,
                                     notesSeen: ctl[C.notes], style: w)
                let node = Self.makeSource(fmt, st, ctl)
                let e = AVAudioEngine()
                e.attach(node)
                e.connect(node, to: e.mainMixerNode, format: fmt)
                engine = e; source = node; render = st; builtStyle = w; builtInstrument = inst
                configObserver = NotificationCenter.default.addObserver(
                    forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in
                    guard let self else { return }
                    self.queue.async { self.ctl[C.running] = 0; _ = self.startNow() }
                }
            }
            guard let e = engine else { return false }
            e.mainMixerNode.outputVolume = wantedGain
            if !e.isRunning { e.prepare(); try e.start() }
            ctl[C.running] = 1
            scheduleIdleCheck(after: idleTimeout)
            return true
        } catch {
            TouchLog.write("swipesound: không khởi động được engine \(error)")
            ctl[C.running] = 0
            return false
        }
    }

    private static func makeSource(_ fmt: AVAudioFormat, _ st: RenderState, _ ctl: UnsafeMutablePointer<Double>) -> AVAudioSourceNode {
        AVAudioSourceNode(format: fmt) { _, _, frameCount, abl -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let frames = Int(frameCount)
            if st.isNotes { SwipeSound.renderNotes(st, ctl, out, frames); return noErr }
            let begins = ctl[C.begins], ends = ctl[C.ends]
            if begins != st.seenBegins {
                st.seenBegins = begins; st.env.begin()
                if st.pitched { st.rate = ctl[C.rate] > 0 ? ctl[C.rate] : 1 }   // cú vuốt mới: bắt cao độ ngay
            }
            if ends != st.seenEnds { st.seenEnds = ends; if ends >= begins { st.env.release() } }
            let lifts = ctl[C.lifts]
            if lifts != st.seenLifts { st.seenLifts = lifts; st.spos = 0; st.shotGain = ctl[C.liftGain] }
            let target = SwipeSoundFx.target(ctl[C.target], sinceMove: CACurrentMediaTime() - ctl[C.lastMove])
            let loop = st.loop, n = loop.count, layer = st.layer, ln = layer.count, shot = st.shot, sn = shot.count
            guard n > 0 else { for i in 0..<frames { out[i] = 0 }; return noErr }
            let sg = Float(st.shotGain)
            let rt = ctl[C.rate] > 0 ? ctl[C.rate] : 1, kg = st.glideK, pitched = st.pitched, nd = Double(n)
            var pos = st.pos, lpos = st.lpos, spos = st.spos, env = st.env, fpos = st.fpos, rate = st.rate
            for i in 0..<frames {
                let g = env.next(target)
                var v: Float = 0
                if pitched {
                    rate += (rt - rate) * kg
                    if g > 0 {
                        let i0 = Int(fpos), fr = Float(fpos - Double(i0))
                        v = (loop[i0] * (1 - fr) + loop[i0 + 1 == n ? 0 : i0 + 1] * fr) * Float(g)
                    }
                    fpos += rate
                    if fpos >= nd { fpos -= nd }
                } else {
                    if g > 0 {
                        v = loop[pos] * Float(g)
                        if ln > 0 { v += layer[lpos] * Float(g * g) }
                    }
                    pos += 1
                    if pos == n { pos = 0 }
                    if ln > 0 { lpos += 1; if lpos == ln { lpos = 0 } }
                }
                if spos < sn { v += shot[spos] * sg; spos += 1 }
                out[i] = v
            }
            st.pos = pos; st.lpos = lpos; st.spos = spos; st.env = env; st.fpos = fpos; st.rate = rate
            return noErr
        }
    }

    private static func renderNotes(_ st: RenderState, _ ctl: UnsafeMutablePointer<Double>,
                                    _ out: UnsafeMutablePointer<Float>, _ frames: Int) {
        let cnt = ctl[C.notes]
        if cnt != st.seenNotes {
            var e = max(st.seenNotes, cnt - Double(eventRing))
            while e < cnt {
                let i = C.events + 2 * (Int(e) % eventRing)
                let step = Int(ctl[i])
                if step >= 0 && step < st.noteCount {
                    let v = st.nextVoice
                    st.nextVoice = (v + 1) % SwipeSoundFx.noteVoices
                    st.vNote[v] = step; st.vPos[v] = 0; st.vGain[v] = Float(ctl[i + 1])
                }
                e += 1
            }
            st.seenNotes = cnt
        }
        let notes = st.notes, len = st.noteLen, vn = SwipeSoundFx.noteVoices
        let vNote = st.vNote, vPos = st.vPos, vGain = st.vGain
        for i in 0..<frames {
            var v: Float = 0
            for k in 0..<vn where vPos[k] < len {
                v += notes[vNote[k] * len + vPos[k]] * vGain[k]
                vPos[k] += 1
            }
            out[i] = v
        }
    }

    private func scheduleIdleCheck(after delay: TimeInterval) {
        guard !idleCheckScheduled else { return }
        idleCheckScheduled = true
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.idleCheck() }
    }

    private func idleCheck() {
        idleCheckScheduled = false
        guard let e = engine, e.isRunning else { return }
        let swipingNow = ctl[C.begins] > ctl[C.ends]
        let d = KeySound.idleDecision(now: CACurrentMediaTime(), lastPlay: ctl[C.lastActive], timeout: idleTimeout)
        if swipingNow || !d.stop { scheduleIdleCheck(after: swipingNow ? idleTimeout : d.recheck); return }
        ctl[C.running] = 0
        e.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func stopNow(keepWanted: Bool) {
        if !keepWanted { wantedStyle = .none }
        ctl[C.running] = 0
        guard let e = engine else { return }
        if let o = configObserver { NotificationCenter.default.removeObserver(o); configObserver = nil }
        e.stop()                       // đồng bộ: render không còn chạy ⇒ nhả buffer an toàn
        if let s = source { e.detach(s) }
        engine = nil; source = nil; render = nil; builtStyle = .none
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    #if DEBUG
    func debugDrain() { queue.sync {} }
    var debugHasEngine: Bool { queue.sync { engine != nil } }
    var debugHasBuffer: Bool { queue.sync { render != nil } }
    var debugBuiltStyle: SwipeSoundStyle { queue.sync { builtStyle } }
    var debugIsSwiping: Bool { swiping }
    var debugHasLayout: Bool { tracker != nil }
    var debugControl: (target: Double, begins: Double, ends: Double) { (ctl[C.target], ctl[C.begins], ctl[C.ends]) }
    var debugLift: (gain: Double, count: Double) { (ctl[C.liftGain], ctl[C.lifts]) }
    var debugRate: Double { ctl[C.rate] }
    var debugNotes: (count: Double, step: Int, gain: Double) {
        let n = ctl[C.notes]
        guard n > 0 else { return (0, -1, 0) }
        let i = C.events + 2 * (Int(n - 1) % Self.eventRing)
        return (n, Int(ctl[i]), ctl[i + 1])
    }
    #endif
}
