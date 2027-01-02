import Foundation

struct TrackpadGesture {
    enum Axis { case horizontal, vertical }
    struct Step: Equatable { let axis: Axis; let count: Int }

    static let hStep = 6.0, vStep = 24.0
    static let offAxis = 0.4
    static let dirAlpha = 0.3
    static let ema = 0.5, minDt = 1.0 / 240, pause = 0.1

    private var accX = 0.0, accY = 0.0
    private var dirX = 0.0, dirY = 0.0
    private var lastX = 0.0, lastY = 0.0, lastT = 0.0
    private var speedX = 0.0, speedY = 0.0
    private var revX = 0, revY = 0
    private var revSumX = 0.0, revSumY = 0.0
    let curve: TrackpadSpeed.Curve

    init(speed: TrackpadSpeed = .defaultValue) { curve = speed.curve }

    mutating func begin(x: Double, y: Double, t: Double) {
        accX = 0; accY = 0; dirX = 0; dirY = 0
        lastX = x; lastY = y; lastT = t
        speedX = 0; speedY = 0
        revX = 0; revY = 0; revSumX = 0; revSumY = 0
    }

    mutating func move(x: Double, y: Double, t: Double) -> Step? {
        let dx = x - lastX, dy = y - lastY, dtRaw = t - lastT
        lastX = x; lastY = y; lastT = t
        if dx == 0 && dy == 0 { return nil }
        let dt = max(dtRaw, Self.minDt)
        let ix = abs(dx) / dt, iy = abs(dy) / dt
        if dtRaw > Self.pause { speedX = ix; speedY = iy }   // nghỉ lâu: không mang đà cũ
        else {
            speedX = Self.ema * ix + (1 - Self.ema) * speedX
            speedY = Self.ema * iy + (1 - Self.ema) * speedY
        }
        let oppX = Self.opposes(dx, dirX), oppY = Self.opposes(dy, dirY)   // so hướng TRƯỚC sự kiện
        dirX = Self.dirAlpha * dx + (1 - Self.dirAlpha) * dirX
        dirY = Self.dirAlpha * dy + (1 - Self.dirAlpha) * dirY
        let hx = abs(dirX), hy = abs(dirY)
        let c = curve
        var addX = 0.0, addY = 0.0
        if hy >= Self.offAxis * hx {                         // không gần-ngang ⇒ tính dọc
            addY = dy * (oppY ? 1 : Self.gain(speedY, slow: c.vSlow, fast: c.vFast, max: c.vMax))
        }
        if hx >= Self.offAxis * hy {                         // không gần-dọc ⇒ tính ngang
            addX = dx * (oppX ? 1 : Self.gain(speedX, slow: c.hSlow, fast: c.hFast, max: c.hMax))
        }
        Self.accumulate(addX, opposite: oppX, moved: dx != 0, instant: ix,
                        acc: &accX, rev: &revX, revSum: &revSumX, speed: &speedX)
        Self.accumulate(addY, opposite: oppY, moved: dy != 0, instant: iy,
                        acc: &accY, rev: &revY, revSum: &revSumY, speed: &speedY)
        let rx = abs(accX) / Self.hStep, ry = abs(accY) / Self.vStep
        if rx < 1 && ry < 1 { return nil }
        return ry >= rx ? emitV() : emitH()
    }

    private mutating func emitH() -> Step {
        let units = Int(accX / Self.hStep)
        accX -= Double(units) * Self.hStep
        return Step(axis: .horizontal, count: units)
    }

    private mutating func emitV() -> Step {
        let lines = Int(accY / Self.vStep)
        accY -= Double(lines) * Self.vStep
        return Step(axis: .vertical, count: lines)
    }

    static func opposes(_ d: Double, _ dir: Double) -> Bool {
        d != 0 && dir != 0 && (d > 0) != (dir > 0)
    }

    static func accumulate(_ add: Double, opposite: Bool, moved: Bool, instant: Double,
                           acc: inout Double, rev: inout Int, revSum: inout Double, speed: inout Double) {
        if opposite { rev += 1; revSum += add } else if moved { rev = 0; revSum = 0 }
        if rev == 2 { acc = revSum; speed = instant } else { acc += add }
    }

    static func gain(_ speed: Double, slow: Double, fast: Double, max m: Double) -> Double {
        if speed <= slow { return 1 }
        if speed >= fast { return m }
        return 1 + (m - 1) * (speed - slow) / (fast - slow)
    }
}

enum TrackpadTouch {
    static func swallows(trackpadActive: Bool, isTrackpadFinger: Bool) -> Bool {
        trackpadActive && !isTrackpadFinger
    }
}

