import Foundation
import Storage

/// The version of each library file that sync last read or wrote in one
/// folder. What changed in a file since then is an edit, however much its
/// document changed meanwhile (docs/SYNC.md, "Files and documents").
struct BaseCopies {
    let folder: URL
    private let files = LocalFileAccess()

    private var current: URL { folder.appendingPathComponent("current", isDirectory: true) }
    /// Versions about to be written to the folder. One that is there turned
    /// out to be written before sync stopped.
    private var next: URL { folder.appendingPathComponent("next", isDirectory: true) }

    func paths() throws -> Set<String> { Set(try files.listFiles(in: current)) }

    func data(_ path: String) throws -> Data? { try read(current.appendingPathComponent(path)) }

    func set(_ path: String, _ data: Data?) throws {
        let url = current.appendingPathComponent(path)
        if let data { try files.writeData(data, to: url) } else { try files.removeItem(at: url) }
        try files.removeItem(at: next.appendingPathComponent(path))
    }

    func willWrite(_ path: String, _ data: Data?) throws {
        guard let data else { return }
        try files.writeData(data, to: next.appendingPathComponent(path))
    }

    /// The version `found` in the folder is to be compared with.
    func base(_ path: String, found: Data?) throws -> Data? {
        if let found, let written = try read(next.appendingPathComponent(path)) {
            if written == found { try set(path, found) } else { try files.removeItem(at: next.appendingPathComponent(path)) }
        }
        return try data(path)
    }

    func clear() throws { try files.removeItem(at: folder) }

    private func read(_ url: URL) throws -> Data? { files.fileExists(at: url) ? try files.readData(at: url) : nil }
}
