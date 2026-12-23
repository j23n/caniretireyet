import CloudSync
import DeviceSync
import Foundation
import LocalAuthentication
import Observation
import Storage
#if canImport(UIKit)
import UIKit
#endif

/// End-to-end encrypted sync between the person's devices (docs/SYNC.md).
///
/// With sync on, the library lives on this device (the local library
/// folder) and ``EncryptedLibrary`` keeps it in step with the other devices
/// through a folder of sealed objects in the app's iCloud container, outside
/// `Documents/`. The library store reads and saves the folder as before; this
/// store syncs after saves, when the app becomes active and every minute,
/// and asks the library store to reload what other devices changed.
///
/// There's no switch: every library syncs this way. Until this device does,
/// ``setup`` says what the person must do, and the root view asks for it. A
/// plain library in iCloud Drive moves once, as part of that, and a device that
/// still opens it is told that it moved.
@Observable @MainActor
final class EncryptedSyncStore {
    enum State: Equatable, Sendable {
        /// Not in this profile, or iCloud Drive isn't available. The library
        /// works on this device meanwhile.
        case unavailable
        /// This device isn't set up yet (``setup``).
        case off
        /// Joined, and still getting the library from the other devices.
        case catchingUp
        case on
        /// Another device removed this one.
        case removed
    }

    private(set) var state: State = .unavailable
    private(set) var isSyncing = false
    private(set) var lastSynced: Date?
    /// The last thing that went wrong, for the Encrypted sync screen.
    private(set) var lastError: String?
    private(set) var lastReport: LibrarySyncReport?
    private(set) var devices: [SyncDevice] = []
    /// Values two devices wrote at once (``review``).
    private(set) var conflicts: [SyncConflict] = []
    /// Conflicts the person settled and then undid, so they're asked again.
    var reopened: [ValueConflict] = []
    /// The last question answered since the app opened, until it's undone or
    /// put away.
    var lastChoice: SyncChoice?
    private(set) var recoveryCodeSavedAt: Date?
    /// Whether another device changed the recovery code, so one saved here
    /// opens nothing new.
    private(set) var recoveryCodeChanged = false
    /// Whether iCloud doesn't show everything the other devices wrote, so
    /// recovering needs the person's word that losing it is fine.
    private(set) var recoveryIsIncomplete = false
    /// The lists of devices to choose from when recovering can't tell which
    /// one counts, because two devices removed each other.
    private(set) var recoverySides: [KeyringSide] = []
    /// The one chosen for the last try.
    private(set) var recoverySide: KeyringSide?
    /// Whether this iCloud account already has a vault, so this device joins
    /// it instead of setting one up; `nil` while that isn't known.
    private(set) var vaultExists: Bool?
    /// Whether this device still opens a plain library in iCloud Drive that
    /// another device moved to encrypted sync.
    private(set) var plainLibraryMoved = false
    /// Whether the library that's open is on this device, and iCloud Drive has
    /// another one that hasn't moved.
    private(set) var hasOtherLibraryInICloud = false
    /// Whether iCloud is still being asked for another device's library, so
    /// first launch waits.
    private(set) var isLookingForLibrary = false
    /// Whether the person can't get into the synced library any more and
    /// starts another one.
    private(set) var startsOver = false
    /// Whether the person put ``setup`` off until the app opens again.
    private(set) var isSetupPostponed = false
    /// Whether this device moved the plain library and still brings in what
    /// devices that weren't updated change there.
    private(set) var watchesPlainLibrary = false

    /// The code this device shows while adding another device.
    private(set) var offeredCode: PairingCode?
    /// The new device's request, once it arrives, for the person to approve.
    private(set) var pendingRequest: JoinRequest?
    /// The code this device is joining with, and how far it got.
    private(set) var joiningCode: PairingCode?
    private(set) var joinProgress: JoinProgress?

