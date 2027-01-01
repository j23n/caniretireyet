import Foundation
import Model
import RecordStorage

/// Where the library is on this device, and what its store needs to open
/// (docs/RECORDS.md, "In the store").
struct LibraryHome: Sendable {
    /// What the library can sync through.
    enum Place: Sendable {
        /// Nothing: a build that isn't signed for iCloud, and a test profile.
        case none
        /// The app's iCloud, or another place that the person chooses.
        case cloud
        /// A folder that stands in for iCloud.
        case trial(SyncTrial)
    }

    /// The app's own folder in the one that the person picks, or in their
    /// account. Every device looks for this name: never change it.
    static let placeName = "Last Monday Sync"

    /// Everything about the library is in here.
    let folder: URL
    let secrets: any SecretStore
    let place: Place
    /// The `UserDefaults` suite that keeps which place the library syncs
    /// through; `nil` for the app's own settings.
    let defaultsSuite: String?
    /// Whether the device's keys are in the Secure Enclave: only the real app's.
    let usesEnclave: Bool

    /// SyncKit's encrypted store: the library.
    var storeFolder: URL { folder.appendingPathComponent("Store", isDirectory: true) }
    /// Where SyncKit keeps the list of an account's files.
    var servicesFolder: URL { folder.appendingPathComponent("SyncService", isDirectory: true) }
    /// The readable copies, which the device's own backups include.
    var backups: RecordBackups { RecordBackups(folder: folder.appendingPathComponent("Backups", isDirectory: true)) }
    /// The folder of files in which earlier versions kept the library. It's
    /// only read.
    var formerLibrary: URL { folder.appendingPathComponent("Library", isDirectory: true) }

    /// The real app's, in `Application Support/<bundle id>`.
    static func standard() -> LibraryHome {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return LibraryHome(
            folder: support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "CanIRetireYet", isDirectory: true),
            secrets: KeychainSecretStore(service: CloudAccess.keychainService, fallsBackToLoginKeychain: true),
            place: CloudAccess.isInThisBuild ? .cloud : .none, defaultsSuite: nil, usesEnclave: true)
    }

    /// A test profile's, or a test's: its keys are files next to the library.
    static func apart(in folder: URL, trial: SyncTrial? = nil, defaultsSuite: String? = nil) -> LibraryHome {
        LibraryHome(folder: folder, secrets: FileSecrets(folder: folder.appendingPathComponent("Keys", isDirectory: true)),
                    place: trial.map(Place.trial) ?? .none, defaultsSuite: defaultsSuite, usesEnclave: false)
    }

    // MARK: Opening

    /// The library's store, and what it syncs through.
    struct Opened: Sendable {
        let store: RecordStore
        /// `nil` when this build can't sync.
        let places: SyncPlaceStore?
        let cloud: CloudKitObjectStore?
    }

    /// Opens the store, or makes an empty one.
    func open(deviceName: String, deviceKind: String) async throws -> Opened {
        try await Task.detached(priority: .userInitiated) {
            var cloud: CloudKitObjectStore?
            let inCloud: (any ObjectStore)?
            switch place {
            case .none: inCloud = nil
            case .trial(let trial): inCloud = trial.store
            case .cloud:
                let store = CloudKitObjectStore(container: CloudAccess.container, folder: storeFolder, secrets: secrets)
                cloud = store
                inCloud = store
            }
            let places = inCloud.map { inCloud in
                // Google Drive and OneDrive appear once the app has a client ID
                // from each.
                let services = SyncServices(googleClientID: nil, microsoftClientID: nil, microsoftRedirect: nil,
                                            folder: servicesFolder, secrets: secrets, deviceName: "Last Monday (\(deviceName))")
                return SyncPlaceStore(cloud: inCloud, folderName: Self.placeName, reach: PickedFolderReach(), services: services,
                                      defaults: defaultsSuite.flatMap { UserDefaults(suiteName: $0) } ?? .standard)
            }
            let store = try RecordStore(folder: storeFolder, store: places ?? NoSyncPlace(), secrets: secrets,
                                        deviceName: deviceName, deviceKind: deviceKind, usesEnclave: usesEnclave)
            return Opened(store: store, places: places, cloud: cloud)
        }.value
    }

    /// Moves a store that can't be read out of the way, so that the library
    /// comes back from a backup.
    func setStoreAside() throws {
        let day = CalendarDate.today().description, files = FileManager.default
        var aside = folder.appendingPathComponent("Store that can’t be read \(day)", isDirectory: true), number = 2
        while files.fileExists(atPath: aside.path) {
            aside = folder.appendingPathComponent("Store that can’t be read \(day) \(number)", isDirectory: true)
            number += 1
        }
        try files.moveItem(at: storeFolder, to: aside)
    }
}
