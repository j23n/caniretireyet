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
/// iCloud (docs/SYNC.md). It's off until they turn it on.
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
    /// Whether iCloud is still being asked for a library to join, so first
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
    /// Whether the library that's open is a plain one in iCloud Drive that
    /// another device moved into sync.
    private(set) var plainLibraryMoved = false
    /// Whether the library that's open is on this device, and iCloud Drive has
    /// another one that hasn't moved.
    private(set) var hasOtherLibraryInICloud = false
    /// Whether this device moved the plain library and still brings in what
    /// devices that weren't updated change there.
    private(set) var watchesPlainLibrary = false
    /// How many devices the library is on, this one included; 0 while sync
    /// is off.
    private(set) var deviceCount = 0

    @ObservationIgnored let library: LibraryStore
    @ObservationIgnored let reviews = Memo<ReviewKey, SyncReview>()
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let locator: LibraryLocator
    @ObservationIgnored private let trial: SyncTrial?
    @ObservationIgnored private let isEnabled: Bool
    /// What the screens do goes through it (``model``).
    @ObservationIgnored let service = LibrarySyncService()
    @ObservationIgnored private var isOpening = false
    @ObservationIgnored private var encrypted: EncryptedLibrary?
    @ObservationIgnored private var plain: PlainLibrary?
    @ObservationIgnored private var following: Task<Void, Never>?
    /// The save that sync last heard of.
    @ObservationIgnored private var lastSave: Date?
    /// Whether the library in sync takes the place of the one that's open.
    @ObservationIgnored private var isReplacing = false
    /// Whether iCloud tells this device about changes.
    @ObservationIgnored private var isSubscribed = false

    /// How SyncKit's screens speak of the app and its library.
    static let app = SyncAppInfo(name: "Last Monday", tagline: "When could your last Monday at work be?", content: "library",
                                 isPlural: false, isInBackups: true, keepsOwnLibrary: true)

    /// `isEnabled` is false for previews, screen tests and test profiles:
    /// the store then never touches iCloud or the Keychain.
    /// A `trial` syncs through a folder instead, for a test profile.
    init(library: LibraryStore, preferences: AppPreferences, locator: LibraryLocator = LibraryLocator(), trial: SyncTrial? = nil,
         isEnabled: Bool) {
        self.library = library
        self.preferences = preferences
        self.locator = locator
        self.trial = trial
        self.isEnabled = isEnabled
        model = SyncModel(app: Self.app, service: service, defaults: preferences.defaults)
    }

    // MARK: Opening

    /// Whether this device's library syncs, and all of it is here.
    var isOn: Bool { model.isOn && !model.isGettingLibrary }

    /// How much on the Sync page needs the person, for a dot on the way there.
    var badge: Int { model.badge }

    /// Whether the library that's open is the plain one in iCloud Drive.
    private var isPlainLibraryOpen: Bool { library.phase == .ready && library.location?.kind == .iCloud }

    /// Opens sync's state on this device and syncs, or looks whether iCloud
    /// has a library to join. Call it once the library has opened, or there's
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
        let files = CoordinatedFileAccess()
        plain = await locator.iCloudLibraryURL().map { PlainLibrary(url: $0, files: files) }
        do {
            let folder = try stateFolder(), libraryFolder = try locator.localLibraryURL()
            let name = Self.deviceName, kind = Self.deviceKind
            encrypted = try await service.open { [trial, plain] in
                if let trial {
                    let library = try EncryptedLibrary(
                        library: libraryFolder, stateFolder: folder, store: trial.store, secrets: trial.secrets,
                        deviceName: name, deviceKind: kind, plain: plain, usesEnclave: false)
                    return .init(library)
                }
                let secrets = KeychainSecretStore(service: CloudAccess.keychainService)
                let cloud = CloudKitObjectStore(container: CloudAccess.container, folder: folder, secrets: secrets)
                let library = try EncryptedLibrary(
                    library: libraryFolder, stateFolder: folder, store: cloud, secrets: secrets,
                    deviceName: name, deviceKind: kind, plain: plain)
                return .init(library, cloud: cloud)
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

    private func stateFolder() throws -> URL {
        if let trial { return trial.stateFolder }
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "CanIRetireYet", isDirectory: true)
            .appendingPathComponent("Sync", isDirectory: true)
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
            (saved: library.lastSavedAt, questions: review.questions.count, notice: notice, cards: cards,
             isInICloudDrive: isInICloudDrive)
        } onChange: {
            continuation.finish()
        }
        if now.saved != lastSave {
            lastSave = now.saved
            if model.isOn { model.requestSync() }
        }
        if model.appQuestions != now.questions { model.appQuestions = now.questions }
        if model.appCards.map(\.id) != now.cards.map(\.id) { model.appCards = now.cards }
        let place = now.isInICloudDrive ? "Your library is in iCloud Drive, as files that aren’t encrypted." : nil
        if model.libraryPlace != place { model.libraryPlace = place }
        library.setSyncNotice(now.notice)
        return changes
    }

    var notice: SyncNotice? {
        if plainLibraryMoved { return .joinNeeded }
        if model.isPaused { return .needsYou }
        return isInICloudDrive && !preferences.keepsLibraryInICloudDrive ? .isInICloudDrive : nil
    }

    /// Whether the library that's open is still the one in iCloud Drive, which
    /// turning on sync would move.
    var isInICloudDrive: Bool {
        isPlainLibraryOpen && encrypted != nil && model.hasStarted && !model.isOn && !plainLibraryMoved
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
        let isOff = await encrypted.phase == .off
        conflicts = await encrypted.conflicts()
        watchesPlainLibrary = await encrypted.watchesPlainLibrary
        deviceCount = isOff ? 0 : await service.devices().count
        plainLibraryMoved = isOff && isPlainLibraryOpen && plain?.hasMoved == true
        hasOtherLibraryInICloud = isOff && library.phase == .ready && library.location?.kind == .local
            && plain.map { $0.holdsLibrary && !$0.hasMoved } == true
    }

    /// Asks iCloud to tell this device about changes, once.
    private func subscribe() async {
        guard !isSubscribed, let cloud = await service.cloud else { return }
        isSubscribed = true
        do { try await cloud.subscribe() } catch { isSubscribed = false }
        CloudAccess.registerForPushes()
    }

    // MARK: The library in iCloud Drive

    /// Opens the library in iCloud Drive instead of the one on this device, so
    /// that one moves into sync (``hasOtherLibraryInICloud``).
    func useLibraryInICloud() async throws {
        try await library.useICloudLibrary()
        await read()
    }

    /// Puts the library that was in iCloud Drive before it moved back, on every
    /// device. A copy of the library as it is goes to `backups/` first.
    func restoreOriginal() async throws {
        guard let encrypted else { return }
        await library.waitForPendingWrites()
        lastReport = try await encrypted.restorePlainLibrary()
        await library.reloadAll()
        await model.sync()
    }

    /// Deletes the plain library's files from iCloud Drive, once every
    /// device has joined. A copy of them goes to `backups/` on this device.
    func removePlainLibrary() async throws {
        guard let encrypted else { return }
        try await encrypted.removePlainLibrary()
        await read()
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
    /// name in a file's path.
    static func logged(_ error: any Error) -> String {
        switch error {
        case ObjectStoreError.unavailable(let reason): "not reachable: \(reason)"
        case is ObjectStoreError, is SyncError, is EncryptedLibraryError: String(String(describing: error).prefix { $0 != "(" })
        default: "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case let error as EncryptedSyncError: error.message
        case let error as LibraryStoreError: error.message
        case EncryptedLibraryError.noLibrary:
            "There's no library to work with. Open your library first, then try again."
        case EncryptedLibraryError.unreadableFiles(let paths):
            "Some library files can't be read, so nothing changed: \(paths.joined(separator: ", ")). Fix them, then try again."
        case EncryptedLibraryError.answeredAlready: SyncQuestionText.answeredAlready
        default: SyncText(app: app).text(for: error)
        }
    }
}

