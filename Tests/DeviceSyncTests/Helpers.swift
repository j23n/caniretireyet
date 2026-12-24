import Automerge
import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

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
    func advance(_ seconds: TimeInterval) { lock.withLock { current += seconds } }
}

/// The store's folder, which tests can take offline, or make slow to show
/// some objects.
final class TestStore: ObjectStore, @unchecked Sendable {
    let folder: TemporaryFolder
    private let base: FolderObjectStore
    private let lock = NSLock()
    private var offline = false
    private var late: Set<String> = []

    init() throws {
        folder = try TemporaryFolder()
        base = FolderObjectStore(folder: folder.url)
    }

    var isOffline: Bool {
        get { lock.withLock { offline } }
        set { lock.withLock { offline = newValue } }
    }

    /// Objects that aren't shown yet.
    var hidden: Set<String> {
        get { lock.withLock { late } }
        set { lock.withLock { late = newValue } }
    }

    private func connect() throws { if isOffline { throw ObjectStoreError.unavailable("offline") } }

    func list(_ prefix: String) async throws -> [String] { try connect(); return try await base.list(prefix).filter { !hidden.contains($0) } }
    func get(_ name: String) async throws -> Data {
        try connect()
        guard !hidden.contains(name) else { throw ObjectStoreError.notFound(name) }
        return try await base.get(name)
    }
    func create(_ name: String, _ data: Data) async throws { try connect(); try await base.create(name, data) }
    func delete(_ name: String) async throws { try connect(); try await base.delete(name) }

    /// Every object's bytes.
    func bytes() throws -> [String: Data] {
        var result: [String: Data] = [:]
        for path in try LocalFileAccess().listFiles(in: folder.url) { result[path] = try folder.data(path) }
        return result
    }
}

/// One device: its library folder, its sync state, its Keychain.
final class TestDevice: @unchecked Sendable {
    let name: String
    let library: TemporaryFolder
    let stateFolder: TemporaryFolder
    private(set) var secrets = MemorySecrets()
    private(set) var store: TestStore
    let clock: TestClock
    let plain: PlainLibrary?
    private(set) var sync: EncryptedLibrary

    init(_ name: String, store: TestStore, clock: TestClock, library: TemporaryFolder? = nil, plain: URL? = nil) throws {
        self.name = name
        self.library = try library ?? TemporaryFolder()
        stateFolder = try TemporaryFolder()
        self.store = store
        self.clock = clock
        self.plain = plain.map { PlainLibrary(url: $0, files: LocalFileAccess()) }
        sync = try Self.make(name, self.library, stateFolder, store, secrets, clock, self.plain)
    }

    private static func make(_ name: String, _ library: TemporaryFolder, _ state: TemporaryFolder, _ store: TestStore,
                             _ secrets: MemorySecrets, _ clock: TestClock, _ plain: PlainLibrary?) throws -> EncryptedLibrary {
        try EncryptedLibrary(library: library.url, stateFolder: state.url.appendingPathComponent("Sync"), store: store, secrets: secrets,
                             deviceName: name, deviceKind: "mac", plain: plain, usesEnclave: false, clock: { clock.now })
    }

    /// Starts the app again with the same folders, and with another store if
    /// there's one.
    func restart(with other: TestStore? = nil) async throws {
        await sync.close()
        store = other ?? store
        sync = try Self.make(name, library, stateFolder, store, secrets, clock, plain)
    }

    /// Starts the app on another Mac that got the folders, but not the Keychain.
    func moveToAnotherMac() async throws {
        await sync.close()
        secrets = MemorySecrets()
        sync = try Self.make(name, library, stateFolder, store, secrets, clock, plain)
    }

    /// The library's data files as parsed JSON, by path.
    func contents() throws -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for path in try LocalFileAccess().listFiles(in: library.url) where LibraryFile(path: path) != nil {
            result[path] = try LibraryDocument.normalized(CanonicalJSON.parse(library.data(path)), path: path)
        }
        return result
    }

    func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: library.url(path).path) }

    func json(_ path: String) throws -> JSONValue { try CanonicalJSON.parse(library.data(path)) }

    func write(_ path: String, _ json: JSONValue) throws { try library.write(path, CanonicalJSON.data(for: json)) }

    func delete(_ path: String) throws { try FileManager.default.removeItem(at: library.url(path)) }

    /// Changes one file's JSON.
    func edit(_ path: String, _ change: (inout [String: JSONValue]) -> Void) throws {
        guard case .object(var members) = try json(path) else { Issue.record("\(path) isn't an object"); return }
        change(&members)
        try write(path, .object(members))
    }

    func backups() throws -> [Backup] { try LibraryFolder(root: library.url, files: LocalFileAccess()).backups() }
}

/// A store and a clock shared by the devices of one test.
struct TestVault {
    let store: TestStore
    let clock = TestClock()

    init() throws { store = try TestStore() }

    func device(_ name: String, library: TemporaryFolder? = nil, plain: URL? = nil) throws -> TestDevice {
        try TestDevice(name, store: store, clock: clock, library: library, plain: plain)
    }

    /// The first device, set up with the example library.
    func first(_ name: String = "Mac") async throws -> TestDevice {
        let device = try device(name, library: TemporaryFolder.exampleLibrary())
        try await device.sync.start(savedCode: RecoveryCode())
        return device
    }

    /// Two devices with the example library.
    func pairOfDevices() async throws -> (TestDevice, TestDevice) {
        let mac = try await first(), phone = try device("iPhone")
        try await pair(phone, via: mac)
        return (mac, phone)
    }

    /// Adds `new` to the vault through `existing`, with a pairing code.
    func pair(_ new: TestDevice, via existing: TestDevice, keepingEdits: Bool = false) async throws {
        let code = PairingCode(app: EncryptedLibrary.appID), offered = clock.now
        try await new.sync.requestToJoin(with: code, keepingEdits: keepingEdits)
        #expect(try await new.sync.continueJoining(with: code) == .waiting)
        // The offering device answers the commitment with its offer.
        #expect(try await existing.sync.joinRequest(for: code, offeredAt: offered) == nil)
        guard case .confirm(let number) = try await new.sync.continueJoining(with: code) else {
            Issue.record("no confirmation number")
            return
        }
        let request = try #require(try await existing.sync.joinRequest(for: code, offeredAt: offered))
        #expect(request.name == new.name)
        #expect(request.confirmation == number)
        try await new.sync.confirmJoining(with: code)
        try await existing.sync.approve(request, for: code, offeredAt: offered)
        #expect(try await new.sync.continueJoining(with: code) == .joined)
        for _ in 0..<2 { for device in [existing, new] { try await device.sync.sync() } }
    }

    func settle(_ devices: TestDevice...) async throws {
        for _ in 0..<3 { for device in devices { try await device.sync.sync() } }
    }
}
