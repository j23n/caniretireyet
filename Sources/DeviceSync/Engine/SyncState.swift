import Crypto
import Foundation

/// What sync remembers between runs, in a folder on this device outside the
/// library and outside iCloud (docs/SYNC.md, "Each device's own copy").
///
/// - `state.plist`: everything small, written atomically after each step.
/// - `docs/`: each library file's Automerge document.
/// - `uploads/`: the bodies of objects waiting to go up.
/// - `plain/`: what was last brought in from a plain library in iCloud
///   Drive, for the move to encrypted sync.
///
/// A document is saved before the state that refers to it, and Automerge
/// ignores changes it already has, so stopping anywhere loses nothing.
struct SyncState: Codable, Sendable {
    var device: String
    /// The vault this device is in. Its objects are named under its ID.
    var vault: String?
    /// The keyring version this device follows.
    var keyring: Data?
    /// The version this device trusts without asking the store: version 1
    /// for the device that set up the vault, the version before the one
    /// that added a device, or the newest final version it followed. Forks
    /// are settled among its descendants; a device never leaves it.
    var root: Data?
    /// Versions that lost to a sibling but that this device can open: their
    /// vault keys are kept for reading.
    var readKeyrings: [Data] = []
    /// The IDs (hex) of the winning versions this device followed, by number.
    var chain: [Int: String] = [:]
    /// The IDs (hex) of versions this device found final. A final version
    /// stays final, even if the store later holds acknowledgments back.
    var finals: Set<String> = []
    /// Acknowledgments that opened and verified: by device, the version IDs
    /// (hex) it follows or followed.
    var acks: [String: Set<String>] = [:]
    /// Whether the version this device followed last was closed, so a
    /// version that reopens the vault sends everything again.
    var followedClosed = false
    /// When this device set up the vault, to look for another vault set up
    /// at the same time during the first day.
    var setUpAt: Date?
    /// Library files with edits this device made but couldn't send under
    /// its old device ID. They go out as edits once it's in a vault again.
    var carried: [String] = []
    /// A keyring change this device wrote, kept until it has won.
    var pending: PendingRecord?
    var removed = false
    /// How far each device's log has been applied.
    var applied: [String: Int] = [:]
    var uploads: [String] = []
    var nextUpload = 1
    /// The latest read marker of each other device.
    var seen: [String: SeenRecord] = [:]
    var seenNumber = 0
    var lastSeen: SeenBody?
    var snapshots: [SnapshotInfo] = []
    /// The SHA-256 of each library file as this device last wrote or read
    /// it, so a change on disk is seen.
    var fileHashes: [String: String] = [:]
    /// Each document's heads when its changes last went into a log.
    var published: [String: Data] = [:]
    /// The documents in `docs/`.
    var documents: Set<String> = []
    /// Values two devices wrote at once, newest first, for the Sync screen.
    var conflicts: [SyncConflict] = []
    var lastSynced: Date?
    var recoverySavedAt: Date?
    /// Set on the device that moved a plain library in iCloud Drive to
    /// encrypted sync: it keeps bringing that library's changes in.
    var plain: PlainState?

    struct SeenRecord: Codable, Sendable {
        var number: Int
        var body: SeenBody
    }

    struct SnapshotInfo: Codable, Sendable {
        var name: String
        var covers: [String: Int]
        /// When this device first saw it.
        var at: Date
        var signer: String
        var total: Int { covers.values.reduce(0, +) }
    }

    /// The newest snapshot: the one whose `covers` adds up to the most, then
    /// the one with the lowest name.
    var newestSnapshot: SnapshotInfo? {
        snapshots.max { ($0.total, $1.name) < ($1.total, $0.name) }
    }

    struct PlainState: Codable, Sendable {
        /// For each plain file, the SHA-256 of what was last brought in. The
        /// file itself is in `plain/`.
        var files: [String: PlainFile] = [:]
    }

    struct PlainFile: Codable, Sendable {
        var sha: String
    }

    init(device: String) { self.device = device }
}

/// A keyring change this device wrote, to write again on top of the winner
/// if another version with the same number wins.
enum PendingChange: Codable, Sendable {
    case add(Keyring.Device, Keyring.Details)
    case remove([String: Int])
    /// This device's old ID replaced by a new one, after its state went
    /// back. Signed with the old ID's keys.
    case replace(old: String, lastLog: Int, new: Keyring.Device)
    /// A new recovery code, signed with the current one. Both codes wait in
    /// the Keychain until the version is final.
    case recovery

    var needsNewKey: Bool {
        switch self {
        case .add: false
        case .remove, .replace, .recovery: true
        }
    }
}

/// The folder that holds ``SyncState`` and the documents.
struct StateFolder: Sendable {
    let url: URL

    init(url: URL) throws {
        self.url = url
        for folder in ["docs", "uploads", "plain"] {
            try FileManager.default.createDirectory(at: url.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        #if canImport(Darwin)
        // A device restored from a backup has no state and joins again,
        // instead of reusing log numbers (docs/SYNC.md, "Starting over").
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = url
        try? folder.setResourceValues(values)
        #endif
    }

    private var stateURL: URL { url.appendingPathComponent("state.plist") }

    func load() throws -> SyncState? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try Wire.decode(SyncState.self, from: data)
    }

    func save(_ state: SyncState) throws {
        try Wire.encode(state).write(to: stateURL, options: .atomic)
    }

    private static func fileName(_ path: String) -> String { path.replacingOccurrences(of: "/", with: "~") }

    func documentURL(_ path: String) -> URL { url.appendingPathComponent("docs/" + Self.fileName(path)) }

    func readDocument(_ path: String) -> Data? { try? Data(contentsOf: documentURL(path)) }

    func writeDocument(_ path: String, _ data: Data) throws { try data.write(to: documentURL(path), options: .atomic) }

    func uploadURL(_ name: String) -> URL { url.appendingPathComponent("uploads/" + Self.fileName(name)) }

    func plainURL(_ path: String) -> URL { url.appendingPathComponent("plain/" + Self.fileName(path)) }

    /// Forgets the documents, uploads and plain copies, for joining a vault
    /// as a new device.
    func clear() throws {
        for folder in ["docs", "uploads", "plain"] {
            let folderURL = url.appendingPathComponent(folder)
            try? FileManager.default.removeItem(at: folderURL)
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        }
    }
}

extension Data {
    var sha256: String { Data(SHA256.hash(data: self)).hex }
}
