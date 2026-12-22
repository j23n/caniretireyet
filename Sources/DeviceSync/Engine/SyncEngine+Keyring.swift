import Crypto
import Foundation
import Model
import Storage

extension SyncEngine {
    // MARK: Setting up

    /// The vaults for this app in the store, by vault ID, each with its
    /// version 1. Pairing messages and anything else are left out.
    func vaults() async throws -> [String: Keyring.Checked] {
        var result: [String: Keyring.Checked] = [:]
        for name in try await store.list("") {
            let parts = name.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2, Keyring.isDeviceID(parts[0]), let parsed = Keyring.parse(parts[1]), parsed.version == 1,
                  let object = try? await store.get(name), let checked = try? Keyring.decode(object), checked.id.hex == parsed.id,
                  checked.payload.vault == parts[0], Keyring.isValidFirst(checked) else { continue }
            if let existing = result[parts[0]], existing.id.hex < checked.id.hex { continue }
            result[parts[0]] = checked
        }
        return result
    }

    /// Whether this iCloud account already has a vault, so this device should
    /// join it.
    public func vaultExists() async throws -> Bool { try await !vaults().isEmpty }

    /// Sets up the first device, with the library folder as it is. Call only
    /// once the person has confirmed that they saved the code, because this
    /// is where uploading begins. Writes the first snapshot and reads it back.
    public func start(savedCode code: RecoveryCode) async throws {
        guard phase != .on else { return }
        guard try await !vaultExists() else { throw SyncError.alreadySetUp }
        try becomeNewDevice(keepingLibrary: true)
        let keys = try PrivateKeys.generate(enclave: usesEnclave)
        let created = try Keyring.create(device: device, keys: keys, details: details, recovery: code.keys(), now: now)
        state.vault = created.vault
        try await objects.create(created.name, created.object)
        try adopt(created, root: created.object, keys: keys)
        state.setUpAt = now
        state.recoverySavedAt = now
        try save()
        var report = SyncReport()
        try scanLibrary(&report)
        try await writeSnapshot(&report)
    }

    /// Follows `keyring` from now on, trusting `root` and every version
    /// between them, and acknowledges it.
    func adopt(_ keyring: Keyring, root: Data, keys: PrivateKeys) throws {
        try secrets.write(Self.keyName(device), keys.serialize())
        self.keys = keys
        state.removed = false
        state.vault = keyring.vault
        state.keyring = keyring.object
        state.root = root
        state.chain[keyring.version] = keyring.id.hex
        self.keyring = keyring
        try acknowledge(keyring)
        try save()
    }

    /// Puts this device's acknowledgment of `keyring` in the outbox, once.
    func acknowledge(_ keyring: Keyring) throws {
        guard state.acks[device]?.contains(keyring.id.hex) != true else { return }
        try enqueue("ack/\(device)/\(keyring.id.hex)", body: body(AckBody(version: keyring.version, id: keyring.id)))
        state.acks[device, default: []].insert(keyring.id.hex)
    }

    /// Takes a new device ID and forgets everything tied to a vault, so this
    /// device never writes a log number or an Automerge change twice. Without
    /// `keepingLibrary`, the library's files are first copied to a backup and
    /// removed, because joining brings the vault's. `carried` are library
    /// files whose contents go out as edits once this device is in a vault.
    func becomeNewDevice(keepingLibrary: Bool, carried: [String] = []) throws {
        let old = device
        if !keepingLibrary { try setLibraryAside() }
        state = SyncState(device: UUID().uuidString.lowercased())
        state.carried = carried
        documents = [:]
        keyring = nil
        keys = nil
        joining = nil
        try folder.clear()
        try save()
        try? secrets.remove(Self.keyName(old))
    }

    private func setLibraryAside() throws {
        let libraryFolder = LibraryFolder(root: library, files: files)
        let paths = try libraryPaths()
        guard !paths.isEmpty else { return }
        _ = try libraryFolder.backup(paths: paths, label: "before-sync", date: now)
        for path in paths { try files.removeItem(at: library.appendingPathComponent(path)) }
    }

    /// Library files with edits that haven't gone into a log: changed on
    /// disk since this device last read them, or changed in their document
    /// since it last sent them.
    func unsentPaths() throws -> [String] {
        var paths = Set<String>()
        for path in try libraryPaths() {
            let data = try? files.readData(at: library.appendingPathComponent(path))
            if data?.sha256 != state.fileHashes[path] { paths.insert(path) }
        }
        for path in state.fileHashes.keys where !files.fileExists(at: library.appendingPathComponent(path)) { paths.insert(path) }
        for path in state.documents {
            if let document = try document(path), document.heads.raw() != state.published[path] { paths.insert(path) }
        }
        return paths.sorted()
    }

