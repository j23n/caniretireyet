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
/// folder) and ``SyncEngine`` keeps it in step with the other devices
/// through a folder of sealed objects in the app's iCloud container, outside
/// `Documents/`. The library store reads and saves the folder as before; this
/// store syncs after saves, when the app becomes active and every minute,
/// and asks the library store to reload what other devices changed.
///
/// It also moves a plain library in iCloud Drive into encrypted sync once,
/// and tells a device that still opens that plain library that it moved.
@Observable @MainActor
final class EncryptedSyncStore {
    enum State: Equatable, Sendable {
        /// Not in this build or profile, or iCloud Drive isn't available.
        case unavailable
        case off
        case on
        /// Another device removed this one.
        case removed
    }

    private(set) var state: State = .unavailable
    private(set) var isSyncing = false
    private(set) var lastSynced: Date?
    /// The last thing that went wrong, for the Encrypted sync screen.
    private(set) var lastError: String?
    private(set) var lastReport: SyncReport?
    private(set) var devices: [SyncDevice] = []
    private(set) var conflicts: [SyncConflict] = []
    private(set) var recoveryCodeSavedAt: Date?
    /// Whether this iCloud account already has a vault, so this device joins
    /// it instead of setting one up.
    private(set) var vaultExists = false
    /// Whether this device still opens a plain library in iCloud Drive that
    /// another device moved to encrypted sync.
    private(set) var plainLibraryMoved = false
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

    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let locator: LibraryLocator
    @ObservationIgnored private let isEnabled: Bool
    @ObservationIgnored private var engine: SyncEngine?
    @ObservationIgnored private var plain: PlainLibrary?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var offerTask: Task<Void, Never>?
    @ObservationIgnored private var offeredAt: Date?
    @ObservationIgnored private var joinTask: Task<Void, Never>?

    /// How often sync runs while nothing else asks for it.
    static let interval: TimeInterval = 60

    /// `isEnabled` is false for previews, screen tests and test profiles:
    /// the store then never touches iCloud or the Keychain.
    init(library: LibraryStore, preferences: AppPreferences, locator: LibraryLocator = LibraryLocator(), isEnabled: Bool) {
        self.library = library
        self.preferences = preferences
        self.locator = locator
        self.isEnabled = isEnabled
    }

    // MARK: Starting

    /// Finds the store in iCloud and this device's sync state, and starts
    /// syncing when sync is on. Call after the library has opened.
    func start() async {
        guard isEnabled, engine == nil else {
            await refresh()
            return
        }
        guard let documents = await locator.iCloudLibraryURL() else { return }
        do {
            let support = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent(Bundle.main.bundleIdentifier ?? "CanIRetireYet", isDirectory: true)
            let objects = FolderObjectStore(
                folder: documents.deletingLastPathComponent().appendingPathComponent("Sync", isDirectory: true),
                files: CoordinatedFileAccess())
            let plain = PlainLibrary(url: documents, files: CoordinatedFileAccess())
            engine = try SyncEngine(
                library: try locator.localLibraryURL(), stateFolder: support.appendingPathComponent("Sync", isDirectory: true),
                objects: objects, secrets: KeychainSecrets(), deviceName: Self.deviceName, kind: Self.deviceKind, plain: plain)
            self.plain = plain
        } catch {
            lastError = Self.describe(error)
            return
        }
        await refresh()
        if state == .on { startLoop() }
    }

    /// The app became active: sync now.
    func becameActive() {
        guard state == .on else { return }
        Task { await syncNow() }
    }

    // MARK: Syncing

    /// Sends and fetches everything new, then reloads the files other
    /// devices changed.
    func syncNow() async {
        guard let engine, state == .on, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        await library.waitForPendingWrites()
        do {
            let report = try await engine.sync()
            lastReport = report
            lastError = nil
            if !report.changedPaths.isEmpty { await library.refreshFromDisk() }
        } catch {
            lastError = Self.describe(error)
        }
        await refresh()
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
        guard let engine else { return }
        switch await engine.phase {
        case .on: state = .on
        case .off: state = .off
        case .removed: state = .removed
        }
        devices = await engine.devices()
        conflicts = await engine.conflicts
        lastSynced = await engine.lastSynced
        recoveryCodeSavedAt = await engine.recoveryCodeSavedAt
        watchesPlainLibrary = await engine.watchesPlainLibrary
        if state != .on { vaultExists = (try? await engine.vaultExists()) ?? false }
        plainLibraryMoved = state != .on && library.location?.kind == .iCloud && plain?.hasMoved == true
        library.setMovedToEncryptedSync(plainLibraryMoved)
    }

    // MARK: Turning on

