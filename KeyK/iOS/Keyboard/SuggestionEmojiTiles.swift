import UIKit

final class SuggestionEmojiTiles {
    enum Lookup: Equatable { case image(UIImage), text, pending }

    static let capacity = 12
    let capacity: Int
    static let missingCapacity = 32

    let fontSize: CGFloat
    private let scale: CGFloat
    private let open: () -> EmojiAtlasStore?
    private let queue = DispatchQueue(label: "com.vstar.keyk.bar-emoji", qos: .userInitiated)

    private enum Atlas: Equatable { case unknown, valid, none }
    private var atlas = Atlas.unknown
    private(set) var side: CGFloat
    private var lru: [(emoji: String, image: UIImage)] = []
    private var missing: [String] = []
    private var queued: [String] = []
    private var inflight = Set<String>()
    private var generation = 0
    var onReady: ((String) -> Void)?

    private var store: EmojiAtlasStore?
    private var opened = false

    #if DEBUG
    private(set) var debugJobs = 0
    private(set) var debugDroppedStale = 0
    #endif

    init(fontSize: CGFloat, scale: CGFloat, capacity: Int = SuggestionEmojiTiles.capacity,
         open: @escaping () -> EmojiAtlasStore?) {
        self.capacity = capacity
        self.fontSize = fontSize
        self.scale = max(scale, 1)
        self.open = open
        side = fontSize
    }

    static func keyboardOpener(scale: CGFloat, pad: Bool) -> () -> EmojiAtlasStore? {
        { EmojiAtlas.defaultRoot.flatMap { EmojiAtlasStore(root: $0, expected: EmojiAtlas.expectedKey(scale: scale, pad: pad)) } }
    }

    func lookup(_ e: String) -> Lookup {
        if atlas == .none { return .text }
        if let i = lru.firstIndex(where: { $0.emoji == e }) {
            let hit = lru.remove(at: i)
            lru.append(hit)
            return .image(hit.image)
        }
        if missing.contains(e) { return .text }
        if !inflight.contains(e), !queued.contains(e) { queued.append(e) }
        return .pending
    }

    func flush() {
        guard !queued.isEmpty else { return }
        let batch = queued
        queued.removeAll()
        inflight.formUnion(batch)
        let gen = generation, fontSize = fontSize, scale = scale
        #if DEBUG
        debugJobs += 1
        #endif
        queue.async { [weak self] in
            guard let self else { return }
            if !self.opened { self.store = self.open(); self.opened = true }
            guard let st = self.store else {
                DispatchQueue.main.async { [weak self] in self?.finish(gen, batch, nil, side: 0) }
                return
            }
            let side = st.side(forFont: fontSize)
            let images = st.renderTiles(batch, px: Int((side * scale).rounded(.up)))
            DispatchQueue.main.async { [weak self] in self?.finish(gen, batch, images, side: side) }
        }
    }

    private func finish(_ gen: Int, _ batch: [String], _ images: [String: CGImage]?, side: CGFloat) {
        guard gen == generation else {
            #if DEBUG
            debugDroppedStale += batch.count
            #endif
            return
        }
        for e in batch { inflight.remove(e) }
        guard let images else {
            atlas = .none
            for e in batch { onReady?(e) }
            return
        }
        atlas = .valid
        self.side = side
        for e in batch {
            if let cg = images[e] {
                lru.removeAll { $0.emoji == e }
                lru.append((e, UIImage(cgImage: cg, scale: scale, orientation: .up)))
                if lru.count > capacity { lru.removeFirst(lru.count - capacity) }
            } else {
                missing.append(e)
                if missing.count > Self.missingCapacity { missing.removeFirst(missing.count - Self.missingCapacity) }
            }
            onReady?(e)
        }
    }

    func reset() {
        generation += 1
        lru.removeAll()
        missing.removeAll()
        queued.removeAll()
        inflight.removeAll()
        atlas = .unknown
        queue.async { [weak self] in self?.store = nil; self?.opened = false }
    }

    var cachedTileCount: Int { lru.count }

    #if DEBUG
    func debugDrain(timeout: TimeInterval = 5) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        repeat {
            queue.sync {}
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        } while !inflight.isEmpty && Date() < deadline
    }
    var debugAtlasState: String { "\(atlas)" }
    #endif
}
