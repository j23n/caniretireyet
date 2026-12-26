import Foundation
import Storage

/// Files in the library folder that changed on disk: written by sync, or
/// edited in a text editor.
public struct LibraryChange: Hashable, Sendable {
    /// Paths relative to the library folder of files that were added,
    /// changed or removed, sorted. Reload them with `LibrarySync.reload`.
    public var paths: [String]

    public init(paths: [String] = []) {
        self.paths = paths
    }

    public var isEmpty: Bool { paths.isEmpty }

    /// Which paths are watched: JSON files outside `backups/`. The README and
    /// anything the app doesn't read are ignored.
    public static func isWatched(_ path: String) -> Bool {
        path.hasSuffix(".json") && !path.hasPrefix(LibraryFolder.backupsFolder + "/")
            && !path.split(separator: "/").contains { $0.hasPrefix(".") }
    }
}

/// The watched files of a library folder at one moment. Comparing two
/// snapshots gives the ``LibraryChange`` between them.
public struct FolderSnapshot: Hashable, Sendable {
    /// When each file's contents last changed, by relative path;
    /// `distantPast` when that can't be read.
    public var files: [String: Date]

    public init(files: [String: Date] = [:]) {
        self.files = files.filter { LibraryChange.isWatched($0.key) }
    }

    /// The watched files under `root` with their modification dates, read
    /// with `access`.
    public static func scan(_ root: URL, using access: any FileAccessing = CoordinatedFileAccess()) -> FolderSnapshot {
        let paths = (try? access.listFiles(in: root)) ?? []
        var files: [String: Date] = [:]
        for path in paths where LibraryChange.isWatched(path) {
            files[path] = (try? access.modificationDate(of: root.appendingPathComponent(path))) ?? .distantPast
        }
        return FolderSnapshot(files: files)
    }

    /// What changed since `previous`: files that are new or gone, or whose
    /// modification date changed.
    public func changes(since previous: FolderSnapshot) -> LibraryChange {
        LibraryChange(paths: Set(files.keys).union(previous.files.keys)
            .filter { files[$0] != previous.files[$0] }.sorted())
    }
}
