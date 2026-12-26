import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

private let account = "accounts/directa.json"

@Suite struct LibrarySyncTests {
    @Test func aNewDeviceGetsTheWholeLibrary() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        #expect(try phone.contents() == mac.contents())
        #expect(try phone.contents().count == Fixtures.allJSONFiles.filter { LibraryFile(path: $0) != nil }.count)
        #expect(await phone.sync.devices().map(\.name).sorted() == ["Mac", "iPhone"])
        let loaded = try LibraryFolder(root: phone.library.url, files: LocalFileAccess()).load()
        #expect(try loaded.library.accounts.count == Fixtures.exampleLibrary().accounts.count)
    }

    /// Nothing goes up, and no file changes, until the person turns sync on.
    @Test func nothingHappensBeforeSyncIsSetUp() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary())
        let before = try mac.contents()
        await #expect(throws: SyncError.notSetUp) { try await mac.sync.sync() }
        #expect(await mac.sync.phase == .off)
        #expect(try vault.store.bytes().isEmpty)
        #expect(try mac.contents() == before)
    }

    @Test func editsOnTwoDevicesMerge() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try mac.edit(account) { $0["name"] = "Directa SIM" }
        try phone.edit(account) { $0["notes"] = "Main broker" }
        try phone.write("accounts/new-bank.json", ["id": "new-bank", "name": "New bank", "kind": "cash", "currency": "EUR"])
        try phone.library.write("NOTES.md", "not synced")
        try mac.delete("instruments/gold.json")

        try await mac.sync.sync()
        let report = try await phone.sync.sync()
        #expect(report.changedPaths == [account, "instruments/gold.json"])
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try device.json(account)["name"] == "Directa SIM")
            #expect(try device.json(account)["notes"] == "Main broker")
            #expect(device.has("accounts/new-bank.json"))
            #expect(!device.has("instruments/gold.json"))
        }
        #expect(!mac.has("NOTES.md"))
        #expect(try phone.contents() == mac.contents())
        #expect(try await mac.sync.sync().changedPaths.isEmpty)
    }

    /// The person edits a file whose document another device already changed,
    /// before the file followed: only their edit counts, not what the file
    /// was lacking.
    @Test func anEditToAFileThatIsBehindUndoesNothing() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let old = try phone.library.data(account)
        try mac.edit(account) { $0["name"] = "Directa SIM" }
        try await mac.sync.sync()
        // Half a file, such as one that is being written by hand.
        try phone.library.write(account, Data("{\"id\": ".utf8))
        let report = try await phone.sync.sync()
        #expect(report.unreadableFiles == [account])
        #expect(try phone.library.data(account) == Data("{\"id\": ".utf8))

        try phone.library.write(account, old)
        try phone.edit(account) { $0["notes"] = "Main broker" }
        try await vault.settle(phone, mac)
        for device in [mac, phone] {
            #expect(try device.json(account)["name"] == "Directa SIM")
            #expect(try device.json(account)["notes"] == "Main broker")
        }
    }

    @Test func aFileDeletedAndMadeAgainComesBack() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let old = try mac.library.data("instruments/gold.json")
        try mac.delete("instruments/gold.json")
        try await vault.settle(mac, phone)
        #expect(!phone.has("instruments/gold.json"))
        try mac.library.write("instruments/gold.json", old)
        try await vault.settle(mac, phone)
        #expect(try phone.library.data("instruments/gold.json") == old)
    }

    @Test func anEditOutlivesADeletionThatDidntKnowIt() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try mac.edit("instruments/gold.json") { $0["name"] = "Gold bars" }
        try phone.delete("instruments/gold.json")
        try await vault.settle(phone, mac)
        for device in [mac, phone] { #expect(try device.json("instruments/gold.json")["name"] == "Gold bars") }
    }

    /// A folder that vanished isn't a person deleting every file.
    @Test func aMissingLibraryDeletesNothingElsewhere() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let before = try mac.contents()
        for path in try phone.contents().keys { try phone.delete(path) }
        #expect(try await phone.sync.sync().isLibraryMissing)
        try await vault.settle(phone, mac)
        #expect(try mac.contents() == before)
    }

    @Test func editsMadeOfflineGoOutLater() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        vault.store.isOffline = true
        try mac.edit(account) { $0["name"] = "Offline" }
        await #expect(throws: (any Error).self) { try await mac.sync.sync() }
        try await mac.restart()
        vault.store.isOffline = false
        try await vault.settle(mac, phone)
        #expect(try phone.json(account)["name"] == "Offline")
    }

    /// Sync stopped after writing a file, before noting it: the file isn't
    /// taken for an edit.
    @Test func aStopWhileWritingAFileIsNoEdit() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let old = try phone.library.data(account)
        try mac.edit(account) { $0["name"] = "First" }
        try await mac.sync.sync()
        try await phone.sync.sync()
        // As if the last step hadn't happened.
        let written = try phone.library.data(account), copies = await phone.sync.copies
        try copies.set(account, old)
        try copies.willWrite(account, written)
        try mac.edit(account) { $0["name"] = "Second" }
        try await mac.sync.sync()
        try await phone.restart()
        try await vault.settle(phone, mac)
        for device in [mac, phone] { #expect(try device.json(account)["name"] == "Second") }
    }

    @Test func valuesWrittenAtOnceShowAsConflicts() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try mac.edit(account) { $0["name"] = "From the Mac" }
        try phone.edit(account) { $0["name"] = "From the iPhone" }
        try await vault.settle(mac, phone)
        #expect(try mac.json(account) == phone.json(account))
        let conflict = try #require(await phone.sync.conflicts().first)
        #expect(conflict.path == account)
        #expect(conflict.location == ["name"])
        #expect(await mac.sync.conflicts() == phone.sync.conflicts())
        // Writing the value settles it on both.
        try mac.edit(account) { $0["name"] = "Settled" }
        try await vault.settle(mac, phone)
        #expect(await mac.sync.conflicts().isEmpty)
        #expect(await phone.sync.conflicts().isEmpty)
    }

    /// Random offline sessions on three devices end with the same library.
    @Test(arguments: 0..<4) func threeDevicesConverge(run: Int) async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let pad = try vault.device("iPad")
        try await vault.pair(pad, via: phone)
        let devices = [mac, phone, pad]
        var added: Set<String> = []
        for round in 0..<20 {
            let device = try #require(devices.randomElement())
            let month = "2027-0\(round % 3 + 1)", path = "history/2027/\(month).json", date = "\(month)-\(10 + round % 18)"
            let known = (try? device.json(path))?["prices"]?.arrayValue ?? []
            let price: JSONValue = ["date": .string(date), "instrument": .string("made-up-\(round)"), "price": "100", "currency": "EUR"]
            added.insert("made-up-\(round)")
            try device.write(path, ["month": .string(month), "prices": .array(known + [price])])
            try device.edit(account) { $0["note\(round % 4)"] = .string("\(device.name) \(round)") }
            if Bool.random() { try await device.sync.sync() }
            if round % 7 == 3 { try await device.restart() }
        }
        try await vault.settle(mac, phone, pad)
        #expect(try phone.contents() == mac.contents())
        #expect(try pad.contents() == mac.contents())
        let kept = try mac.contents().filter { $0.key.hasPrefix("history/2027/") }.values.flatMap { $0["prices"]?.arrayValue ?? [] }
            .compactMap { $0["instrument"]?.stringValue }
        #expect(Set(kept) == added)
    }

    @Test func nothingReadableReachesTheStore() async throws {
        let vault = try TestVault()
        let mac = try await vault.first(), phone = try vault.device("Alex's iPhone")
        try await vault.pair(phone, via: mac)
        try mac.edit(account) { $0["notes"] = "secret-note-text" }
        try await mac.sync.sync()
        for (name, bytes) in try vault.store.bytes() {
            for needle in ["directa", "secret-note-text", "Alex", "Example", "conto-fineco", "iPhone", ".json"] {
                #expect(!name.contains(needle), "\(name)")
                #expect(bytes.range(of: Data(needle.utf8)) == nil, "\(needle) in \(name)")
            }
        }
    }
}

