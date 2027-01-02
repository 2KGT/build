import Foundation

struct SyncEntry: Equatable {
    var v: String?     // nil = tombstone
    var t: Int64
}

typealias SyncDomain = [String: SyncEntry]

enum SyncSection: String, CaseIterable {
    case settings, shortcuts, templates
    var cloudKey: String { "vt.sync.\(rawValue)" }
}

enum SyncMerge {
    static let tombstoneTTL: Int64 = 180 * 86_400_000

    static func stamp(current: [String: String], ledger: SyncDomain?, remote: SyncDomain = [:],
                      now: Int64) -> SyncDomain {
        guard let ledger else {
            return current.filter { remote[$0.key] == nil }.mapValues { SyncEntry(v: $0, t: now) }
        }
        var out = ledger
        for (k, v) in current where ledger[k]?.v != v { out[k] = SyncEntry(v: v, t: now) }
        for (k, e) in ledger where e.v != nil && current[k] == nil { out[k] = SyncEntry(v: nil, t: now) }
        return out
    }

    static func merge(_ a: SyncDomain, _ b: SyncDomain) -> SyncDomain {
        a.merging(b) { x, y in wins(y, over: x) ? y : x }
    }

    static func wins(_ y: SyncEntry, over x: SyncEntry) -> Bool {
        if y.t != x.t { return y.t > x.t }
        switch (x.v, y.v) {
        case (nil, nil): return false
        case (nil, _): return true
        case (_, nil): return false
        case let (xv?, yv?): return yv > xv
        }
    }

    static func live(_ d: SyncDomain) -> [String: String] { d.compactMapValues { $0.v } }

    static func pruned(_ d: SyncDomain, now: Int64) -> SyncDomain {
        d.filter { $0.value.v != nil || now - $0.value.t < tombstoneTTL }
    }

    static func encode(_ d: SyncDomain) -> Data {
        var o: [String: Any] = [:]
        for (k, e) in d {
            var x: [String: Any] = ["t": NSNumber(value: e.t)]
            if let v = e.v { x["v"] = v }
            o[k] = x
        }
        return (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    static func decode(_ data: Data?) -> SyncDomain? {
        guard let data, let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var out: SyncDomain = [:]
        for (k, raw) in o {
            guard let x = raw as? [String: Any], let t = (x["t"] as? NSNumber)?.int64Value else { continue }
            out[k] = SyncEntry(v: x["v"] as? String, t: t)
        }
        return out
    }
}

protocol SyncCloud: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data, forKey key: String)
}

protocol SyncLocal: AnyObject {
    func current(_ s: SyncSection) -> [String: String]
    func apply(_ s: SyncSection, _ values: [String: String])
    func ledger(_ s: SyncSection) -> SyncDomain?
    func setLedger(_ s: SyncSection, _ d: SyncDomain)
    func isUntouched(_ s: SyncSection) -> Bool
}

enum SyncEngine {
    struct Result: Equatable { var pulled: [SyncSection] = []; var pushed: [SyncSection] = [] }

    @discardableResult
    static func run(local: SyncLocal, cloud: SyncCloud, now: Int64,
                    sections: [SyncSection] = SyncSection.allCases) -> Result {
        var r = Result()
        for s in sections {
            let cur = local.current(s)
            let remote = SyncMerge.decode(cloud.data(forKey: s.cloudKey)) ?? [:]
            let ledger = local.ledger(s)
            let contrib = ledger == nil && !remote.isEmpty && local.isUntouched(s) ? [:] : cur
            let stamped = SyncMerge.stamp(current: contrib, ledger: ledger, remote: remote, now: now)
            let merged = SyncMerge.pruned(SyncMerge.merge(stamped, remote), now: now)
            let live = SyncMerge.live(merged)
            if live != cur { local.apply(s, live); r.pulled.append(s) }
            if merged != remote { cloud.set(SyncMerge.encode(merged), forKey: s.cloudKey); r.pushed.append(s) }
            local.setLedger(s, merged)
        }
        return r
    }
}
