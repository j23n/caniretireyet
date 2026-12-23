import Foundation
import Storage
import Testing

/// Listing a folder: what isn't there is empty, what can't be read is an
/// error.
struct FolderListingTests {
    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("listing-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("a/b"), withIntermediateDirectories: true)
        try Data().write(to: url.appendingPathComponent("a/b/one.json"))
        try Data().write(to: url.appendingPathComponent("two.json"))
        return url
    }

    @Test func listsFilesInFolders() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appendingPathComponent(".hidden"))
        try FileManager.default.createDirectory(at: folder.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent(".git/config"))
        // A link to a folder isn't followed, so a loop does no harm.
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("a/loop"), withDestinationURL: folder)
        #expect(try LocalFileAccess().listFiles(in: folder) == ["a/b/one.json", "two.json"])
        #expect(try FolderListing.files(in: folder) { $0 == ".hidden" ? "shown" : nil } == ["a/b/one.json", "shown", "two.json"])
    }

    @Test func aMissingFolderIsEmpty() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try LocalFileAccess().listFiles(in: folder.appendingPathComponent("missing")) == [])
    }

    @Test func aFolderThatCannotBeReadIsAnError() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: (any Error).self) { try LocalFileAccess().listFiles(in: folder.appendingPathComponent("two.json")) }
    }
}
