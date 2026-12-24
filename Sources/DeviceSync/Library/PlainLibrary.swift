import Foundation
import Model
import Storage
import SyncKit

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

    var marker: URL { url.appendingPathComponent(Self.markerName) }

    /// Whether there's a library in the folder.
    public var holdsLibrary: Bool { files.fileExists(at: url.appendingPathComponent(LibraryFile.settings.path)) }

    /// Whether the library moved to encrypted sync: its marker is there.
    public var hasMoved: Bool { files.fileExists(at: marker) }
}

/// Moving a plain library in iCloud Drive to encrypted sync, once
/// (docs/SYNC.md, "Moving to encrypted sync"). Its files stay as they are.
extension EncryptedLibrary {
    /// What the marker in the plain library says.
    struct Marker: Codable {
        var movedTo: String
        var at: Date
        var note: String
    }

    /// Sets up sync with a copy of the plain library's files. The copy
    /// replaces the library folder on this device, whose files go to a backup
    /// first. The plain library must be fully downloaded. Call only once the
    /// person has confirmed that they saved the code.
    ///
    /// The first ``sync()`` that finishes tells the other devices. Throws
    /// `SyncError.alreadySetUp` when another one was first, unless
    /// `besidesOthers`.
    public func moveFromICloudDrive(savedCode code: RecoveryCode, besidesOthers: Bool = false) async throws {
        try await exclusively {
            guard let plain else { throw EncryptedLibraryError.noLibrary }
            try await requireFirst(besidesOthers)
            // All of it, before anything here changes.
            var contents: [String: Data] = [:]
            for path in try libraryPaths(in: plain.url, plain.files) {
                contents[path] = try plain.files.readData(at: plain.url.appendingPathComponent(path))
            }
            guard contents[LibraryFile.settings.path] != nil else { throw EncryptedLibraryError.noLibrary }

            let existing = try libraryPaths(in: library, files)
            if !existing.isEmpty {
                _ = try LibraryFolder(root: library, files: files).backup(paths: existing.sorted(), label: "before-sync", date: clock())
            }
            for path in existing.subtracting(contents.keys) { try files.removeItem(at: library.appendingPathComponent(path)) }
            try plainCopies.clear()
            for (path, data) in contents {
                try files.writeData(data, to: library.appendingPathComponent(path))
                try plainCopies.set(path, data)
            }
            state.plain = .moving
            do { try await setUp(code, besidesOthers: besidesOthers) } catch {
                state.plain = nil
                try save()
                throw error
            }
            if await engine.lastSynced != nil { try tellOthers() }
        }
    }

    /// Whether this device moved the plain library, and brings in what other
    /// devices change there.
    public var watchesPlainLibrary: Bool { state.plain != nil }

    /// Leaves the marker in the plain library. Everything is in the store by
    /// now.
    func tellOthers() throws {
        guard let plain else { return }
        let marker = Marker(
            movedTo: "encrypted-sync", at: clock(),
            note: "This library moved to end-to-end encrypted sync. Update Last Monday on each device and join it there. This copy is no longer updated.")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try plain.files.writeData(encoder.encode(marker), to: plain.marker)
        state.plain = .watching
        try save()
    }

    /// Brings in what devices that haven't joined changed in the plain library.
    func readPlainEdits(_ report: inout LibrarySyncReport) async throws {
        guard let plain, state.plain != nil else { return }
        try await readEdits(in: plain.url, plain.files, plainCopies, writesBack: true, &report)
    }

    /// Deletes the plain library's files, once the person agrees, after a copy
    /// of them goes to a backup on this device. Leaves the marker and the
    /// README, so an app that hasn't been updated finds no library to open
    /// rather than an old one.
    public func removePlainLibrary() async throws {
        try await exclusively {
            guard let plain, state.plain == .watching else { return }
            var report = LibrarySyncReport()
            try await readPlainEdits(&report)
            guard report.unreadableFiles.isEmpty else { throw EncryptedLibraryError.unreadableFiles(report.unreadableFiles) }
            var contents: [String: Data] = [:]
            for path in try libraryPaths(in: plain.url, plain.files) {
                contents[path] = try plain.files.readData(at: plain.url.appendingPathComponent(path))
            }
            _ = try LibraryFolder(root: library, files: files).backup(contents: contents, label: "from-icloud-drive", date: clock())
            state.plain = nil
            try save()
            try plainCopies.clear()
            for path in contents.keys { try plain.files.removeItem(at: plain.url.appendingPathComponent(path)) }
            try await writeArrived(&report)
        }
    }

    /// Puts the plain library's files back as the library, on every device:
    /// they're as they were when it moved, with what devices that haven't
    /// joined changed there since. A copy of the library as it is goes to a
    /// backup first. The plain files stay as they are.
    public func restorePlainLibrary() async throws -> LibrarySyncReport {
        try await exclusively {
            guard let plain, state.plain != nil else { throw EncryptedLibraryError.noLibrary }
            var contents: [String: Data] = [:]
            for path in try libraryPaths(in: plain.url, plain.files) {
                contents[path] = try plain.files.readData(at: plain.url.appendingPathComponent(path))
            }
            guard contents[LibraryFile.settings.path] != nil else { throw EncryptedLibraryError.noLibrary }
            // What other devices wrote and this one hasn't yet is replaced too.
            var report = LibrarySyncReport()
            try await readEdits(&report)
            try await writeArrived(&report)
            let existing = try libraryPaths(in: library, files)
            _ = try LibraryFolder(root: library, files: files).backup(paths: existing.sorted(), label: "before-original", date: clock())
            for path in existing.subtracting(contents.keys) { try files.removeItem(at: library.appendingPathComponent(path)) }
            for (path, data) in contents { try files.writeData(data, to: library.appendingPathComponent(path)) }
            report = LibrarySyncReport()
            try await readEdits(&report)
            report.changedPaths = existing.union(contents.keys)
            return report
        }
    }
}
