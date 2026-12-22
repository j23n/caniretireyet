import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

func normalizedContents(_ device: TestDevice) throws -> [String: JSONValue] {
    try device.contents().reduce(into: [:]) { $0[$1.key] = sortedRecords($1.value, $1.key) }
}

@Suite(.serialized) struct SyncTests {
    @Test func aNewDeviceGetsTheWholeLibrary() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        #expect(try normalizedContents(phone) == normalizedContents(mac))
        #expect(await phone.engine.devices().map(\.name).sorted() == ["Mac", "iPhone"])
        // A reload of the library reads it without problems.
        let loaded = try LibraryFolder(root: phone.library.url, files: LocalFileAccess()).load()
        #expect(try loaded.library.accounts.count == Fixtures.exampleLibrary().accounts.count)
    }

    @Test func editsOnTwoDevicesMerge() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)

        try mac.edit("accounts/directa.json") { $0["name"] = "Directa SIM" }
        try phone.edit("accounts/directa.json") { $0["notes"] = "Main broker" }
        try phone.write("accounts/new-bank.json", ["id": "new-bank", "name": "New bank", "kind": "cash", "currency": "EUR"])
        try phone.library.write("README.md", "not synced")
        try FileManager.default.removeItem(at: mac.library.url("instruments/gold.json"))

        let report = try await mac.engine.sync()
        #expect(report.uploaded > 0)
        let phoneReport = try await phone.engine.sync()
        #expect(phoneReport.changedPaths.contains("accounts/directa.json"))
        #expect(phoneReport.changedPaths.contains("instruments/gold.json"))
        try await mac.engine.sync()

        for device in [mac, phone] {
            let account = try device.json("accounts/directa.json")
            #expect(account["name"] == "Directa SIM")
            #expect(account["notes"] == "Main broker")
            #expect(device.library.url("accounts/new-bank.json").path.isEmpty == false)
            #expect(FileManager.default.fileExists(atPath: device.library.url("accounts/new-bank.json").path))
            #expect(!FileManager.default.fileExists(atPath: device.library.url("instruments/gold.json").path))
        }
        #expect(!FileManager.default.fileExists(atPath: mac.library.url("README.md").path))
        #expect(try normalizedContents(phone) == normalizedContents(mac))
    }

    /// Random offline sessions on three devices end with the same library.
    @Test func threeDevicesConverge() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        let pad = try vault.device("iPad")
        try await vault.pair(phone, via: mac)
        try await vault.pair(pad, via: phone)
        try await mac.engine.sync()
        var generator = SystemRandomNumberGenerator()
        let devices = [mac, phone, pad]
        for round in 0..<12 {
            let device = devices[Int(generator.next(upperBound: UInt32(3)))]
            let month = "2027-0\(round % 3 + 1)"
            let path = "history/2027/\(month).json"
            var prices: [JSONValue] = []
            if let existing = try? device.json(path), let list = existing["prices"]?.arrayValue { prices = list }
            let price: JSONValue = .object([
                "date": .string("\(month)-\(10 + round)"), "instrument": "vwce", "price": .string("\(100 + round)"), "currency": "EUR",
            ])
            prices.append(price)
            try device.write(path, .object(["month": .string(month), "prices": .array(prices)]))
            try device.edit("library.json") { $0["note\(round % 4)"] = .string(device.name) }
            if Bool.random(using: &generator) { try await device.engine.sync() }
        }
        for _ in 0..<2 { for device in devices { try await device.engine.sync() } }
        #expect(try normalizedContents(phone) == normalizedContents(mac))
        #expect(try normalizedContents(pad) == normalizedContents(mac))
    }

    @Test func stoppingAndStartingAgainLosesNothing() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try mac.edit("accounts/directa.json") { $0["name"] = "After restart" }
        try mac.restart()
        try phone.restart()
        try await mac.engine.sync()
        try await phone.engine.sync()
        #expect(try phone.json("accounts/directa.json")["name"] == "After restart")
    }

    @Test func nothingReadableReachesTheStore() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("Alex's iPhone")
        try await vault.pair(phone, via: mac)
        try mac.edit("accounts/directa.json") { $0["notes"] = "secret-note-text" }
        try await mac.engine.sync()
        for (name, bytes) in try vault.storedBytes() {
            for needle in ["directa", "secret-note-text", "Alex", "Example", "conto-fineco", "Alex's iPhone"] {
                #expect(bytes.range(of: Data(needle.utf8)) == nil, "\(needle) in \(name)")
            }
        }
    }

    @Test func aChangedObjectIsNotApplied() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try mac.edit("accounts/directa.json") { $0["name"] = "Tampered?" }
        try await mac.engine.sync()
        let logs = try vault.names("log")
        for name in logs {
            var bytes = try vault.storeFolder.data(name)
            bytes[bytes.count / 2] ^= 0xFF
            try vault.storeFolder.write(name, bytes)
        }
        let report = try await phone.engine.sync()
        #expect(!report.rejected.isEmpty)
        #expect(try phone.json("accounts/directa.json")["name"] == "Directa")
    }

    @Test func aRemovedDeviceReadsNothingNewAndItsEditsDontCount() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        let old = try vault.device("Old iPad")
        try await vault.pair(phone, via: mac)
        try await vault.pair(old, via: mac)
        let oldID = try #require(await old.engine.devices().first { $0.isThisDevice }?.id)
        try await mac.engine.remove(oldID)
        try mac.edit("accounts/directa.json") { $0["name"] = "After removal" }
        try await mac.engine.sync()

        await #expect(throws: SyncError.removed) { try await old.engine.sync() }
        #expect(await old.engine.phase == .removed)
        #expect(try old.json("accounts/directa.json")["name"] == "Directa")

        try await phone.engine.sync()
        #expect(try phone.json("accounts/directa.json")["name"] == "After removal")
        #expect(await phone.engine.devices().count == 2)
    }

    @Test func aDeviceRestoredFromABackupStartsOverAndLosesNothing() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        let saved = try phone.stateFolder.data("state.plist")
        let oldID = try #require(await phone.engine.devices().first { $0.isThisDevice }?.id)
        try phone.edit("accounts/directa.json") { $0["name"] = "Before the backup came back" }
        try await phone.engine.sync()
        try phone.stateFolder.write("state.plist", saved)
        try phone.restart()
        try phone.edit("accounts/directa.json") { $0["notes"] = "After the backup came back" }
        try await phone.engine.sync()
        let newID = try #require(await phone.engine.devices().first { $0.isThisDevice }?.id)
        #expect(newID != oldID)
        try await mac.engine.sync()
        let account = try mac.json("accounts/directa.json")
        #expect(account["name"] == "Before the backup came back")
        #expect(account["notes"] == "After the backup came back")
        let macID = try #require(await mac.engine.devices().first { $0.isThisDevice }?.id)
        #expect(await mac.engine.devices().map(\.id).sorted() == [newID, macID].sorted())
    }

    @Test func aLogNumberWrittenTwiceMakesTheDeviceStartOver() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        let saved = try phone.stateFolder.data("state.plist")
        let before = Set(try vault.storedBytes().keys)
        try phone.edit("accounts/directa.json") { $0["name"] = "First" }
        try await phone.engine.sync()
        // The state comes back, and the store's listing doesn't show what the
        // phone sent since, so the same log number goes up again.
        let hidden = try vault.storedBytes().filter { !before.contains($0.key) }
        for name in hidden.keys { try FileManager.default.removeItem(at: vault.storeFolder.url(name)) }
        try phone.stateFolder.write("state.plist", saved)
        try phone.restart()
        try phone.edit("accounts/directa.json") { $0["notes"] = "Second" }
        try await phone.engine.sync()
        for (name, bytes) in hidden where !FileManager.default.fileExists(atPath: vault.storeFolder.url(name).path) {
            try vault.storeFolder.write(name, bytes)
        }
        #expect(Dictionary(grouping: try vault.names("log").map { $0.split(separator: "/").dropLast().joined(separator: "/") }) { $0 }
            .values.contains { $0.count > 1 })
        try await phone.engine.sync()
        try await mac.engine.sync()
        let account = try mac.json("accounts/directa.json")
        #expect(account["name"] == "First")
        #expect(account["notes"] == "Second")
    }

    @Test func theRecoveryCodeBringsEverythingBack() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary())
        let code = RecoveryCode()
        try await mac.engine.start(savedCode: code)
        try mac.edit("accounts/directa.json") { $0["name"] = "Recovered" }
        try await mac.engine.sync()

        let fresh = try vault.device("New Mac")
        await #expect(throws: SyncError.wrongCode) { try await fresh.engine.recover(with: RecoveryCode()) }
        try await fresh.engine.recover(with: code)
        try await fresh.engine.sync()
        #expect(try fresh.json("accounts/directa.json")["name"] == "Recovered")
        // Recovering means the other devices are lost: they're removed.
        #expect(await fresh.engine.devices().map(\.name) == ["New Mac"])
        await #expect(throws: SyncError.removed) { try await mac.engine.sync() }
    }

    @Test func aChangedRecoveryCodeOpensNothingNew() async throws {
        let vault = try TestVault()
        let mac = try vault.device("Mac", library: TemporaryFolder.exampleLibrary())
        let old = RecoveryCode(), new = RecoveryCode()
        try await mac.engine.start(savedCode: old)
        await #expect(throws: SyncError.wrongCode) { try await mac.engine.changeRecoveryCode(from: RecoveryCode(), to: new) }
        try await mac.engine.changeRecoveryCode(from: old, to: new)
        try await mac.engine.sync()
        let fresh = try vault.device("New Mac")
        await #expect(throws: SyncError.wrongCode) { try await fresh.engine.recover(with: old) }
        try await fresh.engine.recover(with: new)
        try await fresh.engine.sync()
        #expect(try normalizedContents(fresh) == normalizedContents(mac))
    }

    @Test func aWrongOrExpiredPairingCodeGetsNothing() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        let code = PairingCode(), other = PairingCode()
        let offered = vault.clock.now
        try await phone.engine.requestToJoin(with: other)
        #expect(try await mac.engine.joinRequest(for: code, offeredAt: offered) == nil)
        #expect(try await phone.engine.continueJoining(with: other) == .waiting)
        vault.clock.advance(PairingCode.lifetime + 1)
        await #expect(throws: SyncError.codeExpired) { try await mac.engine.joinRequest(for: other, offeredAt: offered) }
        #expect(try await phone.engine.continueJoining(with: other) == .waiting)
        #expect(await phone.engine.phase == .off)
    }

    /// Someone with the code and the store puts in their own request: the
    /// numbers on the two screens differ.
    @Test func aReplacedRequestShowsAnotherNumber() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone"), attacker = try vault.device("Attacker")
        let code = PairingCode(), offered = vault.clock.now
        try await phone.engine.requestToJoin(with: code)
        #expect(try await mac.engine.joinRequest(for: code, offeredAt: offered) == nil)
        guard case .confirm(let number) = try await phone.engine.continueJoining(with: code) else {
            Issue.record("no confirmation number")
            return
        }
        // The attacker replaces the commitment and the request with its own.
        let names = try vault.storedBytes().keys.filter { $0.hasPrefix("pair/") }
        for name in names where name.hasSuffix("/commit") || name.hasSuffix("/request") {
            try FileManager.default.removeItem(at: vault.storeFolder.url(name))
        }
        try await attacker.engine.requestToJoin(with: code)
        await #expect(throws: SyncError.untrusted("commit")) { try await mac.engine.joinRequest(for: code, offeredAt: offered) }
        _ = number
    }

    @Test func twoKeyringChangesAtOnceBothLand() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        // Each adds a device before seeing the other's version.
        let pad = try vault.device("iPad"), watch = try vault.device("Second Mac")
        let padCode = PairingCode(), watchCode = PairingCode()
        try await pad.engine.requestToJoin(with: padCode)
        try await watch.engine.requestToJoin(with: watchCode)
        _ = try await mac.engine.joinRequest(for: padCode, offeredAt: vault.clock.now)
        _ = try await phone.engine.joinRequest(for: watchCode, offeredAt: vault.clock.now)
        _ = try await pad.engine.continueJoining(with: padCode)
        _ = try await watch.engine.continueJoining(with: watchCode)
        let padRequest = try #require(try await mac.engine.joinRequest(for: padCode, offeredAt: vault.clock.now))
        let watchRequest = try #require(try await phone.engine.joinRequest(for: watchCode, offeredAt: vault.clock.now))
        try await mac.engine.approve(padRequest, for: padCode, offeredAt: vault.clock.now)
        try await phone.engine.approve(watchRequest, for: watchCode, offeredAt: vault.clock.now)
        #expect(try await pad.engine.continueJoining(with: padCode) == .joined)
        #expect(try await watch.engine.continueJoining(with: watchCode) == .joined)
        for _ in 0..<3 { for device in [mac, phone, pad, watch] { _ = try? await device.engine.sync() } }
        let names = await mac.engine.devices().map(\.name).sorted()
        #expect(names == ["Mac", "Second Mac", "iPad", "iPhone"])
        #expect(await phone.engine.devices().map(\.name).sorted() == names)
        try pad.edit("accounts/directa.json") { $0["name"] = "From the iPad" }
        for _ in 0..<2 { for device in [pad, watch, mac, phone] { try await device.engine.sync() } }
        #expect(try watch.json("accounts/directa.json")["name"] == "From the iPad")
    }

    @Test func manyEditsGetFoldedIntoASnapshot() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        for round in 0..<(SyncEngine.logsBeforeSnapshot + 2) {
            try mac.edit("accounts/directa.json") { $0["name"] = .string("Round \(round)") }
            try await mac.engine.sync()
            if round % 10 == 0 { try await phone.engine.sync() }
        }
        try await phone.engine.sync()
        try await mac.engine.sync()
        let logs = try vault.names("log")
        #expect(logs.count < SyncEngine.logsBeforeSnapshot)
        let late = try vault.device("iPad")
        try await vault.pair(late, via: phone)
        #expect(try late.json("accounts/directa.json")["name"] == .string("Round \(SyncEngine.logsBeforeSnapshot + 1)"))
    }
}