@Suite struct DevicesTests {
    @Test func theLibraryThatWasOnANewDeviceGoesToABackup() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.edit(account) { $0["name"] = "Only on the iPhone" }
        try phone.write("accounts/phone-only.json", ["id": "phone-only", "name": "Phone only", "kind": "cash", "currency": "EUR"])
        try await vault.pair(phone, via: mac)
        #expect(try phone.contents() == mac.contents())
        #expect(!mac.has("accounts/phone-only.json"))
        let backup = try #require(try phone.backups().first)
        #expect(backup.label == "before-sync")
        #expect(backup.files.contains("accounts/phone-only.json"))
    }

    @Test func joiningCanKeepTheLibraryThatWasThere() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.write("accounts/phone-only.json", ["id": "phone-only", "name": "Phone only", "kind": "cash", "currency": "EUR"])
        try await vault.pair(phone, via: mac, keepingEdits: true)
        try await vault.settle(phone, mac)
        #expect(mac.has("accounts/phone-only.json"))
        #expect(try phone.contents() == mac.contents())
    }

    /// The app stops while it's joining: the library stays, and the next try
    /// works.
    @Test func joiningThatStopsChangesNothing() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.edit(account) { $0["name"] = "Still here" }
        try await phone.sync.requestToJoin(with: PairingCode(app: EncryptedLibrary.appID), keepingEdits: false)
        try await phone.restart()
        #expect(await phone.sync.phase == .off)
        #expect(try phone.json(account)["name"] == "Still here")
        #expect(try phone.backups().isEmpty)
        try await vault.pair(phone, via: mac)
        #expect(try phone.contents() == mac.contents())
    }

    /// The app stops right after it joined, before the library was replaced.
    @Test func joiningGoesOnAfterAStop() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone", library: TemporaryFolder.exampleLibrary())
        try phone.edit(account) { $0["name"] = "Only on the iPhone" }
        let code = PairingCode(app: EncryptedLibrary.appID), now = vault.clock.now
        try await phone.sync.requestToJoin(with: code, keepingEdits: false)
        _ = try await mac.sync.joinRequest(for: code, offeredAt: now)
        _ = try await phone.sync.continueJoining(with: code)
        let request = try #require(try await mac.sync.joinRequest(for: code, offeredAt: now))
        try await phone.sync.confirmJoining(with: code)
        try await mac.sync.approve(request, for: code, offeredAt: now)
        #expect(try await phone.sync.continueJoining(with: code) == .joined)
        try await phone.restart()
        try await vault.settle(mac, phone)
        #expect(try mac.json(account)["name"] == "Directa")
        #expect(try phone.contents() == mac.contents())
        #expect(try phone.backups().count == 1)
    }

    /// Someone who approves the wrong device adds nothing on this one until
    /// the person confirmed the number here too.
    @Test func aDeviceJoinsOnlyOnceThePersonConfirmedItThere() async throws {
        let vault = try TestVault()
        let mac = try await vault.first(), phone = try vault.device("iPhone")
        let code = PairingCode(app: EncryptedLibrary.appID), now = vault.clock.now
        try await phone.sync.requestToJoin(with: code, keepingEdits: false)
        _ = try await mac.sync.joinRequest(for: code, offeredAt: now)
        _ = try await phone.sync.continueJoining(with: code)
        let request = try #require(try await mac.sync.joinRequest(for: code, offeredAt: now))
        try await mac.sync.approve(request, for: code, offeredAt: now)
        #expect(try await phone.sync.continueJoining(with: code) != .joined)
        #expect(await phone.sync.phase == .off)
    }

    @Test func aRemovedDeviceKeepsItsLibraryAndGetsNothingNew() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let id = try #require(await phone.sync.devices().first { $0.isThisDevice }?.id)
        try await mac.sync.remove(id)
        try mac.edit(account) { $0["name"] = "After removal" }
        try await mac.sync.sync()
        await #expect(throws: SyncError.removed) { try await phone.sync.sync() }
        #expect(await phone.sync.phase == .removed)
        #expect(try phone.json(account)["name"] == "Directa")
        // It can come back, with the edits it made meanwhile.
        try phone.edit(account) { $0["notes"] = "Made while removed" }
        try await vault.pair(phone, via: mac, keepingEdits: true)
        try await vault.settle(phone, mac)
        for device in [mac, phone] {
            #expect(try device.json(account)["name"] == "After removal")
            #expect(try device.json(account)["notes"] == "Made while removed")
        }
    }

    @Test func foldersCopiedToAnotherMacStartAsANewDevice() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let before = try mac.contents()
        try await mac.moveToAnotherMac()
        #expect(await mac.sync.phase == .off)
        #expect(try await mac.sync.vaultExists())
        #expect(try mac.contents() == before)
        try phone.edit(account) { $0["name"] = "Edited meanwhile" }
        try await vault.pair(mac, via: phone)
        try await vault.settle(phone, mac)
        #expect(try mac.json(account)["name"] == "Edited meanwhile")
        #expect(await phone.sync.devices().count == 3)
    }

    @Test func theRecoveryCodeBringsEverythingBack() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), code = RecoveryCode()
        try await mac.sync.start(savedCode: code)
        try mac.edit(account) { $0["name"] = "Recovered" }
        try await mac.sync.sync()

        let fresh = try vault.device("New Mac", library: TemporaryFolder.exampleLibrary())
        await #expect(throws: SyncError.wrongCode) { try await fresh.sync.recover(with: RecoveryCode()) }
        #expect(try fresh.json(account)["name"] == "Directa")
        #expect(try fresh.backups().isEmpty)
        _ = try await fresh.sync.recover(with: code)
        #expect(try fresh.contents() == mac.contents())
        #expect(try fresh.backups().count == 1)
        #expect(await fresh.sync.devices().map(\.name) == ["New Mac"])
        await #expect(throws: SyncError.removed) { try await mac.sync.sync() }
    }

    /// The person says which devices they still have.
    @Test func recoveringKeepsTheDevicesThatAreLeft() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone"), code = RecoveryCode()
        try await mac.sync.start(savedCode: code)
        try await mac.sync.sync()
        try await vault.pair(phone, via: mac)
        let phoneID = try #require(await phone.sync.devices().first { $0.isThisDevice }).id
        let fresh = try vault.device("New Mac")
        _ = try await fresh.sync.recover(with: code, keeping: [phoneID])
        #expect(await Set(fresh.sync.devices().map(\.name)) == ["New Mac", "iPhone"])
        try phone.edit(account) { $0["name"] = "Still in sync" }
        try await vault.settle(phone, fresh)
        #expect(try fresh.json(account)["name"] == "Still in sync")
        await #expect(throws: SyncError.removed) { try await mac.sync.sync() }
    }

    /// The store may change under a synced library.
    @Test func anotherStoreGetsEverythingWithoutSettingUpAgain() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try phone.edit(account) { $0["name"] = "Only in the old store" }
        try await phone.sync.sync()
        try mac.edit("library.json") { $0["note"] = "Not sent yet" }

        let moved = try TestVault()
        try await mac.restart(with: moved.store)
        try await mac.sync.sync()
        #expect(await mac.sync.phase == .on)
        #expect(try mac.json(account)["name"] == "Directa")
        try await phone.restart(with: moved.store)
        try await moved.settle(phone, mac)
        #expect(try mac.json(account)["name"] == "Only in the old store")
        #expect(try phone.json("library.json")["note"] == "Not sent yet")
        #expect(try mac.contents() == phone.contents())
        #expect(await mac.sync.devices().count == 2)
    }

    @Test func recoveringAsksWhichDevicesToGoOnWithWhenTwoRemovedEachOther() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone"), code = RecoveryCode()
        try await mac.sync.start(savedCode: code)
        try await mac.sync.sync()
        try await vault.pair(phone, via: mac)
        func id(_ device: TestDevice) async throws -> String { try #require(await device.sync.devices().first { $0.isThisDevice }).id }
        let macID = try await id(mac), phoneID = try await id(phone)
        let before = try Set(await vault.store.list(""))
        try await mac.sync.remove(phoneID)
        vault.store.hidden = try Set(await vault.store.list("")).subtracting(before)
        try await phone.sync.remove(macID)
        try phone.edit(account) { $0["name"] = "From the iPhone" }
        try await phone.sync.sync()
        vault.store.hidden = []

        let fresh = try vault.device("New Mac")
        await #expect(throws: SyncError.keyringStalemate) { try await fresh.sync.recover(with: code) }
        let sides = try await fresh.sync.keyringSides(with: code)
        #expect(Set(sides.map { $0.devices.map(\.name) }) == [["Mac"], ["iPhone"]])
        let side = try #require(sides.first { $0.devices.map(\.name) == ["iPhone"] })
        _ = try await fresh.sync.recover(with: code, side: side.id)
        #expect(await fresh.sync.devices().map(\.name) == ["New Mac"])
        #expect(try fresh.json(account)["name"] == "From the iPhone")
    }

    @Test func anotherDeviceHearsThatTheRecoveryCodeChanged() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary()), phone = try vault.device("iPhone")
        let old = RecoveryCode(), new = RecoveryCode()
        try await mac.sync.start(savedCode: old)
        try await mac.sync.sync()
        try await vault.pair(phone, via: mac)
        await #expect(throws: SyncError.wrongCode) { try await mac.sync.changeRecoveryCode(from: new, to: new) }
        try await mac.sync.changeRecoveryCode(from: old, to: new)
        try await vault.settle(mac, phone)
        #expect(try await !mac.sync.sync().sync.recoveryCodeChanged)
        // Said until the person has read it.
        #expect(try await phone.sync.sync().sync.recoveryCodeChanged)
        #expect(try await phone.sync.sync().sync.recoveryCodeChanged)
        try await phone.sync.acknowledgeRecoveryCodeChange()
        #expect(try await !phone.sync.sync().sync.recoveryCodeChanged)
    }

    /// An earlier version noted there that it had moved the library out of
    /// iCloud Drive, and kept copies of that library's files.
    @Test func stateFromAnEarlierVersionOpens() async throws {
        let vault = try TestVault(), mac = try await vault.first()
        try await mac.sync.sync()
        let url = mac.stateFolder.url.appendingPathComponent("Sync/library.plist")
        var state = try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        state["plain"] = "watching"
        try PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0).write(to: url)
        let copies = mac.stateFolder.url.appendingPathComponent("Sync/plain", isDirectory: true)
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: copies.appendingPathComponent("library.json"))
        try await mac.restart()
        #expect(!FileManager.default.fileExists(atPath: copies.path))
        #expect(await mac.sync.phase == .on)
        try mac.edit(account) { $0["name"] = "Edited after the update" }
        #expect(try await mac.sync.sync().unreadableFiles.isEmpty)
    }

    /// Nobody waits for the library to go up: the sync after it does that.
    @Test func settingUpSendsNothingYet() async throws {
        let vault = try TestVault(), mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary())
        try await mac.sync.start(savedCode: RecoveryCode())
        #expect(await mac.sync.phase == .on)
        #expect(await mac.sync.lastSynced == nil)
        #expect(try vault.store.bytes().isEmpty)
        // An edit before the first sync goes along with it.
        try mac.edit(account) { $0["name"] = "Edited before the first sync" }
        try await mac.sync.sync()
        #expect(await mac.sync.lastSynced != nil)
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        #expect(try phone.json(account)["name"] == "Edited before the first sync")
        #expect(try phone.contents() == mac.contents())
    }

    @Test func settingUpNeedsALibrary() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac")
        await #expect(throws: EncryptedLibraryError.noLibrary) { try await mac.sync.start(savedCode: RecoveryCode()) }
        #expect(await mac.sync.phase == .off)
        #expect(try vault.store.bytes().isEmpty)
    }
}
