import Foundation
import Importer
import UniformTypeIdentifiers

/// Reads files that were picked, dropped or opened from another app.
enum AddedFileReader {
    /// CSV, TSV and plain text.
    static let contentTypes: [UTType] = [.commaSeparatedText, .tabSeparatedText, .delimitedText, .plainText]

    /// Whether the app opens a file like this from another app.
    static func canRead(_ url: URL) -> Bool {
        ["csv", "tsv", "txt"].contains(url.pathExtension.lowercased())
    }

    /// The files at `urls`, and those that couldn't be opened.
    static func read(_ urls: [URL]) async -> (files: [AddedFile], unread: [UnreadFile]) {
        await Task.detached(priority: .userInitiated) {
            var files: [AddedFile] = []
            var unread: [UnreadFile] = []
            for url in urls {
                let name = url.lastPathComponent
                if let data = try? readNow(url) {
                    files.append(AddedFile(name: name, data: data))
                } else {
                    unread.append(UnreadFile(name: name, reason: .file(.emptyFile)))
                }
            }
            return (files, unread)
        }.value
    }

    /// Coordinated, so that a file which iCloud hasn't downloaded yet is
    /// downloaded first.
    private static func readNow(_ url: URL) throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        var failure: NSError?
        var result: Result<Data, any Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &failure) { place in
            result = Result { try Data(contentsOf: place) }
        }
        if let failure { throw failure }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}
