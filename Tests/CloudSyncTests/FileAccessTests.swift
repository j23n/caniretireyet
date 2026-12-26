import CloudSync
import Foundation
import Storage
import Testing
import TestSupport

/// Coordinated file access.
struct FileAccessTests {
    @Test func readsWritesAndDeletes() throws {
        let folder = try TemporaryFolder()
        let access = CoordinatedFileAccess()
        let url = folder.url("plans/base.json")

        try access.writeData(Data("one".utf8), to: url)
        #expect(try access.readData(at: url) == Data("one".utf8))
        try access.writeData(Data("two".utf8), to: url)
        #expect(try folder.text("plans/base.json") == "two")

        try access.removeItem(at: url)
        #expect(!folder.exists("plans/base.json"))
        try access.removeItem(at: url) // nothing to delete

        try access.createDirectory(at: folder.url("imports"))
        #expect(folder.exists("imports"))
    }

    @Test func replacesOnlyWhatWasRead() throws {
        let folder = try TemporaryFolder()
        let access = CoordinatedFileAccess()
        let url = folder.url("accounts/casa.json")
        let one = Data("one".utf8)
        let two = Data("two".utf8)

        #expect(try access.replaceData(at: url, ifContentsAre: nil, with: one))
        #expect(try !access.replaceData(at: url, ifContentsAre: nil, with: two), "the file exists now")
        #expect(try !access.replaceData(at: url, ifContentsAre: two, with: two))
        #expect(try folder.text("accounts/casa.json") == "one")
        #expect(try access.replaceData(at: url, ifContentsAre: one, with: two))
        #expect(try folder.text("accounts/casa.json") == "two")
        #expect(try access.replaceData(at: url, ifContentsAre: two, with: nil))
        #expect(!folder.exists("accounts/casa.json"))
    }

    @Test func storageLoadsThroughCoordinatedAccess() throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let loaded = try LibraryFolder(root: folder.url, files: CoordinatedFileAccess()).load()
        #expect(loaded.library.accounts.count == 10)
        #expect(loaded.report.errors.isEmpty)
    }
}
