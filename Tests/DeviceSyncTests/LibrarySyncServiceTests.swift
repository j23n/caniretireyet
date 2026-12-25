import Foundation
import Model
import SyncKit
import SyncKitUI
import Testing
import TestSupport
@testable import DeviceSync

private let account = "accounts/directa.json"

/// The app, as the service sees it.
private actor TestHost: LibrarySyncHost {
    var contents: SyncContents?
    var isPlain: Bool
    private(set) var reports: [LibrarySyncReport?] = []
    private(set) var joined = 0
    private(set) var turnedOff = 0
    private(set) var folder: URL?

    init(_ contents: String? = "9 accounts", isPlain: Bool = false) {
        self.contents = contents.map { SyncContents($0) }
        self.isPlain = isPlain
    }

    func savePendingEdits() {}
    func opensPlainLibrary() -> Bool { isPlain }
    func libraryContents() -> SyncContents? { contents }
    func libraryFolder() -> URL? { folder }
    func open(_ folder: URL) { self.folder = folder }
    func title(of file: LibraryFile) -> String? { file == .settings ? "Your settings" : nil }
    func didSync(_ report: LibrarySyncReport?) { reports.append(report) }
    func didLookForLibrary() {}
    func didJoin() { joined += 1 }
    func openPlainLibrary() { isPlain = true }
    func didTurnOff() { turnedOff += 1 }
    func didFail(_ error: any Error) {}
}

/// What SyncKit's shared screens get to do with the library.
@Suite struct LibrarySyncServiceTests {
    /// The app keeps its store; the service only refers to it.
    private actor Hosts {
        private var hosts: [TestHost] = []
        func keep(_ host: TestHost) { hosts.append(host) }
    }
    private let hosts = Hosts()

    private func service(_ device: TestDevice, _ host: TestHost) async throws -> LibrarySyncService {
        let service = LibrarySyncService(), library = device.sync
        await hosts.keep(host)
        await service.serve(host)
        try await service.open { .init(library) }
        return service
    }

    /// Adds `new` the way the screens do.
    private func pair(_ new: LibrarySyncService, via existing: LibrarySyncService, _ vault: TestVault, keepingEdits: Bool) async throws {
        let code = PairingCode(app: await new.appID), offered = vault.clock.now
        try await new.requestToJoin(with: code, keepingEdits: keepingEdits)
        #expect(try await new.continueJoining(with: code) == .waiting)
        #expect(try await existing.joinRequest(for: code, offeredAt: offered) == nil)
        #expect(try await new.continueJoining(with: code) != .waiting)
        let request = try #require(try await existing.joinRequest(for: code, offeredAt: offered))
        try await new.confirmJoining(with: code)
        try await existing.approve(request, for: code, offeredAt: offered)
        #expect(try await new.continueJoining(with: code) == .joined)
    }

    /// In a build that can't sync, nothing is ever opened, and the screens say
    /// that the library is only here.
    @Test @MainActor func aServiceThatIsntOpenHasNoStore() async throws {
        let service = LibrarySyncService(), host = TestHost(), defaults = try #require(UserDefaults(suiteName: "aServiceThatIsntOpen"))
        await service.serve(host)
        #expect(await !service.hasStore)
        let model = SyncModel(app: SyncAppInfo(name: "Test", tagline: "", content: "library", isPlural: false), service: service, defaults: defaults)
        await model.start()
        #expect(model.hasStarted && !model.isOn && !model.offersSync)
        #expect(model.badge == 0)
        // The Sync page measures the library in such a build, too.
        await model.measureStorage()
        #expect(await service.localSize() == LocalSize(blobs: 0, database: 0))
        await #expect(throws: (any Error).self) { try await service.start(savedCode: RecoveryCode(), besidesOthers: false) }
        #expect(await host.reports.isEmpty)
    }

