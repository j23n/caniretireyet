import DeviceSync
import SwiftUI
import SyncKitUI

/// Settings, then *Sync* (docs/UI.md, "The Sync page"): SyncKit's shared page,
/// which has everything that every j23n app needs for sync, with what only this
/// app has: what two devices changed at once.
struct SyncPage: View {
    @Environment(EncryptedSyncStore.self) private var sync
    /// The question that's open.
    @State private var question: SyncQuestion?
    /// The note whose two texts show.
    @State private var notes: SyncConflict?

    var body: some View {
        page
            .syncQuestionSheet($question)
            .sheet(item: $notes) { SyncNotesSheet(conflict: $0) }
    }

    @ViewBuilder private var page: some View {
        if let error = sync.openingError {
            // The library is fine: it only doesn't sync.
            SyncOpeningFailureView(app: EncryptedSyncStore.app, error: error) {
                Task { await sync.reopen() }
            } startAgain: {
                Task { await sync.reopen(startingAgain: true) }
            }
            .navigationTitle("Sync")
        } else if sync.model.hasStarted {
            SyncView(model: sync.model) { questions }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Sync")
        }
    }

    // MARK: What two devices changed

    @ViewBuilder private var questions: some View {
        let review = sync.review
        if sync.lastChoice != nil {
            Section {
                SyncChoiceBanner()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        if !review.questions.isEmpty {
            Section {
                ForEach(review.questions) { question in
                    SyncQuestionRow(question: question) { self.question = question }
                }
            } header: {
                Text("For you to choose")
            }
        }
        if !review.settled.isEmpty {
            Section {
                ForEach(review.settled) { change in
                    SyncSettledRow(change: change) { notes = $0 }
                }
            } header: {
                Text("Settled for you")
            } footer: {
                Text("Kept here for 30 days."
                    + (review.settled.contains(where: \.affectsNumbers) ? "" : " None of these change your net worth or your plan."))
            }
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
