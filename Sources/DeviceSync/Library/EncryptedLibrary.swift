import Automerge
import Foundation
import Model
import Storage
import SyncKit

/// Keeps a library folder in step with the person's other devices, end-to-end
/// encrypted (docs/SYNC.md).
///
/// SyncKit's engine syncs one document per library file. This reads what
/// changed in the files into their documents and writes the files that other
/// devices changed, so the app goes on reading and saving a folder of JSON
/// files. Nothing goes up until the person sets sync up on this device with
/// ``start(savedCode:besidesOthers:)`` or ``moveFromICloudDrive(savedCode:)``,
/// or joins with another one.
public actor EncryptedLibrary {
    /// The bundle ID, which SyncKit's codes and keyring are tied to. Never
    /// change it.
    public static let appID = "com.j23n.caniretireyet"

    let engine: SyncEngine
    let library: URL
    let files: any FileAccessing
    let store: any ObjectStore
    let stateFolder: URL
    /// The library folder's base copies, and the plain library's.
    let copies: BaseCopies
    let plainCopies: BaseCopies
    let plain: PlainLibrary?
    let clock: @Sendable () -> Date
    /// How long another device's changes may take to arrive before the
    /// person hears about it.
    static let behindTooLong: TimeInterval = 3 * 24 * 60 * 60
    var state: LibraryState

    private var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    /// Whether joining was started since the app was.
    private var isEntering = false

    /// - Parameters:
    ///   - library: the library folder on this device.
    ///   - stateFolder: where sync keeps its own state, outside the library
    ///     and outside backups.
    ///   - store: where the sealed objects go.
    ///   - plain: the plain library in iCloud Drive that this device may move.
    public init(library: URL, stateFolder: URL, store: any ObjectStore, secrets: any SecretStore, deviceName: String, deviceKind: String,
                files: any FileAccessing = LocalFileAccess(), plain: PlainLibrary? = nil, usesEnclave: Bool = true,
                clock: @escaping @Sendable () -> Date = { Date() }) throws {
        self.library = library
        self.files = files
        self.store = store
        self.stateFolder = stateFolder
        self.plain = plain
        self.clock = clock
        copies = BaseCopies(folder: stateFolder.appendingPathComponent("library", isDirectory: true))
        plainCopies = BaseCopies(folder: stateFolder.appendingPathComponent("plain", isDirectory: true))
        func makeEngine() throws -> SyncEngine {
            try Self.prepare(stateFolder)
            return try SyncEngine(
                app: SyncApp(id: Self.appID, genesis: { LibraryDocument.genesis($0) }),
                folder: stateFolder.appendingPathComponent("engine", isDirectory: true), store: store, secrets: secrets,
                deviceName: deviceName, deviceKind: deviceKind, usesEnclave: usesEnclave, clock: clock)
        }
        do { engine = try makeEngine() } catch SyncError.unreadableCopy {
            // The key stayed on another Mac that this folder was copied from.
            // Nobody can read it, so this is a new device. The library's own
            // files aren't in it.
            try FileManager.default.removeItem(at: stateFolder)
            engine = try makeEngine()
        }
        let saved = Self.stateFile(stateFolder)
        state = FileManager.default.fileExists(atPath: saved.path)
            ? try PropertyListDecoder().decode(LibraryState.self, from: Data(contentsOf: saved)) : LibraryState()
    }

    /// Lets go of the state folder. Don't use this one afterwards.
    public func close() async { await engine.close() }

    private static func stateFile(_ folder: URL) -> URL { folder.appendingPathComponent("library.plist") }

    private static func prepare(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if canImport(Darwin)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var folder = folder
        try folder.setResourceValues(values)
        #endif
    }

    func save() throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(state).write(to: Self.stateFile(stateFolder), options: .atomic)
    }

    // MARK: What the app shows

    public var phase: SyncPhase { get async { await engine.phase } }
    public var lastSynced: Date? { get async { await engine.lastSynced } }
    public var recoveryCodeSavedAt: Date? { get async { await engine.recoveryCodeSavedAt } }
    public func devices() async -> [SyncDevice] { await engine.devices() }
    public func vaultExists() async throws -> Bool { try await engine.vaultExists() }
    /// Values two devices wrote at once, by file, with the devices' names.
    public func conflicts() async -> [SyncConflict] {
        var names: [String: String] = [:]
        var result = state.conflicts.sorted { $0.key < $1.key }.flatMap(\.value)
        for index in result.indices {
            for position in result[index].versions.indices {
                guard let writer = result[index].versions[position].writer else { continue }
                if names[writer] == nil { names[writer] = await engine.writer(writer)?.name }
                result[index].versions[position].device = names[writer]
            }
        }
        return result
    }

    /// Settles conflicts on every device, and writes the library's files that
    /// change with it. The next ``sync()`` sends it. Throws
    /// `SyncError.notReady` while this device doesn't have the library yet,
    /// and ``EncryptedLibraryError/answeredAlready(_:)``, with nothing settled,
    /// when one of the conflicts isn't as the person saw it any more.
    @discardableResult
    public func settle(_ answers: [SyncAnswer]) async throws -> LibrarySyncReport {
        try await exclusively {
            var report = LibrarySyncReport()
            guard await engine.phase == .on, !state.mustReplaceLibrary else { throw SyncError.notReady }
            // What the person changed since is newer than the conflicts.
            try await readEdits(&report)
            var late: [SyncAnswer] = []
            for answer in answers {
                guard let id = LibraryDocument.entity(answer.path) else { continue }
                let counts = try await engine.read(id) { answer.counts(in: LibraryDocument(path: answer.path, document: $0)) }
                if counts != true { late.append(answer) }
            }
            guard late.isEmpty else { throw EncryptedLibraryError.answeredAlready(late) }
            for answer in answers {
                guard let id = LibraryDocument.entity(answer.path) else { continue }
                state.unwritten.insert(answer.path)
                try save()
                try await engine.edit(id) { document in
                    let file = LibraryDocument(path: answer.path, document: document)
                    switch answer.choice {
                    case .value(let value): try file.settle(answer.location, to: value)
                    case .keep: try file.settleKept(answer.location)
                    case .delete: try file.settleDeleted(answer.location)
                    }
                }
            }
            try await writeArrived(&report)
            return report
        }
    }
    /// Whether another device changed the recovery code, so one saved
    /// earlier opens nothing new.
    public var recoveryCodeChanged: Bool { state.recoveryCodeChanged }

    public func acknowledgeRecoveryCodeChange() throws {
        state.recoveryCodeChanged = false
        try save()
    }

    // MARK: One at a time

    /// Runs `body` once nothing else that reads or writes the library's files
    /// is running.
    func exclusively<T: Sendable>(_ body: () async throws -> T) async throws -> T {
        if isBusy { await withCheckedContinuation { waiting.append($0) } } else { isBusy = true }
        defer { if waiting.isEmpty { isBusy = false } else { waiting.removeFirst().resume() } }
        return try await body()
    }

    // MARK: Setting up

    /// Sets up sync with the library on this device. Call only once the
    /// person has confirmed that they saved the code: this is where uploading
    /// begins.
    ///
    /// When there's no connection, sync is set up all the same, and the next
    /// ``sync()`` goes on.
    ///
    /// - Parameter besidesOthers: set up even if this iCloud account already
    ///   has a vault, such as when nobody can get into it any more.
    public func start(savedCode code: RecoveryCode, besidesOthers: Bool = false) async throws {
        try await exclusively { try await setUp(code, besidesOthers: besidesOthers) }
    }

    func setUp(_ code: RecoveryCode, besidesOthers: Bool) async throws {
        guard try libraryPaths(in: library, files).contains(LibraryFile.settings.path) else { throw EncryptedLibraryError.noLibrary }
        state.entering = nil
        state.mustReplaceLibrary = false
        state.unwritten = []
        state.conflicts = [:]
        state.recoveryCodeChanged = false
        state.isBesidesOthers = besidesOthers
        try save()
        // The library as it is counts, whatever was in sync here before.
        let paths = try libraryPaths(in: library, files)
        for id in try await engine.entities(kind: LibraryDocument.kind) where !paths.contains(id.name) { try await engine.delete(id) }
        try copies.clear()
        var report = LibrarySyncReport()
        try await readEdits(&report)
        // Other files that can't be read stay here, and go up once they're fixed.
        guard !report.unreadableFiles.contains(LibraryFile.settings.path) else {
            throw EncryptedLibraryError.unreadableFiles(report.unreadableFiles)
        }
        do { try await engine.start(savedCode: code, besidesOthers: besidesOthers) } catch {
            guard await engine.phase == .on else { throw error }
        }
    }

    // MARK: Joining and recovering

    /// Starts joining with the code the other device shows. Nothing on this
    /// device changes until it has joined. Then call
    /// ``continueJoining(with:)`` every few seconds until it returns `joined`,
    /// and ``sync()``.
    ///
    /// - Parameter keepingEdits: whether the library on this device goes into
    ///   the one in sync. Otherwise that one replaces it, and a copy of its
    ///   files goes to a backup.
    public func requestToJoin(with code: PairingCode, keepingEdits: Bool) async throws {
        try await exclusively {
            if keepingEdits {
                var report = LibrarySyncReport()
                try await readEdits(&report)
            }
            try await willEnter(keepingEdits: keepingEdits)
            try await engine.requestToJoin(with: code, keepingEdits: keepingEdits)
        }
    }

    public func continueJoining(with code: PairingCode) async throws -> JoinProgress { try await engine.continueJoining(with: code) }

    /// Call once the person says that the other device shows the same number.
    public func confirmJoining(with code: PairingCode) async throws { try await engine.confirmJoining(with: code) }

    public func cancelJoining() async throws {
        await engine.cancelJoining()
        isEntering = false
        try await exclusively { try await finishEntering() }
    }

    /// Opens the vault when no other device is left, and removes the others.
    /// What's in sync replaces the library on this device, except for edits
    /// that hadn't gone out of a device that was in it. A copy of the files
    /// goes to a backup.
    ///
    /// - Parameters:
    ///   - acceptingLosses: go on even if iCloud doesn't show everything the
    ///     other devices wrote (``SyncError/incomplete``).
    ///   - side: which devices to go on with, by ``KeyringSide/id``, when they
    ///     removed each other (``SyncError/keyringStalemate``) or iCloud lacks
    ///     a change to them (``SyncError/keyringIncomplete``).
    public func recover(with code: RecoveryCode, side: String? = nil, acceptingLosses: Bool = false) async throws -> LibrarySyncReport {
        try await exclusively {
            var report = LibrarySyncReport()
            let phase = await engine.phase
            if phase == .on || phase == .removed { try await readEdits(&report) }
            try await willEnter(keepingEdits: false)
            do { report.sync = try await engine.recover(with: code, keepingEdits: false, side: side, acceptingLosses: acceptingLosses) } catch {
                // It may have worked all the same.
                try await finishEntering()
                isEntering = false
                guard state.mustReplaceLibrary else { throw error }
            }
            try await finishEntering()
            isEntering = false
            try await writeArrived(&report)
            return report
        }
    }

    private func willEnter(keepingEdits: Bool) async throws {
        isEntering = true
        state.entering = .init(formerDevice: await ownID(), keepingEdits: keepingEdits)
        try save()
    }

    private func ownID() async -> String? { await engine.devices().first { $0.isThisDevice }?.id }

    /// Notes that this device got in, or that it didn't when nothing is going
    /// on any more.
    private func finishEntering() async throws {
        guard let entering = state.entering else { return }
        if let id = await ownID(), id != entering.formerDevice {
            state.mustReplaceLibrary = !entering.keepingEdits
            state.isBesidesOthers = false
            state.conflicts = [:]
            state.entering = nil
            isEntering = false
        } else if !isEntering { state.entering = nil } else { return }
        try save()
    }

    // MARK: Devices

    public func joinRequest(for code: PairingCode, offeredAt: Date) async throws -> JoinRequest? {
        try await engine.joinRequest(for: code, offeredAt: offeredAt)
    }

    public func approve(_ request: JoinRequest, for code: PairingCode, offeredAt: Date) async throws {
        try await engine.approve(request, for: code, offeredAt: offeredAt)
    }

    public func cancelOffer(_ code: PairingCode) async throws { try await engine.cancelOffer(code) }

    /// Removes a device. What syncing meanwhile brought is written to the
    /// library by the next ``sync()``.
    public func remove(_ id: String) async throws { _ = try await engine.remove(id) }

    /// Lets a device stay that another one removed (`SyncReport.heldFor`).
    /// This device sends its edits again.
    public func trust(_ id: String) async throws { try await engine.trust(id) }

    /// The lists of devices to pick from when recovering can't go on by itself.
    public func keyringSides(with code: RecoveryCode) async throws -> [KeyringSide] { try await engine.keyringSides(with: code) }

    /// Ends the dispute after the recovery code was changed on two devices at
    /// once, for the devices listed here.
    public func giveUpOtherSides() async throws { try await engine.giveUpOtherSides() }

    public func changeRecoveryCode(from current: RecoveryCode, to new: RecoveryCode) async throws {
        try await engine.changeRecoveryCode(from: current, to: new)
        try acknowledgeRecoveryCodeChange()
    }

    // MARK: Syncing

    /// Reads what changed in the library's files, sends it and fetches what
    /// other devices changed, and writes that to the files.
    @discardableResult
    public func sync() async throws -> LibrarySyncReport {
        try await exclusively {
            try await finishEntering()
            var report = LibrarySyncReport()
            if await engine.phase == .on, !state.mustReplaceLibrary {
                try await readEdits(&report)
                try await readPlainEdits(&report)
            }
            var failure: (any Error)?
            do { report.sync = try await engine.sync() } catch {
                failure = error
                // What came in before it failed.
                report.sync = try await engine.unhandledChanges()
            }
            try await writeArrived(&report)
            if state.isBesidesOthers { report.sync.otherVault = nil }
            if let failure { throw failure }
            try await noteBehind(&report)
            if state.plain == .moving, await engine.lastSynced != nil { try tellOthers() }
            return report
        }
    }

    /// The library files in a folder: `library.json` and the data files, not
    /// the README, backups or files the app doesn't know.
    func libraryPaths(in folder: URL, _ files: any FileAccessing) throws -> Set<String> {
        Set(try files.listFiles(in: folder).filter { LibraryDocument.entity($0) != nil })
    }

    func readEdits(_ report: inout LibrarySyncReport) async throws {
        try await readEdits(in: library, files, copies, writesBack: false, &report)
    }

    /// Brings what changed in a folder's files since their base copies into
    /// their documents.
    ///
    /// - Parameter writesBack: whether the library's files must follow.
    func readEdits(in folder: URL, _ files: any FileAccessing, _ copies: BaseCopies, writesBack: Bool,
                   _ report: inout LibrarySyncReport) async throws {
        let found = try libraryPaths(in: folder, files), known = try copies.paths()
        // Without its settings file the library isn't there, such as while
        // iCloud Drive hasn't listed it. That deletes nothing.
        guard found.contains(LibraryFile.settings.path) else {
            if !known.isEmpty { report.isLibraryMissing = report.isLibraryMissing || !writesBack }
            return
        }
        for path in found.union(known).sorted() {
            guard let id = LibraryDocument.entity(path) else { continue }
            var data: Data?
            if found.contains(path) {
                guard let read = try? files.readData(at: folder.appendingPathComponent(path)) else {
                    report.unreadableFiles.append(path)
                    continue
                }
                data = read
            }
            let base = try copies.base(path, found: data)
            guard data != base else { continue }
            var theirs: JSONValue?
            if let data {
                // A file that can't be read waits until it's fixed; loading
                // the library points it out.
                guard let json = try? CanonicalJSON.parse(data), case .object = json else {
                    report.unreadableFiles.append(path)
                    continue
                }
                theirs = try LibraryDocument.normalized(json, path: path)
            }
            let before = try LibraryDocument.normalized(base.flatMap { try? CanonicalJSON.parse($0) }, path: path)
            if writesBack, theirs != before {
                state.unwritten.insert(path)
                try save()
            }
            do { try await edit(id, from: before, to: theirs) } catch SyncError.tooLarge, SyncError.unsound {
                // Only this file waits, not everything after it.
                report.unreadableFiles.append(path)
                continue
            }
            // An edit settles the conflicts it writes over.
            if state.conflicts[path] != nil {
                state.conflicts[path] = try await conflicts(in: id)
                try save()
            }
            try copies.set(path, data)
        }
    }

    /// Makes the change from `base` to `theirs` in a file's document. A file
    /// that another device changed meanwhile isn't deleted.
    private func edit(_ id: EntityID, from base: JSONValue?, to theirs: JSONValue?) async throws {
        guard theirs != base else { return }
        let path = id.name
        let current = try await engine.read(id) { LibraryDocument(path: path, document: $0).json() } ?? nil
        guard let theirs else {
            if current != nil, current == base { try await engine.delete(id) }
            return
        }
        guard let merged = JSONMerge.merge(base: current == nil ? nil : base, theirs: theirs, current: current, shape: .of(path)) else { return }
        try await engine.edit(id) { document in
            try LibraryDocument(path: path, document: document).update(to: merged)
        }
    }

    /// Notes since when each device in `SyncReport.behind` is, and names
    /// those that stay there for days.
    private func noteBehind(_ report: inout LibrarySyncReport) async throws {
        let now = clock(), before = state.behindSince
        state.behindSince = Dictionary(uniqueKeysWithValues: report.sync.behind.map { ($0, before[$0] ?? now) })
        if state.behindSince != before { try save() }
        for (id, since) in state.behindSince where now.timeIntervalSince(since) > Self.behindTooLong {
            if let name = await engine.writer(id)?.name { report.missingFrom.insert(name) }
        }
    }

    /// Writes the files whose documents changed. A file edited since sync last
    /// read it waits for the next sync, which brings that edit in first.
    func writeArrived(_ report: inout LibrarySyncReport) async throws {
        state.unwritten.formUnion(report.sync.changed.filter { $0.kind == LibraryDocument.kind }.map(\.name))
        if report.sync.recoveryCodeChanged { state.recoveryCodeChanged = true }
        try save()
        try await engine.handled(report.sync)
        guard await engine.phase == .on else { return }
        if state.mustReplaceLibrary { try await replaceLibrary() }
        guard !state.mustReplaceLibrary else { return }

        try rememberLines()
        // Paths this version doesn't know wait for one that does.
        for path in state.unwritten.sorted() {
            guard let id = LibraryDocument.entity(path) else { continue }
            let url = library.appendingPathComponent(path)
            let found = files.fileExists(at: url) ? try files.readData(at: url) : nil
            guard try found == copies.base(path, found: found) else { continue }
            let json = try await engine.read(id) { LibraryDocument(path: path, document: $0).json() } ?? nil
            let wanted = json.map { CanonicalJSON.data(for: $0) }
            if wanted != found {
                try copies.willWrite(path, wanted)
                guard try files.replaceData(at: url, ifContentsAre: found, with: wanted) else { continue }
                try copies.set(path, wanted)
                report.changedPaths.insert(path)
            }
            state.conflicts[path] = try await conflicts(in: id)
            state.unwritten.remove(path)
        }
        try save()
        try countMergedLines(&report)
    }

    private func conflicts(in id: EntityID) async throws -> [SyncConflict]? {
        var found = try await engine.read(id) { LibraryDocument(path: id.name, document: $0).conflicts() } ?? []
        if let revival = try await revival(of: id) { found.insert(revival, at: 0) }
        return found.isEmpty ? nil : found
    }

    /// An account, a plan or an instrument that was deleted on one device and
    /// changed on another, so its file came back or stayed.
    private func revival(of id: EntityID) async throws -> SyncConflict? {
        switch LibraryFile(path: id.name) {
        case .account?, .plan?, .instrument?: break
        // The app deletes and makes the others itself.
        default: return nil
        }
        // A device that deleted a file and changed it later wanted it back.
        guard let revival = try await engine.revival(of: id), revival.deletedOn != revival.editedOn else { return nil }
        return SyncConflict(path: id.name, location: [], versions: [
            .init(value: .null, writtenAt: revival.deletedAt, writer: revival.deletedOn),
            .init(value: .null, writtenAt: revival.editedAt, writer: revival.editedOn),
        ], wasDeleted: true)
    }

    /// Gets the library's files ready to be replaced by what's in sync, after
    /// this device joined: copies them to a backup, and has them all written.
    private func replaceLibrary() async throws {
        let ids = try await engine.entities(kind: LibraryDocument.kind)
        // Never empty a library for a vault that doesn't show one yet.
        guard ids.contains(where: { $0.name == LibraryFile.settings.path }) else { return }
        let paths = try libraryPaths(in: library, files)
        if !paths.isEmpty {
            _ = try LibraryFolder(root: library, files: files).backup(paths: paths.sorted(), label: "before-sync", date: clock())
        }
        try copies.clear()
        for path in paths { try copies.set(path, files.readData(at: library.appendingPathComponent(path))) }
        state.unwritten.formUnion(paths)
        state.unwritten.formUnion(ids.map(\.name))
        state.mustReplaceLibrary = false
        try save()
    }
}

/// What one sync did to the library.
public struct LibrarySyncReport: Sendable, Equatable {
    /// Library files it wrote or deleted.
    public var changedPaths: Set<String> = []
    /// Files that couldn't be read or are too large, so their edits wait.
    public var unreadableFiles: [String] = []
    /// The library's folder has no `library.json` any more. Nothing it lacks
    /// was deleted on the other devices.
    public var isLibraryMissing = false
    /// The names of devices, also of removed ones, that wrote something which
    /// hasn't arrived here for days.
    public var missingFrom: Set<String> = []
    /// Library files that several devices together made too big to sync, so
    /// that each device may lack something another one added. Nothing is
    /// taken out of the file on any of them.
    public var tooLargeFiles: [String] { sync.tooLarge.filter { $0.kind == LibraryDocument.kind }.map(\.name).sorted() }
    /// What SyncKit says about the sync itself.
    public var sync = SyncReport()

    public init() {}
}

public enum EncryptedLibraryError: Error, Equatable, Sendable {
    /// There's no library to set sync up with.
    case noLibrary
    /// Files that must be fixed first.
    case unreadableFiles([String])
    /// Another device settled a conflict, or its value changed, before these
    /// answers.
    case answeredAlready([SyncAnswer])
}