    @Test @MainActor func turningSyncOnShowsInTheScreens() async throws {
        let vault = try TestVault(), defaults = try #require(UserDefaults(suiteName: "turningSyncOn"))
        defaults.removePersistentDomain(forName: "turningSyncOn")
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary())
        let host = TestHost(), service = try await service(mac, host)
        let model = SyncModel(app: SyncAppInfo(name: "Test", tagline: "", content: "library", isPlural: false), service: service, defaults: defaults)
        await model.start()
        #expect(model.foundLibrary == false)
        #expect(model.offersSync)
        try await service.start(savedCode: RecoveryCode(), besidesOthers: false)
        await model.sync()
        #expect(model.isOn && !model.offersSync && model.badge == 0)
        #expect(await host.reports.last != nil)
        #expect(mac.has(account))
    }

    @Test func storageHasTheFilesTheirBackupsAndSyncsCopy() async throws {
        let mac = try TestVault().device("Mac", library: TemporaryFolder.exampleLibrary()), host = TestHost(), service = try await service(mac, host)
        // In iCloud Drive, the files aren't this app's to count.
        #expect(await service.ownStorage().isEmpty)
        await host.open(mac.library.url)
        let before = await service.ownStorage()
        #expect(before.map(\.title) == ["Library", "Backups"])
        #expect(before[0].bytes > 0)
        let backup = mac.library.url.appendingPathComponent("backups/2026-01-01-000000-test", isDirectory: true)
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        try Data(count: 5000).write(to: backup.appendingPathComponent("settings.json"))
        let after = await service.ownStorage()
        #expect(after[0].bytes == before[0].bytes && after[1].bytes == before[1].bytes + 5000)
        #expect(await service.localSize().database > 0)
    }

    /// A library that was never in sync makes way for the one there, whatever
    /// the screens ask for. One that was in it keeps its edits.
    @Test func joiningReplacesOnlyALibraryFromOutside() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.edit(account) { $0["name"] = "Never in sync" }
        let onMac = try await service(mac, TestHost()), host = TestHost(), onPhone = try await service(phone, host)
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        #expect(await onPhone.joinQuestion() == .replace(SyncContents("9 accounts"), note: "A copy goes to the app’s backups first."))
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        #expect(await onPhone.phase == .catchingUp)
        for _ in 0..<2 { for service in [onMac, onPhone] { _ = try await service.sync() } }
        #expect(await onPhone.phase == .on)
        #expect(try phone.json(account)["name"] == "Directa")
        #expect(try phone.backups().count == 1)

        let phoneID = try #require(await onPhone.devices().first { $0.isThisDevice }).id
        _ = try await onMac.remove(phoneID)
        await #expect(throws: SyncError.removed) { try await onPhone.sync() }
        try phone.edit(account) { $0["name"] = "Edited while it was out" }
        #expect(await onPhone.joinQuestion() == .none)
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        for _ in 0..<3 { for service in [onPhone, onMac] { _ = try await service.sync() } }
        #expect(try mac.json(account)["name"] == "Edited while it was out")
        #expect(await onPhone.deviceName(phoneID) == "iPhone")
    }

    /// Turning sync off leaves the library and what changes in it. Joining again
    /// takes that along, without replacing anything.
    @Test func whatChangesWhileSyncIsOffGoesAlong() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone")
        let host = TestHost(), onMac = try await service(mac, TestHost()), onPhone = try await service(phone, host)
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        for _ in 0..<2 { for service in [onMac, onPhone] { _ = try await service.sync() } }

        try await onPhone.turnOff()
        #expect(await host.turnedOff == 1)
        #expect(await onPhone.phase == .off)
        #expect(try phone.contents() == mac.contents())
        try phone.edit(account) { $0["name"] = "Edited while sync was off" }
        try mac.edit(account) { $0["notes"] = "Edited on the Mac meanwhile" }
        _ = try await onMac.sync()
        #expect(try mac.json(account)["name"] == "Directa")
        // Also after the app was opened again.
        try await phone.restart()
        let again = try await service(phone, TestHost("9 accounts"))
        #expect(await again.phase == .off)
        #expect(await again.joinQuestion() == .none)

        try await pair(again, via: onMac, vault, keepingEdits: true)
        for _ in 0..<3 { for service in [again, onMac] { _ = try await service.sync() } }
        #expect(await again.phase == .on)
        #expect(try mac.json(account)["name"] == "Edited while sync was off")
        #expect(try mac.json(account)["notes"] == "Edited on the Mac meanwhile")
        #expect(try phone.contents() == mac.contents())
        #expect(try phone.backups().isEmpty)
    }

    /// The only device in sync comes back with the recovery code.
    @Test func theOnlyDeviceTurnsSyncOffAndRecovers() async throws {
        let vault = try TestVault(), code = RecoveryCode()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), service = try await service(mac, TestHost("9 accounts"))
        try await service.start(savedCode: code, besidesOthers: false)
        _ = try await service.sync()
        try await service.turnOff()
        try mac.edit(account) { $0["name"] = "Edited while sync was off" }
        #expect(await service.joinQuestion() == .none)
        _ = try await service.recover(with: code, keeping: [], keepingEdits: true, side: nil, acceptingLosses: false)
        _ = try await service.sync()
        #expect(await service.phase == .on)
        #expect(try mac.json(account)["name"] == "Edited while sync was off")
        let phone = try vault.device("iPhone"), onPhone = try await self.service(phone, TestHost())
        try await pair(onPhone, via: service, vault, keepingEdits: true)
        for _ in 0..<2 { for service in [service, onPhone] { _ = try await service.sync() } }
        #expect(try phone.contents() == mac.contents())
    }

    /// The library in iCloud Drive that the person opened since then was never in
    /// sync, so it doesn't make way without a question.
    @Test func anotherLibraryOpenedSinceIsAskedAbout() async throws {
        let vault = try TestVault(), host = TestHost("9 accounts")
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone")
        let onMac = try await service(mac, TestHost()), onPhone = try await service(phone, host)
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        for _ in 0..<2 { for service in [onMac, onPhone] { _ = try await service.sync() } }
        try await onPhone.turnOff()
        #expect(await onPhone.joinQuestion() == .none)
        await host.openPlainLibrary()
        #expect(await onPhone.joinQuestion() == .replace(SyncContents("9 accounts"), note: "The files in iCloud Drive stay as they are."))
        // Then what's in sync comes, whatever is asked for.
        try phone.edit(account) { $0["name"] = "Edited while sync was off" }
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        for _ in 0..<3 { for service in [onPhone, onMac] { _ = try await service.sync() } }
        #expect(try mac.json(account)["name"] == "Directa")
        #expect(try phone.contents() == mac.contents())
    }

    /// With neither another device nor the code, the library starts another one
    /// in sync.
    @Test func aDeviceThatTurnedSyncOffStartsAnotherLibrary() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), service = try await service(mac, TestHost())
        try await service.start(savedCode: RecoveryCode(), besidesOthers: false)
        _ = try await service.sync()
        try await service.turnOff()
        try mac.edit(account) { $0["name"] = "Edited while sync was off" }
        #expect(try await service.vaultExists())
        await #expect(throws: SyncError.alreadySetUp) { try await service.start(savedCode: RecoveryCode(), besidesOthers: false) }
        try await service.start(savedCode: RecoveryCode(), besidesOthers: true)
        _ = try await service.sync()
        #expect(await service.phase == .on)
        #expect(try mac.json(account)["name"] == "Edited while sync was off")
    }

    /// A library that wasn't replaced yet when its device was removed was never
    /// in sync.
    @Test func aLibraryThatWasStillToMakeWayDoesntGoAlong() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.edit(account) { $0["name"] = "Never in sync" }
        let onMac = try await service(mac, TestHost()), onPhone = try await service(phone, TestHost("9 accounts"))
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        try await pair(onPhone, via: onMac, vault, keepingEdits: true)
        await #expect(throws: SyncError.notReady) { try await onPhone.turnOff() }
        #expect(await onPhone.joinQuestion() == .replace(SyncContents("9 accounts"), note: "A copy goes to the app’s backups first."))
    }

    /// The person sees that the numbers differ and doesn't add the device.
    @Test func aDeviceThatIsntAddedStaysAsItIs() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        let onMac = try await service(mac, TestHost()), onPhone = try await service(phone, TestHost())
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        let code = PairingCode(app: await onPhone.appID), offered = vault.clock.now, before = try phone.contents()
        try await onPhone.requestToJoin(with: code, keepingEdits: false)
        _ = try await onPhone.continueJoining(with: code)
        _ = try await onMac.joinRequest(for: code, offeredAt: offered)
        _ = try await onPhone.continueJoining(with: code)
        try await onMac.cancelOffer(code)
        #expect(try await onPhone.continueJoining(with: code) == .refused)
        #expect(await onPhone.phase == .off)
        #expect(try phone.contents() == before)
        // And it can try again.
        try await pair(onPhone, via: onMac, vault, keepingEdits: false)
    }

    /// The question says what becomes of the files.
    @Test func joiningAsksAboutWhatsThere() async throws {
        let vault = try TestVault()
        let empty = try await service(vault.device("iPhone"), TestHost(nil))
        #expect(await empty.joinQuestion() == .none)
        let plain = try await service(vault.device("iPad"), TestHost(isPlain: true))
        #expect(await plain.joinQuestion() == .replace(SyncContents("9 accounts"), note: "The files in iCloud Drive stay as they are."))
    }

    /// Turning sync on moves a plain library, and tells the other devices,
    /// which then join instead of making a second vault.
    @Test func turningSyncOnMovesAPlainLibrary() async throws {
        let vault = try TestVault(), plain = try TemporaryFolder.exampleLibrary()
        let mac = try vault.device("Mac", plain: plain.url), phone = try TestVault().device("iPhone", plain: plain.url)
        let onMac = try await service(mac, TestHost(isPlain: true)), onPhone = try await service(phone, TestHost(isPlain: true))
        #expect(try await !onPhone.vaultExists())
        try await onMac.start(savedCode: RecoveryCode(), besidesOthers: false)
        #expect(mac.has(account))
        #expect(mac.plain?.hasMoved == true)
        // Even where the vault doesn't show yet.
        #expect(try await onPhone.vaultExists())
        await #expect(throws: SyncError.alreadySetUp) { try await onPhone.start(savedCode: RecoveryCode(), besidesOthers: false) }
        #expect(await onPhone.phase == .off)
        #expect(!phone.has(account))
        try await onPhone.start(savedCode: RecoveryCode(), besidesOthers: true)
        #expect(await onPhone.phase == .on)
    }

    @Test func filesHaveTheAppsNames() async throws {
        let service = try await service(TestVault().device("Mac"), TestHost())
        #expect(await service.title(of: LibraryDocument.entity("library.json")!) == "Your settings")
        #expect(await service.title(of: LibraryDocument.entity(account)!) == nil)
    }
}
