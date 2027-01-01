import Foundation
import Model
import Observation
import RecordStorage
import Tracker

/// The library in memory, and everything about keeping it in step with its
/// store on this device (docs/RECORDS.md).
///
/// - **Facts and what follows.** ``records`` is what's saved: the files that
///   were added and what the person said. ``reading``, and the ``library`` in
///   it, are worked out from them, again after every change.
/// - **Load.** ``start()`` opens the store. Without a library there, it brings
///   back the newest backup, or converts the folder in which an earlier
///   version kept it. Without those, ``phase`` is `.needsSetup` and the app
///   shows onboarding, which calls ``createLibrary(settings:)``.
/// - **Edit.** ``updateRecords(files:_:)`` changes the records. ``update(_:)``
///   and ``commit(_:)`` change ``library``, and what's different is recorded.
///   Either way memory changes first, and what changed is saved in the
///   background, one save at a time.
/// - **Sync.** ``takeOverStored()`` takes over what other devices changed.
@Observable @MainActor
final class LibraryStore {
    /// Where the store is in opening a library.
    enum Phase: Equatable, Sendable {
        /// Looking for the library.
        case starting
        /// There's no library yet: show onboarding.
        case needsSetup
        /// The library is loaded.
        case ready
        /// An earlier version's library came out different in the store, so it
        /// isn't used until the person says so (``acceptConversion()``).
        case differs([LibraryConversion.Difference])
        /// The library couldn't be read; the message says why.
        case failed(String)
    }

    /// What the store is doing.
    enum Activity: Equatable, Sendable {
        case idle
        case loading
        case saving
    }

    // MARK: State

    private(set) var phase: Phase = .starting
    /// What's saved. Change it with ``updateRecords(files:_:)``.
    private(set) var records = Records()
    /// What the records lead to: the library, and what's open in it. It
    /// follows an ``update(_:)`` a moment later.
    private(set) var reading = Records().reading()
    /// The whole library. Change it with ``update(_:)``.
    private(set) var library = Library()
    /// Goes up with every change to ``library``; cheap to compare.
    private(set) var revision = 0
    private(set) var activity: Activity = .idle
    /// When changes were last saved.
    private(set) var lastSavedAt: Date?
    /// When a change made on another device last arrived.
    private(set) var lastSyncedAt: Date?
    /// The last thing that went wrong with the library, for a banner.
    private(set) var lastError: String?
    /// The day of the backup that the library was brought back from as it
    /// opened, until ``dismissBroughtBack()``.
    private(set) var broughtBackFrom: CalendarDate?
    /// What a newer version of the app wrote and this one can't read
    /// (`RecordStore.unreadable`).
    private(set) var unreadable: Set<String> = []
    /// Whether the store can't ever be read again, so that
    /// ``startAgainFromBackup()`` is what's left.
    private(set) var isStoreLost = false
    /// Whether this device joined a library that hasn't arrived yet: edits are
    /// refused (``EncryptedSyncStore`` sets it).
    private(set) var isGettingLibrary = false
    /// Whether edits wait on this device until the person does what the Sync
    /// page says, for the banners (``EncryptedSyncStore`` sets it).
    private(set) var syncNeedsYou = false

    // MARK: Plumbing

