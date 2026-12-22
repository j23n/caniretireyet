import Model

/// What the person decided about a conflict
/// (``EncryptedLibrary/settle(_:)``).
public struct SyncAnswer: Sendable, Hashable {
    public enum Choice: Sendable, Hashable {
        /// This value counts: one of the conflict's, or another one.
        case value(JSONValue)
        /// A record stays that another device deleted.
        case keep
        /// It's deleted after all.
        case delete
    }

    /// The library file.
    public var path: String
    /// Where in it (``SyncConflict/location``).
    public var location: [String]
    public var choice: Choice

    public init(_ conflict: SyncConflict, _ choice: Choice) {
        path = conflict.path
        location = conflict.location
        self.choice = choice
    }
}
