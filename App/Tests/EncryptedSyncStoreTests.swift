import CloudSync
import DeviceSync
import Foundation
import Testing
@testable import CanIRetireYet

/// The app's side of encrypted sync (docs/SYNC.md): what a store does
/// without iCloud, and edits on a library that another device syncs.
@MainActor
struct EncryptedSyncStoreTests {
    @Test func aStoreThatIsntEnabledNeverStarts() async throws {
        let defaults = try #require(UserDefaults(suiteName: "EncryptedSyncStoreTests"))
        let store = EncryptedSyncStore(library: .inMemory(PreviewLibrary.library), preferences: AppPreferences(defaults: defaults),
                                       isEnabled: false)
        await store.start()
        #expect(store.state == .unavailable)
        #expect(store.devices.isEmpty)
    }

    @Test func aLibraryThatHasntJoinedRefusesEdits() {
        let library = LibraryStore.inMemory(PreviewLibrary.library)
        #expect(library.canEdit)
        library.setSyncNotice(.joinNeeded)
        #expect(!library.canEdit)
        #expect(throws: LibraryStoreError.joinNeeded) { try library.update { _ in } }
        library.setSyncNotice(nil)
        #expect(library.canEdit)
    }

    /// Trying sync on one Mac (``SyncTrial``): the plain library in the
    /// folder moves, and its files stay as they were.
    @Test func aTrialSyncsThroughAFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("trial-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "trial-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let container = root.appendingPathComponent("iCloud", isDirectory: true)
        let documents = container.appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        let example = try #require(Bundle.main.url(forResource: "ExampleLibrary", withExtension: nil))
        try FileManager.default.copyItem(at: example, to: documents)
        let settings = try Data(contentsOf: documents.appendingPathComponent("library.json"))

        let trial = SyncTrial(container: container, profileFolder: root.appendingPathComponent("Mac", isDirectory: true))
        let locator = LibraryLocator(localFolder: root.appendingPathComponent("Mac/Library", isDirectory: true), usesICloud: false,
                                     container: container)
        let preferences = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
        let library = LibraryStore(locator: locator, preferences: preferences)
        let store = EncryptedSyncStore(library: library, preferences: preferences, locator: locator, trial: trial, isEnabled: true)
        await library.start()
        await store.start()
        #expect(store.setup == .saveRecoveryCode)
        #expect(store.lastError == nil)
        try await store.setUp(savedCode: RecoveryCode())
        #expect(store.state == .on)
        #expect(library.location?.kind == .local)
        #expect(await locator.containsSyncedLibrary())
        #expect(try Data(contentsOf: documents.appendingPathComponent("library.json")) == settings)
        library.close()
    }

    @Test func syncErrorsAreWordedForPeople() {
        #expect(EncryptedSyncStore.describe(EncryptedSyncError.invalidCode).contains("code"))
        #expect(EncryptedSyncStore.describe(EncryptedLibraryError.unreadableFiles(["library.json"])).contains("library.json"))
        #expect(EncryptedSyncStore.describe(SyncError.inUse).contains("Another copy"))
    }
}
