import Foundation

enum SwipeSoundStyle: String, CaseIterable {
    case none, pencil, brush, chalk, marker, whip, lightning, plasma, wand, notes, flute, waves, cat, birds, custom

    static let key = "swipeSound"
    static let defaultValue: SwipeSoundStyle = .none
    static let fallback: SwipeSoundStyle = .pencil

    static func parse(_ raw: Any?) -> SwipeSoundStyle {
        (raw as? String).flatMap(SwipeSoundStyle.init(rawValue:)) ?? defaultValue
    }
    static func load(_ d: UserDefaults?) -> SwipeSoundStyle { parse(d?.object(forKey: key)) }
    static func displayed(_ raw: Any?, plus: Bool = SwipeSoundGate.allows) -> SwipeSoundStyle {
        let s = parse(raw)
        return s.isPlus && !plus ? fallback : s
    }

    var title: String {
        switch self {
        case .none: return L("Tắt")
        case .pencil: return L("Bút chì")
        case .brush: return L("Chổi lông")
        case .chalk: return L("Phấn bảng")
        case .marker: return L("Bút dạ")
        case .whip: return L("Roi vụt")
        case .lightning: return L("Tia sét")
        case .plasma: return L("Plasma")
        case .wand: return L("Đũa phép")
        case .notes: return L("Nốt nhạc theo phím")
        case .flute: return L("Sáo trúc")
        case .waves: return L("Sóng biển")
        case .cat: return L("Mèo kêu")
        case .birds: return L("Chim hót")
        case .custom: return L("Âm của bạn")
        }
    }

    var isPlus: Bool { self != .none && self != .pencil }
    var hasLift: Bool {
        switch self {
        case .whip, .lightning, .plasma, .wand, .waves, .cat, .birds: return true
        default: return false
        }
    }
    var isNotes: Bool { self == .notes }
    var followsX: Bool { self == .flute }
    var needsLayout: Bool { isNotes || followsX }
    static let synthesized: [SwipeSoundStyle] = allCases.filter { $0 != .none && $0 != .custom && $0 != .notes }
}

enum SwipeSoundGate {
    static var allows: Bool { PlusGate.isUnlocked(.premiumThemes) }
    static func allows(_ s: SwipeSoundStyle) -> Bool { !s.isPlus || allows }
}

enum SwipeSoundPolicy {
    static func active(setting: SwipeSoundStyle, plus: Bool, lowPower: Bool, volumePercent: Int) -> SwipeSoundStyle {
        if setting == .none || volumePercent <= 0 { return .none }
        if setting.isPlus && (!plus || lowPower) { return SwipeSoundStyle.fallback }
        return setting
    }
}

enum SwipeSoundFx {
    static let speedMin = 40.0
    static let speedFull = 1500.0
    static let speedTau = 0.05
    static let maxDt = 0.1
    static let minDt = 0.001
    static let hold = 0.08
    static let rampTau = 0.03
    static let fadeOut = 0.1
    static let tick = 0.025
    static let liftWindow = 0.08
    static let liftMin = 150.0
    static let previewLiftGain = 0.8
    static let fluteRelease = 0.25
    static let glideTau = 0.04
    static let fluteBase = 74
    static let fluteSpan = 18.0
    static let flutePull = 0.7
    static let noteFloor = 0.4
    static let noteVoices = 6
    static let previewNoteGain = 0.7

    static func release(_ s: SwipeSoundStyle) -> Double { s == .flute ? fluteRelease : fadeOut }

    static func noteVelocity(_ speed: Double) -> Double { noteFloor + (1 - noteFloor) * speedGain(speed) }

    static func nearestPentatonic(_ m: Double) -> Int {
        let lo = Int(m.rounded(.down))
        var best = lo, bd = Double.infinity
        for k in (lo - 2)...(lo + 3) {
            switch ((k % 12) + 12) % 12 {
            case 0, 2, 4, 7, 9:
                let d = abs(Double(k) - m)
                if d < bd { bd = d; best = k }
            default: break
            }
        }
        return best
    }

    static func fluteMidi(_ u: Double) -> Double {
        let x = min(1, max(0, u))
        let m = Double(fluteBase) - fluteSpan / 2 + fluteSpan * x
        return m + flutePull * (Double(nearestPentatonic(m)) - m)
    }

    static func fluteRate(_ u: Double) -> Double { pow(2, (fluteMidi(u) - Double(fluteBase)) / 12) }

    static func speedGain(_ speed: Double) -> Double {
        if speed <= speedMin { return 0 }
        return min(1, (speed - speedMin) / (speedFull - speedMin)).squareRoot()
    }

    static func liftGain(_ speed: Double) -> Double {
        if speed <= liftMin { return 0 }
        return min(1, (speed - liftMin) / (speedFull - liftMin)).squareRoot()
    }

    static func target(_ gain: Double, sinceMove: Double) -> Double { sinceMove > hold ? 0 : gain }

