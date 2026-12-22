import Crypto
import Foundation

/// The signed envelope inside every sealed object (docs/SYNC.md, "Sealed
/// objects").
struct Envelope: Codable, Sendable {
    var signer: String
    /// The ID of the keyring version the signer follows.
    var keyring: Data
    var signatures: Signatures
    /// The compressed, encoded value.
    var body: Data

    static func message(name: String, keyring: Data, body: Data) -> Data {
        SyncFormat.label("object\0") + Data("\(name)\0".utf8) + keyring + body
    }
}

/// A deleted entity's tombstone. This app marks deleted files with a field
/// instead, so it writes none, but the format has a place for them.
struct Tombstone: Codable, Sendable {
    var id: String
    var heads: Data
    var deletedAt: Date
    var device: String
}

struct Arrival: Codable, Sendable {
    var device: String
    var number: Int
}

/// One entity's changes, as a log carries them.
struct Operation: Codable, Sendable {
    var entity: String
    /// Automerge's encoded changes since the last log.
    var changes: Data?
}

struct LogBody: Codable, Sendable {
    /// How far the writer had read every other device's log, so edits are
    /// applied after the ones they build on.
    var after: [String: Int]
    var operations: [Operation]
}

struct SnapshotEntity: Codable, Sendable {
    var entity: String
    /// `Document.save()`.
    var document: Data
    var tombstones: [Tombstone] = []
    var arrivals: [Arrival] = []
}

struct SnapshotBody: Codable, Sendable {
    var covers: [String: Int]
    var at: Date
    var entities: [SnapshotEntity]
}

struct SeenBody: Codable, Sendable, Equatable {
    /// How far the writer has read every log, its own included.
    var applied: [String: Int]
    /// The ID of the keyring version the writer follows.
    var keyring: Data
    var at: Date
    /// The format versions the writer can use.
    var formats: [Int]
}

/// That a device follows a keyring version, so versions become final.
struct AckBody: Codable, Sendable {
    var version: Int
    var id: Data
}

/// The four messages that add a device, each protected with the pairing
/// code (docs/SYNC.md, "Adding a device").
struct PairCommit: Codable, Sendable {
    /// The SHA-256 of the request's encoded bytes.
    var hash: Data
}

struct PairOffer: Codable, Sendable {
    var vault: String
    /// The ID of the keyring version the offering device follows.
    var keyring: Data
    var nonce: Data
}

struct PairRequest: Codable, Sendable {
    var device: Keyring.Device
    var details: Keyring.Details
    var nonce: Data
}

struct PairReply: Codable, Sendable {
    var version: Int
    var id: Data
    var requester: PublicKeys
}

/// A device of the vault, as the Sync screen lists it.
public struct SyncDevice: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// `mac`, `iphone` or `ipad`.
    public let kind: String
    public let isThisDevice: Bool
    public let addedAt: Date
    /// When it last said how far it had read; for this device, when it last
    /// synced.
    public let lastSynced: Date?
}

/// A new device's request, already proven to come from whoever has the code.
public struct JoinRequest: Sendable, Equatable {
    public let name: String
    public let kind: String
    /// Six digits both devices show, for the person to compare.
    public let confirmation: String
    let device: Keyring.Device
    /// The request's bytes as they were read, to check they didn't change
    /// before the person approved it.
    let bytes: Data
}

/// How far a new device got with joining.
public enum JoinProgress: Sendable, Equatable {
    /// Waiting for the other device.
    case waiting
    /// Show this number; the other device shows it too.
    case confirm(String)
    /// The other device approved this one, and it's in the vault.
    case joined
}

/// The six digits two devices show while pairing: the first 4 bytes of
/// SHA-256("j23n-sync/1/pair/confirm\0" + offer bytes + request bytes),
/// over the encoded messages before sealing, big-endian, mod 1,000,000.
func confirmationNumber(offer: Data, request: Data) -> String {
    let digest = Array(SHA256.hash(data: SyncFormat.label("pair/confirm\0") + offer + request))
    let number = UInt32(bytes: digest.prefix(4)) % 1_000_000
    return String(format: "%06d", number)
}

/// What one sync did.
public struct SyncReport: Sendable, Equatable {
    public var uploaded = 0
    public var appliedLogs = 0
    /// The library files it wrote or deleted, relative to the library
    /// folder: reload them.
    public var changedPaths: Set<String> = []
    /// Values two devices wrote at once that this sync brought in.
    public var conflicts: [SyncConflict] = []
    /// Objects that couldn't be opened or weren't signed by a device that
    /// counts. They are never applied, and stop that device's log.
    public var rejected: [String] = []
    /// Library files that couldn't be read, so their edits wait until
    /// they're fixed.
    public var unreadableFiles: [String] = []
    /// Keyring versions that turned up after a sibling became final. They
    /// are ignored.
    public var lateVersions: [String] = []
    /// Devices whose newest read marker is more than 14 days old.
    public var quietDevices: [String] = []
    /// Another vault for this app in the same iCloud account, found within a
    /// day of setting this one up: ask whether another of the person's
    /// devices is setting up sync too (``SyncEngine/joinOtherVault``).
    public var otherVault: OtherVault?

    public init() {}
}

/// Another vault for the same app, found soon after this device set one up.
public struct OtherVault: Sendable, Equatable {
    public let vault: String
    /// Whether this device should give up its own vault for that one, once
    /// the person says another of their devices set it up: the other's
    /// version 1 has the lower ID.
    public let wins: Bool
}
