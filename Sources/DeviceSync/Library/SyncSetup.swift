import SyncKit

/// What this device must do before its library syncs (docs/SYNC.md, "Setting
/// up"). Sync has no switch, so the app asks for this until it's done.
public enum SyncSetup: Sendable, Equatable {
    /// The person saves the recovery code, and this device sets sync up.
    case saveRecoveryCode
    /// Another device set sync up: this one joins it, with a code from there or
    /// the recovery code.
    case join
    /// This device joined, and is still getting the library.
    case gettingLibrary

    /// What's needed, or `nil` for nothing.
    ///
    /// - Parameters:
    ///   - phase: this device's own part in sync.
    ///   - vaultExists: whether iCloud has a synced library; `nil` when that
    ///     isn't known.
    ///   - plainLibraryMoved: whether the library that's open was moved to
    ///     encrypted sync by another device.
    ///   - startsOver: whether the person can't get into the synced library any
    ///     more and starts another one.
    ///   - hasLibrary: whether a library is open that can be synced.
    public static func needed(phase: SyncPhase, vaultExists: Bool?, plainLibraryMoved: Bool, startsOver: Bool, hasLibrary: Bool) -> SyncSetup? {
        switch phase {
        case .catchingUp: return .gettingLibrary
        // A removed device keeps its library, and may join again.
        case .on, .removed: return nil
        case .off:
            if !startsOver, vaultExists == true || plainLibraryMoved { return .join }
            // Setting up without knowing could make a second vault.
            return hasLibrary && vaultExists != nil ? .saveRecoveryCode : nil
        }
    }
}
