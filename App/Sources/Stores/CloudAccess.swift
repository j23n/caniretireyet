import Foundation
#if os(macOS)
import AppKit
import Security
#else
import UIKit
#endif

/// The app's iCloud container and Keychain items for sync (docs/SYNC.md), and
/// whether this build may use them.
enum CloudAccess {
    /// Keeps sync's keys apart from anything else in the Keychain. The keys
    /// of every device are under it: never change it.
    static let keychainService = "com.j23n.caniretireyet.sync"

    /// The app's container, as in the entitlements.
    static var container: String { "iCloud." + (Bundle.main.bundleIdentifier ?? "") }

    /// Whether this build is signed for iCloud. CloudKit stops an app that
    /// isn't, so one that `make` built without signing never asks for it.
    static let isInThisBuild: Bool = {
        guard isSigned(Bundle.main.object(forInfoDictionaryKey: "SyncSigning") as? String) else { return false }
        #if os(macOS)
        // The Mac says what the running app may do.
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let services = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil) as? [String]
        return services?.contains("CloudKit") == true
        #else
        return true
        #endif
    }()

    /// `build` is Info.plist's `SyncSigning`: whether the build was signed, and
    /// with which entitlements.
    static func isSigned(_ build: String?) -> Bool {
        guard let parts = build?.split(separator: " ", maxSplits: 1), parts.count == 2 else { return false }
        return parts[0] == "YES" && parts[1].hasSuffix(".entitlements")
    }

    /// Lets iCloud wake the app when another device wrote something. The
    /// person isn't asked: these pushes show nothing.
    @MainActor static func registerForPushes() {
        #if os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #else
        UIApplication.shared.registerForRemoteNotifications()
        #endif
    }
}

/// Hears iCloud's silent pushes, which say that another device wrote
/// something.
@MainActor
final class PushListener: NSObject {
    /// Syncs. The app sets it as it starts.
    var sync: (@MainActor () async -> Void)?
}

#if os(macOS)
extension PushListener: NSApplicationDelegate {
    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        Task { await sync?() }
    }
}
#else
extension PushListener: UIApplicationDelegate {
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard let sync else { return .noData }
        await sync()
        return .newData
    }
}
#endif
