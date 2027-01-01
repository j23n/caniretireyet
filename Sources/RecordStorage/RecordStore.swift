import Automerge
import Foundation
import Model
import SyncKit

/// The library's only copy: its ``Records`` in SyncKit's encrypted store on
/// this device, which syncs with the person's other devices once they turn
/// that on (docs/RECORDS.md, "In the store").
///
/// It works in every build, with or without a place to sync through.
public actor RecordStore {
    /// What SyncKit's vaults, codes and keyring are tied to. It isn't the
    /// bundle ID, which a vault of the earlier version's files has: no device
    /// may join that one (docs/SYNC.md, "The vault of the earlier version").
    /// Never change it.
    public static let appID = "com.j23n.caniretireyet.records"

    /// The name under which an import's entity has its original file.
    static let originalFile = "original"

    /// What the keys of a document's blobs start with (SyncKit's FORMAT.md, "Blobs").
    private static let blobPrefix = "blob."

    nonisolated let engine: SyncEngine
    nonisolated let folder: URL
    /// What is in the store, once ``load()`` has read it.
    public private(set) var records = Records()
    /// Whether there's a library: somebody made or moved one here, or it came
    /// from another device.
    public private(set) var hasLibrary = false
    /// What a newer version of the app wrote and this one can't read. It
    /// stays in the store.
    public private(set) var unreadable: Set<String> = []

    private var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// - Parameters:
    ///   - folder: where SyncKit keeps the store, outside backups.
    ///   - store: where the sealed objects go. It may be unavailable.
    public init(folder: URL, store: any ObjectStore, secrets: any SecretStore, deviceName: String, deviceKind: String,
                usesEnclave: Bool = true, clock: @escaping @Sendable () -> Date = { Date() }) throws {
        self.folder = folder
        engine = try SyncEngine(app: SyncApp(id: Self.appID), folder: folder, store: store, secrets: secrets,
                                deviceName: deviceName, deviceKind: deviceKind, usesEnclave: usesEnclave, clock: clock)
    }

    /// Lets go of the folder. Don't use this one afterwards.
    public func close() async { await engine.close() }

    /// Whether this device is in a library that syncs, or was until another
    /// device removed it.
    public var isInVault: Bool { get async { await engine.phase != .off } }

    // MARK: Reading

    /// Reads everything. Call it first, and after this device joined or
    /// recovered a library.
    @discardableResult
    public func load() async throws -> Records {
        try await exclusively { try await loadAll() }
    }

    private func loadAll() async throws -> Records {
        // What changed since it was last read comes with the rest.
        let report = try await engine.unhandledChanges()
        let ids = try await engine.entities()
        let parts = try await Self.read(ids, in: engine)
        var all = Records()
        var unreadable: Set<String> = []
        // Settings that this version can't read are a library too.
        let hasLibrary = ids.contains { $0.kind == RecordEntities.Kind.settings.rawValue }
        for part in parts {
            all.apply(RecordChanges(from: Records(), to: part.records))
            unreadable.formUnion(part.unreadable)
        }
        (records, self.unreadable, self.hasLibrary) = (all, unreadable, hasLibrary)
        try await handled(report)
        return all
    }

    private static func read(_ ids: [EntityID], in engine: SyncEngine) async throws -> [RecordEntities.Part] {
        let fields = try await engine.readAll(ids) { _, document in try Self.fields(of: document) }
        // Reading the JSON takes the longest, so all the processor's cores do it.
        return await withTaskGroup(of: [RecordEntities.Part].self) { group in
            let workers = max(1, ProcessInfo.processInfo.activeProcessorCount)
            for worker in 0..<workers {
                group.addTask {
                    stride(from: worker, to: ids.count, by: workers).compactMap { place in
                        fields[place].map { RecordEntities.read(ids[place], $0) }
                    }
                }
            }
            return await group.reduce(into: []) { $0 += $1 }
        }
    }

    private static func fields(of document: Document) throws -> EntityFields {
        var fields: EntityFields = [:]
        for (key, value) in try document.mapEntries(obj: .ROOT) where !key.hasPrefix(Self.blobPrefix) {
            if case .Scalar(.String(let text)) = value { fields[key] = text }
        }
        return fields
    }

    /// The file that an import was read from, `nil` when it has none. It's
    /// fetched when another device added it.
    public func originalFile(of id: ImportID) async throws -> Data? {
        guard let file = try await engine.blobs(of: RecordEntities.id(.imported, id.rawValue))[Self.originalFile] else { return nil }
        if !engine.isOnDevice(file) { try await engine.download(file) }
        return try await engine.read(file)
    }

    // MARK: Writing

    /// Saves changes, all of them or none, then `files`, the originals of
    /// imports that the changes add. Returns whether another
    /// device changed the same records meanwhile, so that ``records`` has more
    /// than these changes.
    @discardableResult
    public func save(_ changes: RecordChanges, files: [ImportID: Data] = [:]) async throws -> Bool {
        try await exclusively {
            let isMerged = try await write(changes)
            for (id, file) in files where records.imports[id] != nil {
                try await engine.attach(file, to: RecordEntities.id(.imported, id.rawValue), as: Self.originalFile)
            }
            return isMerged
        }
    }

    /// Makes `new` the library on this device, in place of what's there. Other
    /// devices get it as changes, like any other edit.
    public func replace(with new: Records) async throws {
        try await exclusively {
            var changes = RecordChanges(from: records, to: new)
            // The settings are there even when nothing in them is set.
            if !hasLibrary { changes.settings.changes[0] = .init(before: nil, after: new.settings) }
            try await write(changes)
        }
    }

    @discardableResult
    private func write(_ changes: RecordChanges) async throws -> Bool {
        let writes = try RecordEntities.writes(for: changes)
        let edits = writes.edits.sorted { $0.key < $1.key }.map { id, edit in
            (id: id, change: { @Sendable (document: Document) throws in try Self.write(edit, to: document) })
        }
        guard !edits.isEmpty || !writes.deleted.isEmpty else { return false }
        try await engine.edit(edits, deleting: writes.deleted.sorted())
        let before = records
        records.apply(changes)
        if !changes.settings.changes.isEmpty { hasLibrary = true }
        // Of a record that isn't as the edit found it, only the edit's fields
        // were written. The others are in the store.
        guard RecordChanges(from: before, to: records) != changes else { return false }
        let edited = records
        for (id, _) in edits { try await readAgain(id) }
        return records != edited
    }

    private static func write(_ edit: EntityEdit, to document: Document) throws {
        var removed = edit.removed
        if edit.isNew {
            removed.formUnion(document.keys(obj: .ROOT).filter { edit.set[$0] == nil && !$0.hasPrefix(Self.blobPrefix) })
        }
        for (key, text) in edit.set.sorted(by: { $0.key < $1.key }) { try document.put(obj: .ROOT, key: key, value: .String(text)) }
        let there = Set(document.keys(obj: .ROOT))
        for key in removed.sorted() where there.contains(key) { try document.delete(obj: .ROOT, key: key) }
    }

    // MARK: What other devices changed

    /// Takes over what a sync brought. Returns whether the records changed.
    @discardableResult
    public func takeOver(_ report: SyncReport) async throws -> Bool {
        try await exclusively {
            guard !report.changed.isEmpty else { return false }
            let before = records
            for id in report.changed.sorted() { try await readAgain(id) }
            return records != before
        }
    }

    /// Takes over an entity as it is in the store.
    private func readAgain(_ id: EntityID) async throws {
        let fields = try await engine.read(id) { try Self.fields(of: $0) }
        let part = fields.map { RecordEntities.read(id, $0) } ?? RecordEntities.Part()
        unreadable = unreadable.filter { $0 != id.description && !$0.hasPrefix(id.description + "|") }.union(part.unreadable)
        if id.kind == RecordEntities.Kind.settings.rawValue {
            // They're never deleted.
            guard fields != nil else { return }
            hasLibrary = true
            guard part.unreadable.isEmpty else { return }
        }
        records.apply(RecordChanges(from: RecordEntities.part(id, of: records), to: part.records))
    }

    /// Notes that what a report says was taken over. That the recovery code
    /// changed stays until the person has read it.
    private func handled(_ report: SyncReport) async throws {
        var report = report
        report.recoveryCodeChanged = false
        try await engine.handled(report)
    }

    // MARK: One at a time

    /// Runs `body` once nothing else that reads or changes ``records`` is
    /// running.
    private func exclusively<Value: Sendable>(_ body: () async throws -> Value) async throws -> Value {
        if isBusy { await withCheckedContinuation { waiting.append($0) } } else { isBusy = true }
        defer { if waiting.isEmpty { isBusy = false } else { waiting.removeFirst().resume() } }
        return try await body()
    }
}

public enum RecordStoreError: Error, Equatable, Sendable {
    /// An ID with characters that the store doesn't allow.
    case badName(String)
    /// A record that isn't a JSON object.
    case notAnObject
}
