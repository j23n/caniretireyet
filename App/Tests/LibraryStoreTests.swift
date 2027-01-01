import Foundation
import Model
import RecordStorage
import Storage
import Testing
@testable import CanIRetireYet

/// The library in its store on this device (docs/RECORDS.md).
@MainActor
struct LibraryStoreTests {
    /// A device's folder, with what an earlier version or a backup left there.
    @MainActor
    private struct Device {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("library-\(UUID().uuidString)", isDirectory: true)
        var home: LibraryHome { .apart(in: folder) }

        init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

        func open() async -> LibraryStore {
            let store = LibraryStore(home: home)
            await store.start()
            return store
        }

        func end() { try? FileManager.default.removeItem(at: folder) }
    }

    private static let checking = Account(id: "checking", name: "Checking", kind: .cash, currency: .eur, opened: "2026-01-01")

    private static func file(_ id: ImportID, _ date: CalendarDate, _ amount: Decimal) -> ImportRecord {
        ImportRecord(id: id, batch: "2026-02-01 batch", addedAt: 1, file: "\(id).csv",
                     covers: [CoveredDays(account: checking.id, first: "2026-01-02", last: "2026-01-31")],
                     lines: [BankLine(account: checking.id, date: date, id: BankLineID(rawValue: id.rawValue), amount: amount, text: "Shop",
                                      statementClass: .spending)])
    }

    @Test func aNewLibraryIsThereAfterTheAppStartsAgain() async throws {
        let device = try Device()
        defer { device.end() }
        let store = await device.open()
        #expect(store.phase == .needsSetup)
        #expect(throws: LibraryStoreError.notLoaded) { try store.update { $0.settings.taxResidence = "IT" } }
        var settings = LibrarySettings()
        settings.baseCurrency = "CHF"
        try await store.createLibrary(settings: settings)
        #expect(store.phase == .ready && store.baseCurrency == "CHF")
        try store.save(Self.checking)
        try await store.commit { $0.accounts["checking"]?.name = "Main" }
        #expect(store.lastSavedAt != nil && store.activity == .idle)
        let shown = store.library
        await store.close()

        let again = await device.open()
        #expect(again.phase == .ready)
        #expect(again.library == shown)
        #expect(again.library.accounts["checking"]?.name == "Main")
        await again.close()
    }

    @Test func addedFilesAndTheirOriginalsComeBackAndCanBeUndone() async throws {
        let device = try Device()
        defer { device.end() }
        let store = await device.open()
        try await store.createLibrary(settings: LibrarySettings())
        try await store.commit { $0.accounts["checking"] = Self.checking }
        let original = Data("Date;Amount".utf8)
        let added = try #require(try await store.updateRecords(files: ["a": original]) { $0.add([Self.file("a", "2026-01-10", -5)]) })
        #expect(store.library.lines(for: "checking").map(\.amount) == [-5])
        #expect(store.reading.library == store.library)
        #expect(try await store.originalFile(of: "a") == original)
        // An edit of the library is recorded with the files.
        let line = try #require(store.library.lines(for: "checking").first)
        try await store.commit { library in
            var line = line
            line.note = "Cake"
            library.upsert(line)
        }
        await store.close()

        let again = await device.open()
        #expect(try await again.originalFile(of: "a") == original)
        #expect(again.library.lines(for: "checking").map(\.note) == ["Cake"])
        try await again.undo(added)
        #expect(again.records.imports.isEmpty && again.library.lines(for: "checking").isEmpty)
        #expect(again.library.accounts["checking"] == Self.checking)
        #expect(try await again.updateRecords { _ in } == nil)
        await again.close()
    }