    static func smooth(_ prev: Double, _ inst: Double, dt: Double) -> Double {
        let a = 1 - exp(-min(dt, maxDt) / speedTau)
        return prev + (inst - prev) * a
    }
}

struct SwipeSoundMeter {
    private(set) var speed = 0.0
    private var lastX = 0.0, lastY = 0.0, lastT = 0.0
    static let ring = 32
    private var segD = [Double](repeating: 0, count: Self.ring), segT = [Double](repeating: 0, count: Self.ring)
    private var head = 0, filled = 0

    mutating func reset(x: Double, y: Double, t: Double) { lastX = x; lastY = y; lastT = t; speed = 0; filled = 0 }

    mutating func move(x: Double, y: Double, t: Double) {
        let dt = t - lastT
        guard dt >= SwipeSoundFx.minDt else { return }   // điểm gộp trùng giờ: đo từ điểm cũ ở lần sau
        let dist = hypot(x - lastX, y - lastY)
        speed = SwipeSoundFx.smooth(speed, dist / dt, dt: dt)
        lastX = x; lastY = y; lastT = t
        segD[head] = dist; segT[head] = t
        head = (head + 1) % Self.ring
        filled = min(filled + 1, Self.ring)
    }

    var gain: Double { SwipeSoundFx.speedGain(speed) }

    func recentSpeed(at now: Double) -> Double {
        let from = now - SwipeSoundFx.liftWindow
        var sum = 0.0
        for k in 0..<filled {
            let j = (head - 1 - k + Self.ring) % Self.ring
            if segT[j] < from { break }
            if segT[j] <= now + 1e-9 { sum += segD[j] }
        }
        return sum / SwipeSoundFx.liftWindow
    }
}

struct SwipeSoundEnvelope {
    private let k: Double
    private let fadeFrac: Double
    private(set) var gain = 0.0
    private(set) var releasing = false
    private var fadeStep = 0.0

    init(step: Double, fade: Double = SwipeSoundFx.fadeOut) {
        k = 1 - exp(-step / SwipeSoundFx.rampTau)
        fadeFrac = step / fade
    }

    mutating func begin() { releasing = false }

    mutating func release() {
        guard !releasing else { return }
        releasing = true
        fadeStep = max(gain * fadeFrac, 1e-9)
    }

    @discardableResult
    mutating func next(_ target: Double) -> Double {
        gain = releasing ? max(0, gain - fadeStep) : gain + (target - gain) * k
        return gain
    }

    var finished: Bool { releasing && gain <= 0 }

    mutating func reset() { gain = 0; releasing = false; fadeStep = 0 }
}

enum SwipeSoundCustom {
    static let maxDuration = 3.0
    static let minLoop = 0.5
    static let targetPeak: Float = 0.30
    static let fileName = "swipesound-custom.wav"

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppFlavor.appGroup)?
            .appendingPathComponent(fileName)
    }

    enum Failure: Error, Equatable { case empty, silent }
    struct Result: Equatable {
        let samples: [Float]
        let truncated: Bool
    }

    static func process(_ mono: [Float], sampleRate rate: Double) throws -> Result {
        guard !mono.isEmpty, rate > 0 else { throw Failure.empty }
        let sr = KeySoundSynth.swipeSampleRate
        let x = KeySoundCustom.resample(mono, from: rate, to: sr)
        let peak = x.reduce(Float(0)) { max($0, abs($1)) }
        guard peak >= 0.001 else { throw Failure.silent }
        let thr = max(peak * 0.05, 0.001)
        let first = x.firstIndex { abs($0) >= thr } ?? 0
        let last = x.lastIndex { abs($0) >= thr } ?? (x.count - 1)
        let f = Int((KeySoundSynth.swipeCrossfade * sr).rounded())
        let cap = Int((maxDuration * sr).rounded())
        let avail = last + 1 - first
        let truncated = avail > cap + f
        var y = Array(x[first..<(first + min(avail, cap + f))])
        let need = Int((minLoop * sr).rounded()) + f
        if y.count < need {
            let e = min(y.count / 2, Int((0.005 * sr).rounded()))
            for i in 0..<e {
                let w = Float(0.5 - 0.5 * cos(Double.pi * Double(i) / Double(e)))
                y[i] *= w; y[y.count - 1 - i] *= w
            }
            var z = [Float]()
            z.reserveCapacity(need + y.count)
            while z.count < need { z += y }
            y = z
        }
        let len = y.count - f
        var out = [Float](repeating: 0, count: len)
        for i in 0..<len {
            if i < f {
                let w = Double(i) / Double(f)
                out[i] = Float(Double(y[i]) * sin(Double.pi / 2 * w) + Double(y[len + i]) * cos(Double.pi / 2 * w))
            } else {
                out[i] = y[i]
            }
        }
        let p2 = out.reduce(Float(0)) { max($0, abs($1)) }
        guard p2 > 0 else { throw Failure.silent }
        let g = targetPeak / p2
        return Result(samples: out.map { $0 * g }, truncated: truncated)
    }

    static func load(_ url: URL?) -> [Float]? {
        guard let url, let d = try? Data(contentsOf: url), let w = KeySoundSynth.parseWav(d), !w.samples.isEmpty,
              w.samples.count <= Int(maxDuration * KeySoundSynth.swipeSampleRate) + 16
        else { return nil }
        return KeySoundCustom.resample(w.samples, from: w.sampleRate, to: KeySoundSynth.swipeSampleRate)
    }

    static func resolvedLoop(_ custom: [Float]?) -> [Float] {
        if let c = custom, !c.isEmpty { return c }
        return KeySoundSynth.swipeLoopSamples(.pencil)
    }
}

