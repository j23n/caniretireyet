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
