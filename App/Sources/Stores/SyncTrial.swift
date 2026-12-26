import DeviceSync
import Foundation

/// Sync between copies of the app on one Mac: the Mac app and simulators, in
/// a test profile, through a folder that stands in for the app's iCloud
/// (App/README.md, "Trying sync on one Mac"). It needs no Apple
/// Account and no signing, and never touches iCloud or the Keychain. Debug
/// builds only.
struct SyncTrial: Sendable {
    /// The folder in place of the iCloud container.
    let container: URL
    /// The test profile's folder on this device.
    let profileFolder: URL

    var stateFolder: URL { profileFolder.appendingPathComponent("Sync", isDirectory: true) }
    var servicesFolder: URL { profileFolder.appendingPathComponent("SyncService", isDirectory: true) }
    var secrets: FileSecrets { FileSecrets(folder: profileFolder.appendingPathComponent("Keys", isDirectory: true)) }

    /// The folder in place of CloudKit, `Sync` in ``container``. It can't be
    /// reached while the container has a file named `paused`: as if every
    /// device were offline.
    var store: any ObjectStore {
        PausableStore(base: FolderObjectStore(folder: container.appendingPathComponent("Sync", isDirectory: true)),
                      mark: container.appendingPathComponent("paused"))
    }

    private static let containerKey = "syncTrial.container"

    #if DEBUG
    /// Has `profile` sync through `container` from now on, also when the app
    /// is opened without the launch argument.
    static func remember(_ container: URL, for profile: TestProfile) {
        profile.defaults.set(container.path, forKey: containerKey)
    }

    /// The trial of `profile`; `nil` when it has none.
    init?(_ profile: TestProfile, root: URL) {
        guard let path = profile.defaults.string(forKey: Self.containerKey) else { return nil }
        self.init(container: URL(fileURLWithPath: path, isDirectory: true), profileFolder: profile.folder(in: root))
    }
    #endif

    init(container: URL, profileFolder: URL) {
        self.container = container
        self.profileFolder = profileFolder
    }
}

/// A trial's keys, as files: a build that isn't signed has no Keychain.
struct FileSecrets: SecretStore {
    let folder: URL

    private func url(_ name: String) -> URL {
        folder.appendingPathComponent(name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name)
    }

    func read(_ name: String) throws -> Data? {
        let url = url(name)
        return FileManager.default.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
    }

    func write(_ name: String, _ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url(name), options: .atomic)
    }

    func remove(_ name: String) throws {
        let url = url(name)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

private struct PausableStore: ObjectStore {
    let base: any ObjectStore
    let mark: URL

    private func check() throws {
        if FileManager.default.fileExists(atPath: mark.path) { throw ObjectStoreError.unavailable("paused") }
    }

    func list(_ prefix: String) async throws -> [String] { try check(); return try await base.list(prefix) }
    func get(_ name: String) async throws -> Data { try check(); return try await base.get(name) }
    func create(_ name: String, _ data: Data) async throws { try check(); try await base.create(name, data) }
    func delete(_ name: String) async throws { try check(); try await base.delete(name) }
    func isStored(_ name: String) async throws -> Bool { try check(); return try await base.isStored(name) }
    func isConfirmed(_ name: String) async throws -> Bool { try check(); return try await base.isConfirmed(name) }
}
