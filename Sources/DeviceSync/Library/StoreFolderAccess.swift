import Foundation
import Storage
import SyncKit

/// SyncKit's access to the store's folder through Storage's file access: in
/// the app the coordinated one, because the folder is in iCloud Drive.
public struct StoreFolderAccess: FolderAccess {
    private let files: any FileAccessing

    public init(_ files: any FileAccessing) { self.files = files }

    public func listFiles(in folder: URL) throws -> [String] { try files.listFiles(in: folder) }
    public func fileExists(at url: URL) -> Bool { files.fileExists(at: url) }
    public func readData(at url: URL) throws -> Data { try files.readData(at: url) }
    public func createFile(at url: URL, with data: Data) throws -> Bool { try files.replaceData(at: url, ifContentsAre: nil, with: data) }

    public func isUploaded(at url: URL) throws -> Bool { try files.isUploaded(at: url) }

    public func removeFile(at url: URL, in folder: URL) throws {
        if files.fileExists(at: url) { try files.removeItem(at: url) }
        // `rmdir` leaves a folder that isn't empty.
        var parent = url.deletingLastPathComponent()
        while parent.path.hasPrefix(folder.path + "/"), rmdir(parent.path) == 0 { parent.deleteLastPathComponent() }
    }
}
