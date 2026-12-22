import Automerge
import Crypto
import Foundation
import Model
import Storage

/// Keeps a library folder on this device in step with the user's other
/// devices, through a store that can't read anything (docs/SYNC.md).
///
/// The library stays a folder of plain JSON files on each device, outside
/// iCloud, which the app reads and writes as before. Each library file is
/// also an Automerge document. A sync brings changes made to the files into
/// the documents, sends them to the store sealed and signed in this device's
/// log, applies the other devices' logs, and writes the files they changed.
///
/// Each device only ever writes its own log. Every step is recorded in the
/// state folder before the next, so stopping at any point loses nothing.
public actor SyncEngine {
    public enum Phase: Sendable, Equatable {
        /// Not part of a vault: set one up, join one, or recover one.
        case off
        case on
        /// Removed on another device. Joining again makes it a new device.
        case removed
    }

    static let logsBeforeSnapshot = 64
    static let snapshotAge: TimeInterval = 30 * 86400
    static let logBytes = 1_000_000
    static let keptConflicts = 200
    /// After this long without a read marker, a device shows as not syncing.
    static let quietAfter: TimeInterval = 14 * 86400

    /// The library folder on this device.
    public nonisolated let library: URL
    let files: any FileAccessing
    /// The whole store: every vault, and the pairing messages.
    let store: any ObjectStore
    let secrets: any SecretStore
    let folder: StateFolder
    let details: Keyring.Details
    let clock: @Sendable () -> Date
    let usesEnclave: Bool
    /// A plain library in iCloud Drive that this device moved to encrypted
    /// sync, while it's there.
    let plain: PlainLibrary?

    var state: SyncState
    var keys: PrivateKeys?
    var keyring: Keyring?
    var documents: [String: LibraryDocument] = [:]
    /// Documents changed by other devices in this sync, to write to files.
    var arrived: Set<String> = []
    private var running: Task<SyncReport, Error>?
    /// Keyring versions already decoded, by name. A version's name is the
    /// hash of its payload, so it never changes.
    var keyringCache: [String: Keyring.Checked] = [:]
    /// The new device's side of pairing, while it lasts.
    var joining: Joining?
    /// The offering device's side of pairing, by place.
    var offers: [String: Offering] = [:]

    struct Joining: Sendable {
        var code: PairingCode
        var request: Data
        var offer: Data?
    }

    struct Offering: Sendable {
        var commit: Data
        var offer: Data
    }

    var device: String { state.device }
    var now: Date { clock() }
    /// The objects of this device's vault.
    var objects: any ObjectStore { VaultStore(base: store, vault: state.vault ?? "none") }

    /// - Parameters:
    ///   - library: the library folder on this device.
    ///   - stateFolder: where sync keeps its own state, outside the library.
    ///   - objects: the store, a folder in iCloud Drive in the app.
    ///   - secrets: the Keychain in the app.
    ///   - deviceName, kind: how other devices list this one (`mac`,
    ///     `iphone`, `ipad`).
    ///   - plain: the plain library this device may move to encrypted sync.
    public init(library: URL, stateFolder: URL, objects: any ObjectStore, secrets: any SecretStore,
                deviceName: String, kind: String, files: any FileAccessing = LocalFileAccess(),
                plain: PlainLibrary? = nil, usesEnclave: Bool = true,
                clock: @escaping @Sendable () -> Date = { Date() }) throws {
        self.library = library
        self.files = files
        self.store = objects
        self.secrets = secrets
        self.folder = try StateFolder(url: stateFolder)
        self.details = .init(name: deviceName, kind: kind)
        self.plain = plain
        self.usesEnclave = usesEnclave
        self.clock = clock
        var state = try folder.load() ?? SyncState(device: UUID().uuidString.lowercased())
        if let object = state.keyring {
            if let stored = try secrets.read(Self.keyName(state.device)) {
                let keys = try PrivateKeys(serialized: stored)
                self.keys = keys
                let checked = try Keyring.decode(object)
                var readKeys: [Data: SymmetricKey] = [:]
                for loser in state.readKeyrings {
                    if let decoded = try? Keyring.decode(loser), let opened = try? Keyring.open(decoded, reader: state.device, keys: keys) {
                        readKeys.merge(opened.sealer.keys) { first, _ in first }
                    }
                }
                keyring = try Keyring.open(checked, reader: state.device, keys: keys).adding(readKeys: readKeys)
            } else {
                // The state came back from a backup without this device's
                // keys, which never leave it: join again as a new device.
                state = SyncState(device: UUID().uuidString.lowercased())
                try folder.clear()
            }
        }
        self.state = state
        try folder.save(state)
    }

    static func keyName(_ device: String) -> String { "device-keys/\(device)" }

    public var phase: Phase {
        if state.removed { return .removed }
        return keyring == nil ? .off : .on
    }

    public var lastSynced: Date? { state.lastSynced }
    /// When the recovery code in use was made and saved.
    public var recoveryCodeSavedAt: Date? { state.recoverySavedAt ?? keyring?.createdAt }
    /// Values two devices wrote at once, newest first.
    public var conflicts: [SyncConflict] { state.conflicts }

    func save() throws { try folder.save(state) }

    // MARK: Documents

    func document(_ path: String) throws -> LibraryDocument? {
        if let cached = documents[path] { return cached }
        guard state.documents.contains(path), let bytes = folder.readDocument(path) else { return nil }
        let document = try LibraryDocument(path: path, bytes: bytes, device: device)
        documents[path] = document
        return document
    }

    func documentOrNew(_ path: String) throws -> LibraryDocument {
        if let existing = try document(path) { return existing }
        let document = try LibraryDocument(path: path, device: device)
        documents[path] = document
        return document
    }

    /// Saves the document's bytes. Call before saving the state that refers
    /// to it.
    func store(_ document: LibraryDocument) throws {
        try folder.writeDocument(document.path, document.save())
        state.documents.insert(document.path)
    }

    // MARK: Sealing

    private static let compressedLimit = 256_000_000

    /// Encodes and compresses a value, for the outbox.
    func body(_ value: some Encodable) throws -> Data { try Wire.compress(Wire.encode(value)) }

    func seal(body: Data, name: String) throws -> Data {
        guard let keyring, let keys else { throw SyncError.notSetUp }
        let signatures = try keys.sign(Envelope.message(name: name, keyring: keyring.id, body: body))
        return try keyring.sealer.seal(Wire.encode(Envelope(signer: device, keyring: keyring.id, signatures: signatures, body: body)), name: name)
    }

    /// Opens an object and checks that a current device wrote it: `writer`
    /// when given.
    func open<T: Decodable>(_ type: T.Type, name: String, writer: String? = nil) async throws -> (T, signer: String) {
        let (value, envelope) = try await openEnvelope(type, name: name, writer: writer)
        return (value, envelope.signer)
    }

    func openEnvelope<T: Decodable>(_ type: T.Type, name: String, writer: String? = nil) async throws -> (T, Envelope) {
        guard let keyring else { throw SyncError.notSetUp }
        let object = try await objects.get(name)
        let envelope: Envelope
        do { envelope = try Wire.decode(Envelope.self, from: keyring.sealer.open(object, name: name)) } catch let error as SyncError {
            throw error
        } catch { throw SyncError.damaged(name) }
        guard writer == nil || writer == envelope.signer, let signer = keyring.keys(of: envelope.signer),
              signer.verify(envelope.signatures, over: Envelope.message(name: name, keyring: envelope.keyring, body: envelope.body)) else {
            throw SyncError.untrusted(name)
        }
        // Written under a keyring version this device can't find: the store
        // is holding the keyring back, or showing devices different forks.
        guard knowsKeyring(envelope.keyring) else { throw SyncError.wentBackwards("keys") }
        do { return (try Wire.decode(type, from: Wire.decompress(envelope.body, limit: Self.compressedLimit)), envelope) } catch {
            throw SyncError.damaged(name)
        }
    }

    /// Whether `id` is a keyring version this device followed or read.
    func knowsKeyring(_ id: Data) -> Bool {
        state.chain.values.contains(id.hex) || keyring?.id == id || state.finals.contains(id.hex)
            || state.readKeyrings.contains { (try? Keyring.decode($0).id) == id }
    }

    /// Puts a body in the outbox. Save the state afterwards.
    func enqueue(_ name: String, body: Data) throws {
        try body.write(to: folder.uploadURL(name), options: .atomic)
        if !state.uploads.contains(name) { state.uploads.append(name) }
    }

    func upload(_ report: inout SyncReport) async throws {
        while let name = state.uploads.first {
            if let body = try? Data(contentsOf: folder.uploadURL(name)) {
                do { try await objects.create(name, seal(body: body, name: name)) } catch ObjectStoreError.alreadyExists {
                    // Sent just before the app stopped, if it's this device's
                    // with the same body. Otherwise the store holds something
                    // else under this device's name.
                    let existing = try? await openEnvelope(Data.self, name: name, writer: device)
                    guard existing?.1.body == body else { throw SyncError.replaced(name) }
                }
                report.uploaded += 1
            }
            state.uploads.removeFirst()
            try save()
            try? FileManager.default.removeItem(at: folder.uploadURL(name))
        }
    }

    // MARK: Syncing

    /// Sends and fetches everything new. A second call while one is running
    /// waits for that one instead of starting again.
    @discardableResult
    public func sync() async throws -> SyncReport {
        if let running { return try await running.value }
        let task = Task { try await run() }
        running = task
        defer { running = nil }
        return try await task.value
    }

    private func run() async throws -> SyncReport {
        guard phase != .removed else { throw SyncError.removed }
        guard keyring != nil else { throw SyncError.notSetUp }
        var report = SyncReport()
        arrived = []
        try await readKeyring(&report)
        try await readSeen(&report)
        if try await wentBack() {
            try await startOver(&report)
        }
        try await upload(&report)
        if state.applied.keys.allSatisfy({ $0 == device }) { try await readSnapshots(&report) }
        try scanLibrary(&report)
        if !state.carried.isEmpty {
            state.carried = []
            try save()
        }
        try bringInPlainChanges(&report)
        try await readLogs(&report)
        try dropSurplusFromRemovedDevices()
        try writeArrived(&report)
        try await writeLogs(&report)
        try await writeSeen(&report)
        try await cleanUp(&report)
        try await lookForOtherVaults(&report)
        state.lastSynced = now
        try save()
        return report
    }
}

/// A plain library in iCloud Drive: the folder and how to read it.
public struct PlainLibrary: Sendable {
    public var url: URL
    public var files: any FileAccessing

    public init(url: URL, files: any FileAccessing) {
        self.url = url
        self.files = files
    }

    /// The marker that says the library moved to encrypted sync.
    public static let markerName = "MOVED.json"

    /// Whether the library moved to encrypted sync: its marker is there.
    public var hasMoved: Bool { files.fileExists(at: url.appendingPathComponent(Self.markerName)) }
}
