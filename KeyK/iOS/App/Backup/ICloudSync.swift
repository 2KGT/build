import Foundation
import Combine

final class KVSCloud: SyncCloud {
    let kvs: NSUbiquitousKeyValueStore
    init(_ kvs: NSUbiquitousKeyValueStore = .default) { self.kvs = kvs }
    func data(forKey key: String) -> Data? { kvs.data(forKey: key) }
    func set(_ data: Data, forKey key: String) { kvs.set(data, forKey: key) }
}

final class ICloudSync: ObservableObject {
    static let shared = ICloudSync()
    static let enabledKey = "icloudSyncEnabled"
    static let lastSyncKey = "icloudLastSync"
    static var isUnlocked: () -> Bool = { PlusGate.isUnlocked(.iCloudSync) }

    let store: BackupStore
    private let cloud = KVSCloud()
    private var observer: NSObjectProtocol?
    @Published private(set) var lastSync: Date?

    init(store: BackupStore = .appGroup) {
        self.store = store
        let t = store.defaults.double(forKey: Self.lastSyncKey)
        lastSync = t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    var isEnabled: Bool { store.defaults.bool(forKey: Self.enabledKey) && Self.isUnlocked() }
    var iCloudAvailable: Bool { FileManager.default.ubiquityIdentityToken != nil }

    func setEnabled(_ on: Bool) {
        store.defaults.set(on, forKey: Self.enabledKey)
        if on { start() } else { stop() }
    }

    func start() {
        guard isEnabled else { return }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default, queue: .main) { [weak self] _ in
                self?.syncNow()
            }
        }
        NSUbiquitousKeyValueStore.default.synchronize()
        syncNow()
    }

    func stop() {
        if let o = observer { NotificationCenter.default.removeObserver(o) }
        observer = nil
    }

    func syncNow() {
        guard isEnabled else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let r = SyncEngine.run(local: store, cloud: cloud, now: now)
        if !r.pushed.isEmpty { NSUbiquitousKeyValueStore.default.synchronize() }
        let d = Date()
        store.defaults.set(d.timeIntervalSince1970, forKey: Self.lastSyncKey)
        lastSync = d
    }
}

extension BackupStore {
    static let appGroupID = AppFlavor.appGroup
    static let appGroup = BackupStore(
        defaults: UserDefaults(suiteName: appGroupID) ?? .standard,
        containerURL: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID),
        defaultTemplates: { MauCauSections.bundledDefaults.map { BackupTemplate(label: $0.label, text: $0.text) } })
}
