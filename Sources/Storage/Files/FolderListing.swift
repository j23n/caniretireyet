import Foundation

/// Lists the files under a folder, for ``FileAccessing/listFiles(in:)``.
public enum FolderListing {
    /// The regular files under `directory`, recursively, as sorted paths
    /// relative to it. Empty when `directory` isn't there. Throws when it, or
    /// a folder in it, can't be read: whoever asks may take a file that isn't
    /// listed for one that was deleted.
    ///
    /// Folders whose names start with `.` are skipped, and so are links to
    /// folders. `nameOfHidden` says under which name a file counts whose name
    /// starts with `.`, or `nil` to skip it.
    public static func files(in directory: URL, nameOfHidden: (String) -> String? = { _ in nil }) throws -> [String] {
        var files: Set<String> = []
        try collect(directory.path, at: "", nameOfHidden, into: &files)
        return files.sorted()
    }

    private static func collect(_ folder: String, at prefix: String, _ nameOfHidden: (String) -> String?,
                                into files: inout Set<String>) throws {
        let fileManager = FileManager.default
        let names: [String]
        do { names = try fileManager.contentsOfDirectory(atPath: folder) } catch {
            // Not there, or deleted since its parent was read.
            guard isMissing(folder) else { throw error }
            return
        }
        for name in names {
            let path = (folder as NSString).appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                guard !name.hasPrefix("."), (try? fileManager.destinationOfSymbolicLink(atPath: path)) == nil else { continue }
                try collect(path, at: prefix + name + "/", nameOfHidden, into: &files)
            } else if !name.hasPrefix(".") {
                files.insert(prefix + name)
            } else if let real = nameOfHidden(name) {
                files.insert(prefix + real)
            }
        }
    }

    /// Whether nothing is at `path`, as opposed to something that can't be
    /// reached.
    static func isMissing(_ path: String) -> Bool {
        var status = stat()
        return stat(path, &status) != 0 && errno == ENOENT
    }
}