    /// `nil` for a library in memory only.
    @ObservationIgnored let home: LibraryHome?
    /// The open store, for ``EncryptedSyncStore``.
    @ObservationIgnored private(set) var opened: LibraryHome.Opened?
    /// Hears each time a store was opened, before it's read.
    @ObservationIgnored var didOpenStore: (@MainActor (LibraryHome.Opened) async -> Void)?
    @ObservationIgnored private var opening: Task<Void, Never>?
    /// The last queued operation on the store. Each waits for the one before,
    /// so they reach the store in order.
    @ObservationIgnored private var tail: Task<Void, Never>?
    /// What was changed in memory and isn't in the store yet, in order.
    @ObservationIgnored private var unsaved: [RecordChanges] = []
    /// Goes up with every change to ``records``.
    @ObservationIgnored private var recordsRevision = 0
    /// Goes up with every change to ``reading``: the ``recordsRevision`` it is of.
    @ObservationIgnored private(set) var readRevision = 0
    @ObservationIgnored private var readingAgain: Task<Void, Never>?
    /// Whether something changed since the last backup.
    @ObservationIgnored private var needsBackup = false
    @ObservationIgnored private var nextBackup: Task<Void, Never>?
    /// The files that imports were read from, for a library in memory only.
    @ObservationIgnored private var filesInMemory: [ImportID: Data] = [:]
    @ObservationIgnored private let valuators = Memo<Int, Valuator>()
    @ObservationIgnored private let firstMoneyInOuts = Memo<Int, CalendarDate?>()
    @ObservationIgnored private let moneyInOutStarts = Memo<Int, CalendarDate?>()

    /// How long after a change its backup is written.
    private static let backupDelay = Duration.seconds(30)

    /// A store of the library in `home`.
    init(home: LibraryHome = .standard()) {
        self.home = home
    }

    private init(inMemory library: Library) {
        home = nil
        records = Records(converting: library)
        reading = records.reading()
        self.library = library
        phase = .ready
    }

    /// A store holding `library` in memory only, for previews and tests:
    /// edits change memory, and nothing is saved.
    static func inMemory(_ library: Library) -> LibraryStore { LibraryStore(inMemory: library) }

    /// A store without a library, for first launch's screen tests
    /// (``ScreenLaunch``): onboarding shows at once, and *Continue*
    /// creates one in `folder`.
    static func needingSetup(in folder: URL) -> LibraryStore {
        let store = LibraryStore(home: .apart(in: folder))
        store.phase = .needsSetup
        return store
    }

    /// What names the library on this device, for the plans' kept results;
    /// `nil` for one in memory.
    var folder: URL? { home?.formerLibrary }

    // MARK: Derived values

    /// A valuator over the current library, rebuilt only when it changes.
    var valuator: Valuator {
        valuators.value(for: revision) { Valuator(library: library) }
    }

    /// The date of the first value with money in and out, `nil` without
    /// one; looked up only when the library changes.
    var firstMoneyInOut: CalendarDate? {
        firstMoneyInOuts.value(for: revision) { library.allValuations.lazy.filter(\.hasMoneyInOut).map(\.date).min() }
    }

    /// Where money in and out starts as Look Back counts it: the date the
    /// first counted value is measured from (`PlanMoneyInOut.recordedSince`);
    /// `nil` without any recorded. Looked up only when the library changes.
    var moneyInOutRecordedSince: CalendarDate? {
        moneyInOutStarts.value(for: revision) {
            valuator.moneyInOutSeries(.years, through: asOfDate).recorded.measuredFrom
        }
    }

    /// Whether edits are possible.
    var canEdit: Bool { phase == .ready && !isGettingLibrary }

    func setSyncNeedsYou(_ needsYou: Bool) {
        guard needsYou != syncNeedsYou else { return }
        syncNeedsYou = needsYou
        LibraryLog.notice("Sync: \(needsYou ? "needs the person" : "nothing to say")")
    }

    func setGettingLibrary(_ isGetting: Bool) {
        if isGetting != isGettingLibrary { isGettingLibrary = isGetting }
    }

    /// Clears the error banner.
    func dismissError() { lastError = nil }

    /// Clears the note that the library came from a backup.
    func dismissBroughtBack() { broughtBackFrom = nil }

    /// Shows `message` where a failed save shows (``lastError``): something
    /// that went wrong with the library outside an edit, e.g. a check-in's
    /// answer that couldn't be recorded.
    func reportError(_ message: String) { lastError = message }

    // MARK: Opening

    /// Opens the library on this device (at launch, and for *Try Again*).
    /// Without one, ``phase`` becomes `.needsSetup`.
    func start() async { await open(accepting: false) }

    /// Uses an earlier version's library although it came out different.
    func acceptConversion() async {
        guard case .differs = phase else { return }
        await open(accepting: true)
    }

