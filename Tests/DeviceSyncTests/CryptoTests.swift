import Crypto
import Foundation
import Testing
@testable import DeviceSync

@Suite struct CryptoTests {
    @Test func recoveryCodesReadBackAndCatchTypos() throws {
        let code = RecoveryCode()
        #expect(code.groups.count == 8)
        #expect(RecoveryCode(code.text.lowercased()) == code)
        #expect(RecoveryCode(code.groups.joined(separator: "-")) == code)
        var characters = Array(code.text.replacingOccurrences(of: " ", with: ""))
        characters[3] = characters[3] == "A" ? "B" : "A"
        #expect(RecoveryCode(String(characters)) == nil)
        let again = try #require(RecoveryCode(code.text)).keys().publicKeys
        #expect(try code.keys().publicKeys == again)
    }

    @Test func pairingCodesHaveTwentyCharactersAndNameTheApp() throws {
        let code = PairingCode()
        #expect(code.groups.count == 5)
        #expect(code.qrContent.hasPrefix("j23n-pair:com.j23n.caniretireyet:"))
        #expect(PairingCode(code.qrContent) == code)
        #expect(PairingCode(code.text) == code)
        #expect(PairingCode("j23n-pair:com.example.other:" + code.text.replacingOccurrences(of: " ", with: "")) == nil)
        #expect(PairingCode(String(code.text.dropLast())) == nil)
        #expect(code.place != PairingCode().place)
    }

    @Test func sealedObjectsOpenOnlyUnderTheirName() throws {
        let sealer = Sealer(vault: UUID().uuidString.lowercased(), current: SymmetricKey(size: .bits256))
        let sealed = try sealer.seal(Data("hello".utf8), name: "log/a/1")
        #expect(try sealer.open(sealed, name: "log/a/1") == Data("hello".utf8))
        #expect(throws: SyncError.self) { try sealer.open(sealed, name: "log/a/2") }
        var changed = sealed
        changed[changed.count - 1] ^= 1
        #expect(throws: SyncError.self) { try sealer.open(changed, name: "log/a/1") }
    }

    @Test func paddingHidesSizes() {
        #expect(Wire.pad(Data(count: 10)).count == 4096)
        #expect(Wire.pad(Data(count: 4092)).count == 4096)
        #expect(Wire.paddedSize(4097) == 4608)
        #expect(Wire.paddedSize(1_000_000) == 1_048_576)
        for size in [5000, 70_000, 3_000_000] {
            let padded = Wire.paddedSize(size + 4)
            #expect(Double(padded) <= Double(size + 4) * 1.125)
        }
        let unpadded = try? Wire.unpad(Wire.pad(Data([1, 2, 3])))
        #expect(unpadded == Data([1, 2, 3]))
    }

