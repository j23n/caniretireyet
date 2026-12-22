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
    var names: [String] { lock.withLock { Array(values.keys) } }
}

/// A clock tests can move.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_798_000_000)
    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current += seconds } }
}

/// One device: its library folder, its sync state, its Keychain.
final class TestDevice: @unchecked Sendable {
    let name: String
    let library: TemporaryFolder
    let stateFolder: TemporaryFolder
    let secrets = MemorySecrets()
    let store: FolderObjectStore
    let clock: TestClock
    let plain: PlainLibrary?
    private(set) var engine: SyncEngine

    init(_ name: String, store: FolderObjectStore, clock: TestClock, library: TemporaryFolder? = nil, plain: URL? = nil) throws {
        self.name = name
        self.library = try library ?? TemporaryFolder()
        self.stateFolder = try TemporaryFolder()
        self.store = store
        self.clock = clock
        self.plain = plain.map { PlainLibrary(url: $0, files: LocalFileAccess()) }
        engine = try Self.makeEngine(name, self.library, stateFolder, store, secrets, clock, self.plain)
    }

    private static func makeEngine(_ name: String, _ library: TemporaryFolder, _ state: TemporaryFolder, _ store: FolderObjectStore,
                                   _ secrets: MemorySecrets, _ clock: TestClock, _ plain: PlainLibrary?) throws -> SyncEngine {
        try SyncEngine(library: library.url, stateFolder: state.url, objects: store, secrets: secrets, deviceName: name, kind: "mac",
                       plain: plain, usesEnclave: false, clock: { clock.now })
    }

    /// Starts the app again: a new engine from the same folders.
    func restart() throws {
        engine = try Self.makeEngine(name, library, stateFolder, store, secrets, clock, plain)
    }

    /// The library's data files as parsed JSON, by path.
    func contents() throws -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for path in try LocalFileAccess().listFiles(in: library.url) where LibraryFile(path: path) != nil {
            result[path] = try CanonicalJSON.parse(library.data(path))
        }
        return result
    }

    func json(_ path: String) throws -> JSONValue { try CanonicalJSON.parse(library.data(path)) }

    func write(_ path: String, _ json: JSONValue) throws { try library.write(path, CanonicalJSON.data(for: json)) }

    /// Changes one file's JSON.
    func edit(_ path: String, _ change: (inout [String: JSONValue]) -> Void) throws {
        guard case .object(var members) = try json(path) else { Issue.record("\(path) isn't an object"); return }
        change(&members)
        try write(path, .object(members))
    }
}

/// A store and a clock shared by the devices of one test.
struct TestVault {
    let storeFolder: TemporaryFolder
    let store: FolderObjectStore
    let clock = TestClock()

    init() throws {
        storeFolder = try TemporaryFolder()
        store = FolderObjectStore(folder: storeFolder.url)
    }

    func device(_ name: String, library: TemporaryFolder? = nil, plain: URL? = nil) throws -> TestDevice {
        try TestDevice(name, store: store, clock: clock, library: library, plain: plain)
    }

    /// The first device, set up with the example library.
    func first(_ name: String = "Mac") async throws -> TestDevice {
        let device = try device(name, library: TemporaryFolder.exampleLibrary())
        try await device.engine.start(savedCode: RecoveryCode())
        return device
    }

    /// Adds `new` to the vault through `existing`, with a pairing code.
    func pair(_ new: TestDevice, via existing: TestDevice) async throws {
        let code = PairingCode()
        let offered = clock.now
        try await new.engine.requestToJoin(with: code)
        #expect(try await new.engine.continueJoining(with: code) == .waiting)
        // The offering device answers the commitment with its offer.
        #expect(try await existing.engine.joinRequest(for: code, offeredAt: offered) == nil)
        guard case .confirm(let number) = try await new.engine.continueJoining(with: code) else {
            Issue.record("no confirmation number")
            return
        }
        let request = try #require(try await existing.engine.joinRequest(for: code, offeredAt: offered))
        #expect(request.name == new.name)
        #expect(request.confirmation == number)
        try await existing.engine.approve(request, for: code, offeredAt: offered)
        #expect(try await new.engine.continueJoining(with: code) == .joined)
        try await new.engine.sync()
    }

    /// The names of the store's objects of one kind, such as `log`, without
    /// the vault ID.
    func names(_ kind: String) throws -> [String] {
        try storedBytes().keys.compactMap { name in
            let parts = name.split(separator: "/", maxSplits: 1)
            return parts.count == 2 && parts[1].hasPrefix(kind + "/") ? name : nil
        }
    }

    /// Every object's bytes in the store.
    func storedBytes() throws -> [String: Data] {
        var result: [String: Data] = [:]
        for path in try LocalFileAccess().listFiles(in: storeFolder.url) { result[path] = try storeFolder.data(path) }
        return result
    }
}

extension JSONValue {
    /// The JSON with a member set, for building test edits.
    func setting(_ key: String, _ value: JSONValue?) -> JSONValue {
        guard case .object(var members) = self else { return self }
        members[key] = value
        return .object(members)
    }
}