    /// Puts a store that can't be read aside and brings the library back from
    /// the newest backup.
    func startAgainFromBackup() async {
        guard isStoreLost, let home else { return }
        do { try home.setStoreAside() } catch { return fail(error) }
        await start()
    }

    private func open(accepting: Bool) async {
        if let opening { return await opening.value }
        guard let home, phase != .ready else { return }
        phase = .starting
        activity = .loading
        let task = Task {
            do { try await load(from: home, accepting: accepting) } catch { fail(error) }
            activity = .idle
        }
        opening = task
        await task.value
        opening = nil
    }

    private func load(from home: LibraryHome, accepting: Bool) async throws {
        let started = ContinuousClock.now
        let store = try await openedStore(in: home)
        try await store.load()
        if await !store.hasLibrary, await !store.isInVault {
            if let backup = await Self.newestReadable(home.backups) {
                try await store.replace(with: backup.records)
                broughtBackFrom = backup.date
                LibraryLog.notice("Opening: brought back from the backup of \(backup.date)")
            } else if LibraryConversion.isLibrary(home.formerLibrary) {
                let folder = home.formerLibrary
                let conversion = try await Task.detached(priority: .userInitiated) { try LibraryConversion(folder: folder) }.value
                LibraryLog.notice("Opening: converted an earlier version's library, \(conversion.differences.count) differences")
                guard conversion.differences.isEmpty || accepting else {
                    phase = .differs(conversion.differences)
                    return
                }
                try await store.replace(with: conversion.records)
            }
        }
        guard await store.hasLibrary else {
            LibraryLog.notice("Opening: no library on this device, so onboarding")
            phase = .needsSetup
            return
        }
        await show(store)
        LibraryLog.notice("Opening: ready after \(LibraryLog.seconds(.now - started))")
    }

    private func openedStore(in home: LibraryHome) async throws -> RecordStore {
        if let opened { return opened.store }
        do {
            let new = try await home.open(deviceName: EncryptedSyncStore.deviceName, deviceKind: EncryptedSyncStore.deviceKind)
            opened = new
            isStoreLost = false
            await didOpenStore?(new)
            return new.store
        } catch {
            isStoreLost = error as? SyncError == .unreadableCopy
            throw error
        }
    }

    /// The newest backup of a day that can be read, or else one made before
    /// something.
    nonisolated private static func newestReadable(_ backups: RecordBackups) async -> (records: Records, date: CalendarDate)? {
        await Task.detached(priority: .userInitiated) {
            let all = backups.all()
            for backup in all.filter({ $0.reason == nil }) + all.filter({ $0.reason != nil }) {
                if let data = try? Data(contentsOf: backup.url), let records = try? RecordBackups.records(from: data) {
                    return (records, backup.date)
                }
            }
            return nil
        }.value
    }

    /// Shows what's in the store once all of it is worked out.
    private func show(_ store: RecordStore) async {
        setRecords(await store.records)
        unreadable = await store.unreadable
        await workedOut()
        phase = .ready
        backUpSoon()
    }

    /// Creates a new library on this device and opens it.
    func createLibrary(settings: LibrarySettings) async throws {
        guard let home, phase != .ready else { return }
        do {
            let store = try await openedStore(in: home)
            // Sync may have brought one meanwhile.
            if await !store.hasLibrary { try await store.replace(with: Records(settings: settings)) }
            await show(store)
        } catch {
            throw LibraryStoreError.openFailed(Self.describe(error))
        }
    }

    private func fail(_ error: any Error) {
        LibraryLog.error("Opening failed: \(Self.logged(error))")
        phase = .failed(Self.describe(error))
    }

    /// Waits until everything changed so far is saved.
    func waitForPendingWrites() async { await tail?.value }

    /// Saves what's left and lets go of the store, for a model the app is
    /// replacing (switching test profiles, ``AppSession``).
    func close() async {
        await opening?.value
        await backUp()
        nextBackup?.cancel()
        await waitForPendingWrites()
        await opened?.store.close()
        opened = nil
        phase = .starting
    }

