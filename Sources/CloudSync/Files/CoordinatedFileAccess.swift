import Foundation
import Storage

/// Storage's file access through `NSFileCoordinator`, for a library in
/// iCloud Drive (or anywhere another process may touch it).
///
/// - Reads are coordinated. Reading a file that iCloud hasn't downloaded yet
///   downloads it first.
/// - Writes replace the file atomically inside a coordinated write, creating
///   missing parent folders.
/// - Deletes are coordinated.
/// - ``replaceData(at:ifContentsAre:with:)`` compares and writes inside one
///   coordinated write, so a version iCloud Drive delivers meanwhile is
///   never overwritten unseen.
/// - Listing includes files that exist only as iCloud placeholders
///   (`.name.json.icloud`), under their real names, and ``fileExists(at:)``
///   counts them, so a library that isn't fully downloaded still loads whole.
///
/// On Linux there is no coordination: it behaves like `LocalFileAccess`,
/// plus the placeholder handling.
public struct CoordinatedFileAccess: FileAccessing {
    public init() {}

    public func listFiles(in directory: URL) throws -> [String] {
        try FolderListing.files(in: directory, nameOfHidden: ICloudPlaceholder.realName(forPlaceholder:))
    }

    public func fileExists(at url: URL) -> Bool {
        let fileManager = FileManager.default
        return fileManager.fileExists(atPath: url.path) || fileManager.fileExists(atPath: Self.placeholderURL(for: url).path)
    }

    public func readData(at url: URL) throws -> Data {
        try Coordination.read(url) { try Data(contentsOf: $0) }
    }

    /// Once the limit is over, iCloud Drive goes on downloading the file, so a
    /// later read finds it.
    public func readData(at url: URL, within limit: TimeInterval) throws -> Data {
        try Coordination.read(url, within: limit) { try Data(contentsOf: $0) }
    }

    public func writeData(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Coordination.write(url, deleting: false) { try data.write(to: $0, options: .atomic) }
    }

    public func removeItem(at url: URL) throws {
        let fileManager = FileManager.default
        let placeholder = Self.placeholderURL(for: url)
        if fileManager.fileExists(atPath: url.path) {
            try Coordination.write(url, deleting: true) { try FileManager.default.removeItem(at: $0) }
        } else if fileManager.fileExists(atPath: placeholder.path) {
            try Coordination.write(url, deleting: true) { _ in try FileManager.default.removeItem(at: placeholder) }
        }
    }

    public func modificationDate(of url: URL) throws -> Date {
        let fileManager = FileManager.default
        let path = fileManager.fileExists(atPath: url.path) ? url.path : Self.placeholderURL(for: url).path
        let attributes = try fileManager.attributesOfItem(atPath: path)
        guard let date = attributes[.modificationDate] as? Date else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return date
    }

    public func createDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    public func replaceData(at url: URL, ifContentsAre expected: Data?, with data: Data?) throws -> Bool {
        let fileManager = FileManager.default
        // A file that is only a placeholder can't be compared. Reading it
        // (`readData(at:)`) downloads it; the caller then tries again.
        if !fileManager.fileExists(atPath: url.path), fileManager.fileExists(atPath: Self.placeholderURL(for: url).path) {
            return false
        }
        if data != nil {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        return try Coordination.write(url, deleting: data == nil, merging: true) { accessURL in
            let fileManager = FileManager.default
            let current = fileManager.fileExists(atPath: accessURL.path) ? try Data(contentsOf: accessURL) : nil
            guard current == expected else { return false }
            if let data {
                try data.write(to: accessURL, options: .atomic)
            } else if current != nil {
                try fileManager.removeItem(at: accessURL)
            }
            return true
        }
    }

    public func isUploaded(at url: URL) throws -> Bool {
        #if canImport(Darwin)
        // What isn't downloaded is only in iCloud.
        guard FileManager.default.fileExists(atPath: url.path) else { return fileExists(at: url) }
        // The URL may have kept an earlier answer.
        var url = url
        url.removeAllCachedResourceValues()
        let values = try url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsUploadedKey])
        return values.isUbiquitousItem != true || values.ubiquitousItemIsUploaded == true
        #else
        return true
        #endif
    }

    /// Where iCloud keeps the placeholder of a file that isn't downloaded.
    static func placeholderURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(ICloudPlaceholder.placeholderName(for: url.lastPathComponent))
    }
}

/// Runs file operations inside `NSFileCoordinator` reads and writes.
enum Coordination {
    /// Holds the result of an accessor block, which can't return one.
    private final class Outcome<Value>: @unchecked Sendable {
        var result: Result<Value, any Error>?
    }

    #if canImport(Darwin)
    /// Cancels a coordinator from another thread, which it allows
    /// (`NSFileCoordinator.cancel()`).
    private struct Canceller: @unchecked Sendable {
        let coordinator: NSFileCoordinator
    }

    /// A queue of its own, so that a limit ends a read also when reads that
    /// wait for downloads hold every thread of the shared ones.
    private static let timers = DispatchQueue(label: "com.j23n.caniretireyet.read-limits", qos: .utility)
    #endif

    /// Runs `body` with the URL to read from, inside a coordinated read.
    /// Throws when the file isn't there to read within `limit` seconds.
    static func read<Value>(_ url: URL, within limit: TimeInterval? = nil, _ body: @Sendable (URL) throws -> Value) throws -> Value {
        #if canImport(Darwin)
        let outcome = Outcome<Value>()
        var coordinationError: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var timer: DispatchWorkItem?
        if let limit {
            let canceller = Canceller(coordinator: coordinator)
            let item = DispatchWorkItem { canceller.coordinator.cancel() }
            timers.asyncAfter(deadline: .now() + limit, execute: item)
            timer = item
        }
        defer { timer?.cancel() }
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { accessURL in
            outcome.result = Result { try body(accessURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let result = outcome.result else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return try result.get()
        #else
        return try body(url)
        #endif
    }

    /// Runs `body` with the URL to write to (or delete), inside a coordinated
    /// write. `merging`: `body` reads the file before it replaces it.
    static func write<Value>(_ url: URL, deleting: Bool, merging: Bool = false,
                             _ body: @Sendable (URL) throws -> Value) throws -> Value {
        #if canImport(Darwin)
        let outcome = Outcome<Value>()
        var coordinationError: NSError?
        let options: NSFileCoordinator.WritingOptions = deleting ? .forDeleting : merging ? .forMerging : .forReplacing
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: options, error: &coordinationError) {
            accessURL in
            outcome.result = Result { try body(accessURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let result = outcome.result else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return try result.get()
        #else
        return try body(url)
        #endif
    }
}
