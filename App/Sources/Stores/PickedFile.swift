import Foundation

/// A file that the person picked or dropped.
enum PickedFile {
    /// Reads it, away from the main thread. One in a cloud folder is
    /// downloaded first.
    static func read(_ url: URL) async throws -> Data {
        try await Task.detached(priority: .userInitiated) { try readNow(url) }.value
    }

    private static func readNow(_ url: URL) throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        var unreachable: NSError?
        var result: Result<Data, any Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &unreachable) { current in
            result = Result { try Data(contentsOf: current) }
        }
        if let unreachable { throw unreachable }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}