    // MARK: Sync

    /// Takes over what other devices changed, which is in the store already.
    /// `opens` is whether a library that just arrived shows now.
    func takeOverStored(opens: Bool) async {
        guard let store = opened?.store else { return }
        if phase == .ready {
            await enqueue { [weak self] in
                guard let self else { return }
                if await self.takeStored(from: store) { self.lastSyncedAt = Date() }
            }.value
            await workedOut()
        } else if opens, await store.hasLibrary {
            await show(store)
        }
    }

    /// What's in the store, with what isn't saved yet. Call it in the queue.
    @discardableResult
    private func takeStored(from store: RecordStore) async -> Bool {
        var stored = await store.records
        unreadable = await store.unreadable
        for changes in unsaved { stored.apply(changes) }
        guard stored != records else { return false }
        setRecords(stored)
        needsBackup = true
        backUpSoon()
        return true
    }

    // MARK: Editing

    /// Changes the library: `edit` runs on a copy, which replaces
    /// ``library`` at once; what's different is recorded and saved in the
    /// background. Nothing happens if `edit` changes nothing.
    ///
    /// Throws ``LibraryStoreError/notLoaded`` before a library is open, and
    /// ``LibraryStoreError/busy`` while another device's arrives. A failed
    /// save shows in ``lastError``, and the edit is taken back.
    func update(_ edit: (inout Library) throws -> Void) throws {
        if let changes = try stage(edit) { save(changes) }
    }

    /// Like ``update(_:)``, and waits until the change is saved: throws
    /// ``LibraryStoreError/saveFailed(_:)`` if it isn't. Returns what changed,
    /// for ``undo(_:)``; `nil` when nothing did.
    @discardableResult
    func commit(_ edit: (inout Library) throws -> Void) async throws -> LibraryChange? {
        guard let changes = try stage(edit) else { return nil }
        try await saved(changes)
        return LibraryChange(records: changes)
    }

    /// Like ``commit(_:)``, with a backup of the whole library first, such as
    /// one from "before deleting an account". Nothing changes when it can't be
    /// written.
    @discardableResult
    func commit(backingUp reason: String, _ edit: (inout Library) throws -> Void) async throws -> LibraryChange? {
        try checkCanEdit()
        do { try await keepBackup(reason: reason) } catch { throw LibraryStoreError.saveFailed(Self.describe(error)) }
        return try await commit(edit)
    }

    /// Changes the records, and waits until the change is saved and
    /// ``reading`` and ``library`` follow. `files` are the originals of
    /// imports that the edit adds (``originalFile(of:)``). Returns what
    /// changed, for ``undo(_:)``; `nil` when nothing did.
    @discardableResult
    func updateRecords(files: [ImportID: Data] = [:], _ edit: (inout Records) throws -> Void) async throws -> LibraryChange? {
        try checkCanEdit()
        var next = records
        try edit(&next)
        let changes = RecordChanges(from: records, to: next)
        guard !changes.isEmpty || !files.isEmpty else { return nil }
        setRecords(next)
        if home == nil { filesInMemory.merge(files) { $1 } }
        try await saved(changes, files: files)
        await workedOut()
        return changes.isEmpty ? nil : LibraryChange(records: changes)
    }

    /// Takes a change back, except where something changed again since.
    func undo(_ change: LibraryChange) async throws {
        try await updateRecords { $0.undo(change.records) }
    }

    /// The file that an import was read from, `nil` when it has none. It's
    /// fetched when another device added it.
    func originalFile(of id: ImportID) async throws -> Data? {
        guard let store = opened?.store else { return filesInMemory[id] }
        await waitForPendingWrites()
        return try await store.originalFile(of: id)
    }

    private func checkCanEdit() throws {
        guard phase == .ready else { throw LibraryStoreError.notLoaded }
        guard !isGettingLibrary else { throw LibraryStoreError.busy }
    }

