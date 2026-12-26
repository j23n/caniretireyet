import CloudSync
import DeviceSync
import Foundation
import Model
import Observation
import Storage
import SyncKitUI
#if canImport(UIKit)
import UIKit
#endif

/// End-to-end encrypted sync between the person's devices, through their
/// iCloud or another place they choose (docs/SYNC.md). It's off until they turn
/// it on.
///
/// With sync on, the library lives on this device (the local library folder)
/// and ``EncryptedLibrary`` keeps it in step with the other devices. The
/// library store reads and saves the folder as before. ``model`` runs sync and
/// holds what SyncKit's shared screens show, which do all the setting up; this
/// store tells them about the library (`LibrarySyncHost`), reloads what other
/// devices changed, and has what two devices changed at once (``review``).
@Observable @MainActor
final class EncryptedSyncStore {
    /// What SyncKit's screens show. It's there in every build: one that can't
    /// sync has no store, and says so.
    let model: SyncModel
    /// Whether sync is still looking for a library to join, so first
    /// launch waits. It doesn't wait long: the welcome shows one that turns up
    /// later too.
    private(set) var isLookingForLibrary = false
    /// Why sync's own files on this device couldn't be opened.
    private(set) var openingError: (any Error)?
    /// What the last sync that finished ran into in the library's files.
    private(set) var lastReport: LibrarySyncReport?
    /// Values two devices wrote at once (``review``).
    private(set) var conflicts: [SyncConflict] = []
    /// Conflicts the person settled and then undid, so they're asked again.
    var reopened: [ValueConflict] = []
    /// The last question answered since the app opened, until it's undone or
    /// put away.
    var lastChoice: SyncChoice?

    @ObservationIgnored let library: LibraryStore
    @ObservationIgnored let reviews = Memo<ReviewKey, SyncReview>()
    @ObservationIgnored private let locator: LibraryLocator
    @ObservationIgnored private let trial: SyncTrial?
    @ObservationIgnored private let isEnabled: Bool
    /// Keeps which place the library syncs through.
    @ObservationIgnored private let defaults: UserDefaults
    /// What the screens do goes through it (``model``).
    @ObservationIgnored let service = LibrarySyncService()
    @ObservationIgnored private var isOpening = false
    @ObservationIgnored private var encrypted: EncryptedLibrary?
    @ObservationIgnored private var following: Task<Void, Never>?
    /// The save that sync last heard of.
    @ObservationIgnored private var lastSave: Date?
    /// Whether the library in sync takes the place of the one that's open.
    @ObservationIgnored private var isReplacing = false
    /// Whether iCloud tells this device about changes.
    @ObservationIgnored private var isSubscribed = false

    /// The app's own folder in the one that the person picks, or in their
    /// account. Every device looks for this name: never change it.
    nonisolated static let placeName = "Last Monday Sync"

    /// How SyncKit's screens speak of the app and its library.
    static let app = SyncAppInfo(name: "Last Monday", tagline: "When could your last Monday at work be?", content: "library",
                                 isPlural: false, isInBackups: true, keepsOwnLibrary: true)

    /// `isEnabled` is false for previews, screen tests and test profiles:
    /// the store then never touches iCloud or the Keychain.
    /// A `trial` syncs through a folder instead, for a test profile.
    init(library: LibraryStore, preferences: AppPreferences, locator: LibraryLocator = LibraryLocator(), trial: SyncTrial? = nil,
         isEnabled: Bool) {
        self.library = library
        self.locator = locator
        self.trial = trial
        self.isEnabled = isEnabled
        defaults = preferences.defaults
        model = SyncModel(app: Self.app, service: service, defaults: preferences.defaults)
    }

    // MARK: Opening

    /// Whether this device's library syncs, and all of it is here.
    var isOn: Bool { model.isOn && !model.isGettingLibrary }

    /// How much on the Sync page needs the person, for a dot on the way there.
    var badge: Int { model.badge }

    /// Opens sync's state on this device and syncs, or looks whether there's
    /// a library to join. Call it once the library has opened, or there's
    /// none.
    func start() async {
        guard !isOpening, !model.hasStarted else { return }
        isOpening = true
        defer { isOpening = false }
        isLookingForLibrary = isEnabled && library.phase == .needsSetup
        let patience = Task {
            try? await Task.sleep(for: .seconds(5))
            isLookingForLibrary = false
        }
        await service.serve(self)
        if isEnabled { await open() }
        keepInStep()
        await model.start()
        isLookingForLibrary = false
        patience.cancel()
    }