    @Test func anEarlierVersionsFolderMovesOverOnce() async throws {
        let device = try Device()
        defer { device.end() }
        let example = try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil))
        try FileManager.default.copyItem(at: example, to: device.home.formerLibrary)
        let before = try FileManager.default.subpathsOfDirectory(atPath: device.home.formerLibrary.path).sorted()
        let store = await device.open()
        #expect(store.phase == .ready && store.broughtBackFrom == nil)
        #expect(store.library.accounts == PreviewLibrary.library.accounts)
        #expect(store.valuator.total(on: "2026-09-30") { _ in true }.total == PreviewLibrary.valuator.total(on: "2026-09-30") { _ in true }.total)
        #expect(try FileManager.default.subpathsOfDirectory(atPath: device.home.formerLibrary.path).sorted() == before)
        try await store.deleteAccount("directa")
        await store.close()
        let again = await device.open()
        #expect(again.library.accounts["directa"] == nil)
        #expect(await again.backups().contains { $0.reason == "before deleting an account" })
        await again.close()
    }

    @Test func anEarlierVersionsFolderCanBeBroughtInByHand() async throws {
        let device = try Device()
        defer { device.end() }
        let store = await device.open()
        try await store.createLibrary(settings: LibrarySettings())
        #expect(store.formerLibrary == nil)
        try await store.commit { $0.accounts["checking"] = Self.checking }
        let example = try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil))
        let folder = device.folder.appendingPathComponent("Copy"), before = store.library
        await #expect(throws: LibraryStoreError.noLibraryThere) { try await store.bringIn(folder: device.folder) }
        try FileManager.default.copyItem(at: example, to: folder)

        // What came out different is said first, and nothing is replaced.
        let account = folder.appendingPathComponent("accounts/directa.json"), whole = try Data(contentsOf: account)
        try Data("{".utf8).write(to: account)
        #expect(try await store.bringIn(folder: folder).contains(.unreadable(["accounts/directa.json"])))
        #expect(store.library == before)

        try whole.write(to: account)
        #expect(try await store.bringIn(folder: folder).isEmpty)
        #expect(store.library.accounts == PreviewLibrary.library.accounts)
        #expect(await store.backups().first?.reason == "before bringing in files")
        await store.close()
    }

    /// A file that can't be read stops the conversion until the person says
    /// to go on.
    @Test func whatDidntMoveOverIsAskedAbout() async throws {
        let device = try Device()
        defer { device.end() }
        let example = try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil)), old = device.home.formerLibrary
        try FileManager.default.copyItem(at: example, to: old)
        try Data("{".utf8).write(to: old.appendingPathComponent("accounts/directa.json"))
        let store = await device.open()
        guard case .differs(let differences) = store.phase else { return #expect(Bool(false), "\(store.phase)") }
        #expect(differences.contains(.unreadable(["accounts/directa.json"])))
        #expect(ConversionWords().line(.unreadable(["a.json"])) == "Files that can’t be read: a.json")
        #expect(!store.canEdit)
        await store.acceptConversion()
        #expect(store.phase == .ready && store.library.accounts["conto-fineco"] != nil)
        await store.close()
    }

    /// The store isn't in a device's backup, and its key never leaves the
    /// device.
    @Test func theLibraryComesBackFromABackup() async throws {
        let device = try Device()
        defer { device.end() }
        let store = await device.open()
        try await store.createLibrary(settings: LibrarySettings())
        try await store.commit { $0.accounts["checking"] = Self.checking }
        let shown = store.library
        await store.close()
        try FileManager.default.removeItem(at: device.home.storeFolder)
        let restored = await device.open()
        #expect(restored.phase == .ready && restored.library == shown)
        #expect(restored.broughtBackFrom == .today())
        await restored.close()

        // Its key is gone: it's only brought back when the person says so.
        try FileManager.default.removeItem(at: device.folder.appendingPathComponent("Keys"))
        let lost = await device.open()
        #expect(lost.isStoreLost)
        if case .failed = lost.phase {} else { #expect(Bool(false), "\(lost.phase)") }
        await lost.startAgainFromBackup()
        #expect(lost.phase == .ready && lost.library == shown)
        await lost.close()
    }

    @Test func restoringABackupKeepsHowItWas() async throws {
        let device = try Device()
        defer { device.end() }
        let store = await device.open()
        try await store.createLibrary(settings: LibrarySettings())
        try await store.commit { $0.accounts["checking"] = Self.checking }
        await store.backUp()
        let backup = try #require(await store.backups().first)
        let copy = device.folder.appendingPathComponent("copy.json")
        try FileManager.default.copyItem(at: backup.url, to: copy)
        try await store.commit { $0.accounts["checking"] = nil }
        try await store.restore(from: copy)
        #expect(store.library.accounts["checking"] == Self.checking)
        #expect(await store.backups().first?.reason == "before restoring")
        try Data("{}".utf8).write(to: copy)
        await #expect(throws: (any Error).self) { try await store.restore(from: copy) }
        #expect(store.library.accounts["checking"] == Self.checking)
        await store.close()
    }

    @Test func aLibraryInMemoryWorksTheSame() async throws {
        let store = LibraryStore.inMemory(Library())
        let account = try #require(try await store.commit { $0.accounts["checking"] = Self.checking })
        try await store.updateRecords(files: ["a": Data([1])]) { $0.add([Self.file("a", "2026-01-10", -5)]) }
        #expect(store.library.lines(for: "checking").count == 1)
        #expect(try await store.originalFile(of: "a") == Data([1]))
        try await store.undo(account)
        #expect(store.library.accounts.isEmpty)
    }
}
