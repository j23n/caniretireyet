import SwiftUI
import SyncKitUI

/// Settings, then *Sync* (docs/UI.md, "The Sync page"): SyncKit's shared page.
struct SyncPage: View {
    @Environment(EncryptedSyncStore.self) private var sync

    var body: some View {
        if sync.model.hasStarted {
            SyncView(model: sync.model)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Sync")
        }
    }
}

/// Offers sync, once the library has more than the first launch's rough amounts.
/// With sync on, it says when the storage it goes through is full (both are
/// SyncKit's `SyncOfferView`). It's nothing in a stack while there's nothing to
/// say.
struct SyncOffer: View {
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library

    var body: some View {
        if sync.model.isOn || library.folder != nil && library.library.openStartingEstimates.isEmpty {
            SyncOfferView(model: sync.model)
        }
    }
}

#Preview("Sync") {
    NavigationStack { SyncPage() }
        .previewEnvironment()
}