    private func open() async {
        guard trial != nil || CloudAccess.isInThisBuild else { return }
        do {
            let folder = try stateFolder(), servicesFolder = try servicesFolder(), libraryFolder = try locator.localLibraryURL()
            let name = Self.deviceName, kind = Self.deviceKind, signInName = "\(Self.app.name) (\(name))"
            // UserDefaults is safe on any thread, but doesn't say so.
            nonisolated(unsafe) let defaults = defaults
            encrypted = try await service.open { [trial] in
                let secrets: any SecretStore = trial?.secrets ?? KeychainSecretStore(service: CloudAccess.keychainService)
                let cloud = trial == nil ? CloudKitObjectStore(container: CloudAccess.container, folder: folder, secrets: secrets) : nil
                // Google Drive and OneDrive appear once the app has a client ID
                // from each.
                let services = SyncServices(googleClientID: nil, microsoftClientID: nil, microsoftRedirect: nil,
                                            folder: servicesFolder, secrets: secrets, deviceName: signInName)
                let places = SyncPlaceStore(cloud: trial?.store ?? cloud, folderName: Self.placeName, reach: PickedFolderReach(),
                                            services: services, defaults: defaults)
                let library = try EncryptedLibrary(
                    library: libraryFolder, stateFolder: folder, store: places, secrets: secrets,
                    deviceName: name, deviceKind: kind, usesEnclave: trial == nil)
                return .init(library, places: places, cloud: cloud)
            }
            openingError = nil
        } catch {
            LibraryLog.error("Sync: its files on this device can't be opened")
            openingError = error
        }
    }

    /// Opens sync's state again after ``openingError``. `startingAgain` first
    /// deletes it, so this device joins its library anew: for state that can
    /// never be read again (`SyncError.unreadableCopy`).
    func reopen(startingAgain: Bool = false) async {
        guard openingError != nil, !isOpening else { return }
        isOpening = true
        defer { isOpening = false }
        if startingAgain, let folder = try? stateFolder() { try? FileManager.default.removeItem(at: folder) }
        await open()
        if openingError == nil { await model.sync() }
    }

    private func stateFolder() throws -> URL { try trial?.stateFolder ?? folder("Sync") }

    /// Where SyncKit keeps the list of an account's files, apart from its state.
    private func servicesFolder() throws -> URL { try trial?.servicesFolder ?? folder("SyncService") }

