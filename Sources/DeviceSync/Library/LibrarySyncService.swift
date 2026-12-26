import Foundation
import Model
import Storage
import SyncKit
import SyncKitUI

/// What ``LibrarySyncService`` asks of the app, which has the library open.
public protocol LibrarySyncHost: AnyObject, Sendable {
    /// Waits until every edit made in the app is in the library's files.
    func savePendingEdits() async
    /// What's in the library, or `nil` without one.
    func libraryContents() async -> SyncContents?
    /// The folder of the library that's open, or `nil` when none is.
    func libraryFolder() async -> URL?
    /// What the person calls what a library file holds.
    func title(of file: LibraryFile) async -> String?
    /// A sync ran, so files may have changed. `report` is `nil` for one that
    /// failed, which may have changed some too.
    func didSync(_ report: LibrarySyncReport?) async
    /// This device, which isn't in sync, looked whether another one is.
    func didLookForLibrary() async
    /// This device joined or recovered the library in sync, which replaces the
    /// one that's open once all of it is here.
    func didJoin() async
    /// The person turned sync off. Files may have changed with the last of what
    /// came in.
    func didTurnOff() async
    /// Syncing by itself, or looking for a library to join, didn't work. It's
    /// tried again every minute.
    func didFail(_ error: any Error) async
}

