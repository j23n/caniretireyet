import Foundation
import Model
import SyncKit
import SyncKitUI

/// What ``RecordSyncService`` asks of the app, which has the library open.
public protocol RecordSyncHost: AnyObject, Sendable {
    /// Waits until every edit made in the app is in the store.
    func savePendingEdits() async
    /// What's in the library, such as `3 accounts`, or `nil` without one.
    func libraryContents() async -> String?
    /// Another device's library is about to replace or join this one's.
    func willJoin() async throws
    /// ``RecordStore/records`` changed with what other devices did, or are all
    /// new after this device joined.
    func recordsChanged() async
    /// A sync ran, or this device looked for a library to join.
    func didSync() async
    /// Syncing by itself, or looking for a library to join, didn't work. It's
    /// tried again every minute.
    func didFail(_ error: any Error) async
}

/// Lets SyncKit's shared screens (`SyncModel`) work on the library.
///
/// It's there before the store is opened. Until ``open(_:places:cloud:)``
/// there's nothing to sync with.
public actor RecordSyncService: SyncService {
    private var store: RecordStore?
    public private(set) var places: SyncPlaceStore?
    public private(set) var cloud: CloudKitObjectStore?
    private var backups: RecordBackups?
    private weak var host: (any RecordSyncHost)?

    public init() {}

    /// Whose library it is. Call it before anything else.
    public func serve(_ host: any RecordSyncHost) { self.host = host }

    /// - Parameter places: what the store syncs through. Without it, this build
    ///   can't sync.
    public func open(_ store: RecordStore, places: SyncPlaceStore? = nil, cloud: CloudKitObjectStore? = nil,
                     backups: RecordBackups? = nil) {
        (self.store, self.places, self.cloud, self.backups) = (store, places, cloud, backups)
    }

    private var opened: RecordStore {
        get throws {
            guard let store else { throw ObjectStoreError.unavailable("The library isn’t open") }
            return store
        }
    }

    /// Only what works on an open one uses it: every requirement that the
    /// shared screens call without a store is implemented here.
    public var engine: SyncEngine {
        guard let store else { preconditionFailure("The library isn't open") }
        return store.engine
    }

    public var appID: String { RecordStore.appID }
    public var hasStore: Bool { store != nil && places?.hasStore == true }

    // MARK: The library

    public func contents() async -> SyncContents? {
        guard let text = await host?.libraryContents() else { return nil }
        let size = await localSize()
        return SyncContents(text, bytes: size.blobs + size.database)
    }

    public func ownStorage() async -> [SyncStoragePart] {
        backups.map { [SyncStoragePart("Backups", files: [$0.folder])] } ?? []
    }

    public func title(of id: EntityID) async -> String? {
        guard let records = await store?.records, let kind = RecordEntities.Kind(rawValue: id.kind) else { return nil }
        let name = id.name
        return switch kind {
        case .settings: "Settings"
        case .account: records.accounts[AccountID(rawValue: name)]?.name
        case .instrument: records.instruments[InstrumentID(rawValue: name)]?.name
        case .plan: records.plans[PlanID(rawValue: name)]?.name
        case .format: records.importProfiles[ImportProfileID(rawValue: name)]?.name
        case .baseline: records.plans[PlanID(rawValue: String(name.prefix { $0 != "/" }))]?.name
        case .imported: records.imports[ImportID(rawValue: name)]?.file
        case .month, .market: nil
        }
    }

    public func apply(_ report: SyncReport) async throws {
        if try await opened.takeOver(report) { await host?.recordsChanged() }
    }

    public func reload() async throws {
        try await opened.load()
        await host?.recordsChanged()
    }

    // MARK: What the screens show without a store

    public func localSize() async -> LocalSize { await store?.engine.localSize() ?? LocalSize(blobs: 0, database: 0) }
    public func transfers() async -> SyncTransfers { SyncTransfers(uploadsLeft: (try? await store?.engine.blobsToUpload().count) ?? 0) }
    public func filesElsewhere() async -> Int { (try? await store?.engine.blobsElsewhere().count) ?? 0 }
    public func returned() async throws -> Set<EntityID> { try await store?.engine.returned() ?? [] }
    public var phase: SyncEngine.Phase { get async { await store?.engine.phase ?? .off } }
    public var lastSynced: Date? { get async { await store?.engine.lastSynced } }
    public var recoveryCodeSavedAt: Date? { get async { await store?.engine.recoveryCodeSavedAt } }
    public func devices() async -> [SyncDevice] { await store?.engine.devices() ?? [] }
    public func deviceName(_ id: String) async -> String? { await store?.engine.writer(id)?.name }

    // MARK: Syncing

    public func sync() async throws -> SyncReport {
        let engine = try opened.engine, before = await engine.phase
        await host?.savePendingEdits()
        do {
            let report = try await engine.sync()
            try await handle(report)
            // All of it is here now, in place of what was.
            if before != .on, await engine.phase == .on { try await reload() }
            await host?.didSync()
            return report
        } catch {
            // Some of it may have been done.
            if let partial = try? await engine.unhandledChanges() { try? await handle(partial) }
            throw error
        }
    }

    public func vaultExists() async throws -> Bool {
        let exists = try await opened.engine.vaultExists()
        await host?.didSync()
        return exists
    }

    public func failed(_ work: SyncWork, _ error: any Error) async { await host?.didFail(error) }

    // MARK: Setting up, joining and recovering

    public func start(savedCode code: RecoveryCode, besidesOthers: Bool) async throws {
        await host?.savePendingEdits()
        try await opened.engine.start(savedCode: code, besidesOthers: besidesOthers, syncs: false)
    }

    public func requestToJoin(with code: PairingCode, keepingEdits: Bool) async throws {
        try await prepareToJoin()
        try await opened.engine.requestToJoin(with: code, keepingEdits: keepingEdits)
    }

    public func recover(with code: RecoveryCode, keeping: Set<String>, keepingEdits: Bool, side: String?,
                        acceptingLosses: Bool) async throws -> SyncReport {
        try await prepareToJoin()
        let report = try await opened.engine.recover(with: code, keeping: keeping, keepingEdits: keepingEdits, side: side,
                                                     acceptingLosses: acceptingLosses)
        try await handle(report)
        return report
    }

    private func prepareToJoin() async throws {
        await host?.savePendingEdits()
        try await host?.willJoin()
    }

    public func turnOff() async throws {
        await host?.savePendingEdits()
        try await opened.engine.turnOff()
    }
}
