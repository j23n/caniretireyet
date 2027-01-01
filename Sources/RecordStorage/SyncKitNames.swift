import Foundation
import SyncKit

// What the app needs of SyncKit, under this module's name, so that the app
// links one product.
public typealias RecoveryCode = SyncKit.RecoveryCode
public typealias PairingCode = SyncKit.PairingCode
public typealias JoinRequest = SyncKit.JoinRequest
public typealias JoinProgress = SyncKit.JoinProgress
public typealias SyncDevice = SyncKit.SyncDevice
public typealias SyncReport = SyncKit.SyncReport
public typealias OtherVault = SyncKit.OtherVault
public typealias KeyringSide = SyncKit.KeyringSide
public typealias SyncError = SyncKit.SyncError
public typealias SyncPhase = SyncKit.SyncEngine.Phase
public typealias SecretStore = SyncKit.SecretStore
public typealias ObjectStore = SyncKit.ObjectStore
public typealias ObjectStoreError = SyncKit.ObjectStoreError
public typealias FolderObjectStore = SyncKit.FolderObjectStore
public typealias CloudKitObjectStore = SyncKit.CloudKitObjectStore
public typealias ServiceObjectStore = SyncKit.ServiceObjectStore
public typealias SyncPlaceStore = SyncKit.SyncPlaceStore
public typealias SyncServices = SyncKit.SyncServices
#if canImport(Security)
public typealias KeychainSecretStore = SyncKit.KeychainSecretStore
#endif
#if canImport(Darwin)
public typealias PickedFolderReach = SyncKit.PickedFolderReach
#endif

/// No place to sync through: a build that isn't signed for iCloud, and a test
/// profile.
public struct NoSyncPlace: ObjectStore {
    public init() {}

    private var unavailable: ObjectStoreError { .unavailable(SyncPlaceStore.noPlace) }
    public func list(_ prefix: String) async throws -> [String] { throw unavailable }
    public func get(_ name: String) async throws -> Data { throw unavailable }
    public func create(_ name: String, _ data: Data) async throws { throw unavailable }
    public func delete(_ name: String) async throws { throw unavailable }
}
