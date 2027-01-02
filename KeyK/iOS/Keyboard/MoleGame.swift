import Foundation

enum MoleEvent: Equatable {
    case none
    case spawn
    case hit(Character)
    case duck
}

struct MoleGame {
    static let themeGame = "mole"
    static let upTime = 1.5
    static let idleAfter = 3.0
    static let spawnMin = 2.0, spawnMax = 6.0
    static let gapCap = 1.0

    private(set) var rng: FxRandom
    private(set) var mole: Character?
    private(set) var moleSince = 0.0
    private(set) var lastKey: Double?
    private(set) var typed = 0.0
    private(set) var nextSpawn = 0.0
    private(set) var pending = false
    private(set) var hits = 0, streak = 0, bestStreak = 0, misses = 0, spawns = 0

    init(seed: Int) {
        rng = FxRandom(seed: seed)
        nextSpawn = drawGap()
    }

    private mutating func drawGap() -> Double { Self.spawnMin + (Self.spawnMax - Self.spawnMin) * rng.next() }

    mutating func key(_ letter: Character?, at t: Double) -> MoleEvent {
        let gap = lastKey.map { t - $0 } ?? 0
        let idle = gap >= Self.idleAfter
        lastKey = t
        if let m = mole {
            if t - moleSince >= Self.upTime || idle { miss(); return .duck }
            guard let l = letter, l == m else { return .none }
            mole = nil
            hits += 1; streak += 1
            if streak > bestStreak { bestStreak = streak }
            rearm()
            return .hit(m)
        }
        if idle { typed = 0; return .none }       // gõ lại sau khi nghỉ: đếm lại từ đầu
        typed += min(max(gap, 0), Self.gapCap)
        guard !pending, typed >= nextSpawn else { return .none }
        pending = true
        return .spawn
    }

    mutating func place(_ k: Character, at t: Double) {
        guard pending else { return }
        pending = false
        mole = k; moleSince = t; spawns += 1
    }

    mutating func cancelSpawn() {
        pending = false
        rearm()
    }

    mutating func tick(at t: Double) -> MoleEvent {
        guard mole != nil else { return .none }
        let idle = lastKey.map { t - $0 >= Self.idleAfter } ?? true
        if t - moleSince >= Self.upTime - 1e-9 || idle { miss(); return .duck }
        return .none
    }

    mutating func hide() {
        let had = mole != nil || pending
        mole = nil; pending = false
        if had { rearm() }
    }

    mutating func chooseTarget(prefix: String, candidates: [String], allowed: (Character) -> Bool = { _ in true }) -> Character {
        MoleTarget.next(prefix: prefix, candidates: candidates, rng: &rng, allowed: allowed)
    }

    #if DEBUG
    mutating func debugArm() { mole = nil; pending = true }
    #endif

    private mutating func miss() {
        mole = nil
        streak = 0
        misses += 1
        rearm()
    }

    private mutating func rearm() {
        typed = 0
        nextSpawn = drawGap()
    }
}

enum MoleTarget {
    static let common: [Character] = Array("nnnhhhaaattccciiggoommuuyed")

    static func fold(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "đ", with: "d")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func isAZ(_ c: Character) -> Bool { c >= "a" && c <= "z" && c.unicodeScalars.count == 1 }

    static func next(prefix: String, candidates: [String], rng: inout FxRandom,
                     allowed: (Character) -> Bool = { _ in true }) -> Character {
        let p = Array(fold(prefix))
        for c in candidates {
            let f = Array(fold(c))
            guard f.count > p.count, Array(f[0..<p.count]) == p else { continue }
            let ch = f[p.count]
            if isAZ(ch), allowed(ch) { return ch }
        }
        let pool = common.filter(allowed)
        let from = pool.isEmpty ? common : pool
        let i = min(from.count - 1, Int(rng.next() * Double(from.count)))
        return from[max(0, i)]
    }
}

struct MoleStats: Equatable {
    static let dayKey = "moleDay", todayKey = "moleToday", bestKey = "moleBest", totalKey = "moleTotal"
    var day = 0
    var today = 0
    var best = 0
    var total = 0

    static func dayNumber(_ date: Date = Date(), calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    func count(on d: Int) -> Int { d == day ? today : 0 }

    mutating func record(hits n: Int, streak: Int, day d: Int) {
        if d != day { day = d; today = 0 }
        today += n
        total += n
        if streak > best { best = streak }
    }

    static func load(_ d: UserDefaults?) -> MoleStats {
        guard let d else { return MoleStats() }
        return MoleStats(day: d.integer(forKey: dayKey), today: d.integer(forKey: todayKey),
                         best: d.integer(forKey: bestKey), total: d.integer(forKey: totalKey))
    }

    func save(_ d: UserDefaults?) {
        d?.set(day, forKey: Self.dayKey)
        d?.set(today, forKey: Self.todayKey)
        d?.set(best, forKey: Self.bestKey)
        d?.set(total, forKey: Self.totalKey)
    }
}

enum MolePolicy {
    static func active(game: String?, plus: Bool, lowPower: Bool, voiceOver: Bool) -> Bool {
        game == MoleGame.themeGame && plus && !lowPower && !voiceOver
    }

    static func shouldSqueak(customSound: Bool) -> Bool { customSound }
}