struct TrackpadCoalescer {
    private(set) var pending: [TrackpadGesture.Step] = []

    var isEmpty: Bool { pending.isEmpty }

    mutating func add(_ step: TrackpadGesture.Step) {
        guard step.count != 0 else { return }
        if let last = pending.last, last.axis == step.axis {
            let sum = last.count + step.count
            pending.removeLast()
            if sum != 0 { pending.append(.init(axis: step.axis, count: sum)) }
        } else {
            pending.append(step)
        }
    }

    mutating func drain() -> [TrackpadGesture.Step] {
        defer { pending.removeAll(keepingCapacity: true) }
        return pending
    }
}

struct TrackpadContext {
    private var lastRead: (before: String, after: String)?
    private(set) var before = "", after = ""

    mutating func reset() { lastRead = nil; before = ""; after = "" }

    mutating func resolve(before b: String, after a: String) -> (before: String, after: String) {
        if let r = lastRead, r.before == b, r.after == a { return (before, after) }
        lastRead = (b, a); before = b; after = a
        return (b, a)
    }

    mutating func moved(by off: Int) {
        guard off != 0, lastRead != nil else { return }
        let full = before + after
        let target = min(max(before.utf16.count + off, 0), full.utf16.count)
        var u = 0
        var cut = full.startIndex
        for i in full.indices {
            let n = full[i].utf16.count
            if u + n > target { break }
            u += n
            cut = full.index(after: i)
        }
        before = String(full[..<cut]); after = String(full[cut...])
    }
}

enum VerticalMove {
    static func charsPerLine(fieldWidth: Double, avgAdvance: Double) -> Int {
        guard fieldWidth > 0, avgAdvance > 0 else { return 0 }
        return max(minCharsPerLine, Int(fieldWidth / avgAdvance))
    }
    static let minCharsPerLine = 8
    static let fieldInset = 48.0
    static let sample = "Hôm nay trời đẹp quá, mình rủ mấy đứa bạn đi uống cà phê rồi về nhà nấu cơm tối nhé."
    static func avgAdvance(sampleWidth: Double) -> Double {
        sampleWidth / Double(sample.count) * 1.05
    }

    static func offset(before: String, after: String, lines: Int, charsPerLine cpl: Int = 0) -> Int? {
        guard lines != 0 else { return 0 }
        let b = Array(before), a = Array(after)
        if b.isEmpty && a.isEmpty { return nil }
        let chars = b + a
        let caret = b.count
        let vl = layout(chars, charsPerLine: cpl)
        let cur = vl.lastIndex { $0.start <= caret } ?? 0
        if lines < 0 && cur == 0 { return b.isEmpty ? -1 : -before.utf16.count }
        if lines > 0 && cur == vl.count - 1 { return a.isEmpty ? 1 : after.utf16.count }
        let line = vl[min(max(cur + lines, 0), vl.count - 1)]
        let col = caret - vl[cur].start
        let maxCol = line.hardEnd ? line.end - line.start : max(line.end - line.start - 1, 0)
        let pos = line.start + min(col, maxCol)
        if pos >= caret { return chars[caret..<pos].reduce(0) { $0 + $1.utf16.count } }
        return -chars[pos..<caret].reduce(0) { $0 + $1.utf16.count }
    }

    struct Line: Equatable { let start: Int; let end: Int; let hardEnd: Bool }

    static func layout(_ chars: [Character], charsPerLine cpl: Int) -> [Line] {
        var out: [Line] = []
        func wrap(_ ps: Int, _ pe: Int) {
            var ls = ps
            if cpl > 0 {
                while pe - ls > cpl {
                    let limit = ls + cpl
                    var next = limit
                    if isSpace(chars[limit]) {
                        while next < pe && isSpace(chars[next]) { next += 1 }
                    } else {
                        while next > ls && !isSpace(chars[next - 1]) { next -= 1 }
                        if next == ls { next = limit }
                    }
                    if next >= pe { break }           // chỉ còn dấu cách treo: cùng dòng
                    out.append(Line(start: ls, end: next, hardEnd: false))
                    ls = next
                }
            }
            out.append(Line(start: ls, end: pe, hardEnd: true))
        }
        var ps = 0
        for (i, c) in chars.enumerated() where c.isNewline {
            wrap(ps, i)
            ps = i + 1
        }
        wrap(ps, chars.count)
        return out
    }

    private static func isSpace(_ c: Character) -> Bool { c.isWhitespace && !c.isNewline }
}
