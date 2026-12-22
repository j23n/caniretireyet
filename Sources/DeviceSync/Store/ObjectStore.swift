import Foundation
import Storage

public enum ObjectStoreError: Error, Equatable, Sendable {
    case alreadyExists(String)
    case notFound(String)
    /// No connection, or no iCloud account. Worth trying again later.
    case unavailable(String)
}

/// Where sealed objects live (docs/SYNC.md, "The store"). Objects are
/// created, read, listed and deleted, but never changed.
public protocol ObjectStore: Sendable {
    /// Names starting with `prefix`, in no particular order.
    func list(_ prefix: String) async throws -> [String]
    func get(_ name: String) async throws -> Data
    /// Throws `alreadyExists` when it can tell that the name exists. A store
    /// that can't tell (iCloud Drive) may let two writers race; only keyring
    /// versions can, and they're named by their hash.
    func create(_ name: String, _ data: Data) async throws
    /// Does nothing when the object is already gone.
    func delete(_ name: String) async throws
}

extension ObjectStore {
    /// Whether `name` is a valid object name: lowercase letters, digits, `-`
    /// and `/`, never `.`. Anything else (iCloud Drive's conflict copies, a
    /// file someone put there) is ignored.
    static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix("/") && !name.hasSuffix("/") && !name.contains("//")
            && name.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "/" }
    }
}

/// Keeps objects as files in a folder: a folder in the app's iCloud
/// container outside `Documents/` (with CloudSync's coordinated file access),
/// or a local folder for tests and for trying sync on one Mac.
///
/// An object named `log/<device>/3` is the file `log/<device>/3` in the
/// folder. Files are written beside their name and then moved into place,
/// so a reader never sees half of one. Whether a name exists is checked
/// first, which tells only about writers this device already sees.
public struct FolderObjectStore: ObjectStore {
    public let folder: URL
    private let files: any FileAccessing

    public init(folder: URL, files: any FileAccessing = LocalFileAccess()) {
        self.folder = folder
        self.files = files
    }

    private func url(_ name: String) -> URL { folder.appendingPathComponent(name, isDirectory: false) }

    public func list(_ prefix: String) async throws -> [String] {
        do {
            return try files.listFiles(in: folder).filter { $0.hasPrefix(prefix) && Self.isValidName($0) }
        } catch {
            throw ObjectStoreError.unavailable(error.localizedDescription)
        }
    }

    public func get(_ name: String) async throws -> Data {
        guard files.fileExists(at: url(name)) else { throw ObjectStoreError.notFound(name) }
        do { return try files.readData(at: url(name)) } catch {
            if !files.fileExists(at: url(name)) { throw ObjectStoreError.notFound(name) }
            throw ObjectStoreError.unavailable(error.localizedDescription)
        }
    }

    public func create(_ name: String, _ data: Data) async throws {
        guard Self.isValidName(name) else { throw ObjectStoreError.unavailable("invalid name \(name)") }
        if files.fileExists(at: url(name)) { throw ObjectStoreError.alreadyExists(name) }
        do {
            // The file access writes atomically: beside the name, then moved.
            guard try files.replaceData(at: url(name), ifContentsAre: nil, with: data) else { throw ObjectStoreError.alreadyExists(name) }
        } catch let error as ObjectStoreError { throw error } catch {
            throw ObjectStoreError.unavailable(error.localizedDescription)
        }
    }

    public func delete(_ name: String) async throws {
        do { try files.removeItem(at: url(name)) } catch {
            throw ObjectStoreError.unavailable(error.localizedDescription)
        }
    }
}

/// The objects of one vault, which are named under its vault ID
/// (docs/SYNC.md, "Objects in the store"). Names inside are the ones the
/// format uses, such as `keys/1/<ID>`, and the ones that are sealed and
/// signed.
struct VaultStore: ObjectStore {
    let base: any ObjectStore
    let vault: String

    private var prefix: String { vault + "/" }

    func list(_ prefix: String) async throws -> [String] {
        try await base.list(self.prefix + prefix).map { String($0.dropFirst(self.prefix.count)) }
    }

    func get(_ name: String) async throws -> Data { try await base.get(prefix + name) }
    func create(_ name: String, _ data: Data) async throws { try await base.create(prefix + name, data) }
    func delete(_ name: String) async throws { try await base.delete(prefix + name) }
}