    @Test func keyringForksPickTheSameWinner() throws {
        let deviceA = UUID().uuidString.lowercased(), deviceB = UUID().uuidString.lowercased()
        let keysA = try PrivateKeys.generate(enclave: false), keysB = try PrivateKeys.generate(enclave: false)
        let recovery = try RecoveryCode().keys()
        let first = try Keyring.create(device: deviceA, keys: keysA, details: .init(name: "A", kind: "mac"), recovery: recovery, now: Date())
        let second = try first.child(signer: deviceA, keys: keysA, now: Date()) { payload, details in
            payload.devices.append(.init(id: deviceB, keys: keysB.publicKeys, addedAt: Date()))
            details[deviceB] = .init(name: "B", kind: "iphone")
        }
        #expect(Keyring.isValidChild(second.checked, of: first.checked))
        // A removes B while B adds a device: B's version loses, whatever its hash.
        let removal = try second.child(signer: deviceA, keys: keysA, now: Date(), newKey: SymmetricKey(size: .bits256)) { payload, _ in
            payload.devices.removeAll { $0.id == deviceB }
            payload.removed.append(.init(id: deviceB, keys: keysB.publicKeys, lastLog: 0))
        }
        let other = UUID().uuidString.lowercased()
        let addition = try second.child(signer: deviceB, keys: keysB, now: Date()) { payload, _ in
            payload.devices.append(.init(id: other, keys: keysA.publicKeys, addedAt: Date()))
        }
        #expect(Keyring.isValidChild(removal.checked, of: second.checked))
        #expect(Keyring.isValidChild(addition.checked, of: second.checked))
        #expect(Keyring.winner(of: [removal.checked, addition.checked], parent: second.checked)?.id == removal.id)
        #expect(Keyring.winner(of: [addition.checked, removal.checked], parent: second.checked)?.id == removal.id)
        // A removal without a new vault key isn't valid.
        let sameKey = try second.child(signer: deviceA, keys: keysA, now: Date()) { payload, _ in
            payload.devices.removeAll { $0.id == deviceB }
            payload.removed.append(.init(id: deviceB, keys: keysB.publicKeys, lastLog: 0))
        }
        #expect(!Keyring.isValidChild(sameKey.checked, of: second.checked))
        // A version signed by a device that isn't in the parent isn't valid.
        let forged = try first.child(signer: deviceB, keys: keysB, now: Date()) { _, _ in }
        #expect(!Keyring.isValidChild(forged.checked, of: first.checked))

        // Two siblings that remove each other's signers: only the recovery code settles it.
        let byB = try second.child(signer: deviceB, keys: keysB, now: Date(), newKey: SymmetricKey(size: .bits256)) { payload, _ in
            payload.devices.removeAll { $0.id == deviceA }
            payload.removed.append(.init(id: deviceA, keys: keysA.publicKeys, lastLog: 0))
        }
        guard case .stalemate = Keyring.pick([removal.checked, byB.checked], parent: second.checked) else {
            Issue.record("expected a stalemate")
            return
        }
        let settled = try second.child(signer: Keyring.recoveryID, keys: recovery, now: Date(), newKey: SymmetricKey(size: .bits256)) { payload, _ in
            payload.devices.removeAll { $0.id == deviceB }
            payload.removed.append(.init(id: deviceB, keys: keysB.publicKeys, lastLog: 0))
        }
        #expect(Keyring.winner(of: [removal.checked, byB.checked, settled.checked], parent: second.checked)?.id == settled.id)
    }

