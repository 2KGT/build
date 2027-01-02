import Foundation

public enum ClientPolicy {

    public static let forcePassthroughBundleIDs: Set<String> = [
        "com.microsoft.rdc.macos",
        "com.microsoft.rdc.osx.beta",
        "com.parallels.desktop.console",
        "com.parallels.macvm",          // cửa sổ VM macOS của Parallels (mỗi VM một tiến trình, chung id) — #128
        "com.vmware.fusion",
        "com.utmapp.UTM",
        "com.apple.ScreenSharing",
        "com.citrix.receiver.icaviewer.mac",
        "com.teamviewer.TeamViewer",
        "com.realvnc.vncviewer",
        "com.nulana.remotixmac",
        "com.carriez.rustdesk",
        "com.philandro.anydesk",
    ]

    public static let chromeRemoteDesktopExtensionIDs: Set<String> = [
        "inomeogfingihgjfjlpeplalcfajhgai",
        "gbchcmhmhahfdphkhkmpfmiifomcnacc",
        "cmkncekebbebpfilplodngbpllndjkfo",
    ]

    public static let returnSwallowingBundleIDs: Set<String> = ["com.apple.ScreenContinuity"]

    public static func swallowsReturn(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return returnSwallowingBundleIDs.contains(bundleID)
    }

    public static func isRemoteDesktop(_ bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        if forcePassthroughBundleIDs.contains(id) { return true }
        return isChromeRemoteDesktopApp(id)
    }

    public static func isChromeRemoteDesktopApp(_ bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        for ext in chromeRemoteDesktopExtensionIDs where id.contains(ext) { return true }
        return false
    }

    public static func isRemoteDesktopURL(_ url: URL?) -> Bool {
        guard let url else { return false }
        let scheme = url.scheme?.lowercased()
        guard let host = url.host?.lowercased() else { return false }
        if isChromeRemoteDesktopHost(host) { return true }
        if scheme == "chrome-extension" && chromeRemoteDesktopExtensionIDs.contains(host) {
            return true
        }
        return false
    }

    public static func isChromeRemoteDesktopHost(_ host: String) -> Bool {
        host == "remotedesktop.google.com"
            || host.hasSuffix(".remotedesktop.google.com")
            || host == "remotedesktop.corp.google.com"
            || host.hasSuffix(".remotedesktop.corp.google.com")
    }
}
