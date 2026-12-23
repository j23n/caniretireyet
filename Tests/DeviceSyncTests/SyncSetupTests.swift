import SyncKit
import Testing
import TestSupport
@testable import DeviceSync

/// What a device asks for before its library syncs.
@Suite struct SyncSetupTests {
    private func needed(_ phase: SyncPhase = .off, vault: Bool? = false, moved: Bool = false, startsOver: Bool = false,
                        library: Bool = true) -> SyncSetup? {
        .needed(phase: phase, vaultExists: vault, plainLibraryMoved: moved, startsOver: startsOver, hasLibrary: library)
    }

    @Test func theFirstDeviceSavesTheRecoveryCode() {
        #expect(needed() == .saveRecoveryCode)
        // First launch makes a library before that.
        #expect(needed(library: false) == nil)
    }

    @Test func otherDevicesJoin() {
        #expect(needed(vault: true) == .join)
        #expect(needed(vault: true, library: false) == .join)
        // The marker can arrive before the vault does.
        #expect(needed(moved: true) == .join)
        #expect(needed(vault: nil, moved: true) == .join)
        #expect(needed(.catchingUp, vault: true) == .gettingLibrary)
    }

    @Test func aSecondVaultIsNeverMadeByAccident() {
        #expect(needed(vault: nil) == nil)
        #expect(needed(vault: true, startsOver: true) == .saveRecoveryCode)
        #expect(needed(vault: true, startsOver: true, library: false) == nil)
    }

    @Test func nothingIsAskedOnceItSyncsOrWasRemoved() {
        #expect(needed(.on, vault: true) == nil)
        #expect(needed(.removed, vault: true) == nil)
    }

    /// Nobody can get into the first vault any more.
    @Test func startingOverMakesAnotherVault() async throws {
        let vault = try TestVault()
        let lost = try await vault.first("Old Mac")
        try await lost.sync.sync()
        let mac = try vault.device("New Mac", library: TemporaryFolder.exampleLibrary())
        await #expect(throws: SyncError.alreadySetUp) { try await mac.sync.start(savedCode: RecoveryCode()) }
        try await mac.sync.start(savedCode: RecoveryCode(), besidesOthers: true)
        #expect(try await mac.sync.sync().sync.otherVault == nil)
        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try await vault.settle(mac, phone)
        #expect(try phone.contents() == mac.contents())
        #expect(await phone.sync.devices().count == 2)
    }
}
