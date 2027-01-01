import Foundation
import Model
import RecordStorage
import SyncKitUI
import Testing
@testable import CanIRetireYet

/// The app's side of sync (docs/RECORDS.md): SyncKit's screens act through the
/// store's `service`, and the library that's open follows.
@MainActor
struct EncryptedSyncStoreTests {
    /// Devices that sync through a folder (``SyncTrial``), as `make try-sync`
    /// has them.
    @MainActor
    private final class Trial {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trial-\(UUID().uuidString)", isDirectory: true)
        var container: URL { root.appendingPathComponent("iCloud", isDirectory: true) }
        private var suites: [String] = []
        private var stores: [EncryptedSyncStore] = []

        init() throws { try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true) }

        static var example: URL {
            get throws { try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil)) }
        }

        /// A device whose app has just opened; with an earlier version's
        /// `library` on it already.
        func device(_ name: String, library folder: URL? = nil) async throws -> EncryptedSyncStore {
            let profile = root.appendingPathComponent(name, isDirectory: true), suite = "trial-\(UUID().uuidString)"
            let home = LibraryHome.apart(in: profile, trial: SyncTrial(container: container), defaultsSuite: suite)
            try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
            if let folder { try FileManager.default.copyItem(at: folder, to: home.formerLibrary) }
            suites.append(suite)
            let preferences = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
            let library = LibraryStore(home: home)
            let store = EncryptedSyncStore(library: library, preferences: preferences)
            stores.append(store)
            await library.start()
            await store.start()
            return store
        }

        /// Adds `new` as the screens do.
        func pair(_ new: EncryptedSyncStore, via existing: EncryptedSyncStore, keepingEdits: Bool = false) async throws {
            let code = PairingCode(app: RecordStore.appID), offered = Date()
            let new = new.service, existing = existing.service
            try await new.requestToJoin(with: code, keepingEdits: keepingEdits)
            _ = try await new.continueJoining(with: code)
            _ = try await existing.joinRequest(for: code, offeredAt: offered)
            _ = try await new.continueJoining(with: code)
            let request = try #require(try await existing.joinRequest(for: code, offeredAt: offered))
            try await new.confirmJoining(with: code)
            try await existing.approve(request, for: code, offeredAt: offered)
            #expect(try await new.continueJoining(with: code) == .joined)
            try await new.reload()
        }

        func end() async {
            for store in stores {
                store.close()
                await store.library.close()
            }
            for suite in suites { UserDefaults().removePersistentDomain(forName: suite) }
            try? FileManager.default.removeItem(at: root)
        }
    }

    @Test func aBuildThatCantSyncOnlySaysSo() async throws {
        let defaults = try #require(UserDefaults(suiteName: "EncryptedSyncStoreTests"))
        let store = EncryptedSyncStore(library: .inMemory(PreviewLibrary.library), preferences: AppPreferences(defaults: defaults))
        await store.start()
        #expect(store.model.hasStarted)
        #expect(!store.model.isOn && !store.model.offersSync)
        #expect(await !store.service.hasStore)
        #expect(!store.library.syncNeedsYou)
        #expect(store.library.canEdit)
    }

    /// A new device joins from its first launch, and its library opens once
    /// all of it is here.
    @Test func aNewDeviceJoins() async throws {
        let trial = try Trial()
        let mac = try await trial.device("Mac", library: Trial.example)
        #expect(!mac.library.syncNeedsYou)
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
        await trial.end()
    }

    /// The library that was on a device that joins makes way, and the one in
    /// sync opens in its place.
    @Test func joiningReplacesTheLibraryThatsOpen() async throws {
        let trial = try Trial()
        let mac = try await trial.device("Mac", library: Trial.example), phone = try await trial.device("iPhone", library: Trial.example)
        try await phone.library.commit { $0.accounts["directa"]?.name = "Never in sync" }
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        await mac.model.sync()
        let contents = try #require(await phone.service.contents()), question = await phone.service.joinQuestion()
        #expect(contents.bytes ?? 0 > 0)
        #expect(question == .addOrRemove(contents))
        try await trial.pair(phone, via: mac)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(phone.library.library.accounts["directa"]?.name == "Directa")
        #expect(await phone.library.backups().contains { $0.reason == "before syncing" })
        await trial.end()
    }

    /// Two devices sync through a folder that the person picked, and nothing
    /// goes to iCloud.
    @Test func syncsThroughAFolderThePersonPicked() async throws {
        let trial = try Trial()
        let picked = trial.root.appendingPathComponent("Picked", isDirectory: true)
        try FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let mac = try await trial.device("Mac", library: Trial.example), phone = try await trial.device("iPhone")
        let onMac = try #require(await mac.service.places), onPhone = try #require(await phone.service.places)
        #expect(onMac.isCloud && onMac.services?.available == [.nextcloud])

        try onMac.tryFolder(picked)
        try onMac.makeFolder()
        try await mac.service.start(savedCode: RecoveryCode(), besidesOthers: false)
        onMac.keep()
        await mac.model.sync()
        #expect(mac.isOn)
        try onPhone.tryFolder(picked)
        try await trial.pair(phone, via: mac)
        onPhone.keep()
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(phone.isOn && phone.library.library == mac.library.library)
        #expect(FileManager.default.fileExists(atPath: picked.appendingPathComponent("Last Monday Sync").path))
        let inCloud = try? FileManager.default.contentsOfDirectory(atPath: trial.container.appendingPathComponent("Sync").path)
        #expect(inCloud?.isEmpty ?? true)
        await trial.end()
    }

    /// Turning sync off leaves the library open. What changes meanwhile goes
    /// along when the device joins again.
    @Test func turningSyncOffKeepsTheLibrary() async throws {
        let trial = try Trial()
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
        #expect(!phone.library.syncNeedsYou)
        #expect(phone.library.library == mac.library.library)
        try await phone.library.commit { $0.accounts["directa"]?.name = "Edited while sync was off" }
        #expect(await phone.service.joinQuestion() == .addOrRemove(try #require(await phone.service.contents())))

        try await trial.pair(phone, via: mac, keepingEdits: true)
        for _ in 0..<3 {
            await phone.model.sync()
            await mac.model.sync()
        }
        #expect(mac.library.library.accounts["directa"]?.name == "Edited while sync was off")
        #expect(phone.library.library == mac.library.library)
        await trial.end()
    }

    /// The log is public, and a folder's name is the person's.
    @Test func theLogHasNoFolderNames() {
        let folder = ObjectStoreError.unavailable("“Money” couldn’t be opened.")
        #expect(EncryptedSyncStore.logged(folder, isCloud: false) == "not reachable")
        #expect(LibraryStore.logged(folder) == "unavailable")
        #expect(EncryptedSyncStore.logged(ObjectStoreError.unavailable(SyncPlaceStore.folderGone), isCloud: false).contains(SyncPlaceStore.folderGone))
        #expect(EncryptedSyncStore.logged(SyncError.notReady) == "notReady")
    }

    @Test func onlyASignedBuildUsesICloud() {
        #expect(CloudAccess.isSigned("YES App/Config/CanIRetireYet.entitlements"))
        #expect(!CloudAccess.isSigned("NO App/Config/CanIRetireYet.entitlements"))
        #expect(!CloudAccess.isSigned("YES "))
        #expect(!CloudAccess.isSigned("$(CODE_SIGNING_ALLOWED) $(CODE_SIGN_ENTITLEMENTS)"))
        #expect(!CloudAccess.isSigned(nil))
    }
}
