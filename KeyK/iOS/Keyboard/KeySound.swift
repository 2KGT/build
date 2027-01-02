import AVFoundation

final class KeySound {
    static let shared = KeySound()

    var idleTimeout: TimeInterval = 8
    static let lateWindow: TimeInterval = 0.040

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "vt.keysound", qos: .userInteractive)
    private var engine: AVAudioEngine?
    private var nodes: [AVAudioPlayerNode] = []
    private var buffers: [AVAudioPCMBuffer] = []
    private var returnBuffer: AVAudioPCMBuffer?
    private var letterVariants: [AVAudioPCMBuffer] = []
    private var letterCount = 0
    private(set) var lastLetterVariant = -1
    private var running = false
    private var wanted = false
    private var restarting = false
    private var pending: (kind: KeySoundKind, at: TimeInterval)?
    private var lastPlay: TimeInterval = 0
    private var idleCheckScheduled = false
    private var gain: Float = KeySoundSynth.gain(forPercent: 50)
    private var configObserver: NSObjectProtocol?
    private var styleRaw = KeySoundStyle.defaultStyle.rawValue
    private var customURL: URL? = KeySoundCustom.fileURL
    private var builtKey: String?
    private(set) var activeStyle: KeySoundStyle = .defaultStyle

    private var pianoMode = false
    private(set) var instrument: KeyInstrument = .piano
    private var pianoNodes: [AVAudioPlayerNode] = []
    private var sustainNodes: [AVAudioPlayerNode] = []
    private var pianoBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
    private var sustainBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
    private var pianoExtra: [AVAudioPCMBuffer] = []
    private var pianoPool = VoicePool(size: PianoSynth.voices)
    private var sustainPool = VoicePool(size: PianoSynth.voices)
    private var sustainReady = false
    private var sustainBuilding = false
    private var sustainGen = 0
    private(set) var lastPianoVoice = -1

    private var squeakWanted = false
    private var squeakBuffer: AVAudioPCMBuffer?

    static let surfLateWindow: TimeInterval = 0.3
    private var surfWanted = false
    private var surfBuffer: AVAudioPCMBuffer?
    private var surfNodes: [AVAudioPlayerNode] = []
    private var surfCursor = 0
    private var pendingSurf: (volume: Float, at: TimeInterval)?
    private var surfSound: FxEventSound = .surf

    private let configGate = NSLock()
    private var queuedConfig = 0

    @discardableResult
    private func configure(_ body: @escaping () -> Void) -> Bool {
        configGate.lock()
        if queuedConfig == 0, lock.try() {
            configGate.unlock()
            body()
            lock.unlock()
            return true
        }
        queuedConfig += 1
        configGate.unlock()
        queue.async { [self] in
            lock.lock(); body(); lock.unlock()
            configGate.lock(); queuedConfig -= 1; configGate.unlock()
        }
        return false
    }

    func setVolume(percent: Int) {
        let g = KeySoundSynth.gain(forPercent: percent)
        configure { [self] in
            gain = g
            engine?.mainMixerNode.outputVolume = g
        }
    }

    func setStyle(_ raw: String, customURL: URL? = KeySoundCustom.fileURL) {
        configure { [self] in
            styleRaw = raw
            self.customURL = customURL
        }
    }

    func prepare() {
        configure { [self] in
            guard KeySoundStyle.needsEngine(styleRaw) else { return }   // kiểu "iOS": click hệ thống, không engine
            wanted = true
            let ready = running && builtKey == KeySoundCustom.bankKey(style: styleRaw, customURL: customURL)
            if !ready { queue.async { [self] in _ = startNow() } }
        }
    }

    func shutdown() {
        configure { [self] in
            wanted = false
            if engine != nil { queue.async { [self] in stopNow() } }
        }
    }

    #if DEBUG
    func debugHoldLock(for seconds: TimeInterval) {
        queue.async { [self] in lock.lock(); Thread.sleep(forTimeInterval: seconds); lock.unlock() }
    }
    func debugDrain() { queue.sync {} }
    var debugStyleRaw: String { lock.lock(); defer { lock.unlock() }; return styleRaw }
    var debugGain: Float { lock.lock(); defer { lock.unlock() }; return gain }
    var debugWanted: Bool { lock.lock(); defer { lock.unlock() }; return wanted }
    #endif

    @discardableResult
    func play(_ kind: KeySoundKind) -> Bool {
        guard lock.try() else { return false }   // queue đang start/stop — bỏ 1 tiếng, không chặn main
        defer { lock.unlock() }
        let now = CACurrentMediaTime()
        lastPlay = now
        guard wanted else { return false }
        guard running, let e = engine, e.isRunning else {
            running = false
            pending = (kind, now)
            if !restarting {
                restarting = true
                queue.async { [self] in _ = startNow() }
            }
            return false
        }
        if pianoMode { return playPianoLocked(Self.pianoEvent(for: kind), sustain: false, now: now) }
        nodes[kind.rawValue].scheduleBuffer(bufferLocked(kind), at: nil, options: .interrupts, completionHandler: nil)
        return true
    }

    private func bufferLocked(_ kind: KeySoundKind) -> AVAudioPCMBuffer {
        guard kind == .letter, !letterVariants.isEmpty else { return buffers[kind.rawValue] }
        let v = KeySoundSynth.rainVariant(letterCount) % letterVariants.count
        letterCount = (letterCount + 1) % KeySoundSynth.rainOrder.count
        lastLetterVariant = v
        return letterVariants[v]
    }

    @discardableResult
    func playReturn() -> Bool {
        guard lock.try() else { return false }
        let ret = returnBuffer
        let ready = ret != nil && wanted && running && !pianoMode && engine?.isRunning == true
        if ready, let ret {
            defer { lock.unlock() }
            lastPlay = CACurrentMediaTime()
            nodes[KeySoundKind.modifier.rawValue].scheduleBuffer(ret, at: nil, options: .interrupts, completionHandler: nil)
            return true
        }
        lock.unlock()
        return play(.modifier)
    }

    func setSqueakEnabled(_ on: Bool) {
        configure { [self] in
            squeakWanted = on
            if !on { squeakBuffer = nil }
            if on && engine != nil && squeakBuffer == nil {
                queue.async { [self] in lock.lock(); buildSqueakLocked(); lock.unlock() }
            }
        }
    }

    private func buildSqueakLocked() {
        guard squeakWanted, squeakBuffer == nil,
              let fmt = AVAudioFormat(standardFormatWithSampleRate: KeySoundSynth.sampleRate, channels: 1) else { return }
        squeakBuffer = Self.pcm(KeySoundSynth.squeakSamples(), fmt)
    }

    @discardableResult
    func playSqueak() -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        guard wanted, running, engine?.isRunning == true, let b = squeakBuffer,
              nodes.count > KeySoundKind.modifier.rawValue else { return false }
        lastPlay = CACurrentMediaTime()
        nodes[KeySoundKind.modifier.rawValue].scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
        return true
    }

    var hasSqueak: Bool { lock.lock(); defer { lock.unlock() }; return squeakBuffer != nil }

    func setSurfEnabled(_ on: Bool) { setEventSound(on ? .surf : nil) }

    func setEventSound(_ e: FxEventSound?) {
        configure { [self] in
            let on = e != nil
            if let e, e != surfSound {
                if let en = engine { for n in surfNodes { n.stop(); en.detach(n) } }
                surfNodes = []; surfBuffer = nil; pendingSurf = nil
                surfSound = e
            }
            surfWanted = on
            if !on {
                if let e = engine { for n in surfNodes { n.stop(); e.detach(n) } }
                surfNodes = []; surfBuffer = nil; pendingSurf = nil
            }
            if on && engine != nil && surfBuffer == nil {
                queue.async { [self] in lock.lock(); buildSurfLocked(); lock.unlock() }
            }
        }
    }

    private func buildSurfLocked() {
        guard surfWanted, let e = engine,
              let fmt = AVAudioFormat(standardFormatWithSampleRate: KeySoundSynth.surfSampleRate, channels: 1) else { return }
        if surfBuffer == nil { surfBuffer = Self.pcm(surfSound.samples(), fmt) }
        if surfNodes.isEmpty {
            for _ in 0..<SeaFx.surfVoices {
                let n = AVAudioPlayerNode()
                e.attach(n); e.connect(n, to: e.mainMixerNode, format: fmt)
                surfNodes.append(n)
            }
        }
        if e.isRunning { for n in surfNodes where !n.isPlaying { n.play() } }
    }

    @discardableResult
    func playSurf(volume: Float) -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        guard wanted, surfWanted else { return false }
        let now = CACurrentMediaTime()
        lastPlay = now
        guard running, let e = engine, e.isRunning else {
            running = false
            pendingSurf = (volume, now)
            if !restarting {
                restarting = true
                queue.async { [self] in _ = startNow() }
            }
            return false
        }
        return playSurfLocked(volume)
    }

    private func playSurfLocked(_ volume: Float) -> Bool {
        guard let b = surfBuffer, surfNodes.count == SeaFx.surfVoices else { return false }
        let n = surfNodes[surfCursor]
        surfCursor = (surfCursor + 1) % surfNodes.count
        n.volume = volume
        n.scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
        return true
    }

    var eventSound: FxEventSound? { lock.lock(); defer { lock.unlock() }; return surfWanted ? surfSound : nil }

    var hasSurf: Bool { lock.lock(); defer { lock.unlock() }; return surfBuffer != nil && surfNodes.count == SeaFx.surfVoices }

    var hasReturnSound: Bool { lock.lock(); defer { lock.unlock() }; return returnBuffer != nil }

    static func pianoEvent(for kind: KeySoundKind) -> PianoEvent {
        switch kind {
        case .letter: return .note(PianoMap.fallbackBase)
        case .delete: return .delete
        case .modifier: return .note(PianoMap.modifierNote)
        }
    }

    @discardableResult
    func playPiano(_ ev: PianoEvent, sustain: Bool) -> Bool {
        guard lock.try() else { return false }
        defer { lock.unlock() }
        let now = CACurrentMediaTime()
        lastPlay = now
        guard wanted, pianoMode else { return false }
        guard running, let e = engine, e.isRunning else {
            running = false
            if !restarting {
                restarting = true
                queue.async { [self] in _ = startNow() }
            }
            return false
        }
        return playPianoLocked(ev, sustain: sustain, now: now)
    }

    private func playPianoLocked(_ ev: PianoEvent, sustain: Bool, now: TimeInterval) -> Bool {
        var buf: AVAudioPCMBuffer?
        var useSustain = false
        switch ev {
        case .note(let m):
            guard m >= 0 && m < 128 else { return false }
            if sustain {
                if sustainReady, let b = sustainBuf[m] { buf = b; useSustain = true }
                else { kickSustainBuildLocked() }
            }
            if buf == nil { buf = pianoBuf[m] }
        case .space: buf = pianoExtra.count > 0 ? pianoExtra[0] : nil
        case .chord(let i): buf = i >= 0 && 4 + i < pianoExtra.count ? pianoExtra[4 + i] : (pianoExtra.count > 0 ? pianoExtra[0] : nil)
        case .returnKey: buf = pianoExtra.count > 1 ? pianoExtra[1] : nil
        case .delete: buf = pianoExtra.count > 2 ? pianoExtra[2] : nil
        case .pedal:
            buf = pianoExtra.count > 3 ? pianoExtra[3] : nil
            kickSustainBuildLocked()
        }
        guard let b = buf else { return false }
        let ns = useSustain ? sustainNodes : pianoNodes
        guard ns.count == PianoSynth.voices else { return false }
        let v: Int
        let scale: Float
        if useSustain {
            v = sustainPool.allocate(now: now)
            scale = VoicePool.chordScale(sustainPool.simultaneous(now: now))
            for i in 0..<ns.count where sustainPool.isRecent(i, now: now) { ns[i].volume = scale }
        } else {
            v = pianoPool.allocate(now: now)
            scale = VoicePool.chordScale(pianoPool.simultaneous(now: now))
            for i in 0..<ns.count where pianoPool.isRecent(i, now: now) { ns[i].volume = scale }
        }
        ns[v].scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
        lastPianoVoice = v + (useSustain ? PianoSynth.voices : 0)
        return true
    }

    var pianoExtraCount: Int { lock.lock(); defer { lock.unlock() }; return pianoExtra.count }

    var pianoSimultaneous: Int {
        lock.lock(); defer { lock.unlock() }
        return pianoPool.simultaneous(now: CACurrentMediaTime())
    }

    func damper() {
        queue.async { [self] in
            lock.lock(); defer { lock.unlock() }
            guard pianoMode, running else { return }
            for n in sustainNodes { n.volume = min(n.volume, 0.35) }
            queue.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                guard let self else { return }
                self.lock.lock(); defer { self.lock.unlock() }
                for n in self.sustainNodes { n.volume = min(n.volume, 0.12) }
            }
            queue.asyncAfter(deadline: .now() + 0.09) { [weak self] in
                guard let self else { return }
                self.lock.lock(); defer { self.lock.unlock() }
                guard self.running, self.engine?.isRunning == true else { return }
                for n in self.sustainNodes { n.stop(); n.volume = 1; n.play() }
            }
        }
    }

    private func kickSustainBuildLocked() {
        guard pianoMode, !sustainReady, !sustainBuilding else { return }
        sustainBuilding = true
        let inst = instrument, gen = sustainGen
        queue.async { [self] in
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: PianoSynth.sustainSampleRate, channels: 1) else {
                lock.lock(); sustainBuilding = false; lock.unlock(); return
            }
            let banks = Self.sustainPCMBank(inst, fmt)
            lock.lock(); defer { lock.unlock() }
            sustainBuilding = false
            guard pianoMode, instrument == inst, gen == sustainGen, let e = engine else { return }
            for (m, b) in banks { sustainBuf[m] = b }
            if sustainNodes.isEmpty {
                for _ in 0..<PianoSynth.voices {
                    let n = AVAudioPlayerNode()
                    e.attach(n); e.connect(n, to: e.mainMixerNode, format: fmt)
                    sustainNodes.append(n)
                }
            }
            if e.isRunning { for n in sustainNodes where !n.isPlaying { n.play() } }
            sustainReady = true
        }
    }

    static func sustainPCMBank(_ inst: KeyInstrument, _ fmt: AVAudioFormat,
                               step: ((Int) -> Void)? = nil) -> [(Int, AVAudioPCMBuffer)] {
        var out: [(Int, AVAudioPCMBuffer)] = []
        out.reserveCapacity(inst.map.notes.count)
        for m in inst.map.notes {
            if let b = autoreleasepool(invoking: { pcm(inst.note(m, sustain: true), fmt) }) { out.append((m, b)) }
            step?(m)
        }
        return out
    }

    private func releaseSustainLocked() {
        sustainGen &+= 1
        guard sustainReady || sustainBuf.contains(where: { $0 != nil }) else { return }
        sustainBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        sustainReady = false
    }

    func releaseSustainBank() {
        configure { [self] in releaseSustainLocked() }
    }

    var hasSustainBank: Bool { lock.lock(); defer { lock.unlock() }; return sustainReady || sustainBuf.contains { $0 != nil } }

    private static func pcm(_ s: [Float], _ fmt: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(s.count)),
              let ch = b.floatChannelData?[0] else { return nil }
        s.withUnsafeBufferPointer { ch.update(from: $0.baseAddress!, count: s.count) }
        b.frameLength = AVAudioFrameCount(s.count)
        return b
    }

    private func buildPianoLocked(_ e: AVAudioEngine, _ inst: KeyInstrument) -> Bool {
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: PianoSynth.sampleRate, channels: 1) else { return false }
        var nb = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        for m in inst.map.notes { nb[m] = Self.pcm(inst.note(m), fmt) }
        let chords = (0..<inst.map.progression.count).compactMap { Self.pcm(inst.chord($0), fmt) }
        guard chords.count == inst.map.progression.count else { return false }
        let space = chords.first ?? Self.pcm(inst.space(), fmt)
        let rest = [inst.returnChord(), inst.delete(), inst.pedal()].compactMap { Self.pcm($0, fmt) }
        guard let space, rest.count == 3 else { return false }
        let extra = [space] + rest + chords
        if instrument != inst || !pianoMode {
            for n in sustainNodes { n.stop() }
            sustainBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
            sustainReady = false
            sustainPool = VoicePool(size: PianoSynth.voices)
        }
        instrument = inst
        pianoBuf = nb; pianoExtra = extra
        if pianoNodes.isEmpty {
            for _ in 0..<PianoSynth.voices {
                let n = AVAudioPlayerNode()
                e.attach(n); e.connect(n, to: e.mainMixerNode, format: fmt)
                pianoNodes.append(n)
            }
        }
        pianoPool = VoicePool(size: PianoSynth.voices)
        return true
    }

    private func releasePianoLocked() {
        if let e = engine { for n in pianoNodes + sustainNodes { n.stop(); e.detach(n) } }
        pianoNodes = []; sustainNodes = []
        pianoBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        sustainBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        pianoExtra = []
        sustainReady = false
        pianoMode = false
    }

    var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return running }
    var hasEngine: Bool { lock.lock(); defer { lock.unlock() }; return engine != nil }

    static func idleDecision(now: TimeInterval, lastPlay: TimeInterval, timeout: TimeInterval) -> (stop: Bool, recheck: TimeInterval) {
        let idle = now - lastPlay
        if idle >= timeout { return (true, 0) }
        return (false, max(0.05, timeout - idle))
    }

    @discardableResult
    func startNow() -> Bool {
        lock.lock(); defer { lock.unlock() }
        defer { restarting = false }
        guard wanted, KeySoundStyle.needsEngine(styleRaw) else { pending = nil; return false }
        let key = KeySoundCustom.bankKey(style: styleRaw, customURL: customURL)
        if running, engine?.isRunning == true, builtKey == key { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: KeySoundSynth.sampleRate, channels: 1)
            else { return false }
            let e = engine ?? AVAudioEngine()
            if engine == nil {
                var ns: [AVAudioPlayerNode] = []
                for _ in KeySoundKind.allCases {
                    let node = AVAudioPlayerNode()
                    e.attach(node)
                    e.connect(node, to: e.mainMixerNode, format: fmt)
                    ns.append(node)
                }
                nodes = ns; engine = e
                configObserver = NotificationCenter.default.addObserver(
                    forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in
                    guard let self else { return }
                    self.queue.async { _ = self.startNow() }
                }
            }
            if builtKey != key, let inst = KeyInstrument.of(styleRaw) {
                guard buildPianoLocked(e, inst) else { return false }
                buffers = []; returnBuffer = nil; letterVariants = []; builtKey = key; activeStyle = inst.style; pianoMode = true
            } else if builtKey != key {
                if pianoMode { releasePianoLocked() }
                let custom = styleRaw == KeySoundStyle.custom.rawValue ? KeySoundCustom.load(customURL) : nil
                let bank = KeySoundSynth.bank(styleRaw, custom: custom)
                var bs: [AVAudioPCMBuffer] = []
                for s in bank.samples {
                    guard let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(s.count)),
                          let ch = b.floatChannelData?[0] else { return false }
                    s.withUnsafeBufferPointer { ch.update(from: $0.baseAddress!, count: s.count) }
                    b.frameLength = AVAudioFrameCount(s.count)
                    bs.append(b)
                }
                buffers = bs; builtKey = key; activeStyle = bank.style
                returnBuffer = KeySoundSynth.returnSamples(bank.style).flatMap { Self.pcm($0, fmt) }
                letterVariants = bank.style == .rain
                    ? (0..<KeySoundSynth.rainVariants).compactMap { Self.pcm(KeySoundSynth.rainLetterSamples($0), fmt) } : []
                letterCount = 0; lastLetterVariant = -1
                if bank.style.rawValue != styleRaw { TouchLog.write("keysound: \(styleRaw) thiếu file → \(bank.style.rawValue)") }
            }
            if squeakWanted, squeakBuffer == nil { buildSqueakLocked() }
            if surfWanted, surfBuffer == nil || surfNodes.isEmpty { buildSurfLocked() }
            e.mainMixerNode.outputVolume = gain
            if !e.isRunning {
                e.prepare()
                try e.start()
            }
            for n in nodes where !n.isPlaying { n.play() }
            for n in pianoNodes + sustainNodes + surfNodes where !n.isPlaying { n.play() }
            running = true
            let now = CACurrentMediaTime()
            if let p = pendingSurf, now - p.at <= Self.surfLateWindow { _ = playSurfLocked(p.volume) }
            pendingSurf = nil
            if let p = pending, now - p.at <= Self.lateWindow, !pianoMode {
                nodes[p.kind.rawValue].scheduleBuffer(bufferLocked(p.kind), at: nil, options: .interrupts, completionHandler: nil)
            }
            pending = nil
            lastPlay = now   // khởi động = hoạt động: đếm 8 s nghỉ từ đây
            scheduleIdleCheckLocked(after: idleTimeout)
            #if DEBUG
            NSLog("VTKB keysound start style=%@ io=%.1fms out=%.1fms", activeStyle.rawValue, session.ioBufferDuration * 1000, session.outputLatency * 1000)
            #endif
            return true
        } catch {
            TouchLog.write("keysound: không khởi động được engine \(error)")
            running = false
            pending = nil
            return false
        }
    }

    private func scheduleIdleCheckLocked(after delay: TimeInterval) {
        guard !idleCheckScheduled else { return }
        idleCheckScheduled = true
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.idleCheck() }
    }

    private func idleCheck() {
        lock.lock(); defer { lock.unlock() }
        idleCheckScheduled = false
        guard running, let e = engine else { return }
        let d = Self.idleDecision(now: CACurrentMediaTime(), lastPlay: lastPlay, timeout: idleTimeout)
        if !d.stop { scheduleIdleCheckLocked(after: d.recheck); return }
        running = false
        releaseSustainLocked()
        e.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #if DEBUG
        NSLog("VTKB keysound idle pause")
        #endif
    }

    func stopNow() {
        lock.lock(); defer { lock.unlock() }
        guard !wanted, engine != nil else { return }   // prepare() lại kịp ⇒ giữ engine
        running = false
        pending = nil
        if let o = configObserver { NotificationCenter.default.removeObserver(o); configObserver = nil }
        for n in nodes + pianoNodes + sustainNodes + surfNodes { n.stop() }
        engine?.stop()
        engine = nil; nodes = []; buffers = []; returnBuffer = nil; letterVariants = []; builtKey = nil; squeakBuffer = nil
        surfBuffer = nil; surfNodes = []; pendingSurf = nil
        pianoNodes = []; sustainNodes = []; pianoExtra = []; pianoMode = false; sustainReady = false
        pianoBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        sustainBuf = [AVAudioPCMBuffer?](repeating: nil, count: 128)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    #if DEBUG
    var debugLetterVariantCount: Int { lock.lock(); defer { lock.unlock() }; return letterVariants.count }
    func debugWant(_ on: Bool) { lock.lock(); wanted = on; lock.unlock() }
    func debugIdleCheck() { idleCheck() }
    func debugSetLastPlay(ago: TimeInterval) { lock.lock(); lastPlay = CACurrentMediaTime() - ago; lock.unlock() }
    #endif
}