    private func folder(_ name: String) throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "CanIRetireYet", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
    }

    /// iCloud said that another device wrote something. The app may have been
    /// started for it.
    func syncAfterPush() async {
        await start()
        await model.syncWithFiles()
    }

    /// Syncs at once and every minute while the app is in front.
    func setActive(_ isActive: Bool) {
        model.setActive(isActive)
        if isActive, openingError != nil { Task { await reopen() } }
    }

    /// Lets go of sync's state, for a model the app is replacing (switching
    /// test profiles, ``AppSession``).
    func close() async {
        following?.cancel()
        model.setActive(false)
        await encrypted?.close()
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
            (saved: library.lastSavedAt, questions: review.questions.count, needsYou: model.isPaused, cards: cards)
        } onChange: {
            continuation.finish()
        }
        if now.saved != lastSave {
            lastSave = now.saved
            if model.isOn { model.requestSync() }
        }
        if model.appQuestions != now.questions { model.appQuestions = now.questions }
        if model.appCards.map(\.id) != now.cards.map(\.id) { model.appCards = now.cards }
        library.setSyncNeedsYou(now.needsYou)
        return changes
    }

    /// What the app adds at the top of the Sync page.
    private var cards: [SyncCard] {
        var cards: [SyncCard] = []
        if lastReport?.isLibraryMissing == true {
            cards.append(SyncCard(
                id: "app.missing", title: "The library’s files are gone",
                text: "They aren’t on this device any more. Nothing was deleted on your other devices."))
        }
        if lastReport?.unreadableFiles.isEmpty == false {
            cards.append(SyncCard(
                id: "app.unreadable", title: "Some files can’t be read",
                text: "Their changes don’t sync until they’re fixed. Files & backups, in Settings, lists them."))
        }
        return cards
    }

    /// Reads what only this store shows.
    private func read() async {
        guard let encrypted else { return }
        conflicts = await encrypted.conflicts()
    }

    /// Asks iCloud to tell this device about changes, once. No other place
    /// can.
    private func subscribe() async {
        guard !isSubscribed, let cloud = await service.cloud, await service.places?.isCloud == true else { return }
        isSubscribed = true
        do { try await cloud.subscribe() } catch { isSubscribed = false }
        CloudAccess.registerForPushes()
    }

    // MARK: Conflicts

    /// Writes the person's answers to conflicts, loads the files that change
    /// with them, and sends them. Use ``settle(_:)``.
    func writeAnswers(_ answers: [SyncAnswer]) async throws {
        guard let encrypted, isOn else { throw EncryptedSyncError.unavailable }
        await library.waitForPendingWrites()
        do { _ = try await encrypted.settle(answers) } catch {
            // Shows what counts instead.
            await library.refreshFromDisk()
            await read()
            throw error
        }
        await library.refreshFromDisk()
        await read()
        model.requestSync()
    }

    /// Shows conflicts without a second device, for previews and tests.
    func showConflicts(_ conflicts: [SyncConflict]) {
        guard !isEnabled else { return }
        self.conflicts = conflicts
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

    /// An error for the log, without the person's data, such as an account's
    /// name in a file's path. Outside iCloud, the reason can have the name of
    /// their folder in it.
    static func logged(_ error: any Error, isCloud: Bool = true) -> String {
        switch error {
        case ObjectStoreError.unavailable(let reason): isCloud || placeReasons.contains(reason) ? "not reachable: \(reason)" : "not reachable"
        case is ObjectStoreError, is SyncError, is EncryptedLibraryError: String(String(describing: error).prefix { $0 != "(" })
        default: "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    /// SyncKit's own reasons, which name nothing of the person's.
    private static let placeReasons = [SyncPlaceStore.folderGone, SyncPlaceStore.noPlace, ServiceObjectStore.signedOut,
                                       ServiceObjectStore.storageFull, ServiceObjectStore.unreachable]

    func describe(_ error: any Error) -> String {
        switch error {
        case let error as EncryptedSyncError: error.message
        case let error as LibraryStoreError: error.message
        case EncryptedLibraryError.noLibrary:
            "There's no library to work with. Open your library first, then try again."
        case EncryptedLibraryError.unreadableFiles(let paths):
            "Some library files can't be read, so nothing changed: \(paths.joined(separator: ", ")). Fix them, then try again."
        case EncryptedLibraryError.answeredAlready: SyncQuestionText.answeredAlready
        default: model.text.text(for: error)
        }
    }
}

/// What SyncKit's screens ask of the app.
extension EncryptedSyncStore: LibrarySyncHost {
    func savePendingEdits() async { await library.waitForPendingWrites() }

    func libraryContents() -> SyncContents? {
        guard library.phase == .ready else { return nil }
        let accounts = library.library.accounts.count, plans = library.library.plans.count
        let parts = [accounts > 0 ? Wording.count(accounts, "account") : nil, plans > 0 ? Wording.count(plans, "plan") : nil]
        let text = parts.compactMap { $0 }.joined(separator: " and ")
        return text.isEmpty ? nil : SyncContents(text)
    }

    func libraryFolder() -> URL? { library.phase == .ready ? library.folder : nil }

    func title(of file: LibraryFile) -> String? {
        let library = library.library
        return switch file {
        case .settings: "Settings"
        case .account(let id): library.accounts[id]?.name
        case .instrument(let id): library.instruments[id]?.name
        case .month(let month): AmountFormat.monthAndYear(month.firstDay)
        case .plan(let id), .baseline(let id, _), .headlines(let id, _): library.plans[id]?.name
        case .importProfile(let id): library.importProfiles[id]?.name
        }
    }

    func didLookForLibrary() async { await read() }

    func didJoin() { isReplacing = true }

    func didTurnOff() async {
        lastReport = nil
        await library.refreshFromDisk()
        await read()
    }

    func didFail(_ error: any Error) async {
        let isCloud = await service.places?.isCloud ?? true
        LibraryLog.notice("Sync didn't work: \(Self.logged(error, isCloud: isCloud))")
    }

    func didSync(_ report: LibrarySyncReport?) async {
        if let report { lastReport = report }
        guard let encrypted else { return }
        if await encrypted.phase == .on {
            // The library in sync is on this device. The app may have stopped
            // right after this one joined.
            if isReplacing || (library.phase == .needsSetup && report?.isLibraryMissing != true) {
                isReplacing = false
                await library.openSyncedLibrary()
            } else {
                await library.refreshFromDisk()
            }
            if report != nil { await subscribe() }
        }
        await read()
    }
}

enum EncryptedSyncError: Error, Equatable, LocalizedError {
    case unavailable

    var message: String { "Sync is still getting your library. Wait a moment and try again." }
    var errorDescription: String? { message }
}
