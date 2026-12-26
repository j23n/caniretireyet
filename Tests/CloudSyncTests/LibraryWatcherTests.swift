import CloudSync
import Foundation
import Testing
import TestSupport

/// Finding the library folder, and watching it.
@MainActor
struct LibraryWatcherTests {
    @Test func findsTheLocalFolder() throws {
        let folder = try TemporaryFolder()
        #expect(try LibraryLocator(localFolder: folder.url).localLibraryURL() == folder.url)
        #expect(try LibraryLocator().localLibraryURL().lastPathComponent == "Library")
    }

    @Test func reportsChangedFiles() async throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let (_, snapshot) = try await LibrarySync(root: folder.url).loadWithSnapshot()
        let watcher = LibraryWatcher(root: folder.url, interval: .milliseconds(50))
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

    @Test func theFirstLookReportsWhatChangedSinceTheLibraryWasLoaded() async throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let sync = LibrarySync(root: folder.url)
        let (_, snapshot) = try await sync.loadWithSnapshot()
        #expect(snapshot.files["accounts/casa.json"] != nil)

        // A change lands after the load, before the watcher starts.
        try folder.write("accounts/casa.json", "{}")
        try folder.setModificationDate(Date(timeIntervalSinceNow: 5), for: "accounts/casa.json")
        let watcher = LibraryWatcher(root: folder.url, interval: .seconds(60))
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
}