/// Lets SyncKit's shared screens (`SyncModel`) work on the library's files,
/// through ``EncryptedLibrary``.
///
/// It's there before sync's state is opened, and in a build that can't sync,
/// which never opens it. Until ``open(_:)`` there's no store.
public actor LibrarySyncService: SyncService {
    /// Sync's state and what it syncs through.
    public struct Opened: Sendable {
        public var library: EncryptedLibrary
        /// The library's store, when the person may choose where it syncs.
        public var places: SyncPlaceStore?
        /// The one of ``places`` that's in iCloud; `nil` in a trial.
        public var cloud: CloudKitObjectStore?

        public init(_ library: EncryptedLibrary, places: SyncPlaceStore? = nil, cloud: CloudKitObjectStore? = nil) {
            self.library = library
            self.places = places
            self.cloud = cloud
        }
    }

    private var opened: Opened?
    private weak var host: (any LibrarySyncHost)?

    public init() {}

    /// Whose library it is. Call it before anything else.
    public func serve(_ host: any LibrarySyncHost) { self.host = host }

    /// Opens sync's state, off the main thread, and returns it.
    @discardableResult
    public func open(_ make: @Sendable () throws -> Opened) throws -> EncryptedLibrary {
        let opened = try make()
        self.opened = opened
        return opened.library
    }

    /// Sync's state, or an error that the screens show as "not reachable now".
    private var library: EncryptedLibrary {
        get throws {
            guard let opened else { throw ObjectStoreError.unavailable("Sync isn’t open") }
            return opened.library
        }
    }

    // MARK: The store

    /// Only what works on an open one uses it: every requirement that the
    /// shared screens call without a store is implemented here.
    public var engine: SyncEngine {
        guard let opened else { preconditionFailure("Sync isn't open") }
        return opened.library.engine
    }

    public var appID: String { EncryptedLibrary.appID }
    public var cloud: CloudKitObjectStore? { opened?.cloud }
    public var places: SyncPlaceStore? { opened?.places }
    public var hasStore: Bool { opened.map { $0.places?.hasStore ?? true } ?? false }

    // MARK: The library

    /// With how much of it syncs: its files, without their backups.
    public func contents() async -> SyncContents? {
        guard var contents = await host?.libraryContents() else { return nil }
        if let folder = await host?.libraryFolder() { contents.bytes = Self.files(of: folder).bytes }
        return contents
    }

    public func title(of id: EntityID) async -> String? {
        guard id.kind == LibraryDocument.kind, let file = LibraryFile(path: id.name) else { return nil }
        return await host?.title(of: file)
    }

    /// ``EncryptedLibrary`` writes the files itself, as part of each sync.
    public func apply(_ report: SyncReport) {}

    public func reload() async { await host?.didJoin() }

    /// Whether the library goes along when this device joins: it was in sync
    /// before.
    private var keepsLibraryWhenJoining: Bool { get async { await opened?.library.hasBeenInSync == true } }

    /// The library in sync always takes the place of one that was never in it.
    /// A device that was in it before, until it was removed or the person turned
    /// sync off, keeps its edits.
    public func joinQuestion() async -> SyncJoinQuestion {
        guard await !keepsLibraryWhenJoining, let contents = await contents() else { return .none }
        return .replace(contents, note: "A copy goes to the app’s backups first.")
    }

    /// What two devices deleted and changed is listed with the app's other
    /// settled changes (`SyncReview`), so the screens never ask about it.
    public func returned() -> Set<EntityID> { [] }

    // MARK: Files

    // The library has none besides its documents.
    public func transfer() {}
    public func transfers() -> SyncTransfers { SyncTransfers() }
    public func fetchEverything() {}
    public func filesElsewhere() -> Int { 0 }

    // MARK: Storage

    /// The library's files, which are what the app works on, and their backups.
    public func ownStorage() async -> [SyncStoragePart] {
        guard let folder = await host?.libraryFolder() else { return [] }
        let backups = folder.appendingPathComponent(LibraryFolder.backupsFolder, isDirectory: true)
        return [Self.files(of: folder), SyncStoragePart("Backups", files: [backups])]
    }

    /// The library in `folder` without its backups.
    private static func files(of folder: URL) -> SyncStoragePart {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return SyncStoragePart("Library", files: names.filter { $0 != LibraryFolder.backupsFolder }.map(folder.appendingPathComponent))
    }

    /// Everything sync keeps on this device: SyncKit's folder, and the copies
    /// that changes are compared with. Without `async`, Swift would call
    /// SyncKit's own version, which needs an open engine.
    public func localSize() async -> LocalSize {
        guard let folder = opened?.library.stateFolder else { return LocalSize(blobs: 0, database: 0) }
        return LocalSize(blobs: 0, database: SyncStoragePart("Sync", files: [folder]).bytes)
    }

    // MARK: What the screens show

    public var phase: SyncPhase { get async { await opened?.library.phase ?? .off } }
    public var lastSynced: Date? { get async { await opened?.library.lastSynced } }
    public var recoveryCodeSavedAt: Date? { get async { await opened?.library.recoveryCodeSavedAt } }
    public func devices() async -> [SyncDevice] { await opened?.library.devices() ?? [] }
    public func deviceName(_ id: String) async -> String? { await opened?.library.deviceName(id) }

    // MARK: Syncing

    public func sync() async throws -> SyncReport {
        let library = try library
        await host?.savePendingEdits()
        do {
            let report = try await library.sync()
            await host?.didSync(report)
            return report.sync
        } catch {
            await host?.didSync(nil)
            throw error
        }
    }

    // MARK: Setting up, joining and recovering

    public func vaultExists() async throws -> Bool {
        let library = try library
        await host?.didLookForLibrary()
        return try await library.vaultExists()
    }

    public func start(savedCode code: RecoveryCode, besidesOthers: Bool) async throws {
        let library = try library
        await host?.savePendingEdits()
        try await library.start(savedCode: code, besidesOthers: besidesOthers)
    }

    /// A library that was never in sync doesn't go into the one there
    /// (``joinQuestion()``), whatever is asked for.
    public func requestToJoin(with code: PairingCode, keepingEdits: Bool) async throws {
        let library = try library
        await host?.savePendingEdits()
        let keepingEdits = await keepsLibraryWhenJoining && keepingEdits
        try await library.requestToJoin(with: code, keepingEdits: keepingEdits)
    }

    public func continueJoining(with code: PairingCode) async throws -> JoinProgress { try await library.continueJoining(with: code) }
    public func confirmJoining(with code: PairingCode) async throws { try await library.confirmJoining(with: code) }
    public func cancelJoining() async { try? await library.cancelJoining() }

    public func keyringSides(with code: RecoveryCode) async throws -> [KeyringSide] { try await library.keyringSides(with: code) }

    /// What a device that was in it hadn't sent goes along, and what another
    /// one has makes way, whatever is asked for.
    public func recover(with code: RecoveryCode, keeping: Set<String>, keepingEdits: Bool, side: String?,
                        acceptingLosses: Bool) async throws -> SyncReport {
        let library = try library
        await host?.savePendingEdits()
        return try await library.recover(with: code, keeping: keeping, side: side, acceptingLosses: acceptingLosses).sync
    }

    // MARK: Turning sync off

    public func turnOff() async throws {
        let library = try library
        await host?.savePendingEdits()
        try await library.turnOff()
        await host?.didTurnOff()
    }

    // MARK: Errors

    public func failed(_ work: SyncWork, _ error: any Error) async { await host?.didFail(error) }

    // MARK: Devices and the recovery code

    public func joinRequest(for code: PairingCode, offeredAt: Date) async throws -> JoinRequest? {
        try await library.joinRequest(for: code, offeredAt: offeredAt)
    }
    public func approve(_ request: JoinRequest, for code: PairingCode, offeredAt: Date) async throws {
        try await library.approve(request, for: code, offeredAt: offeredAt)
    }
    public func cancelOffer(_ code: PairingCode) async throws { try await library.cancelOffer(code) }
    public func remove(_ device: String) async throws -> SyncReport { try await library.remove(device) }
    public func trust(_ device: String) async throws { try await library.trust(device) }
    public func giveUpOtherSides() async throws { try await library.giveUpOtherSides() }
    public func changeRecoveryCode(from current: RecoveryCode, to new: RecoveryCode) async throws {
        try await library.changeRecoveryCode(from: current, to: new)
    }
    public func acknowledgeCodeChange() async throws { try await library.acknowledgeRecoveryCodeChange() }
}
