import Foundation
import Storage
import SyncKit

/// SyncKit's access to the store's folder through Storage's file access: in
/// the app the coordinated one, because the folder is in iCloud Drive.
///
/// The engine puts everything back into a store that's empty, so a folder that
/// can't be reached must never look like one. That's what `container` is for:
/// without it, listing and writing throw.
public struct StoreFolderAccess: FolderAccess {
    private let files: any FileAccessing
    private let container: URL

    /// How many seconds iCloud Drive has to download a file.
    static let downloadLimit: TimeInterval = 60
    static let readsAtOnce = 8

    /// Where reads wait for downloads: a few at once, so they never hold all
    /// the threads that the app shares.
    private static let reads: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = readsAtOnce
        queue.qualityOfService = .utility
        return queue
    }()

    /// - Parameter container: a folder that the store's folder is in, and that
    ///   is there whenever the store can be reached: the app's iCloud
    ///   container, which goes away when the person signs out.
    public init(_ files: any FileAccessing, container: URL) {
        self.files = files
        self.container = container
    }

    private func reach() throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: container.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: container.path])
        }
    }

    public func listFiles(in folder: URL) throws -> [String] {
        try reach()
        let found = try files.listFiles(in: folder)
        // It may have gone away meanwhile.
        try reach()
        return found
    }

    /// `true` when nobody can tell, so that reading the file says why.
    public func fileExists(at url: URL) -> Bool { files.fileExists(at: url) || (try? reach()) == nil }

    /// Waits for a download apart from Swift's own threads, so nothing else
    /// waits. A read whose sync has ended gives its place to the next.
    public func readData(at url: URL) async throws -> Data {
        let isCancelled = Flag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                Self.reads.addOperation { [files] in
                    continuation.resume(with: Result {
                        if isCancelled.isSet { throw CancellationError() }
                        return try files.readData(at: url, within: Self.downloadLimit)
                    })
                }
            }
        } onCancel: {
            isCancelled.set()
        }
    }

    public func createFile(at url: URL, with data: Data) throws -> Bool {
        // Otherwise this would make the folder anew, outside iCloud.
        try reach()
        return try files.replaceData(at: url, ifContentsAre: nil, with: data)
    }

    public func isUploaded(at url: URL) throws -> Bool {
        try reach()
        return try files.isUploaded(at: url)
    }

    public func removeFile(at url: URL, in folder: URL) throws {
        try reach()
        if files.fileExists(at: url) { try files.removeItem(at: url) }
        // `rmdir` leaves a folder that isn't empty.
        var parent = url.deletingLastPathComponent()
        while parent.path.hasPrefix(folder.path + "/"), rmdir(parent.path) == 0 { parent.deleteLastPathComponent() }
    }
}

/// Something that happened, told from one thread to another.
private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}