    @ObservationIgnored let library: LibraryStore
    @ObservationIgnored let reviews = Memo<ReviewKey, SyncReview>()
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let locator: LibraryLocator
    @ObservationIgnored private let trial: SyncTrial?
    @ObservationIgnored private let isEnabled: Bool
    @ObservationIgnored private var engine: EncryptedLibrary?
    @ObservationIgnored private var plain: PlainLibrary?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var offerTask: Task<Void, Never>?
    @ObservationIgnored private var offeredAt: Date?
    @ObservationIgnored private var joinTask: Task<Void, Never>?
    @ObservationIgnored private var lookup: Task<Bool, Never>?
    @ObservationIgnored private var isStarting = false
    /// Whether iCloud reported a vault that isn't listed on this device yet;
    /// `nil` until it was asked.
    @ObservationIgnored private var foundVault: Bool?

    /// Whether sync goes through a folder in place of iCloud (``SyncTrial``).
    var isTrial: Bool { trial != nil }

    /// How often sync runs while nothing else asks for it.
    static let interval: TimeInterval = 60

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
    }

    // MARK: Setting up

    /// What must be done before this device's library syncs; `nil` for nothing.
    var setup: SyncSetup? {
        let phase: SyncPhase
        switch state {
        case .unavailable: return nil
        case .off: phase = .off
        case .catchingUp: phase = .catchingUp
        case .on: phase = .on
        case .removed: phase = .removed
        }
        return .needed(phase: phase, vaultExists: vaultExists, plainLibraryMoved: plainLibraryMoved, startsOver: startsOver,
                       hasLibrary: library.phase == .ready && !library.isReadOnly)
    }

    /// Opens the app without ``setup`` until the next launch: to look at the
    /// library before this device joins, or after setting up failed.
    func postponeSetup() { isSetupPostponed = true }

    /// Sets sync up again beside a library nobody can get into any more.
    func startOver() async {
        startsOver = true
        isSetupPostponed = false
        await refresh()
    }

    // MARK: Starting

    /// Starts asking iCloud whether another device has a synced library, on a
    /// device without one. It takes a few seconds, so call it while the library
    /// opens.
    func lookForLibrary() {
        guard isEnabled, preferences.libraryLocation == nil, locator.isICloudAvailable else { return }
        isLookingForLibrary = true
        lookup = Task { [locator] in await locator.containsSyncedLibrary() }
    }

    /// Finds the store in iCloud and this device's sync state, and starts
    /// syncing. Call after the library has opened. Before this device is set
    /// up, it only looks whether another one is.
    func start() async {
        guard isEnabled, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        if engine == nil { await makeEngine() }
        await refresh()
        if state == .off, vaultExists != true {
            // Without the answer this device could set up a second vault.
            let lookup = lookup ?? Task { [locator] in await locator.containsSyncedLibrary() }
            self.lookup = nil
            foundVault = await lookup.value
            await refresh()
        }
        isLookingForLibrary = false
        switch state {
        case .unavailable: break
        case .off: waitForSetup()
        case .catchingUp: startCatchingUp()
        case .removed: startLoop()
        case .on:
            // The app may have stopped right after this device was set up.
            if preferences.libraryLocation != .local { await openLibraryOnThisDevice() }
            startLoop()
        }
    }

    private func makeEngine() async {
        guard let documents = await locator.iCloudLibraryURL() else { return }
        do {
            let access = CoordinatedFileAccess()
            let container = documents.deletingLastPathComponent()
            let store = FolderObjectStore(
                folder: container.appendingPathComponent(LibraryLocator.syncFolderName, isDirectory: true),
                files: StoreFolderAccess(access, container: container))
            let plain = PlainLibrary(url: documents, files: access)
            let secrets: any SecretStore = trial?.secrets ?? KeychainSecrets()
            engine = try EncryptedLibrary(
                library: try locator.localLibraryURL(), stateFolder: try stateFolder(), store: trial?.pausable(store) ?? store,
                secrets: secrets, deviceName: Self.deviceName, deviceKind: Self.deviceKind, plain: plain, usesEnclave: trial == nil)
            self.plain = plain
        } catch {
            lastError = Self.describe(error)
        }
    }

    /// Looks every few seconds whether another device set sync up meanwhile,
    /// so this one joins it instead.
    private func waitForSetup() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self, self.state == .off else { return }
                await self.refresh()
            }
        }
    }

    /// Whether this device was set up before, whatever iCloud says now.
    private var hasSynced: Bool {
        guard let folder = try? stateFolder() else { return false }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("library.plist").path)
    }

    private func stateFolder() throws -> URL {
        if let trial { return trial.stateFolder }
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "CanIRetireYet", isDirectory: true)
            .appendingPathComponent("Sync", isDirectory: true)
    }

    /// The app became active: sync now, or look again whether iCloud Drive is
    /// there.
    func becameActive() {
        if engine == nil, library.phase != .starting {
            Task { await start() }
        } else {
            Task { await syncNow() }
        }
    }

    // MARK: Syncing

    /// Sends and fetches everything new, then reloads the files other
    /// devices changed.
    func syncNow() async {
        // A removal can be undone, when devices removed each other.
        guard let engine, state == .on || state == .removed && joiningCode == nil, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        await library.waitForPendingWrites()
        do {
            lastReport = try await engine.sync()
            lastError = nil
        } catch SyncError.removed {
            // The screen and the banner say so.
            lastError = nil
        } catch {
            lastError = Self.describe(error)
        }
        // Even a sync that failed may have written files that came in before.
        await library.refreshFromDisk()
        await refresh()
    }

    /// Writes the person's answers to conflicts, loads the files that change
    /// with them, and sends them. Use ``settle(_:)``.
    func writeAnswers(_ answers: [SyncAnswer]) async throws {
        guard let engine, state == .on else { throw EncryptedSyncError.unavailable }
        await library.waitForPendingWrites()
        do { _ = try await engine.settle(answers) } catch {
            // Shows what counts instead.
            await library.refreshFromDisk()
            await refresh()
            throw error
        }
        await library.refreshFromDisk()
        await refresh()
        Task { await syncNow() }
    }

    /// Shows conflicts without a second device, for previews and tests.
    func showConflicts(_ conflicts: [SyncConflict]) {
        guard !isEnabled else { return }
        self.conflicts = conflicts
    }

    /// Syncs every ``interval`` seconds, and a few seconds after a save.
    private func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            var lastRun = Date.distantPast
            var lastSave: Date?
            while !Task.isCancelled {
                guard let self else { return }
                let saved = self.library.lastSavedAt
                if saved != lastSave || Date().timeIntervalSince(lastRun) > Self.interval {
                    lastSave = saved
                    lastRun = Date()
                    await self.syncNow()
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func stopLoop() {
        loop?.cancel()
        loop = nil
    }

    /// Reads the engine's state for the screen, and whether the plain
    /// library this device opens moved.
    private func refresh() async {
        guard let engine else {
            library.setSyncNotice(isEnabled && preferences.libraryLocation == .local && hasSynced ? .paused : nil)
            return
        }
        switch await engine.phase {
        case .on: state = .on
        case .off: state = .off
        case .catchingUp: state = .catchingUp
        case .removed: state = .removed
        }
        devices = await engine.devices()
        conflicts = await engine.conflicts()
        lastSynced = await engine.lastSynced
        recoveryCodeSavedAt = await engine.recoveryCodeSavedAt
        watchesPlainLibrary = await engine.watchesPlainLibrary
        recoveryCodeChanged = await engine.recoveryCodeChanged
        if state == .off { vaultExists = (try? await engine.vaultExists()).flatMap { $0 ? true : foundVault } }
        // First launch looks for its marker too, once the plain files are gone.
        plainLibraryMoved = state == .off && library.location?.kind != .local && plain?.hasMoved == true
        hasOtherLibraryInICloud = state == .off && library.location?.kind == .local && plain.map { $0.holdsLibrary && !$0.hasMoved } == true
        library.setSyncNotice(state == .removed ? .removed : setup == .join && library.phase == .ready ? .joinNeeded
            : heldFor.isEmpty ? nil : .deviceInQuestion)
    }

    /// Sets up encrypted sync on this device, the first one, once the person
    /// saved `code`. A library in iCloud Drive moves into it: its files are
    /// copied to this device and stay as they are, and a note beside them
    /// tells the other devices to join. From then on the library is on this
    /// device.
    func setUp(savedCode code: RecoveryCode) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        await library.waitForPendingWrites()
        do {
            if library.location?.kind == .iCloud {
                try await engine.moveFromICloudDrive(savedCode: code, besidesOthers: startsOver)
            } else {
                try await engine.start(savedCode: code, besidesOthers: startsOver)
            }
        } catch {
            // Another device may have been first.
            await refresh()
            throw error
        }
        startsOver = false
        await openLibraryOnThisDevice()
        startLoop()
    }

    /// Opens the library in iCloud Drive instead of the one on this device, so
    /// that one moves into sync (``hasOtherLibraryInICloud``).
    func useLibraryInICloud() async throws {
        try await library.useICloudLibrary()
        await refresh()
    }

    /// Opens the library on this device, where sync keeps it.
    private func openLibraryOnThisDevice() async {
        preferences.libraryLocation = .local
        library.setSyncNotice(nil)
        await library.start()
        await refresh()
    }

    /// Puts the library that was in iCloud Drive before it moved back, on every
    /// device. A copy of the library as it is goes to `backups/` first.
    func restoreOriginal() async throws {
        guard let engine else { return }
        await library.waitForPendingWrites()
        lastReport = try await engine.restorePlainLibrary()
        await library.reloadAll()
        await syncNow()
    }

    // MARK: Joining

    /// Starts joining the vault with the code another device shows. The
    /// library on this device is replaced by the one in sync; a copy of its
    /// files goes to `backups/` first. With `keepingEdits`, its files go
    /// into sync as this device's edits instead.
    func join(with text: String, keepingEdits: Bool = false) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        guard let code = PairingCode(text, app: EncryptedLibrary.appID) else { throw EncryptedSyncError.invalidCode }
        stopLoop()
        await library.waitForPendingWrites()
        do { try await engine.requestToJoin(with: code, keepingEdits: keepingEdits) } catch {
            resumeLoop()
            throw error
        }
        joiningCode = code
        joinProgress = .waiting
        joinTask?.cancel()
        joinTask = Task { [weak self] in
            let started = Date()
            while !Task.isCancelled, Date().timeIntervalSince(started) < PairingCode.lifetime {
                guard let self else { return }
                do {
                    let progress = try await engine.continueJoining(with: code)
                    guard !Task.isCancelled else { return }
                    self.joinProgress = progress
                    if progress == .joined {
                        await self.finishJoining()
                        return
                    }
                } catch ObjectStoreError.unavailable {
                    // No connection for a moment.
                } catch {
                    guard !Task.isCancelled else { return }
                    await self.stopJoining()
                    self.lastError = Self.describe(error)
                    return
                }
                try? await Task.sleep(for: .seconds(2))
            }
            guard !Task.isCancelled else { return }
            await self?.stopJoining()
        }
    }

    /// The person says that the other device shows the same number. Until
    /// then this device joins nothing.
    func confirmJoining() async throws {
        guard let engine, let code = joiningCode else { return }
        try await engine.confirmJoining(with: code)
        joinProgress = .waitingForApproval
    }

    /// Stops waiting for the other device. Nothing here has changed.
    func cancelJoining() async {
        joinTask?.cancel()
        await stopJoining()
    }

    private func stopJoining() async {
        joinTask = nil
        joiningCode = nil
        joinProgress = nil
        try? await engine?.cancelJoining()
        await refresh()
        resumeLoop()
    }

    /// Goes on with what runs in the background in this state.
    private func resumeLoop() {
        switch state {
        case .on, .removed: startLoop()
        case .catchingUp: startCatchingUp()
        case .off: waitForSetup()
        case .unavailable: break
        }
    }

    private func finishJoining() async {
        joinTask = nil
        joiningCode = nil
        joinProgress = nil
        await refresh()
        startCatchingUp()
    }

    /// Syncs until the library is here, then opens it. The files on this
    /// device stay until all of it has arrived.
    private func startCatchingUp() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.syncBeforeOpening()
                if self.state != .catchingUp { break }
                try? await Task.sleep(for: .seconds(3))
            }
            guard !Task.isCancelled, let self, self.state == .on else { return }
            await self.openLibraryOnThisDevice()
            self.startLoop()
        }
    }

    /// A sync that brings the library, so it runs before that opens.
    private func syncBeforeOpening() async {
        guard let engine else { return }
        do {
            lastReport = try await engine.sync()
            lastError = nil
        } catch {
            lastError = Self.describe(error)
        }
        await refresh()
    }

    /// Opens the library in sync with the recovery code when no other device
    /// is left. The other devices are removed, and the library on this device
    /// is replaced; a copy of its files goes to `backups/` first.
    /// `side`: the list of devices to go on with, from ``recoverySides``.
    func recover(with text: String, side: KeyringSide? = nil, acceptingLosses: Bool = false) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        guard let code = RecoveryCode(text) else { throw EncryptedSyncError.invalidCode }
        stopLoop()
        await library.waitForPendingWrites()
        do {
            lastReport = try await engine.recover(with: code, side: side?.id, acceptingLosses: acceptingLosses)
            lastError = nil
            recoveryIsIncomplete = false
            recoverySides = []
            recoverySide = nil
        } catch {
            recoveryIsIncomplete = error as? SyncError == .incomplete
            recoverySide = side
            if [.keyringStalemate, .keyringIncomplete].contains(error as? SyncError) {
                recoverySides = (try? await engine.keyringSides(with: code)) ?? []
            }
            await refresh()
            resumeLoop()
            throw error
        }
        await openLibraryOnThisDevice()
        startLoop()
    }

    // MARK: Adding a device

    /// Shows a code for a new device, and waits for its request.
    func offerCode() {
        guard let engine else { return }
        let code = PairingCode(app: EncryptedLibrary.appID)
        let offeredAt = Date()
        offeredCode = code
        self.offeredAt = offeredAt
        pendingRequest = nil
        offerTask?.cancel()
        offerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    if let request = try await engine.joinRequest(for: code, offeredAt: offeredAt) {
                        guard !Task.isCancelled else { return }
                        self.pendingRequest = request
                        return
                    }
                } catch ObjectStoreError.unavailable {
                    // No connection for a moment.
                } catch {
                    guard !Task.isCancelled else { return }
                    self.lastError = Self.describe(error)
                    self.offeredCode = nil
                    return
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Adds the new device, once the person compared the numbers and
    /// confirms with Face ID, Touch ID or the device's passcode.
    func approve() async throws {
        guard let engine, let code = offeredCode, let offeredAt, let request = pendingRequest else { return }
        let context = LAContext()
        guard try await context.evaluatePolicy(
            .deviceOwnerAuthentication, localizedReason: "Add \(request.name) to encrypted sync") else { return }
        try await engine.approve(request, for: code, offeredAt: offeredAt)
        offeredCode = nil
        pendingRequest = nil
        await refresh()
    }

    /// Takes the code back, whether or not a device used it.
    func cancelOffer() async {
        offerTask?.cancel()
        offerTask = nil
        if let engine, let code = offeredCode { try? await engine.cancelOffer(code) }
        offeredCode = nil
        pendingRequest = nil
    }

    // MARK: Devices and codes

    func remove(_ device: SyncDevice) async throws {
        guard let engine else { return }
        try await engine.remove(device.id)
        await refresh()
        await syncNow()
    }

    /// The devices that someone removed and that are back all the same. This
    /// one sends no changes until the person decides about each.
    var heldFor: [SyncDevice] { devices.filter { lastReport?.sync.heldFor.contains($0.id) == true } }

    /// Lets a device stay that another one removed.
    func trust(_ device: SyncDevice) async throws {
        try await engine?.trust(device.id)
        await syncNow()
    }

    /// The devices listed here are the ones that sync, after the recovery
    /// code was changed on two devices at once.
    func keepThisList() async throws {
        try await engine?.giveUpOtherSides()
        await syncNow()
    }

    /// Replaces the recovery code; needs the current one.
    func changeRecoveryCode(from current: String, to new: RecoveryCode) async throws {
        guard let engine else { return }
        guard let current = RecoveryCode(current) else { throw EncryptedSyncError.invalidCode }
        try await engine.changeRecoveryCode(from: current, to: new)
        await refresh()
    }

    /// The person has seen that the recovery code changed.
    func acknowledgeRecoveryCodeChange() async throws {
        try await engine?.acknowledgeRecoveryCodeChange()
        await refresh()
    }

    /// Deletes the plain library's files from iCloud Drive, once every
    /// device has joined. A copy of them goes to `backups/` on this device.
    func removePlainLibrary() async throws {
        guard let engine else { return }
        try await engine.removePlainLibrary()
        await refresh()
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

    static func describe(_ error: any Error) -> String {
        switch error {
        case let error as EncryptedSyncError: return error.message
        case let error as EncryptedLibraryError:
            switch error {
            case .noLibrary:
                return "There's no library to work with. Open your library first, then try again."
            case .unreadableFiles(let paths):
                return "Some library files can't be read, so nothing changed: \(paths.joined(separator: ", ")). Fix them, then try again."
            case .answeredAlready:
                return SyncQuestionText.answeredAlready
            }
        case let error as SyncError:
            switch error {
            case .damaged, .untrusted, .unknownKeyring:
                return "Something in the sync folder didn't check out, so it wasn't used."
            case .alreadySetUp:
                return "Another of your devices already syncs a library in this iCloud account. Add this device with a code from there."
            case .notSetUp:
                return "This device doesn't sync yet. Add it with a code from one of your other devices."
            case .removed:
                return "This device was removed from encrypted sync on another device."
            case .wrongCode:
                return "That code doesn't open your encrypted library."
            case .codeExpired:
                return "The code expired. Show a new one on your other device."
            case .incomplete:
                return "iCloud doesn't show everything your other devices wrote yet. Wait a while and try again."
            case .needsNewerApp:
                return "Another device uses a newer version of encrypted sync. Update the app to keep syncing."
            case .keyringIncomplete:
                return "iCloud doesn't show every change to your devices yet. Wait a while and try again, or choose which devices to go on with."
            case .notOnEverySide:
                return "Your devices don't agree whether that one is in sync. Add it again afterwards."
            case .keyringStalemate:
                return "Two of your devices removed each other. Choose which devices to go on with."
            case .replaced:
                return "iCloud holds something else under a name this device wrote. Sync stopped to be safe."
            case .inUse:
                return "Another copy of the app is syncing this library. Quit it, then open this one again."
            case .unreadableCopy:
                return "Sync's own files on this device can't be read, so it doesn't sync. Your library isn't affected."
            case .notReady:
                return "This device is still getting what your other devices wrote. Wait a moment and try again."
            case .thisDevice:
                return "A device can't remove itself. Remove it on another of your devices."
            case .deleted, .tooLarge, .unsound, .contentLost, .notUploadedYet, .notDownloaded:
                return "One of the library's files couldn't be synced."
            }
        case let error as ObjectStoreError:
            if case .unavailable = error { return "iCloud Drive isn't reachable right now. Sync tries again later." }
            return "A sync file in iCloud Drive is missing. Sync tries again later."
        default:
            return error.localizedDescription
        }
    }
}

enum EncryptedSyncError: Error, Equatable, LocalizedError {
    case unavailable
    case invalidCode

    var message: String {
        switch self {
        case .unavailable: "Sync needs iCloud Drive. Sign in to iCloud and turn on iCloud Drive for this app."
        case .invalidCode: "That code isn't complete. Check each character and try again."
        }
    }

    var errorDescription: String? { message }
}
