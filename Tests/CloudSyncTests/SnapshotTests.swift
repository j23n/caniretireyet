import CloudSync
import Foundation
import Testing
import TestSupport

/// What a watcher reports: changes between two looks at the folder.
struct SnapshotTests {
    private let t0 = Date(timeIntervalSince1970: 1_790_000_000)
    private let t1 = Date(timeIntervalSince1970: 1_790_000_100)

    @Test func onlyLibraryDataIsWatched() {
        #expect(LibraryChange.isWatched("accounts/casa.json"))
        #expect(LibraryChange.isWatched("library.json"))
        #expect(!LibraryChange.isWatched("README.md"))
        #expect(!LibraryChange.isWatched("backups/2026-09-30-v1/library.json"))
        #expect(!LibraryChange.isWatched(".Trash/casa.json"))
    }

    @Test func reportsAddedChangedAndRemovedFiles() {
        let before = FolderSnapshot(files: [
            "accounts/casa.json": t0, "accounts/tfr.json": t0, "plans/base.json": t0,
        ])
        let after = FolderSnapshot(files: [
            "accounts/casa.json": t0, "accounts/tfr.json": t1, "accounts/directa.json": t1, "README.md": t1,
        ])
        #expect(after.changes(since: before).paths == ["accounts/directa.json", "accounts/tfr.json", "plans/base.json"])
        #expect(after.changes(since: after).isEmpty)
    }

    @Test func scansAFolder() throws {
        let folder = try TemporaryFolder()
        try folder.write("accounts/casa.json", "{}")
        try folder.write("README.md", "hello")
        #expect(Set(FolderSnapshot.scan(folder.url).files.keys) == ["accounts/casa.json"])
    }
}
