import Automerge
import Foundation
import Model
import Storage

/// Moving a plain library in iCloud Drive to encrypted sync, once
/// (docs/SYNC.md, "Moving to encrypted sync").
extension SyncEngine {
    /// What the marker in the plain library says.
    struct Marker: Codable {
        var movedTo: String
        var at: Date
        var note: String
    }

    /// Sets up the vault with the plain library's files, on the first device.
    ///
    /// Copies every library file into this device's library folder, sets up
    /// the vault, writes the first snapshot and reads it back, and only then
    /// leaves `MOVED.json` in the plain library. Until the plain files are
    /// removed, each sync brings in what other devices still change there.
    /// The plain library must be fully downloaded first. Call only once the
    /// person has confirmed that they saved the code.
    public func moveToEncryptedSync(savedCode code: RecoveryCode) async throws {
        guard let plain else { throw SyncError.notSetUp }
        if phase != .on {
            try copyPlainLibrary(plain)
            try await start(savedCode: code)
        }
        try recordPlainBaseline(plain)
        let marker = Marker(
            movedTo: "encrypted-sync", at: now,
            note: "This library moved to end-to-end encrypted sync. Update Last Monday on each device and join it there. This copy is no longer updated.")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try plain.files.writeData(encoder.encode(marker), to: plain.url.appendingPathComponent(PlainLibrary.markerName))
    }

    /// Whether this device brings in changes from a plain library.
    public var watchesPlainLibrary: Bool { state.plain != nil }

    /// Replaces this device's library folder with the plain library's files.
    private func copyPlainLibrary(_ plain: PlainLibrary) throws {
        let paths = try plain.files.listFiles(in: plain.url).filter { LibraryFile(path: $0) != nil }
        let existing = try libraryPaths()
        if !existing.isEmpty {
            _ = try LibraryFolder(root: library, files: files).backup(paths: existing, label: "before-sync", date: now)
            for path in existing { try files.removeItem(at: library.appendingPathComponent(path)) }
        }
        for path in paths {
            try files.writeData(plain.files.readData(at: plain.url.appendingPathComponent(path)), to: library.appendingPathComponent(path))
        }
    }

    /// Records each plain file as brought in, with its document's heads now.
    private func recordPlainBaseline(_ plain: PlainLibrary) throws {
        var record = SyncState.PlainState()
        for path in try plain.files.listFiles(in: plain.url) where LibraryFile(path: path) != nil {
            guard let data = try? plain.files.readData(at: plain.url.appendingPathComponent(path)) else { continue }
            try data.write(to: folder.plainURL(path), options: .atomic)
            record.files[path] = .init(sha: data.sha256)
        }
        state.plain = record
        try save()
    }

    /// Brings in what devices that haven't been updated changed in the plain
    /// library: the difference between each plain file and the version last
    /// brought in, applied to the document as it is now, so fields nobody
    /// changed there don't overwrite newer edits.
    func bringInPlainChanges(_ report: inout SyncReport) throws {
        guard let plain, var record = state.plain else { return }
        let paths = Set(try plain.files.listFiles(in: plain.url).filter { LibraryFile(path: $0) != nil })
        for path in paths.union(record.files.keys).sorted() {
            let url = plain.url.appendingPathComponent(path)
            let data = paths.contains(path) ? try? plain.files.readData(at: url) : nil
            if paths.contains(path), data == nil { continue }
            guard data?.sha256 != record.files[path]?.sha else { continue }
            var theirs: JSONValue?
            if let data {
                guard let parsed = try? CanonicalJSON.parse(data), case .object = parsed else {
                    report.unreadableFiles.append(path)
                    continue
                }
                theirs = parsed
            }
            let base = (try? Data(contentsOf: folder.plainURL(path))).flatMap { try? CanonicalJSON.parse($0) }
            let document = try documentOrNew(path)
            let merged = PlainMerge.merge(base: base, theirs: theirs, current: document.json(), shape: document.shape)
            if try document.update(to: merged, at: now) {
                try store(document)
                arrived.insert(path)
            }
            if let data {
                try data.write(to: folder.plainURL(path), options: .atomic)
                record.files[path] = .init(sha: data.sha256)
            } else {
                try? FileManager.default.removeItem(at: folder.plainURL(path))
                record.files[path] = nil
            }
        }
        state.plain = record
        try save()
    }

    /// Deletes the plain library's files, once the person agrees. Leaves the
    /// marker and the README, so an app that hasn't been updated finds no
    /// library to open rather than an old one.
    public func removePlainLibrary() throws {
        guard let plain else { return }
        var report = SyncReport()
        try bringInPlainChanges(&report)
        for path in try plain.files.listFiles(in: plain.url) where LibraryFile(path: path) != nil || path.hasPrefix("backups/") {
            try plain.files.removeItem(at: plain.url.appendingPathComponent(path))
        }
        state.plain = nil
        try save()
    }
}

/// A three-way merge of JSON: what changed from `base` to `theirs`, applied
/// to `current`. Where both changed the same value, `theirs` counts. Lists of
/// keyed records merge record by record.
enum PlainMerge {
    static func merge(base: JSONValue?, theirs: JSONValue?, current: JSONValue?, shape: DocumentShape) -> JSONValue? {
        merge(base, theirs, current, records: shape.records)
    }

    private static func merge(_ base: JSONValue?, _ theirs: JSONValue?, _ current: JSONValue?, records: [String: RecordRule]) -> JSONValue? {
        if theirs == base { return current }
        if current == base { return theirs }
        guard case .object(let theirMembers)? = theirs, case .object(let currentMembers)? = current else { return theirs }
        let baseMembers = base?.objectValue ?? [:]
        var result: [String: JSONValue] = [:]
        for key in Set(theirMembers.keys).union(currentMembers.keys).union(baseMembers.keys) {
            let value: JSONValue?
            if let rule = records[key] {
                value = mergeRecords(baseMembers[key], theirMembers[key], currentMembers[key], rule: rule)
            } else {
                value = merge(baseMembers[key], theirMembers[key], currentMembers[key], records: [:])
            }
            result[key] = value
        }
        return .object(result)
    }

    private static func mergeRecords(_ base: JSONValue?, _ theirs: JSONValue?, _ current: JSONValue?, rule: RecordRule) -> JSONValue? {
        func keyed(_ value: JSONValue?) -> [String: JSONValue] {
            var result: [String: JSONValue] = [:]
            for item in value?.arrayValue ?? [] { result[LibraryDocument.recordKey(item, rule)] = item }
            return result
        }
        let b = keyed(base), t = keyed(theirs), c = keyed(current)
        var merged: [String: JSONValue] = [:]
        for key in Set(b.keys).union(t.keys).union(c.keys) {
            merged[key] = merge(b[key], t[key], c[key], records: rule.nested)
        }
        guard !merged.isEmpty || theirs != nil || current != nil else { return nil }
        return .array(merged.keys.sorted().compactMap { merged[$0] })
    }
}
