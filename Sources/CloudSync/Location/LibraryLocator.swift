import Foundation

/// Finds the library folder on this device, in Application Support.
///
/// Nothing here creates a library; see `LibraryFolder.createLibrary`.
public struct LibraryLocator: Sendable {
    /// The folder the library lives in. `nil` for
    /// `Application Support/<bundle id>/Library`.
    public var localFolder: URL?

    public init(localFolder: URL? = nil) {
        self.localFolder = localFolder
    }

    /// The folder name of the library inside Application Support.
    public static let localFolderName = "Library"

    /// The library folder, `Application Support/<bundle id>/Library` (or
    /// ``localFolder``). The folder may not exist yet.
    public func localLibraryURL() throws -> URL {
        if let localFolder { return localFolder }
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let bundle = Bundle.main.bundleIdentifier ?? "CanIRetireYet"
        return support
            .appendingPathComponent(bundle, isDirectory: true)
            .appendingPathComponent(Self.localFolderName, isDirectory: true)
    }
}
