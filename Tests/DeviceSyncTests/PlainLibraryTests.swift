import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

private let account = "accounts/directa.json"

/// The one-off move of a plain library in iCloud Drive.
@Suite struct PlainLibraryTests {
    private func bytes(_ folder: TemporaryFolder) throws -> [String: Data] {
        var result: [String: Data] = [:]
        for path in try LocalFileAccess().listFiles(in: folder.url) { result[path] = try folder.data(path) }
        return result
    }

    private func moved(_ vault: TestVault) async throws -> (TestDevice, TemporaryFolder) {
        let plain = try TemporaryFolder.exampleLibrary()
        let mac = try vault.device("Mac", plain: plain.url)
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        return (mac, plain)
    }

    @Test func movingLeavesThePlainFilesAsTheyAre() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary(), before = try bytes(plain)
        let mac = try vault.device("Mac", plain: plain.url)
        #expect(try bytes(plain) == before)
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        try mac.edit(account) { $0["name"] = "Edited in sync" }
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try await vault.settle(mac, phone)
        #expect(try phone.json(account)["name"] == "Edited in sync")

        var after = try bytes(plain)
        #expect(after.removeValue(forKey: PlainLibrary.markerName) != nil)
        #expect(after == before)
        // Every file's bytes came over, not only its values.
        for (path, data) in before where LibraryFile(path: path) != nil && path != account { #expect(try mac.library.data(path) == data) }
    }

    @Test func aLibraryThatWasOnThisDeviceGoesToABackup() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary(), local = try TemporaryFolder.exampleLibrary()
        let mac = try vault.device("Mac", library: local, plain: plain.url)
        try mac.write("accounts/local-only.json", ["id": "local-only", "name": "Local", "kind": "cash", "currency": "EUR"])
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        #expect(!mac.has("accounts/local-only.json"))
        #expect(try mac.backups().first?.files.contains("accounts/local-only.json") == true)
    }

    /// The others are told only once everything is in the store.
    @Test func withoutAConnectionTheOthersArentTold() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary(), before = try bytes(plain)
        let mac = try vault.device("Mac", plain: plain.url)
        vault.store.isOffline = true
        await #expect(throws: (any Error).self) { try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode()) }
        #expect(try bytes(plain) == before)
        #expect(await !mac.sync.watchesPlainLibrary)
        vault.store.isOffline = false
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        #expect(await mac.sync.watchesPlainLibrary)
        #expect(mac.plain?.hasMoved == true)
    }

    /// A device that wasn't updated keeps editing the plain files: its edits
    /// come in, without undoing newer edits made in sync.
    @Test func editsMadeInThePlainLibraryComeIn() async throws {
        let vault = try TestVault()
        let (mac, plain) = try await moved(vault)
        try mac.edit(account) { $0["name"] = "Edited in sync" }
        try await mac.sync.sync()
        let old = try CanonicalJSON.parse(plain.data(account))
        guard case .object(var members) = old else { Issue.record("not an object"); return }
        members["notes"] = "Edited on an old iPhone"
        try plain.write(account, CanonicalJSON.data(for: .object(members)))
        try plain.write("accounts/added-later.json", CanonicalJSON.data(for: ["id": "added-later", "name": "Later", "kind": "cash", "currency": "EUR"]))
        try FileManager.default.removeItem(at: plain.url("instruments/gold.json"))

        let report = try await mac.sync.sync()
        #expect(report.changedPaths == [account, "accounts/added-later.json", "instruments/gold.json"])
        #expect(try mac.json(account)["name"] == "Edited in sync")
        #expect(try mac.json(account)["notes"] == "Edited on an old iPhone")
        #expect(try mac.json("accounts/added-later.json")["name"] == "Later")
        #expect(!mac.has("instruments/gold.json"))
        #expect(try await mac.sync.sync().changedPaths.isEmpty)
    }

    @Test func aPlainLibraryThatVanishesDeletesNothing() async throws {
        let vault = try TestVault()
        let (mac, plain) = try await moved(vault)
        let before = try mac.contents()
        for path in try bytes(plain).keys { try FileManager.default.removeItem(at: plain.url(path)) }
        let report = try await mac.sync.sync()
        #expect(!report.isLibraryMissing)
        #expect(try mac.contents() == before)
    }

    @Test func removingThePlainCopyKeepsABackup() async throws {
        let vault = try TestVault()
        let (mac, plain) = try await moved(vault)
        let before = try bytes(plain)
        try await mac.sync.removePlainLibrary()
        #expect(try bytes(plain).keys.filter { LibraryFile(path: $0) != nil }.isEmpty)
        #expect(mac.plain?.hasMoved == true)
        #expect(await !mac.sync.watchesPlainLibrary)
        let backup = try #require(try mac.backups().first { $0.label == "from-icloud-drive" })
        #expect(Set(backup.files) == Set(before.keys.filter { LibraryFile(path: $0) != nil }))
        let contents = try mac.contents()
        try await mac.sync.sync()
        #expect(try mac.contents() == contents)
    }

    /// The original stays as it was, and can replace what's in sync.
    @Test func theOriginalCanBeRestoredOnEveryDevice() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary(), before = try bytes(plain)
        let mac = try vault.device("Mac", plain: plain.url)
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        let original = try mac.contents()
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try phone.edit(account) { $0["name"] = "Edited in sync" }
        try phone.write("accounts/added.json", ["id": "added", "name": "Added", "kind": "cash", "currency": "EUR"])
        try phone.delete("instruments/gold.json")
        try await vault.settle(phone, mac)
        #expect(try mac.json(account)["name"] == "Edited in sync")

        _ = try await mac.sync.restorePlainLibrary()
        try await vault.settle(mac, phone)
        #expect(try mac.contents() == original)
        #expect(try phone.contents() == original)
        let backup = try #require(try mac.backups().first { $0.label == "before-original" })
        #expect(backup.files.contains("accounts/added.json"))
        var after = try bytes(plain)
        after.removeValue(forKey: PlainLibrary.markerName)
        #expect(after == before)
    }

    /// Everyone's library moves, also one with a file someone broke by hand.
    @Test func aFileThatCantBeReadDoesntStopTheMove() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary()
        try plain.write(account, "{ broken")
        let mac = try vault.device("Mac", plain: plain.url)
        try await mac.sync.moveFromICloudDrive(savedCode: RecoveryCode())
        #expect(try mac.library.text(account) == "{ broken")
        #expect(try await mac.sync.sync().unreadableFiles.contains(account))
        try mac.write(account, ["id": "directa", "name": "Fixed", "kind": "investment", "currency": "EUR"])
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try await vault.settle(mac, phone)
        #expect(try phone.json(account)["name"] == "Fixed")
    }
}