    /// Sets up encrypted sync on this device, the first one, once the person
    /// saved `code`. A library in iCloud Drive moves into it: its files are
    /// copied to this device, and a note in the iCloud folder tells the
    /// other devices to join. From then on the library is on this device.
    func turnOn(savedCode code: RecoveryCode) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        await library.waitForPendingWrites()
        if library.location?.kind == .iCloud {
            try await engine.moveToEncryptedSync(savedCode: code)
        } else {
            try await engine.start(savedCode: code)
        }
        await openLibraryOnThisDevice()
        startLoop()
    }

    /// Opens the library on this device, where sync keeps it.
    private func openLibraryOnThisDevice() async {
        preferences.libraryLocation = .local
        library.setMovedToEncryptedSync(false)
        await library.start()
        await refresh()
    }

    // MARK: Joining

    /// Starts joining the vault with the code another device shows. The
    /// library on this device is replaced by the vault's; a copy of its
    /// files goes to `backups/` first. With `carryingEdits`, its files go
    /// into the vault as this device's edits instead.
    func join(with text: String, carryingEdits: Bool = false) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        guard let code = PairingCode(text) else { throw EncryptedSyncError.invalidCode }
        stopLoop()
        await library.waitForPendingWrites()
        try await engine.requestToJoin(with: code, carryingEdits: carryingEdits)
        joiningCode = code
        joinProgress = .waiting
        joinTask?.cancel()
        joinTask = Task { [weak self] in
            let started = Date()
            while !Task.isCancelled, Date().timeIntervalSince(started) < PairingCode.lifetime {
                guard let self else { return }
                do {
                    let progress = try await engine.continueJoining(with: code)
                    self.joinProgress = progress
                    if progress == .joined {
                        await self.finishJoining()
                        return
                    }
                } catch {
                    self.lastError = Self.describe(error)
                    self.cancelJoining()
                    return
                }
                try? await Task.sleep(for: .seconds(2))
            }
            self?.cancelJoining()
        }
    }

    /// Stops waiting for the other device.
    func cancelJoining() {
        joinTask?.cancel()
        joinTask = nil
        joiningCode = nil
        joinProgress = nil
    }

    private func finishJoining() async {
        joiningCode = nil
        joinProgress = nil
        await refresh()
        await syncNowWhileOpening()
        await openLibraryOnThisDevice()
        startLoop()
    }

    /// The first sync of a device that just joined: it brings the library,
    /// so it runs before the library opens.
    private func syncNowWhileOpening() async {
        guard let engine else { return }
        do {
            lastReport = try await engine.sync()
            lastError = nil
        } catch {
            lastError = Self.describe(error)
        }
    }

    /// Opens the vault with the recovery code when no other device is left.
    /// The other devices are removed, and the library on this device is
    /// replaced by the vault's.
    func recover(with text: String) async throws {
        guard let engine else { throw EncryptedSyncError.unavailable }
        guard let code = RecoveryCode(text) else { throw EncryptedSyncError.invalidCode }
        stopLoop()
        await library.waitForPendingWrites()
        try await engine.recover(with: code)
        await refresh()
        await syncNowWhileOpening()
        await openLibraryOnThisDevice()
        startLoop()
    }

    // MARK: Adding a device

    /// Shows a code for a new device, and waits for its request.
    func offerCode() {
        guard let engine else { return }
        let code = PairingCode()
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
                        self.pendingRequest = request
                        return
                    }
                } catch {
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
    }

    /// Replaces the recovery code; needs the current one.
    func changeRecoveryCode(from current: String, to new: RecoveryCode) async throws {
        guard let engine else { return }
        guard let current = RecoveryCode(current) else { throw EncryptedSyncError.invalidCode }
        try await engine.changeRecoveryCode(from: current, to: new)
        await refresh()
    }

    /// Deletes the plain library's files from iCloud Drive, once every
    /// device has joined.
    func removePlainLibrary() async throws {
        guard let engine else { return }
        try await engine.removePlainLibrary()
        await refresh()
    }

    // MARK: Words

    static var deviceName: String {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        UIDevice.current.name
        #endif
    }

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
        case let error as SyncError:
            switch error {
            case .damaged, .untrusted:
                return "Something in the sync folder didn't check out, so it wasn't used. Sync goes on without it."
            case .alreadySetUp:
                return "Encrypted sync is already set up in this iCloud account. Join it with a code from one of your other devices."
            case .notSetUp:
                return "Encrypted sync isn't set up on this device. Join with a code from one of your other devices."
            case .removed:
                return "This device was removed from encrypted sync on another device."
            case .wrongCode:
                return "That code doesn't open your encrypted library."
            case .codeExpired:
                return "The code expired. Show a new one on your other device."
            case .wentBackwards:
                return "iCloud is showing older sync data than this device already has. Sync waits until it catches up."
            case .needsNewerApp:
                return "Another device uses a newer version of encrypted sync. Update the app to keep syncing."
            case .keyringStalemate:
                return "Two devices removed each other at the same time. Enter your recovery code to settle it."
            case .replaced:
                return "iCloud holds something else under a name this device wrote. Sync stopped to be safe."
            case .closed:
                return "Encrypted sync was closed on another device. Join again with a code from it, or reopen it with your recovery code."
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
        case .unavailable: "Encrypted sync needs iCloud Drive. Sign in to iCloud and turn on iCloud Drive for this app."
        case .invalidCode: "That code isn't complete. Check each character and try again."
        }
    }

    var errorDescription: String? { message }
}
