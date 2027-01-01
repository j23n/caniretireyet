import Foundation
import Model
import Observation
import RecordStorage
import SyncKitUI
#if canImport(UIKit)
import UIKit
#endif

/// End-to-end encrypted sync between the person's devices, through their
/// iCloud or another place they choose (docs/RECORDS.md). It's off until they
/// turn it on.
///
/// The library is in SyncKit's store either way (``LibraryStore``). ``model``
/// runs sync and holds what SyncKit's shared screens show, which do all the
/// setting up. This store tells them about the library (`RecordSyncHost`), and
/// has the library take over what other devices changed.
@Observable @MainActor
final class EncryptedSyncStore {
    /// What SyncKit's screens show. It's there in every build: one that can't
    /// sync says so.
    let model: SyncModel
    /// Whether sync is still looking for a library to join, so first
    /// launch waits. It doesn't wait long: the welcome shows one that turns up
    /// later too.
    private(set) var isLookingForLibrary = false

    @ObservationIgnored let library: LibraryStore
    /// What the screens do goes through it (``model``).
    @ObservationIgnored let service = RecordSyncService()
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var following: Task<Void, Never>?
    /// The save that sync last heard of.
    @ObservationIgnored private var lastSave: Date?
    /// Whether iCloud tells this device about changes.
    @ObservationIgnored private var isSubscribed = false

    /// How SyncKit's screens speak of the app and its library. The daily
    /// backups are in the device's own.
    static let app = SyncAppInfo(name: "Last Monday", tagline: "When could your last Monday at work be?", content: "library",
                                 isPlural: false, isInBackups: true)

    init(library: LibraryStore, preferences: AppPreferences) {
        self.library = library
        model = SyncModel(app: Self.app, service: service, defaults: preferences.defaults)
        // Trying again opens a store too.
        library.didOpenStore = { [weak self, service, home = library.home] opened in
            await service.open(opened.store, places: opened.places, cloud: opened.cloud, backups: home?.backups)
            if let self, self.model.hasStarted { self.model.requestSync() }
        }
    }

    // MARK: Opening

    /// Whether this device's library syncs, and all of it is here.
    var isOn: Bool { model.isOn && !model.isGettingLibrary }

    /// How much on the Sync page needs the person, for a dot on the way there.
    var badge: Int { model.badge }

    /// Syncs, or looks whether there's a library to join. Call it once the
    /// library has opened, or there's none.
    func start() async {
        guard !isStarting, !model.hasStarted else { return }
        isStarting = true
        defer { isStarting = false }
        isLookingForLibrary = library.phase == .needsSetup && library.opened?.places != nil
        let patience = Task {
            try? await Task.sleep(for: .seconds(5))
            isLookingForLibrary = false
        }
        await service.serve(self)
        keepInStep()
        await model.start()
        isLookingForLibrary = false
        patience.cancel()
    }

    /// iCloud said that another device wrote something. The app may have been
    /// started for it.
    func syncAfterPush() async {
        await start()
        await model.syncWithFiles()
    }

    /// Syncs at once and every minute while the app is in front.
    func setActive(_ isActive: Bool) { model.setActive(isActive) }

    /// Stops syncing, for a model the app is replacing (switching test
    /// profiles, ``AppSession``). The library closes the store.
    func close() {
        following?.cancel()
        model.setActive(false)
    }

    // MARK: Following the library

    /// Has sync follow the library's saves, and the banners and the badge
    /// follow sync, for as long as the store lives.
    private func keepInStep() {
        following = Task { [weak self] in
            while !Task.isCancelled, let changes = self?.step() {
                for await _ in changes {}
            }
        }
    }

    /// One step; what it returns finishes at the next change.
    private func step() -> AsyncStream<Void> {
        let (changes, continuation) = AsyncStream<Void>.makeStream()
        let now = withObservationTracking {
            (saved: library.lastSavedAt, needsYou: model.isPaused, isGetting: model.isGettingLibrary)
        } onChange: {
            continuation.finish()
        }
        if now.saved != lastSave {
            lastSave = now.saved
            if model.isOn { model.requestSync() }
        }
        library.setSyncNeedsYou(now.needsYou)
        library.setGettingLibrary(now.isGetting)
        return changes
    }

    /// Asks iCloud to tell this device about changes, once. No other place
    /// can.
    private func subscribe() async {
        guard !isSubscribed, let cloud = await service.cloud, await service.places?.isCloud == true else { return }
        isSubscribed = true
        do { try await cloud.subscribe() } catch { isSubscribed = false }
        CloudAccess.registerForPushes()
    }

    // MARK: Words

    /// Read once, because asking the Mac for it can take a while.
    static let deviceName: String = {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        UIDevice.current.name
        #endif
    }()

    static var deviceKind: String {
        #if os(macOS)
        "mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        #endif
    }

    /// An error for the log, without the person's data. Outside iCloud, the
    /// reason can have the name of their folder in it.
    static func logged(_ error: any Error, isCloud: Bool = true) -> String {
        guard case ObjectStoreError.unavailable(let reason) = error else { return LibraryStore.logged(error) }
        return isCloud || placeReasons.contains(reason) ? "not reachable: \(reason)" : "not reachable"
    }

    /// SyncKit's own reasons, which name nothing of the person's.
    private static let placeReasons = [SyncPlaceStore.folderGone, SyncPlaceStore.noPlace, ServiceObjectStore.signedOut,
                                       ServiceObjectStore.storageFull, ServiceObjectStore.unreachable]
}

/// What SyncKit's screens ask of the app.
extension EncryptedSyncStore: RecordSyncHost {
    func savePendingEdits() async { await library.waitForPendingWrites() }

    func libraryContents() -> String? {
        guard library.phase == .ready else { return nil }
        let accounts = library.library.accounts.count, plans = library.library.plans.count
        let parts = [accounts > 0 ? Wording.count(accounts, "account") : nil, plans > 0 ? Wording.count(plans, "plan") : nil]
        let text = parts.compactMap { $0 }.joined(separator: " and ")
        return text.isEmpty ? nil : text
    }

    func willJoin() async throws {
        if library.phase == .ready { try await library.keepBackup(reason: "before syncing") }
    }

    func recordsChanged() async {
        // A library that's still arriving shows once all of it is here.
        await library.takeOverStored(opens: await service.phase != .catchingUp)
    }

    func didSync() async {
        if await service.phase == .on { await subscribe() }
    }

    func didFail(_ error: any Error) async {
        let isCloud = await service.places?.isCloud ?? true
        LibraryLog.notice("Sync didn't work: \(Self.logged(error, isCloud: isCloud))")
    }
}