    static func nonce() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }

    // MARK: Adding a device

    /// On the new device: starts joining with the code the other device
    /// shows. The library on this device is replaced by the vault's, after a
    /// copy of its files goes to a backup. With `carryingEdits`, as when
    /// another of the person's devices set up a vault at the same moment as
    /// this one, the files stay and go into the vault as this device's edits.
    /// Then call ``continueJoining(with:)`` until it returns `joined`.
    public func requestToJoin(with code: PairingCode, carryingEdits: Bool = false) async throws {
        let carried = carryingEdits ? try libraryPaths() : []
        try becomeNewDevice(keepingLibrary: carryingEdits, carried: carried)
        let keys = try PrivateKeys.generate(enclave: usesEnclave)
        try secrets.write(Self.keyName(device), keys.serialize())
        self.keys = keys
        let request = try Wire.encode(PairRequest(
            device: .init(id: device, keys: keys.publicKeys, addedAt: now), details: details, nonce: Self.nonce()))
        let commit = try Wire.encode(PairCommit(hash: Data(SHA256.hash(data: request))))
        do { try await store.create(code.name("commit"), code.protect(commit, as: "commit")) } catch ObjectStoreError.alreadyExists {
            throw SyncError.codeExpired
        }
        joining = Joining(code: code, request: request)
    }

    /// On the new device: sends the request once the other device's offer
    /// is there, and finishes once it approved this one. Shows the
    /// confirmation number in between.
    public func continueJoining(with code: PairingCode) async throws -> JoinProgress {
        guard var joining, joining.code == code, let keys else { throw SyncError.notSetUp }
        if joining.offer == nil {
            guard let offer = try await read(code, "offer") else { return .waiting }
            guard let decoded = try? Wire.decode(PairOffer.self, from: offer), Keyring.isDeviceID(decoded.vault),
                  decoded.keyring.count == 32 else { throw SyncError.untrusted("offer") }
            try await store.create(code.name("request"), code.protect(joining.request, as: "request"))
            joining.offer = offer
            self.joining = joining
        }
        guard let offerBytes = joining.offer, let offer = try? Wire.decode(PairOffer.self, from: offerBytes) else {
            throw SyncError.untrusted("offer")
        }
        let number = confirmationNumber(offer: offerBytes, request: joining.request)
        guard let replyBytes = try await read(code, "reply") else { return .confirm(number) }
        guard let reply = try? Wire.decode(PairReply.self, from: replyBytes), reply.requester == keys.publicKeys else {
            throw SyncError.untrusted("reply")
        }
        // The reply's version must be in the offer's vault and descend from
        // the offer's version, which the confirmation number covers.
        let vault = VaultStore(base: store, vault: offer.vault)
        let top = try Keyring.decode(await vault.get(Keyring.name(reply.version, reply.id)))
        guard top.id == reply.id, top.version == reply.version, top.payload.vault == offer.vault else { throw SyncError.untrusted("reply") }
        var checked = top
        while checked.id != offer.keyring {
            guard checked.version > 1 else { throw SyncError.untrusted("reply") }
            let parent = try Keyring.decode(await vault.get(Keyring.name(checked.version - 1, checked.payload.parent)))
            guard parent.id == checked.payload.parent, Keyring.isValidChild(checked, of: parent) else { throw SyncError.untrusted("reply") }
            checked = parent
        }
        // Trust the version before the offer's too, so that a sibling that
        // wins over the offer's version can still be followed.
        var root = checked
        if checked.version > 1, let object = try? await vault.get(Keyring.name(checked.version - 1, checked.payload.parent)),
           let parent = try? Keyring.decode(object), parent.id == checked.payload.parent, Keyring.isValidChild(checked, of: parent) {
            root = parent
        }
        let carried = Set(state.carried)
        try adopt(Keyring.open(top, reader: device, keys: keys), root: root.object, keys: keys)
        // Files kept on this device that aren't carried edits are replaced
        // by the vault's as they arrive.
        for path in try libraryPaths() where !carried.contains(path) {
            state.fileHashes[path] = try? files.readData(at: library.appendingPathComponent(path)).sha256
        }
        try save()
        self.joining = nil
        try? await store.delete(code.name("reply"))
        return .joined
    }

    /// A pairing message, opened with the code; nil while it isn't there.
    private func read(_ code: PairingCode, _ purpose: String) async throws -> Data? {
        let name = code.name(purpose)
        guard try await store.list(name).contains(name) else { return nil }
        let sealed: Data
        do { sealed = try await store.get(name) } catch ObjectStoreError.notFound { return nil }
        do { return try code.open(sealed, as: purpose) } catch { throw SyncError.untrusted(purpose) }
    }

    /// On a device already in use, while it shows a code: answers the new
    /// device's commitment with an offer, then returns its request once it
    /// arrives, for the person to compare the numbers and approve it.
    public func joinRequest(for code: PairingCode, offeredAt: Date) async throws -> JoinRequest? {
        guard now.timeIntervalSince(offeredAt) < PairingCode.lifetime else {
            try? await cancelOffer(code)
            throw SyncError.codeExpired
        }
        guard let keyring else { throw SyncError.notSetUp }
        guard let commitBytes = try await read(code, "commit") else { return nil }
        guard let commit = try? Wire.decode(PairCommit.self, from: commitBytes) else { throw SyncError.untrusted("commit") }
        guard let offering = offers[code.place] else {
            let offer = try Wire.encode(PairOffer(vault: keyring.vault, keyring: keyring.id, nonce: Self.nonce()))
            try await store.create(code.name("offer"), code.protect(offer, as: "offer"))
            offers[code.place] = Offering(commit: commitBytes, offer: offer)
            return nil
        }
        guard offering.commit == commitBytes else {
            try? await cancelOffer(code)
            throw SyncError.untrusted("commit")
        }
        guard let requestBytes = try await read(code, "request") else { return nil }
        guard Data(SHA256.hash(data: requestBytes)) == commit.hash, let request = try? Wire.decode(PairRequest.self, from: requestBytes),
              Keyring.isDeviceID(request.device.id), !keyring.isCurrent(request.device.id),
              !keyring.removed.contains(where: { $0.id == request.device.id }) else {
            try? await cancelOffer(code)
            throw SyncError.untrusted("request")
        }
        return JoinRequest(name: request.details.name, kind: request.details.kind,
                           confirmation: confirmationNumber(offer: offering.offer, request: requestBytes),
                           device: request.device, bytes: requestBytes)
    }

    /// Call only after the person compared the confirmation numbers and
    /// approved the device by name.
    public func approve(_ request: JoinRequest, for code: PairingCode, offeredAt: Date) async throws {
        guard now.timeIntervalSince(offeredAt) < PairingCode.lifetime else { throw SyncError.codeExpired }
        guard try await read(code, "request") == request.bytes else {
            try? await cancelOffer(code)
            throw SyncError.untrusted("request")
        }
        var device = request.device
        device.addedAt = now
        try await writeKeyring(.add(device, .init(name: request.name, kind: request.kind)))
        guard let keyring else { throw SyncError.notSetUp }
        let reply = PairReply(version: keyring.version, id: keyring.id, requester: request.device.keys)
        try await store.create(code.name("reply"), code.protect(Wire.encode(reply), as: "reply"))
        for purpose in ["commit", "offer", "request"] { try? await store.delete(code.name(purpose)) }
        offers[code.place] = nil
        var report = SyncReport()
        try await upload(&report)
    }

    /// Makes a code useless, whether or not anyone used it.
    public func cancelOffer(_ code: PairingCode) async throws {
        offers[code.place] = nil
        for purpose in ["commit", "offer", "request", "reply"] { try await store.delete(code.name(purpose)) }
    }

    // MARK: Two vaults

    /// During the first day after setting up a vault, looks for another one
    /// that isn't closed: another of the person's devices may have set one
    /// up at the same moment (docs/SYNC.md, "Two vaults").
    func lookForOtherVaults(_ report: inout SyncReport) async throws {
        guard let setUpAt = state.setUpAt, now.timeIntervalSince(setUpAt) < 86400, let vault = state.vault,
              let mine = state.chain[1] else { return }
        var found: [(vault: String, id: String)] = []
        for (other, first) in try await vaults() where other != vault {
            let scoped = VaultStore(base: store, vault: other)
            let names = try await scoped.list(Keyring.prefix)
            let newest = names.compactMap { name in Keyring.parse(name).map { (name, $0.version) } }.max { $0.1 < $1.1 }
            if let newest, let object = try? await scoped.get(newest.0), (try? Keyring.decode(object))?.payload.closed == true { continue }
            found.append((other, first.id.hex))
        }
        guard let other = found.min(by: { $0.id < $1.id }) else { return }
        report.otherVault = OtherVault(vault: other.vault, wins: other.id < mine)
    }

    // MARK: Recovery

    struct Recovered {
        var vault: String
        var root: Keyring.Checked
        var chain: Chain
        var last: Keyring.Checked
    }

    /// The vault this code opens: the newest version it proves, which must
    /// have won, and the winning chain from there.
    private func recoveryChain(_ recovery: PrivateKeys) async throws -> Recovered {
        var best: (vault: String, anchor: Keyring.Checked)?
        for vault in try await vaults().keys.sorted() {
            let scoped = VaultStore(base: store, vault: vault)
            let names = try await scoped.list(Keyring.prefix).compactMap { name in Keyring.parse(name).map { (name, $0) } }
            // The store can't make up a version this code proves, and through
            // its parent ID it vouches for the ones before.
            for (name, parsed) in names.sorted(by: { $0.1.version > $1.1.version }) {
                if let best, best.anchor.version >= parsed.version { break }
                guard let checked = try? Keyring.decode(await scoped.get(name)), checked.id.hex == parsed.id,
                      checked.payload.vault == vault, checked.payload.recovery == recovery.publicKeys,
                      let proof = checked.signed.recoveryProof,
                      recovery.publicKeys.verify(proof, over: Keyring.message(checked.signed.payload)) else { continue }
                best = (vault, checked)
                break
            }
        }
        guard let best else { throw SyncError.wrongCode }
        let anchor = best.anchor
        let scoped = VaultStore(base: store, vault: best.vault)
        var root = anchor
        if anchor.version > 1 {
            root = try Keyring.decode(await scoped.get(Keyring.name(anchor.version - 1, anchor.payload.parent)))
            guard root.id == anchor.payload.parent, Keyring.isValidChild(anchor, of: root) else { throw SyncError.untrusted("keys") }
        }
        let nodes = try await descendants(of: root, in: scoped)
        let chain = try winners(from: root, nodes: nodes, finals: [])
        let followed = anchor.version == 1 ? [root] + chain.winners : chain.winners
        guard followed.first?.id == anchor.id, followed.allSatisfy({ $0.payload.recovery == recovery.publicKeys }),
              let last = followed.last else { throw SyncError.wrongCode }
        return Recovered(vault: best.vault, root: root, chain: chain, last: last)
    }

    /// Opens the vault without another device: reads everything, then adds
    /// this device and removes the others, which recovering means are lost,
    /// except those in `keeping`. Reopens a vault that a device closed. The
    /// library on this device is replaced by the vault's.
    public func recover(with code: RecoveryCode, keeping: Set<String> = []) async throws {
        let recovery = try code.keys()
        let found = try await recoveryChain(recovery)
        try becomeNewDevice(keepingLibrary: false)
        state.vault = found.vault
        var opened = try Keyring.open(found.last, reader: Keyring.recoveryID, keys: recovery)
        for loser in found.chain.losers {
            if let other = try? Keyring.open(loser, reader: Keyring.recoveryID, keys: recovery) { opened = opened.adding(readKeys: other.sealer.keys) }
        }
        // Read everything with the recovery key first.
        keyring = opened
        state.keyring = found.last.object
        state.root = found.root.object
        state.chain[found.root.version] = found.root.id.hex
        for winner in found.chain.winners { state.chain[winner.version] = winner.id.hex }
        var report = SyncReport()
        try await readSnapshots(&report)
        try await readLogs(&report)
        try writeArrived(&report)
        let keys = try PrivateKeys.generate(enclave: usesEnclave)
        let lastLogs = Dictionary(uniqueKeysWithValues: opened.devices.map { ($0.id, state.applied[$0.id] ?? 0) })
        let joined = try opened.child(signer: Keyring.recoveryID, keys: recovery, now: now, newKey: SymmetricKey(size: .bits256)) { payload, details in
            for old in payload.devices where !keeping.contains(old.id) {
                payload.removed.append(.init(id: old.id, keys: old.keys, lastLog: lastLogs[old.id] ?? 0))
                details[old.id] = nil
            }
            payload.devices = payload.devices.filter { keeping.contains($0.id) } + [.init(id: device, keys: keys.publicKeys, addedAt: now)]
            payload.roles = payload.roles.filter { keeping.contains($0.value) }
            payload.closed = nil
            details[device] = self.details
        }
        try await objects.create(joined.name, joined.object)
        try adopt(joined, root: found.root.object, keys: keys)
        state.recoverySavedAt = opened.createdAt
        // Everything read so far goes out again as this device's.
        state.published = [:]
        try save()
        try await writeSnapshot(&report)
    }

    /// Changes the recovery code, which needs the current one. The old code
    /// then opens only what was written before.
    public func changeRecoveryCode(from current: RecoveryCode, to new: RecoveryCode) async throws {
        guard let keyring else { throw SyncError.notSetUp }
        guard try keyring.payload.recovery == current.keys().publicKeys else { throw SyncError.wrongCode }
        try secrets.write("recovery-current", Data(current.text.utf8))
        try secrets.write("recovery-new", Data(new.text.utf8))
        try await writeKeyring(.recovery)
        state.recoverySavedAt = now
        try save()
    }

    // MARK: Devices

    public func devices() -> [SyncDevice] {
        guard let keyring else { return [] }
        return keyring.devices.map { entry in
            let details = keyring.details[entry.id]
            return SyncDevice(
                id: entry.id, name: details?.name ?? "Unnamed device", kind: details?.kind ?? "", isThisDevice: entry.id == device,
                addedAt: entry.addedAt, lastSynced: entry.id == device ? state.lastSynced : state.seen[entry.id]?.body.at)
        }.sorted { ($0.isThisDevice ? 0 : 1, $0.addedAt) < ($1.isThisDevice ? 0 : 1, $1.addedAt) }
    }

    /// Removes a device: it reads nothing written afterwards, and nothing it
    /// writes counts. Writes a snapshot that carries its edits up to where
    /// this device had read them.
    public func remove(_ id: String) async throws {
        guard id != device else { return }
        // Read as much as possible of what it wrote before drawing the line.
        _ = try await sync()
        try await writeKeyring(.remove([id: state.applied[id] ?? 0]))
        var report = SyncReport()
        try await writeSnapshot(&report)
    }

    // MARK: Keyring versions

    struct Chain {
        /// The winning versions after the root, in order.
        var winners: [Keyring.Checked] = []
        var losers: [Keyring.Checked] = []
        /// Siblings of a final version. They are ignored.
        var late: [String] = []
    }

    /// Every version in `store` that descends from `root` through valid
    /// children.
    func descendants(of root: Keyring.Checked, in store: any ObjectStore) async throws -> [Keyring.Checked] {
        let listed = try await store.list(Keyring.prefix).compactMap { name in Keyring.parse(name).map { (name: name, parsed: $0) } }
        let byVersion = Dictionary(grouping: listed) { $0.parsed.version }
        var known: [Data: Keyring.Checked] = [root.id: root]
        var result: [Keyring.Checked] = []
        var number = root.version + 1
        while let names = byVersion[number] {
            for (name, parsed) in names {
                let checked: Keyring.Checked
                let key = (store as? VaultStore).map { "\($0.vault)/\(name)" } ?? name
                if let cached = keyringCache[key] { checked = cached } else {
                    guard let object = try? await store.get(name), let decoded = try? Keyring.decode(object), decoded.id.hex == parsed.id else {
                        continue
                    }
                    keyringCache[key] = decoded
                    checked = decoded
                }
                guard let parent = known[checked.payload.parent], Keyring.isValidChild(checked, of: parent) else { continue }
                known[checked.id] = checked
                result.append(checked)
            }
            number += 1
        }
        return result
    }

    /// The winning versions from `root` on (docs/SYNC.md, "Forks"). A final
    /// version wins over its siblings, which are late.
    func winners(from root: Keyring.Checked, nodes: [Keyring.Checked], finals: Set<String>) throws -> Chain {
        let children = Dictionary(grouping: nodes) { $0.payload.parent }
        let final = Set(finals.compactMap { Data(hex: $0) })
        var chain = Chain()
        var parent = root
        while let siblings = children[parent.id], !siblings.isEmpty {
            let winner: Keyring.Checked
            switch Keyring.pick(siblings, parent: parent, final: final) {
            case .none: return chain
            case .stalemate: throw SyncError.keyringStalemate
            case .winner(let picked): winner = picked
            }
            if siblings.contains(where: { final.contains($0.id) }) {
                chain.late += siblings.filter { !final.contains($0.id) }.map(\.name)
            }
            chain.winners.append(winner)
            chain.losers += siblings.filter { $0.id != winner.id }
            parent = winner
        }
        return chain
    }

    /// The versions that are final (docs/SYNC.md, "Finality"): every device
    /// a version lists acknowledged it or a descendant, or a descendant is
    /// final.
    func finalVersions(root: Keyring.Checked, nodes: [Keyring.Checked]) -> Set<String> {
        let children = Dictionary(grouping: nodes) { $0.payload.parent }
        var acked: [Data: Set<String>] = [:]
        func ackedBelow(_ node: Keyring.Checked) -> Set<String> {
            if let known = acked[node.id] { return known }
            var devices = Set(state.acks.filter { $0.value.contains(node.id.hex) }.keys)
            for child in children[node.id] ?? [] { devices.formUnion(ackedBelow(child)) }
            acked[node.id] = devices
            return devices
        }
        var finals: Set<String> = []
        func mark(_ node: Keyring.Checked) -> Bool {
            var isFinal = state.finals.contains(node.id.hex)
            for child in children[node.id] ?? [] where mark(child) { isFinal = true }
            if !isFinal { isFinal = Set(node.payload.devices.map(\.id)).isSubset(of: ackedBelow(node)) }
            if isFinal { finals.insert(node.id.hex) }
            return isFinal
        }
        _ = mark(root)
        return finals
    }

    /// Opens the acknowledgments of the versions in `nodes` that this device
    /// hasn't checked yet. Each counts only when signed by a device that
    /// the version it names lists.
    func readAcks(_ nodes: [Keyring.Checked], _ report: inout SyncReport) async throws {
        guard var keyring, let keys else { return }
        // An acknowledgment is sealed under the key of the version its
        // writer follows, which may be newer than this device's.
        for node in nodes {
            if let opened = try? Keyring.open(node, reader: device, keys: keys) { keyring = keyring.adding(readKeys: opened.sealer.keys) }
        }
        let byID = Dictionary(nodes.map { ($0.id.hex, $0) }) { first, _ in first }
        for name in try await objects.list("ack/") {
            let parts = name.split(separator: "/").map(String.init)
            guard parts.count == 3, let node = byID[parts[2]], state.acks[parts[1]]?.contains(parts[2]) != true,
                  let signer = node.payload.devices.first(where: { $0.id == parts[1] }) else { continue }
            do {
                // One that can't be opened yet waits: it may be sealed under a
                // key this device doesn't have yet.
                guard let opened = try? keyring.sealer.open(await objects.get(name), name: name) else { continue }
                let envelope = try Wire.decode(Envelope.self, from: opened)
                guard envelope.signer == signer.id,
                      signer.keys.verify(envelope.signatures, over: Envelope.message(name: name, keyring: envelope.keyring, body: envelope.body)),
                      let ack = try? Wire.decode(AckBody.self, from: Wire.decompress(envelope.body, limit: 1_000_000)),
                      ack.id == node.id, ack.version == node.version else {
                    report.rejected.append(name)
                    continue
                }
                state.acks[signer.id, default: []].insert(node.id.hex)
            } catch {
                if !report.rejected.contains(name) { report.rejected.append(name) }
            }
        }
    }

    /// Follows the winning versions from the root, acknowledges the one it
    /// follows, and writes its pending change again if its version lost.
    func readKeyring(_ report: inout SyncReport) async throws {
        guard let current = keyring, let keys, let rootObject = state.root else { throw SyncError.notSetUp }
        let root = try Keyring.decode(rootObject)
        let listed = try await objects.list(Keyring.prefix)
        guard (listed.compactMap { Keyring.parse($0)?.version }.max() ?? 0) >= current.version else { throw SyncError.wentBackwards("keys") }
        // The version this device follows is gone from the listing.
        if current.version > root.version, !listed.contains(current.name) { throw SyncError.wentBackwards("keys") }
        let nodes = try await descendants(of: root, in: objects)
        try await readAcks(nodes + [root], &report)
        state.finals.formUnion(finalVersions(root: root, nodes: nodes))
        let chain = try winners(from: root, nodes: nodes, finals: state.finals)
        report.lateVersions += chain.late
        let last = chain.winners.last ?? root
        if last.payload.format > SyncFormat.version { throw SyncError.needsNewerApp }
        var readKeys = current.sealer.keys
        for loser in chain.losers {
            guard let opened = try? Keyring.open(loser, reader: device, keys: keys) else { continue }
            readKeys.merge(opened.sealer.keys) { first, _ in first }
            if !state.readKeyrings.contains(loser.object) { state.readKeyrings.append(loser.object) }
        }
        for winner in chain.winners { state.chain[winner.version] = winner.id.hex }
        // A device never leaves a final version.
        if let newestFinal = chain.winners.last(where: { state.finals.contains($0.id.hex) }) { state.root = newestFinal.object }
        if last.id != current.id {
            do {
                let opened = try Keyring.open(last, reader: device, keys: keys)
                state.keyring = last.object
                keyring = opened.adding(readKeys: readKeys)
                try acknowledge(opened)
                if state.followedClosed, !last.isClosed {
                    // The vault reopened: everything goes out again, to fill
                    // the store.
                    state.published = [:]
                }
            } catch SyncError.removed {
                state.removed = true
                try save()
                throw SyncError.removed
            } catch SyncError.notSetUp {
                // Not in the winning version yet: the device that added this
                // one writes its change again on top. Keep reading with what
                // this device has.
                keyring = current.adding(readKeys: readKeys)
            }
        } else {
            keyring = current.adding(readKeys: readKeys)
        }
        state.followedClosed = last.isClosed
        try save()
        if last.isClosed { throw SyncError.closed }
        try await settlePending(chain)
    }

    /// Clears this device's pending change once its version is final, or
    /// writes the change again on top of the winner when it lost.
    private func settlePending(_ chain: Chain) async throws {
        guard let pending = state.pending, let written = Keyring.parse(pending.name) else { return }
        if state.chain[written.version] == written.id {
            guard state.finals.contains(written.id) else { return }
            state.pending = nil
            switch pending.change {
            case .recovery:
                try? secrets.remove("recovery-current")
                try? secrets.remove("recovery-new")
            case let .replace(old, _, _):
                try? secrets.remove(Self.keyName(old))
            case .add, .remove:
                break
            }
            try save()
        } else if state.chain[written.version] != nil, let keys {
            let lost = chain.losers.first { $0.id.hex == written.id }
            let losingKey = lost.flatMap { try? Keyring.open($0, reader: device, keys: keys) }.flatMap { try? $0.sealer.currentKey }
            try await writeKeyring(pending.change, again: true, losingKey: losingKey)
        }
    }

    /// Writes a keyring version with `change` on top of the winning version,
    /// and keeps it pending until it is final. A change written again after
    /// losing always gets a new vault key, with the losing one in `earlier`.
    func writeKeyring(_ change: PendingChange, again: Bool = false, losingKey: SymmetricKey? = nil) async throws {
        guard let ring = keyring, let keys else { throw SyncError.notSetUp }
        let newKey = change.needsNewKey || again ? SymmetricKey(size: .bits256) : nil
        let earlier = losingKey.map { [$0] } ?? []
        let next: Keyring?
        switch change {
        case let .add(added, addedDetails):
            next = ring.isCurrent(added.id) || ring.removed.contains(where: { $0.id == added.id }) ? nil
                : try ring.child(signer: device, keys: keys, now: now, newKey: newKey, earlierKeys: earlier) { payload, details in
                    payload.devices.append(added)
                    payload.vaultKeys.removeAll { $0.recipient == added.id }
                    details[added.id] = addedDetails
                }
        case let .remove(lastLogs):
            let ids = lastLogs.keys.filter { ring.isCurrent($0) }
            next = ids.isEmpty ? nil : try ring.child(signer: device, keys: keys, now: now, newKey: newKey, earlierKeys: earlier) { payload, _ in
                for id in ids {
                    guard let removed = payload.devices.first(where: { $0.id == id }) else { continue }
                    payload.devices.removeAll { $0.id == id }
                    payload.removed.append(.init(id: id, keys: removed.keys, lastLog: lastLogs[id] ?? 0))
                    payload.roles = payload.roles.filter { $0.value != id }
                }
            }
        case let .replace(old, lastLog, new):
            // Signed with the old ID's keys, which wait in the Keychain until
            // the version is final.
            if ring.isCurrent(old), !ring.isCurrent(new.id), let stored = try secrets.read(Self.keyName(old)) {
                let oldKeys = try PrivateKeys(serialized: stored)
                next = try ring.child(signer: old, keys: oldKeys, now: now, newKey: newKey, earlierKeys: earlier) { payload, details in
                    guard let entry = payload.devices.first(where: { $0.id == old }) else { return }
                    payload.devices.removeAll { $0.id == old }
                    payload.removed.append(.init(id: old, keys: entry.keys, lastLog: lastLog))
                    payload.devices.append(new)
                    payload.roles = payload.roles.mapValues { $0 == old ? new.id : $0 }
                    details[new.id] = details[old]
                    details[old] = nil
                }
            } else {
                next = nil
            }
        case .recovery:
            guard let current = try secrets.read("recovery-current").flatMap({ String(data: $0, encoding: .utf8) }).flatMap(RecoveryCode.init),
                  let new = try secrets.read("recovery-new").flatMap({ String(data: $0, encoding: .utf8) }).flatMap(RecoveryCode.init) else {
                throw SyncError.wrongCode
            }
            let signing = try current.keys(), proof = try new.keys()
            next = ring.payload.recovery == proof.publicKeys ? nil
                : try ring.child(signer: Keyring.recoveryID, keys: signing, now: now, newKey: newKey, earlierKeys: earlier, proof: proof) { payload, _ in
                    payload.recovery = proof.publicKeys
                }
        }
        guard let next else {
            state.pending = nil
            try save()
            return
        }
        try await objects.create(next.name, next.object)
        state.keyring = next.object
        state.chain[next.version] = next.id.hex
        state.pending = PendingRecord(change: change, name: next.name)
        if let opened = try? Keyring.open(next.checked, reader: device, keys: keys) {
            keyring = opened.adding(readKeys: ring.sealer.keys)
            try acknowledge(opened)
        } else {
            keyring = next.adding(readKeys: ring.sealer.keys)
        }
        try save()
    }

    // MARK: Went back?

    /// Whether this device's state went back, for example to a backup: the
    /// store knows of a log of its own that it doesn't, or two of its own
    /// logs share a number.
    func wentBack() async throws -> Bool {
        let known = state.applied[device] ?? 0
        let own = try await objects.list("log/\(device)/").compactMap(Self.parseLog)
        if Dictionary(grouping: own, by: \.number).values.contains(where: { $0.count > 1 }) { return true }
        var highest = state.seen.values.compactMap { $0.body.applied[device] }.max() ?? 0
        highest = max(highest, state.snapshots.compactMap { $0.covers[device] }.max() ?? 0)
        // A read marker of this device's own that it doesn't remember writing.
        let ownMarkers = try await objects.list("seen/\(device)/").compactMap { Self.parseNumbered($0)?.number }
        if let newest = ownMarkers.max(), newest > state.seenNumber,
           let marker = try? await open(SeenBody.self, name: "seen/\(device)/\(newest)", writer: device) {
            highest = max(highest, marker.0.applied[device] ?? 0, known + 1)
        }
        if highest <= known {
            for log in own.filter({ $0.number > known }).sorted(by: { $0.number > $1.number }) {
                // Only a log that verifies as this device's counts.
                if (try? await open(LogBody.self, name: log.name, writer: device)) != nil {
                    highest = log.number
                    break
                }
            }
        }
        return highest > known
    }

    /// Starts over as a new device after this device's state went back
    /// (docs/SYNC.md, "Starting over as a new device"): reads everything
    /// again, replaces its old ID with a new one in the keyring, signed with
    /// its old keys, and sends the edits it hadn't sent as the new ID's.
    func startOver(_ report: inout SyncReport) async throws {
        guard keyring != nil, keys != nil else { throw SyncError.notSetUp }
        let old = device
        let own = try await objects.list("log/\(old)/").compactMap(Self.parseLog)
        let byNumber = Dictionary(grouping: own, by: \.number)
        let lastLog = byNumber.filter { $0.value.count > 1 }.keys.min().map { $0 - 1 } ?? byNumber.keys.max() ?? 0
        // 1. The files changed since its last log that counts: those not
        // sent yet, and those in its logs after that one.
        var paths = Set(try unsentPaths())
        for log in own where log.number > lastLog {
            guard let body = try? await open(LogBody.self, name: log.name, writer: old).0 else { continue }
            paths.formUnion(body.operations.compactMap { LibraryDocument.path(ofEntity: $0.entity) })
        }
        var carried: [String: Data?] = [:]
        for path in paths {
            let url = library.appendingPathComponent(path)
            carried[path] = files.fileExists(at: url) ? try? files.readData(at: url) : nil
        }
        // 2. Forget the documents and read everything again, the old ID's
        // logs too, under a new device ID.
        let newID = UUID().uuidString.lowercased()
        let newKeys = try PrivateKeys.generate(enclave: usesEnclave)
        try secrets.write(Self.keyName(newID), newKeys.serialize())
        let fileHashes = state.fileHashes
        state.device = newID
        state.applied = [:]
        state.published = [:]
        state.documents = []
        state.uploads = []
        state.snapshots = []
        state.seen = [:]
        state.seenNumber = 0
        state.lastSeen = nil
        state.pending = nil
        documents = [:]
        try folder.clear()
        try save()
        try await readSnapshots(&report)
        try await readLogs(&report, limits: [old: lastLog])
        // 3. Replace the old ID with the new one.
        keys = newKeys
        try await writeKeyring(.replace(old: old, lastLog: lastLog, new: .init(id: newID, keys: newKeys.publicKeys, addedAt: now)))
        guard keyring?.isCurrent(newID) == true else {
            // No longer in the vault: pair again, carrying the edits.
            try becomeNewDevice(keepingLibrary: true, carried: carried.keys.sorted())
            throw SyncError.notSetUp
        }
        // 4. The edits that hadn't gone out, as the new ID's.
        state.fileHashes = fileHashes
        for (path, data) in carried {
            let json = data.flatMap { try? CanonicalJSON.parse($0) }
            let document = try documentOrNew(path)
            try document.update(to: json, at: now)
            try store(document)
            state.fileHashes[path] = data?.sha256
            arrived.insert(path)
        }
        try save()
        try writeArrived(&report)
        try await writeSnapshot(&report)
    }

    /// `seen/<device>/<n>` read back as its parts.
    static func parseNumbered(_ name: String) -> (device: String, number: Int)? {
        let parts = name.split(separator: "/")
        guard parts.count == 3, let number = Int(parts[2]), number > 0 else { return nil }
        return (String(parts[1]), number)
    }

    /// `log/<device>/<n>/<random>` read back as its parts.
    static func parseLog(_ name: String) -> (name: String, device: String, number: Int)? {
        let parts = name.split(separator: "/")
        guard parts.count == 4, parts[0] == "log", let number = Int(parts[2]), number > 0, Keyring.isDeviceID(String(parts[3])) else {
            return nil
        }
        return (name, String(parts[1]), number)
    }
}

/// A keyring change this device wrote, and the name of the version it wrote.
struct PendingRecord: Codable, Sendable {
    var change: PendingChange
    var name: String
}
