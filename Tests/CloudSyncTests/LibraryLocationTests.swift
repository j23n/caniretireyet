import CloudSync
import Foundation
import Storage
import Testing
import TestSupport

/// Finding and moving the library folder, and watching it.
struct LibraryLocationTests {
    @Test func findsTheLocalFolder() async throws {
        let folder = try TemporaryFolder()
        let locator = LibraryLocator(localFolder: folder.url)
        #expect(try locator.localLibraryURL() == folder.url)
        #expect(try await locator.location(.local) == LibraryLocation(kind: .local, url: folder.url))
        #if !canImport(Darwin)
        #expect(!locator.isICloudAvailable)
        #expect(await locator.iCloudLibraryURL() == nil)
        #expect(try await locator.location(.iCloud) == nil)
        #endif
    }

    /// A locator that doesn't use iCloud Drive finds only the local folder,
    /// signed in or not.
    @Test func leavesICloudAloneWhenAsked() async throws {
        let folder = try TemporaryFolder()
        let locator = LibraryLocator(localFolder: folder.url, usesICloud: false)
        #expect(!locator.isICloudAvailable)
        #expect(await locator.iCloudLibraryURL() == nil)
        #expect(try await locator.location(.iCloud) == nil)
        #expect(try await locator.location(.local) == LibraryLocation(kind: .local, url: folder.url))
    }

    /// A folder in place of the iCloud container: the library and sync's
    /// store are looked for there.
    @Test func aFolderStandsInForTheContainer() async throws {
        let folder = try TemporaryFolder()
        let locator = LibraryLocator(usesICloud: false, container: folder.url)
        #expect(locator.isICloudAvailable)
        #expect(await locator.iCloudLibraryURL()?.path == folder.url("Documents").path)
        #expect(await !locator.containsSyncedLibrary())
        try folder.write("Sync/keys/1", "a keyring")
        #expect(await locator.containsSyncedLibrary())
    }

    @MainActor
    @Test func pollingReportsChangedFiles() async throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let sync = LibrarySync(location: LibraryLocation(kind: .local, url: folder.url), versions: NoFileVersions())
        let (_, snapshot) = try await sync.loadWithSnapshot()
        let watcher = PollingLibraryWatcher(root: folder.url, interval: .milliseconds(50))
        // Without a snapshot, a first look after the change would miss it.
        let changes = watcher.start(since: snapshot)
        defer { watcher.stop() }

        try await Task.sleep(for: .milliseconds(120))
        try folder.write("accounts/new-bank.json", "{}")
        var received: LibraryChange?
        for await change in changes {
            received = change
            break
        }
        #expect(received?.paths == ["accounts/new-bank.json"])
    }

    @MainActor
    @Test func theFirstLookReportsWhatChangedSinceTheLibraryWasLoaded() async throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let sync = LibrarySync(location: LibraryLocation(kind: .local, url: folder.url), versions: NoFileVersions())
        let (_, snapshot) = try await sync.loadWithSnapshot()
        #expect(snapshot.files["accounts/casa.json"] != nil)

        // A change lands after the load, before the watcher starts.
        try folder.write("accounts/casa.json", "{}")
        try folder.setModificationDate(Date(timeIntervalSinceNow: 5), for: "accounts/casa.json")
        let watcher = PollingLibraryWatcher(root: folder.url, interval: .seconds(60))
        let changes = watcher.start(since: snapshot)
        defer { watcher.stop() }
        var received: LibraryChange?
        for await change in changes {
            received = change
            break
        }
        #expect(received?.paths == ["accounts/casa.json"])

        // Catching up later compares with the snapshot too.
        try folder.remove("accounts/tfr.json")
        let (change, next) = await sync.changes(since: snapshot)
        #expect(change.paths == ["accounts/casa.json", "accounts/tfr.json"])
        #expect(await sync.changes(since: next).change.isEmpty)
    }

    @MainActor
    @Test func aLocalFolderContainsALibraryOnlyIfItHasOne() async throws {
        let folder = try TemporaryFolder()
        let location = LibraryLocation(kind: .local, url: folder.url)
        #expect(await !location.containsLibrary(waitingUpTo: .milliseconds(10)))
        try LibraryFolder(root: folder.url).createLibrary()
        #expect(await location.containsLibrary())
    }
}