    /// A final version wins over its siblings; siblings that remove each
    /// other in a chain stop everywhere; a closed vault reopens only with
    /// the recovery key.
    @Test func finalVersionsChainsAndClosedVaults() throws {
        let ids = (0..<3).map { _ in UUID().uuidString.lowercased() }
        let keys = try (0..<3).map { _ in try PrivateKeys.generate(enclave: false) }
        let recovery = try RecoveryCode().keys()
        let first = try Keyring.create(device: ids[0], keys: keys[0], details: .init(name: "A", kind: "mac"), recovery: recovery, now: Date())
        let all = try first.child(signer: ids[0], keys: keys[0], now: Date()) { payload, details in
            for index in 1..<3 {
                payload.devices.append(.init(id: ids[index], keys: keys[index].publicKeys, addedAt: Date()))
                details[ids[index]] = .init(name: "\(index)", kind: "mac")
            }
        }
        func removal(by signer: Int, of removed: Int) throws -> Keyring {
            try all.child(signer: ids[signer], keys: keys[signer], now: Date(), newKey: SymmetricKey(size: .bits256)) { payload, _ in
                payload.devices.removeAll { $0.id == ids[removed] }
                payload.removed.append(.init(id: ids[removed], keys: keys[removed].publicKeys, lastLog: 0))
            }
        }
        let aRemovesB = try removal(by: 0, of: 1), bRemovesC = try removal(by: 1, of: 2), cRemovesA = try removal(by: 2, of: 0)
        let siblings = [aRemovesB.checked, bRemovesC.checked, cRemovesA.checked]
        for order in [siblings, siblings.reversed(), [siblings[1], siblings[0], siblings[2]]] {
            guard case .stalemate = Keyring.pick(order, parent: all.checked) else {
                Issue.record("expected a stalemate")
                return
            }
        }
        // B's removal of C is out, but it still puts C's removal of A out.
        #expect(Keyring.winner(of: [aRemovesB.checked, bRemovesC.checked], parent: all.checked)?.id == aRemovesB.id)
        // Once final, a version wins over a sibling that would otherwise win.
        let late = try removal(by: 2, of: 1)
        let final: Set<Data> = [bRemovesC.id]
        #expect(Keyring.winner(of: [late.checked, bRemovesC.checked], parent: all.checked, final: final)?.id == bRemovesC.id)

        let closed = try all.child(signer: ids[0], keys: keys[0], now: Date()) { payload, _ in payload.closed = true }
        #expect(Keyring.isValidChild(closed.checked, of: all.checked))
        let closedAndChanged = try all.child(signer: ids[0], keys: keys[0], now: Date()) { payload, _ in
            payload.closed = true
            payload.devices.removeAll { $0.id == ids[1] }
        }
        #expect(!Keyring.isValidChild(closedAndChanged.checked, of: all.checked))
        let byDevice = try closed.child(signer: ids[0], keys: keys[0], now: Date()) { payload, _ in payload.closed = nil }
        #expect(!Keyring.isValidChild(byDevice.checked, of: closed.checked))
        let reopened = try closed.child(signer: Keyring.recoveryID, keys: recovery, now: Date(), newKey: SymmetricKey(size: .bits256)) { payload, _ in
            payload.closed = nil
            payload.devices.removeAll { $0.id == ids[2] }
            payload.removed.append(.init(id: ids[2], keys: keys[2].publicKeys, lastLog: 0))
        }
        #expect(Keyring.isValidChild(reopened.checked, of: closed.checked))
    }

    /// The store can't make a new version by re-encoding the wrapper.
    @Test func aVersionsIDIsItsPayloads() throws {
        let device = UUID().uuidString.lowercased()
        let keys = try PrivateKeys.generate(enclave: false)
        let first = try Keyring.create(device: device, keys: keys, details: .init(name: "A", kind: "mac"),
                                       recovery: RecoveryCode().keys(), now: Date())
        var signed = first.checked.signed
        signed.signatures.p256 = try keys.sign(Keyring.message(signed.payload)).p256
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        let rewrapped = try Keyring.decode(encoder.encode(signed))
        #expect(rewrapped.object != first.object)
        #expect(rewrapped.id == first.id)
        #expect(Keyring.isValidFirst(rewrapped))
    }

    /// Each genesis change has its fixed hash.
    @Test func genesisChangesHaveTheirFixedHashes() throws {
        let hashes = try ["accounts/a.json", "history/2026/2026-01.json", "projections/base/headlines/2026.json"].map { path in
            try LibraryDocument.genesis(DocumentShape.of(path)).heads().map(\.debugDescription).joined()
        }
        #expect(hashes == GenesisHashes.expected)
    }

    @Test func confirmationNumbersHaveSixDigits() {
        let number = confirmationNumber(offer: Data("offer".utf8), request: Data("request".utf8))
        #expect(number.count == 6)
        #expect(number.allSatisfy { $0.isNumber })
        #expect(number == confirmationNumber(offer: Data("offer".utf8), request: Data("request".utf8)))
    }
}

enum GenesisHashes {
    static let expected = [
        "c50fec50c4b2a12a02702daf4a8683bf37473c841ca58bf87ba97d03acad0d97",
        "615108a7d6bc8effaed7ee41fa8067f9fba503181038f1ed5b99c26502c85b07",
        "87d2df317f52910a38052f970e2731336a61753d7fde685151aed978b5ea84f8",
    ]
}
