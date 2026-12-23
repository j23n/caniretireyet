import Foundation
import Storage
import SyncKit
import Testing
import TestSupport
@testable import DeviceSync

/// The store's folder when it can't be reached.
@Suite struct StoreFolderAccessTests {
    @Test func aFolderThatIsNotThereYetIsEmpty() async throws {
        let container = try TemporaryFolder()
        let store = FolderObjectStore(folder: container.url("Sync"), files: StoreFolderAccess(LocalFileAccess(), container: container.url))
        #expect(try await store.list("keys/") == [])
        try await store.create("keys/a", Data("a".utf8))
        #expect(try await store.list("keys/") == ["keys/a"])
        #expect(try await store.get("keys/a") == Data("a".utf8))
        await #expect(throws: ObjectStoreError.notFound("keys/b")) { try await store.get("keys/b") }
    }

    @Test func aContainerThatIsGoneIsNotAnEmptyStore() async throws {
        let folder = try TemporaryFolder()
        let container = folder.url("container"), sync = container.appendingPathComponent("Sync")
        let store = FolderObjectStore(folder: sync, files: StoreFolderAccess(LocalFileAccess(), container: container))
        func isUnavailable(_ body: () async throws -> Void) async -> Bool {
            do { try await body() } catch ObjectStoreError.unavailable { return true } catch {}
            return false
        }
        #expect(await isUnavailable { _ = try await store.list("keys/") })
        #expect(await isUnavailable { _ = try await store.get("keys/a") })
        #expect(await isUnavailable { _ = try await store.isStored("keys/a") })
        #expect(await isUnavailable { try await store.create("keys/a", Data()) })
        #expect(await isUnavailable { try await store.delete("keys/a") })
        #expect(!FileManager.default.fileExists(atPath: container.path))
    }

    /// Signed out of iCloud and in again.
    @Test func aDevicePutsNothingBackWhileTheContainerIsGone() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let container = vault.store.folder.url, elsewhere = container.appendingPathExtension("away")
        try FileManager.default.moveItem(at: container, to: elsewhere)
        try mac.library.write("README.md", "")
        await #expect(throws: (any Error).self) { try await mac.sync.sync() }
        #expect(!FileManager.default.fileExists(atPath: container.path))
        try FileManager.default.moveItem(at: elsewhere, to: container)
        try await vault.settle(mac, phone)
        #expect(await mac.sync.phase == .on)
    }

    /// iCloud Drive lists the store's files only after a sync.
    @Test func filesThatAreListedLateChangeNothing() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let store = vault.store.folder, before = try vault.store.bytes(), library = try mac.contents()
        for path in before.keys { try FileManager.default.removeItem(at: store.url(path)) }
        try await mac.sync.sync()
        let putBack = try vault.store.bytes()
        // The list of devices as it was, and the library under a new name:
        // nothing that iCloud Drive has another version of.
        #expect(!putBack.isEmpty)
        for (path, data) in putBack { #expect(before[path] == data || (before[path] == nil && path.hasPrefix("snap/")), "\(path)") }
        for (path, data) in before { try store.write(path, data) }
        try await vault.settle(mac, phone)
        #expect(try mac.contents() == library)
        #expect(try phone.contents() == library)
        #expect(await mac.sync.phase == .on)
        #expect(await phone.sync.phase == .on)
    }

    /// Reading may wait for a download, so it has a limit and doesn't hold up
    /// the threads that everything else runs on.
    @Test func readingHasALimit() async throws {
        let folder = try TemporaryFolder()
        try folder.write("a", "a")
        let files = SlowFiles()
        #expect(try await StoreFolderAccess(files, container: folder.url).readData(at: folder.url("a")) == Data("60".utf8))
    }

    /// A read whose sync has ended gives its place to the next.
    @Test func aCancelledReadNeverStarts() async throws {
        let folder = try TemporaryFolder(), files = HeldFiles()
        let access = StoreFolderAccess(files, container: folder.url)
        let running = (0..<StoreFolderAccess.readsAtOnce).map { number in Task { try await access.readData(at: folder.url("\(number)")) } }
        while files.started.count < running.count { try await Task.sleep(for: .milliseconds(5)) }
        let waiting = Task { try await access.readData(at: folder.url("waiting")) }
        waiting.cancel()
        files.release()
        for read in running { _ = try await read.value }
        await #expect(throws: CancellationError.self) { try await waiting.value }
        #expect(!files.started.contains("waiting"))
    }
}

/// Reads that wait until they're released.
private final class HeldFiles: FileAccessing, @unchecked Sendable {
    private let local = LocalFileAccess()
    private let condition = NSCondition()
    private var names: Set<String> = []
    private var isReleased = false

    var started: Set<String> { condition.withLock { names } }
    func release() { condition.withLock { isReleased = true; condition.broadcast() } }

    func readData(at url: URL, within limit: TimeInterval) throws -> Data {
        condition.withLock {
            names.insert(url.lastPathComponent)
            while !isReleased { condition.wait() }
        }
        return Data()
    }

    func listFiles(in directory: URL) throws -> [String] { try local.listFiles(in: directory) }
    func fileExists(at url: URL) -> Bool { local.fileExists(at: url) }
    func readData(at url: URL) throws -> Data { try local.readData(at: url) }
    func writeData(_ data: Data, to url: URL) throws { try local.writeData(data, to: url) }
    func removeItem(at url: URL) throws { try local.removeItem(at: url) }
    func modificationDate(of url: URL) throws -> Date { try local.modificationDate(of: url) }
    func createDirectory(at url: URL) throws { try local.createDirectory(at: url) }
}

/// Reads its limit in place of a file.
private struct SlowFiles: FileAccessing {
    private let local = LocalFileAccess()
    func readData(at url: URL, within limit: TimeInterval) throws -> Data { Data("\(Int(limit))".utf8) }
    func listFiles(in directory: URL) throws -> [String] { try local.listFiles(in: directory) }
    func fileExists(at url: URL) -> Bool { local.fileExists(at: url) }
    func readData(at url: URL) throws -> Data { try local.readData(at: url) }
    func writeData(_ data: Data, to url: URL) throws { try local.writeData(data, to: url) }
    func removeItem(at url: URL) throws { try local.removeItem(at: url) }
    func modificationDate(of url: URL) throws -> Date { try local.modificationDate(of: url) }
    func createDirectory(at url: URL) throws { try local.createDirectory(at: url) }
}
