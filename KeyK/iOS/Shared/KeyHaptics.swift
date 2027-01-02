import CoreHaptics
import Foundation

struct HapticBackoff: Equatable {
    static let baseDelay: Double = 0.5
    static let maxDelay: Double = 30
    private(set) var failures = 0
    private(set) var retryAt: Double = 0
    func canTry(now: Double) -> Bool { failures == 0 || now >= retryAt }
    mutating func failed(now: Double) {
        failures += 1
        retryAt = now + min(Self.maxDelay, Self.baseDelay * pow(2, Double(failures - 1)))
    }
    mutating func succeeded() { failures = 0; retryAt = 0 }
}

final class KeyHaptics {
    static let shared = KeyHaptics()
    nonisolated(unsafe) static var log: (String) -> Void = { _ in }
    static let defaultPercent = 30
    private(set) var percent = KeyHaptics.defaultPercent
    private(set) var intensity: Float = KeyHaptics.intensity(forPercent: KeyHaptics.defaultPercent)
    private(set) var sharpness: Float = KeyHaptics.sharpness(forPercent: KeyHaptics.defaultPercent)
    static func intensity(forPercent p: Int) -> Float { Float(max(10, min(100, p))) / 100 }
    static func sharpness(forPercent p: Int) -> Float {
        0.4 + 0.3 * Float(max(10, min(100, p)) - 10) / 90
    }
    static func fallbackSoundID(forPercent p: Int) -> UInt32 { max(10, min(100, p)) <= 65 ? 1519 : 1520 }

    func setStrength(_ p: Int) {
        let c = max(10, min(100, p))
        guard c != percent else { return }
        percent = c
        intensity = Self.intensity(forPercent: c)
        sharpness = Self.sharpness(forPercent: c)
        player = nil   // pattern dựng lại lần rung sau
    }
    private var engine: HapticEngineLike?
    private var player: HapticPlayerLike?
    private(set) var backoff = HapticBackoff()
    var clock: () -> Double = { ProcessInfo.processInfo.systemUptime }
    private let backend: HapticBackend
    private let warmQueue: DispatchQueue
    init(backend: HapticBackend = .coreHaptics,
         warmQueue: DispatchQueue = DispatchQueue(label: "com.vstar.keyk.haptics.warm", qos: .userInitiated)) {
        self.backend = backend
        self.warmQueue = warmQueue
    }
    private lazy var hardwareSupported: Bool = {
        let ok = backend.supportsHaptics()
        if !ok { Self.log("haptics: máy không hỗ trợ Core Haptics → system sound") }
        return ok
    }()
    private(set) var engineStarts = 0
    private(set) var enginesBuiltOnKeyPath = 0
    private(set) var warming = false
    private var engineEpoch = 0

    #if DEBUG
    nonisolated(unsafe) static var debugPrepareRequests = 0
    #endif

    func resetFailures() { backoff.succeeded() }

    func prepare() {
        #if DEBUG
        Self.debugPrepareRequests += 1
        #endif
        guard engine == nil, !warming, hardwareSupported, backoff.canTry(now: clock()) else { return }
        warming = true
        let epoch = engineEpoch, i = intensity, s = sharpness, backend = backend
        warmQueue.async { [weak self] in
            var built: (engine: HapticEngineLike, player: HapticPlayerLike)?
            var failure: Error?
            do {
                let e = try backend.makeEngine()
                try e.start()
                built = (e, try e.makeTransientPlayer(intensity: i, sharpness: s))
            } catch { failure = error }
            DispatchQueue.main.async {
                guard let self else { return }
                self.warming = false
                if let failure { Self.log("haptics: dựng sẵn lỗi \(failure) → phím đầu tự dựng"); return }
                guard let built, self.engine == nil, self.engineEpoch == epoch else { return }
                self.engineStarts += 1
                self.adopt(built.engine)
                if self.intensity == i, self.sharpness == s { self.player = built.player }
            }
        }
    }

    private func adopt(_ e: HapticEngineLike) {
        engineEpoch += 1
        engine = e
        e.setInvalidationHandler { [weak self, weak e] in
            DispatchQueue.main.async {
                guard let self, let e, self.engine === e else { return }
                self.player = nil
            }
        }
    }

    private func dropEngine() {
        engineEpoch += 1
        engine = nil; player = nil
    }

    func play() -> Bool {
        guard hardwareSupported, backoff.canTry(now: clock()) else { return false }
        do {
            if engine == nil {
                let e = try backend.makeEngine()
                try e.start(); engineStarts += 1
                enginesBuiltOnKeyPath += 1
                adopt(e)
            }
            guard let e = engine else { return false }
            if player == nil { player = try e.makeTransientPlayer(intensity: intensity, sharpness: sharpness) }
            do {
                try player?.start()
            } catch {
                try e.start(); engineStarts += 1
                player = try e.makeTransientPlayer(intensity: intensity, sharpness: sharpness)
                try player?.start()
            }
            if backoff.failures > 0 { Self.log("haptics: Core Haptics chạy lại sau \(backoff.failures) lỗi") }
            backoff.succeeded()
            return true
        } catch {
            dropEngine()
            backoff.failed(now: clock())
            if backoff.failures <= 3 || backoff.failures % 20 == 0 {
                Self.log("haptics: Core Haptics lỗi #\(backoff.failures) \(error) → system sound, thử lại sau")
            }
            return false
        }
    }
}

protocol HapticPlayerLike {
    func start() throws
}

protocol HapticEngineLike: AnyObject {
    func start() throws
    func makeTransientPlayer(intensity: Float, sharpness: Float) throws -> HapticPlayerLike
    func setInvalidationHandler(_ handler: @escaping () -> Void)
}

struct HapticBackend {
    var supportsHaptics: () -> Bool
    var makeEngine: () throws -> HapticEngineLike

    static let coreHaptics = HapticBackend(
        supportsHaptics: { CHHapticEngine.capabilitiesForHardware().supportsHaptics },
        makeEngine: { try CoreHapticEngine() })
}

private struct CoreHapticPlayer: HapticPlayerLike {
    let player: CHHapticPatternPlayer
    func start() throws { try player.start(atTime: CHHapticTimeImmediate) }
}

private final class CoreHapticEngine: HapticEngineLike {
    private let engine: CHHapticEngine
    init() throws {
        engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
    }
    func start() throws { try engine.start() }
    func makeTransientPlayer(intensity: Float, sharpness: Float) throws -> HapticPlayerLike {
        let ev = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: 0)
        return CoreHapticPlayer(player: try engine.makePlayer(with: CHHapticPattern(events: [ev], parameters: [])))
    }
    func setInvalidationHandler(_ handler: @escaping () -> Void) {
        engine.stoppedHandler = { _ in handler() }
        engine.resetHandler = handler
    }
}