    /// Applies `edit` to a copy, makes it the library in memory and records
    /// what's different; `nil` when nothing is.
    private func stage(_ edit: (inout Library) throws -> Void) throws -> RecordChanges? {
        try checkCanEdit()
        var next = library
        try edit(&next)
        // What was spent from a wallet follows from its lines, the bank's and what was counted.
        next.countWallets()
        guard next != library else { return nil }
        var recorded = records
        recorded.record(next, over: library)
        let changes = RecordChanges(from: records, to: recorded)
        setLibrary(next)
        setRecords(recorded)
        return changes
    }

    // MARK: Saving

    /// Queues `operation` after the ones already queued.
    @discardableResult
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            await operation()
        }
        tail = task
        return task
    }

    /// Saves changes that are in memory already. The task has why it failed,
    /// or `nil` once they're saved.
    @discardableResult
    private func save(_ changes: RecordChanges, files: [ImportID: Data] = [:]) -> Task<String?, Never> {
        guard home != nil else { return Task { nil } }
        unsaved.append(changes)
        activity = .saving
        let result = Task<String?, Never> { @MainActor [previous = tail] in
            await previous?.value
            return await self.write(changes, files: files)
        }
        tail = Task { _ = await result.value }
        return result
    }

    private func write(_ changes: RecordChanges, files: [ImportID: Data]) async -> String? {
        defer { if unsaved.isEmpty { activity = .idle } }
        guard let store = opened?.store else {
            unsaved.removeFirst()
            return "The library was closed before the change was saved."
        }
        do {
            let isMerged = try await store.save(changes, files: files)
            unsaved.removeFirst()
            lastSavedAt = Date()
            lastError = nil
            needsBackup = true
            backUpSoon()
            if isMerged { await takeStored(from: store) }
            return nil
        } catch {
            unsaved.removeFirst()
            LibraryLog.error("Saving failed: \(Self.logged(error))")
            let message = Self.describe(error)
            lastError = "Couldn't save your changes. \(message)"
            await takeStored(from: store)
            return message
        }
    }

    /// Saves, and throws when that fails.
    private func saved(_ changes: RecordChanges, files: [ImportID: Data] = [:]) async throws {
        if let failure = await save(changes, files: files).value { throw LibraryStoreError.saveFailed(failure) }
    }

    // MARK: Working it out

    private func setLibrary(_ library: Library) {
        self.library = library
        revision += 1
    }

    /// Takes new records, and has ``reading`` and ``library`` follow.
    private func setRecords(_ new: Records) {
        records = new
        recordsRevision += 1
        if home == nil {
            // Without files, everything happens at once, as previews and tests expect.
            reading = new.reading()
            readRevision = recordsRevision
            return
        }
        guard readingAgain == nil else { return }
        readingAgain = Task { [weak self] in
            while let self, self.readRevision != self.recordsRevision { await self.read() }
            self?.readingAgain = nil
        }
    }

    private func read() async {
        let revision = recordsRevision, records = records, shown = library
        let (reading, isSame) = await Task.detached(priority: .userInitiated) {
            let reading = records.reading()
            return (reading, reading.library == shown)
        }.value
        // Changed meanwhile: the next turn has it all.
        guard revision == recordsRevision else { return }
        readRevision = revision
        self.reading = reading
        if !isSame { setLibrary(reading.library) }
    }

    /// Waits until ``library`` is what ``records`` lead to.
    private func workedOut() async {
        if home == nil {
            if library != reading.library { setLibrary(reading.library) }
            return
        }
        while let readingAgain { await readingAgain.value }
    }

    // MARK: Backups

    /// The backups on this device, newest first.
    func backups() async -> [RecordBackup] {
        guard let backups = home?.backups else { return [] }
        return await Task.detached { backups.all() }.value
    }

    /// Writes the day's backup, if anything changed since the last one.
    func backUp() async {
        guard needsBackup, phase == .ready else { return }
        do { try await keepBackup() } catch { LibraryLog.error("The backup failed: \(Self.logged(error))") }
    }

    private func backUpSoon() {
        needsBackup = true
        nextBackup?.cancel()
        nextBackup = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.backupDelay)) != nil else { return }
            await self?.backUp()
        }
    }

    /// Writes a backup of the library as it is now: the day's, or with a
    /// `reason`, such as "before syncing", one of its own.
    func keepBackup(reason: String? = nil) async throws {
        guard let backups = home?.backups else { return }
        let records = records
        if reason == nil { needsBackup = false }
        do {
            try await Task.detached(priority: .utility) { _ = try backups.write(records, on: .today(), reason: reason) }.value
        } catch {
            needsBackup = true
            throw error
        }
    }

    /// Puts the library back as it is in `file`, a backup or a copy of one,
    /// after a backup of how it is now.
    func restore(from file: URL) async throws {
        try checkCanEdit()
        let isOutside = file.startAccessingSecurityScopedResource()
        defer { if isOutside { file.stopAccessingSecurityScopedResource() } }
        let restored = try await Task.detached(priority: .userInitiated) {
            try RecordBackups.records(from: Data(contentsOf: file))
        }.value
        do { try await keepBackup(reason: "before restoring") } catch { throw LibraryStoreError.saveFailed(Self.describe(error)) }
        try await updateRecords { $0 = restored }
    }

    /// The folder an earlier version kept its library in on this device, if
    /// it's still there.
    var formerLibrary: URL? {
        guard let folder = home?.formerLibrary, LibraryConversion.isLibrary(folder) else { return nil }
        return folder
    }

    /// Replaces the library with the one in `folder`, which an earlier version
    /// of the app kept there, after a backup of how it is now. The folder isn't
    /// changed.
    ///
    /// - Returns: what came out different. Then nothing was replaced, unless
    ///   it's `accepting`.
    @discardableResult
    func bringIn(folder: URL, accepting: Bool = false) async throws -> [LibraryConversion.Difference] {
        try checkCanEdit()
        let isOutside = folder.startAccessingSecurityScopedResource()
        defer { if isOutside { folder.stopAccessingSecurityScopedResource() } }
        guard LibraryConversion.isLibrary(folder) else { throw LibraryStoreError.noLibraryThere }
        let conversion = try await Task.detached(priority: .userInitiated) { try LibraryConversion(folder: folder) }.value
        guard conversion.differences.isEmpty || accepting else { return conversion.differences }
        do { try await keepBackup(reason: "before bringing in files") } catch { throw LibraryStoreError.saveFailed(Self.describe(error)) }
        try await updateRecords { $0 = conversion.records }
        return conversion.differences
    }

    // MARK: Words

    /// An error for the log, without the person's data.
    static func logged(_ error: any Error) -> String {
        switch error {
        case is SyncError, is ObjectStoreError, is RecordStoreError: String(String(describing: error).prefix { $0 != "(" })
        default: "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case let error as LibraryStoreError: error.message
        case SyncError.unreadableCopy:
            "The key to your library isn't on this device anymore, so it can't be read."
        case SyncError.inUse: "Last Monday is open twice. Close the other one, then try again."
        case is DecodingError: "This isn't a backup that Last Monday can read."
        default: error.localizedDescription
        }
    }
}

/// What an edit changed, for ``LibraryStore/undo(_:)``.
struct LibraryChange: Hashable, Sendable {
    var records: RecordChanges
}

/// Why the library store refused or failed to do something.
enum LibraryStoreError: Error, Equatable, Sendable, LocalizedError {
    /// No library is open yet.
    case notLoaded
    /// The library couldn't be created.
    case openFailed(String)
    /// A change couldn't be saved, and was taken back.
    case saveFailed(String)
    /// Another device's library is arriving.
    case busy
    /// A folder that was picked has no library of an earlier version.
    case noLibraryThere

    var message: String {
        switch self {
        case .notLoaded: "The library isn't open yet."
        case .openFailed(let message): message
        case .saveFailed(let message): "Couldn't save your changes. \(message)"
        case .busy: "Your library is still arriving. Try again in a moment."
        case .noLibraryThere: "There's no library in this folder. Pick the one with library.json in it."
        }
    }

    var errorDescription: String? { message }
}
