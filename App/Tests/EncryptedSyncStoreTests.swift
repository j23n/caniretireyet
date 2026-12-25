import CloudSync
import DeviceSync
import Foundation
import Model
import SyncKitUI
import Testing
@testable import CanIRetireYet

/// The app's side of sync (docs/SYNC.md): SyncKit's screens act through the
/// store's `service`, and the library that's open follows.
@MainActor
struct EncryptedSyncStoreTests {
    /// Devices that sync through a folder (``SyncTrial``), as `make try-sync`
    /// has them.
    @MainActor
    private final class Trial {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trial-\(UUID().uuidString)", isDirectory: true)
        var container: URL { root.appendingPathComponent("iCloud", isDirectory: true) }
        var documents: URL { container.appendingPathComponent("Documents", isDirectory: true) }
        private var suites: [String] = []
        private var libraries: [LibraryStore] = []

        /// With the example library in the folder that stands in for iCloud
        /// Drive, unless it's `empty`.
        init(empty: Bool = false) throws {
            try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
            if !empty { try FileManager.default.copyItem(at: Self.example, to: documents) }
        }

        static var example: URL {
            get throws { try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil)) }
        }

        /// A device whose app has just opened; with `library` on it already.
        func device(_ name: String, library folder: URL? = nil) async throws -> EncryptedSyncStore {
            let profile = root.appendingPathComponent(name, isDirectory: true)
            let local = profile.appendingPathComponent("Library", isDirectory: true)
            if let folder {
                try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: folder, to: local)
            }
            let suite = "trial-\(UUID().uuidString)"
            suites.append(suite)
            let preferences = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
            if folder != nil { preferences.libraryLocation = .local }
            let locator = LibraryLocator(localFolder: local, usesICloud: false, container: container)
            let library = LibraryStore(locator: locator, preferences: preferences)
            libraries.append(library)
            let store = EncryptedSyncStore(library: library, preferences: preferences, locator: locator,
                                           trial: SyncTrial(container: container, profileFolder: profile), isEnabled: true)
            await library.start()
            await store.start()
            return store
        }

        /// Adds `new` as the screens do.
        func pair(_ new: EncryptedSyncStore, via existing: EncryptedSyncStore, keepingEdits: Bool = false) async throws {
            let code = PairingCode(app: EncryptedLibrary.appID), offered = Date()
            let new = new.service, existing = existing.service
            try await new.requestToJoin(with: code, keepingEdits: keepingEdits)
            _ = try await new.continueJoining(with: code)
            _ = try await existing.joinRequest(for: code, offeredAt: offered)
            _ = try await new.continueJoining(with: code)
            let request = try #require(try await existing.joinRequest(for: code, offeredAt: offered))
            try await new.confirmJoining(with: code)
            try await existing.approve(request, for: code, offeredAt: offered)
            #expect(try await new.continueJoining(with: code) == .joined)
            await new.reload()
        }

        func end() {
            for library in libraries { library.close() }
            for suite in suites { UserDefaults().removePersistentDomain(forName: suite) }
            try? FileManager.default.removeItem(at: root)
        }
    }

    @Test func aStoreThatIsntEnabledOnlySaysSo() async throws {
        let defaults = try #require(UserDefaults(suiteName: "EncryptedSyncStoreTests"))
        let store = EncryptedSyncStore(library: .inMemory(PreviewLibrary.library), preferences: AppPreferences(defaults: defaults),
                                       isEnabled: false)
        await store.start()
        #expect(store.model.hasStarted)
        #expect(!store.model.isOn && !store.model.offersSync)
        #expect(await !store.service.hasStore)
        #expect(store.library.syncNotice == nil)
        #expect(store.library.canEdit)
    }

    @Test func aLibraryThatMovedRefusesEdits() {
        let library = LibraryStore.inMemory(PreviewLibrary.library)
        #expect(library.canEdit)
        library.setSyncNotice(.joinNeeded)
        #expect(!library.canEdit)
        #expect(throws: LibraryStoreError.joinNeeded) { try library.update { _ in } }
        library.setSyncNotice(.needsYou)
        #expect(library.canEdit)
    }

    /// Turning sync on moves a library in iCloud Drive, without closing what
    /// shows, and leaves its files as they were.
    @Test func turningOnSyncMovesTheLibraryInICloudDrive() async throws {
        let trial = try Trial()
        defer { trial.end() }
        let settings = try Data(contentsOf: trial.documents.appendingPathComponent("library.json"))
        let mac = try await trial.device("Mac"), other = try await trial.device("iPad")
        #expect(mac.library.location?.kind == .iCloud)
        #expect(mac.library.syncNotice == .isInICloudDrive)
        // Sync is a choice: until it's made the library works as before, and
        // the banner goes away for good.
        #expect(mac.library.canEdit)
        #expect(mac.model.badge == 0)
        mac.library.keepInICloudDrive()
        #expect(mac.library.syncNotice == nil)
        #expect(mac.notice == nil)
        #expect(mac.isInICloudDrive)
        #expect(mac.model.libraryPlace?.contains("iCloud Drive") == true)

        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        #expect(mac.library.phase == .ready)
        await mac.model.sync()
        #expect(mac.isOn)
        #expect(mac.library.phase == .ready)
        #expect(mac.library.location?.kind == .local)
        #expect(mac.library.library.accounts.count == other.library.library.accounts.count)
        #expect(mac.watchesPlainLibrary)
        #expect(try Data(contentsOf: trial.documents.appendingPathComponent("library.json")) == settings)

        // The other device still opens those files. Its edits would go nowhere.
        await other.model.sync()
        #expect(other.plainLibraryMoved)
        #expect(other.model.foundLibrary == true)
        for _ in 0..<50 where other.library.canEdit { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!other.library.canEdit)
    }

    /// A new device joins from its first launch, and its library opens once
    /// all of it is here.
    @Test func aNewDeviceJoins() async throws {
        let trial = try Trial(empty: true)
        defer { trial.end() }
        let mac = try await trial.device("Mac", library: Trial.example)
        #expect(mac.library.syncNotice == nil)
        #expect(mac.model.offersSync)
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        await mac.model.sync()
        let phone = try await trial.device("iPhone")
        #expect(phone.library.phase == .needsSetup)
        #expect(phone.model.foundLibrary == true)
        #expect(!phone.isLookingForLibrary)
        try await trial.pair(phone, via: mac)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(phone.isOn)
        #expect(phone.library.phase == .ready)
        #expect(phone.library.library == mac.library.library)

        // Edits go both ways.
        try await phone.library.commit { $0.accounts["directa"]?.name = "From the iPhone" }
        await phone.model.sync()
        await mac.model.sync()
        #expect(mac.library.library.accounts["directa"]?.name == "From the iPhone")
    }

    /// The library that was on a device that joins makes way, and the one in
    /// sync opens in its place.
    @Test func joiningReplacesTheLibraryThatsOpen() async throws {
        let trial = try Trial(empty: true)
        defer { trial.end() }
        let mac = try await trial.device("Mac", library: Trial.example), phone = try await trial.device("iPhone", library: Trial.example)
        try await phone.library.commit { $0.accounts["directa"]?.name = "Never in sync" }
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        await mac.model.sync()
        let contents = try #require(phone.libraryContents()), question = await phone.service.joinQuestion()
        #expect(question == .replace(contents, note: "A copy goes to the app’s backups first."))
        try await trial.pair(phone, via: mac)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(phone.library.library.accounts["directa"]?.name == "Directa")
        #expect(await phone.library.backups().contains { $0.label == "before-sync" })
    }

    /// Turning sync off leaves the library open. What changes meanwhile goes
    /// along when the device joins again.
    @Test func turningSyncOffKeepsTheLibrary() async throws {
        let trial = try Trial(empty: true)
        defer { trial.end() }
        let mac = try await trial.device("Mac", library: Trial.example), phone = try await trial.device("iPhone")
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        await mac.model.sync()
        try await trial.pair(phone, via: mac)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(phone.isOn)

        try await phone.service.turnOff()
        await phone.model.sync()
        #expect(!phone.isOn)
        #expect(phone.library.phase == .ready && phone.library.canEdit)
        #expect(phone.library.syncNotice == nil)
        #expect(phone.library.library == mac.library.library)
        try await phone.library.commit { $0.accounts["directa"]?.name = "Edited while sync was off" }
        #expect(await phone.service.joinQuestion() == .none)

        try await trial.pair(phone, via: mac, keepingEdits: true)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(mac.library.library.accounts["directa"]?.name == "Edited while sync was off")
        #expect(phone.library.library == mac.library.library)
    }

    /// The log is public, and a file's path can hold an account's name.
    @Test func theLogHasNoFileNames() {
        let line = EncryptedSyncStore.logged(EncryptedLibraryError.unreadableFiles(["accounts/directa.json"]))
        #expect(line == "unreadableFiles")
        #expect(EncryptedSyncStore.logged(SyncError.notReady) == "notReady")
    }

    @Test func onlyASignedBuildUsesICloud() {
        #expect(CloudAccess.isSigned("YES App/Config/CanIRetireYet.entitlements"))
        #expect(!CloudAccess.isSigned("NO App/Config/CanIRetireYet.entitlements"))
        #expect(!CloudAccess.isSigned("YES "))
        #expect(!CloudAccess.isSigned("$(CODE_SIGNING_ALLOWED) $(CODE_SIGN_ENTITLEMENTS)"))
        #expect(!CloudAccess.isSigned(nil))
    }

    @Test func syncErrorsAreWordedForPeople() {
        #expect(EncryptedSyncStore.describe(EncryptedSyncError.unavailable).contains("Wait"))
        #expect(EncryptedSyncStore.describe(EncryptedLibraryError.unreadableFiles(["library.json"])).contains("library.json"))
        #expect(EncryptedSyncStore.describe(SyncError.inUse).contains("already open"))
    }
}