enum SwipeNoteMap {
    static let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    static let rowShift = [4, 2, 0]
    static let base = 55
    static let steps = 14
    static let letterSteps: [Int] = (0..<26).map { k in
        for (r, row) in rows.enumerated() {
            if let c = Array(row.unicodeScalars).firstIndex(where: { Int($0.value) - 97 == k }) { return c + rowShift[r] }
        }
        return 0
    }

    static func step(letter k: Int) -> Int { letterSteps[k] }

    static func midi(step: Int, scale: [Int]) -> Int { base + 12 * (step / 5) + scale[step % 5] }
}

struct SwipeKeyTracker: Equatable {
    static let core = 0.7
    let keyWidth: Double
    let rowHeight: Double
    let minX: Double, maxX: Double
    private let rowY: [Double]
    private let rowStart: [Int]
    private let flatX: [Double]
    private let flatLetter: [Int]
    private let coreX: Double, coreY: Double
    private(set) var last = -1

    init?(centers c: [Float], keyWidth kw: Float) {
        guard kw > 0, c.count == 52 else { return nil }
        let kwd = Double(kw)
        var ys = [Double](), xs = [[Double]](), ls = [[Int]](), all = [Double]()
        for row in SwipeNoteMap.rows {
            var lx = [Double](), ll = [Int](), sy = 0.0
            for ch in row.unicodeScalars {
                let k = Int(ch.value) - 97
                let x = c[2 * k]
                guard x.isFinite else { continue }
                lx.append(Double(x)); ll.append(k); sy += Double(c[2 * k + 1]); all.append(Double(x))
            }
            xs.append(lx); ls.append(ll)
            ys.append(lx.isEmpty ? .infinity : sy / Double(lx.count))
        }
        guard let lo = all.min(), let hi = all.max() else { return nil }
        var rh = Double.infinity
        for r in 0..<2 where ys[r].isFinite && ys[r + 1].isFinite { rh = min(rh, abs(ys[r + 1] - ys[r])) }
        keyWidth = kwd
        rowHeight = rh.isFinite && rh > 0 ? rh : kwd * 1.4
        rowY = ys
        rowStart = [0, xs[0].count, xs[0].count + xs[1].count, xs[0].count + xs[1].count + xs[2].count]
        flatX = xs.flatMap { $0 }; flatLetter = ls.flatMap { $0 }
        coreX = Self.core * kwd / 2; coreY = Self.core * rowHeight / 2
        minX = lo - kwd / 2; maxX = hi + kwd / 2
    }

    func key(x: Double, y: Double) -> Int {
        var best = -1, bd = Double.infinity
        for r in 0..<3 {
            let d = abs(y - rowY[r])
            if d < bd { bd = d; best = r }
        }
        guard best >= 0, bd <= coreY else { return -1 }
        let s0 = rowStart[best], n = rowStart[best + 1] - s0
        let g = min(n - 1, max(0, Int(((x - flatX[s0]) / keyWidth + 0.5).rounded(.down))))
        var bc = -1, bdx = Double.infinity
        var c = max(0, g - 1)
        let cEnd = min(n - 1, g + 1)
        while c <= cEnd {
            let dx = abs(x - flatX[s0 + c])
            if dx < bdx { bdx = dx; bc = c }
            c += 1
        }
        guard bdx <= coreX else { return -1 }
        return flatLetter[s0 + bc]
    }

    mutating func feed(x: Double, y: Double) -> Int {
        let k = key(x: x, y: y)
        guard k >= 0, k != last else { return -1 }
        last = k
        return k
    }

    mutating func reset() { last = -1 }

    func unitX(_ x: Double) -> Double { min(1, max(0, (x - minX) / (maxX - minX))) }

    static func qwertyCenters(keyWidth kw: Float, rowHeight rh: Float) -> [Float] {
        var c = [Float](repeating: .infinity, count: 52)
        let rows: [(String, Double)] = [("qwertyuiop", 0.5), ("asdfghjkl", 1.0), ("zxcvbnm", 2.0)]
        for (r, (row, x0)) in rows.enumerated() {
            for (i, ch) in row.unicodeScalars.enumerated() {
                let k = Int(ch.value) - 97
                c[2 * k] = Float((x0 + Double(i)) * Double(kw))
                c[2 * k + 1] = Float((Double(r) + 0.5) * Double(rh))
            }
        }
        return c
    }
}
