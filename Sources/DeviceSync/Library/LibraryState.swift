import Foundation

/// What ``EncryptedLibrary`` remembers beside SyncKit's own state.
struct LibraryState: Codable, Sendable {
    /// Joining or recovering that may not have finished.
    struct Entering: Codable, Sendable {
        /// This device's ID in sync before, if it had one: with another one it
        /// got in.
        var formerDevice: String?
        /// Whether the library on this device stays, and goes in as edits.
        var keepingEdits: Bool
    }

    /// The plain library in iCloud Drive that this device moved.
    enum Plain: String, Codable, Sendable {
        /// Its files are in sync, but the first sync hasn't finished.
        case moving
        /// The others are told, and what they still change there comes in.
        case watching
    }

    var entering: Entering?
    var plain: Plain?
    /// Whether the library's files must be replaced by what's in sync.
    var mustReplaceLibrary = false
    /// Files whose document changed, still to be written to the library.
    var unwritten: Set<String> = []
    /// Values two devices wrote at once, by file.
    var conflicts: [String: [SyncConflict]] = [:]
    /// What each account's months were last counted from
    /// (``EncryptedLibrary/countMergedLines(_:)``).
    var counted: [String: String] = [:]
    /// What each account's months could be counted from before the files that
    /// came in were written, until those are counted.
    var uncounted: [String: String]?
    /// Since when devices have written more than arrived here
    /// (``LibrarySyncReport/missingFrom``).
    var behindSince: [String: Date] = [:]
    /// Whether another device changed the recovery code, until the person
    /// has seen that.
    var recoveryCodeChanged = false
    /// Whether this vault was set up although there was another one, which
    /// isn't worth telling the person about then.
    var isBesidesOthers = false
}
