import Foundation

enum PlusGate {
    static var defaults: UserDefaults = UserDefaults(suiteName: PlusConfig.appGroup) ?? .standard

    static var allowsDebugOverride: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    static var paywallEnabled: Bool = PlusConfig.paywallEnabled

    static func isUnlocked(_ feature: PlusFeature) -> Bool {
        if feature == .thanksBadge { return isPlus }
        return !paywallEnabled || isPlus
    }

    static var isPlus: Bool {
        codeUnlocked || resolve(purchased: purchased,
                debugOverride: defaults.bool(forKey: PlusConfig.debugOverrideKey),
                allowDebugOverride: allowsDebugOverride)
    }

    static var codeUnlocked: Bool { defaults.bool(forKey: PlusConfig.codeUnlockedKey) }

    static func setCodeUnlocked() {
        defaults.set(true, forKey: PlusConfig.codeUnlockedKey)
    }

    static var purchased: Bool { defaults.bool(forKey: PlusConfig.unlockedKey) }

    static func setPurchased(_ on: Bool) {
        defaults.set(on, forKey: PlusConfig.unlockedKey)
    }

    static var debugOverride: Bool {
        get { defaults.bool(forKey: PlusConfig.debugOverrideKey) }
        set { defaults.set(newValue, forKey: PlusConfig.debugOverrideKey) }
    }

    static func resolve(purchased: Bool, debugOverride: Bool, allowDebugOverride: Bool) -> Bool {
        purchased || (allowDebugOverride && debugOverride)
    }

    static var pinnedClipLimit: Int? {
        isUnlocked(.advancedClipboard) ? nil : PlusConfig.freePinnedClipLimit
    }
}
