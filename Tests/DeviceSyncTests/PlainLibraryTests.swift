import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

@Suite(.serialized) struct PlainLibraryTests {
    /// The one-off move of a plain library in iCloud Drive.
    @Test func movingCopiesTheLibraryAndLeavesAMarker() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary()
        let mac = try vault.device("Mac", plain: plain.url)
        try await mac.engine.moveToEncryptedSync(savedCode: RecoveryCode())
        #expect(FileManager.default.fileExists(atPath: plain.url(PlainLibrary.markerName).path))
        #expect(try normalizedContents(mac).count == Fixtures.allJSONFiles.filter { LibraryFile(path: $0) != nil }.count)
        // Doing it again changes nothing.
        try await mac.engine.moveToEncryptedSync(savedCode: RecoveryCode())
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        #expect(try normalizedContents(phone) == normalizedContents(mac))
    }

    /// A device that wasn't updated keeps editing the plain files: its edits
    /// come in, without undoing newer edits made in the vault.
    @Test func editsMadeInThePlainLibraryComeIn() async throws {
        let vault = try TestVault()
        let plain = try TemporaryFolder.exampleLibrary()
        let mac = try vault.device("Mac", plain: plain.url)
        try await mac.engine.moveToEncryptedSync(savedCode: RecoveryCode())

        // Newer edit in the vault, then an old app edits another field of the
        // same file in the plain library, and adds a file.
        try mac.edit("accounts/directa.json") { $0["name"] = "Edited in the vault" }
        try await mac.engine.sync()
        guard case .object(var account) = try CanonicalJSON.parse(plain.data("accounts/directa.json")) else { Issue.record(); return }
        account["notes"] = "Edited on an old iPhone"
        try plain.write("accounts/directa.json", CanonicalJSON.data(for: .object(account)))
        try plain.write("accounts/added-later.json", CanonicalJSON.data(for: ["id": "added-later", "name": "Later", "kind": "cash", "currency": "EUR"]))
        try FileManager.default.removeItem(at: plain.url("instruments/gold.json"))

        let report = try await mac.engine.sync()
        #expect(report.changedPaths.contains("accounts/directa.json"))
        let merged = try mac.json("accounts/directa.json")
        #expect(merged["name"] == "Edited in the vault")
        #expect(merged["notes"] == "Edited on an old iPhone")
        #expect(try mac.json("accounts/added-later.json")["name"] == "Later")
        #expect(!FileManager.default.fileExists(atPath: mac.library.url("instruments/gold.json").path))

        // Nothing new: nothing changes.
        #expect(try await mac.engine.sync().changedPaths.isEmpty)

        try await mac.engine.removePlainLibrary()
        #expect(!FileManager.default.fileExists(atPath: plain.url("accounts/directa.json").path))
        #expect(FileManager.default.fileExists(atPath: plain.url(PlainLibrary.markerName).path))
        #expect(await !mac.engine.watchesPlainLibrary)
    }
}
