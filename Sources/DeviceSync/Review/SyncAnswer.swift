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
    /// What must still hold for the answer to count.
    public var basis: Basis

    /// What the person saw when they answered.
    public enum Basis: Sendable, Hashable {
        /// These values, which no device has settled.
        case conflict([SyncConflict.Version])
        /// This value, after the conflict was settled.
        case value(JSONValue)
    }

    /// An answer to `conflict`. It counts only while the conflict is still
    /// there as the person saw it.
    public init(_ conflict: SyncConflict, _ choice: Choice) {
        self.init(conflict, choice, basis: .conflict(conflict.versions))
    }

    /// Another answer to `conflict`, settled since. It counts only while
    /// `current` is still the value.
    public init(_ conflict: SyncConflict, _ choice: Choice, replacing current: JSONValue) {
        self.init(conflict, choice, basis: .value(current))
    }

    private init(_ conflict: SyncConflict, _ choice: Choice, basis: Basis) {
        path = conflict.path
        location = conflict.location
        self.choice = choice
        self.basis = basis
    }

    /// Whether what the person saw is still what `file` holds.
    func counts(in file: LibraryDocument) -> Bool {
        switch basis {
        case .value(let value):
            return file.value(at: location) == value && !file.conflicts().contains { $0.location == location }
        case .conflict(let versions):
            // Without the devices' names, which the document doesn't have.
            let unnamed = versions.map { SyncConflict.Version(value: $0.value, writtenAt: $0.writtenAt, writer: $0.writer) }
            return file.conflicts().contains { $0.location == location && $0.versions == unnamed }
        }
    }
}