/// What SyncKit's screens ask of the app.
extension EncryptedSyncStore: LibrarySyncHost {
    func savePendingEdits() async { await library.waitForPendingWrites() }

    func opensPlainLibrary() -> Bool { isPlainLibraryOpen }

    func libraryContents() -> SyncContents? {
        guard library.phase == .ready else { return nil }
        let accounts = library.library.accounts.count, plans = library.library.plans.count
        let parts = [accounts > 0 ? Wording.count(accounts, "account") : nil, plans > 0 ? Wording.count(plans, "plan") : nil]
        let text = parts.compactMap { $0 }.joined(separator: " and ")
        return text.isEmpty ? nil : SyncContents(text)
    }

    func libraryFolder() -> URL? {
        guard library.phase == .ready, let location = library.location, location.kind == .local else { return nil }
        return location.url
    }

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

    func didFail(_ error: any Error) { LibraryLog.notice("Sync didn't work: \(Self.logged(error))") }

    func didSync(_ report: LibrarySyncReport?) async {
        if let report { lastReport = report }
        guard let encrypted else { return }
        if await encrypted.phase == .on {
            // The library in sync is on this device. The app may have stopped
            // right after this one was set up or joined.
            if isReplacing || (preferences.libraryLocation != .local && report?.isLibraryMissing != true) {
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
