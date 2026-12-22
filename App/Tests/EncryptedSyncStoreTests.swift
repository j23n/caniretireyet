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

    @Test func syncErrorsAreWordedForPeople() {
        #expect(EncryptedSyncStore.describe(EncryptedSyncError.invalidCode).contains("code"))
        #expect(EncryptedSyncStore.describe(EncryptedLibraryError.unreadableFiles(["library.json"])).contains("library.json"))
        #expect(EncryptedSyncStore.describe(SyncError.inUse).contains("Another copy"))
    }
}
