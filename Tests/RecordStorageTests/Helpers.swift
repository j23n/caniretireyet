import Foundation
import Model
import SyncKit
import Testing
import TestSupport
@testable import RecordStorage

/// Secrets in memory, as the Keychain holds them in the app.
final class MemorySecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]

    func read(_ name: String) throws -> Data? { lock.withLock { values[name] } }
    func write(_ name: String, _ data: Data) throws { lock.withLock { values[name] = data } }
    func remove(_ name: String) throws { lock.withLock { values[name] = nil } }
}

/// A clock tests can move.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_798_000_000)
    var now: Date { lock.withLock { current } }
}

/// One device: its store's folder and its Keychain.
final class TestDevice: @unchecked Sendable {
    let name: String
    let folder: TemporaryFolder
    let secrets = MemorySecrets()
    let place: any ObjectStore
    let clock: TestClock
    private(set) var store: RecordStore
    private(set) var service = RecordSyncService()

    init(_ name: String, place: any ObjectStore = NoPlace(), clock: TestClock = TestClock()) async throws {
        self.name = name
        self.place = place
        self.clock = clock
        folder = try TemporaryFolder()
        store = try Self.open(name, folder, place, secrets, clock)
        await service.open(store)
        try await store.load()
    }

    private static func open(_ name: String, _ folder: TemporaryFolder, _ place: any ObjectStore, _ secrets: MemorySecrets,
                             _ clock: TestClock) throws -> RecordStore {
        try RecordStore(folder: folder.url.appendingPathComponent("Store"), store: place, secrets: secrets, deviceName: name,
                        deviceKind: "mac", usesEnclave: false, clock: { clock.now })
    }

    /// Starts the app again.
    func restart() async throws {
        await store.close()
        store = try Self.open(name, folder, place, secrets, clock)
        service = RecordSyncService()
        await service.open(store)
        try await store.load()
    }

    var records: Records { get async { await store.records } }

    func edit(_ change: (inout Records) -> Void) async throws {
        let before = await records
        var after = before
        change(&after)
        try await store.save(RecordChanges(from: before, to: after))
    }
}

/// A build without iCloud, or a person who didn't choose a place.
struct NoPlace: ObjectStore {
    private var unavailable: ObjectStoreError { .unavailable("no place") }
    func list(_ prefix: String) async throws -> [String] { throw unavailable }
    func get(_ name: String) async throws -> Data { throw unavailable }
    func create(_ name: String, _ data: Data) async throws { throw unavailable }
    func delete(_ name: String) async throws { throw unavailable }
}

/// Two devices that sync through a folder.
struct TestPair {
    let mac: TestDevice
    let phone: TestDevice
    private let folder: TemporaryFolder

    /// `records` are the Mac's, and `others` what the phone had.
    init(_ records: Records, others: Records? = nil, keepingEdits: Bool = false) async throws {
        folder = try TemporaryFolder()
        let clock = TestClock(), place = FolderObjectStore(folder: folder.url)
        mac = try await TestDevice("Mac", place: place, clock: clock)
        phone = try await TestDevice("iPhone", place: place, clock: clock)
        try await mac.store.replace(with: records)
        if let others { try await phone.store.replace(with: others) }
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        _ = try await mac.service.sync()

        let code = PairingCode(app: RecordStore.appID), offered = clock.now
        try await phone.service.requestToJoin(with: code, keepingEdits: keepingEdits)
        _ = try await phone.service.continueJoining(with: code)
        _ = try await mac.service.joinRequest(for: code, offeredAt: offered)
        _ = try await phone.service.continueJoining(with: code)
        let request = try #require(try await mac.service.joinRequest(for: code, offeredAt: offered))
        try await phone.service.confirmJoining(with: code)
        try await mac.service.approve(request, for: code, offeredAt: offered)
        #expect(try await phone.service.continueJoining(with: code) == .joined)
        try await settle()
    }

    func settle() async throws {
        for _ in 0..<3 { for device in [mac, phone] { _ = try await device.service.sync() } }
    }
}
