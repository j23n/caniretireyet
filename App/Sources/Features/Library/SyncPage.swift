import DeviceSync
import SwiftUI
import SyncKitUI

/// Settings, then *Sync* (docs/UI.md, "The Sync page"): SyncKit's shared page,
/// which has everything that every j23n app needs for sync, with what only this
/// app has: what two devices changed at once, and the library that was in
/// iCloud Drive.
struct SyncPage: View {
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    /// The question that's open.
    @State private var question: SyncQuestion?
    /// The note whose two texts show.
    @State private var notes: SyncConflict?
    @State private var asked: Ask?
    @State private var errorMessage: String?

    /// What asks before it goes on.
    private enum Ask: Identifiable {
        case removeOriginal, restoreOriginal, useOther
        var id: Self { self }
    }

    var body: some View {
        page
            .syncQuestionSheet($question)
            .sheet(item: $notes) { SyncNotesSheet(conflict: $0) }
            .confirmationDialog(title, isPresented: isAsking, titleVisibility: .visible, presenting: asked) { ask in
                Button(button(ask), role: .destructive) { perform(ask) }
            } message: { Text(message($0)) }
            .alert("That didn’t work", isPresented: hasError) {} message: { Text(errorMessage ?? "") }
    }

    @ViewBuilder private var page: some View {
        if let error = sync.openingError {
            SyncStateFailure(error: error)
        } else if sync.model.hasStarted {
            SyncView(model: sync.model) { questions } options: { original }
                // Device names, and what the cards say about the library.
                .privacySensitiveInFeedback()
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
        if sync.isInICloudDrive {
            Section {
                Text("It syncs as files that aren't encrypted, so Apple could read them. Turn on sync to move it. The files in iCloud "
                    + "Drive stay as they are, so you can go back to them.")
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Your library is in iCloud Drive")
            }
        }
        if sync.hasOtherLibraryInICloud {
            Section {
                Button("Use the Library in iCloud Drive…") { asked = .useOther }
            } footer: {
                Text("iCloud Drive has another library than the one on this device. Only one of them can sync.")
            }
        }
    }

    // MARK: The library that was in iCloud Drive

    @ViewBuilder private var original: some View {
        if sync.watchesPlainLibrary {
            Section {
                Button("Remove the Unencrypted Copy…", role: .destructive) { asked = .removeOriginal }
                Button("Restore This Library…") { asked = .restoreOriginal }
            } header: {
                Text("Original library in iCloud Drive")
            } footer: {
                Text("It's still there, as it was before it moved, and Apple can read it. Until every device is added, changes that "
                    + "the others make there still come in. Remove it once they all are.")
            }
        }
    }

    private var title: String {
        switch asked {
        case .removeOriginal: "Remove the unencrypted copy?"
        case .restoreOriginal: "Restore the library from iCloud Drive?"
        case .useOther: "Use the library in iCloud Drive?"
        case nil: ""
        }
    }

    private func button(_ ask: Ask) -> String {
        switch ask {
        case .removeOriginal: "Remove"
        case .restoreOriginal: "Restore"
        case .useOther: "Use That One"
        }
    }

    private func message(_ ask: Ask) -> String {
        switch ask {
        case .removeOriginal:
            "Do this once every device you use has joined. A copy of the files goes to backups on this device, and iCloud Drive "
                + "keeps deleted files in Recently Deleted for 30 days."
        case .restoreOriginal:
            "Your library goes back to how it was before it moved, on all your devices. What you changed since isn't in it. A copy "
                + "of your library as it is now goes to backups first."
        case .useOther:
            "It opens in place of the library on this device. Turn on sync afterwards to move it. A copy of this one goes to backups then."
        }
    }

    private func perform(_ ask: Ask) {
        Task {
            do {
                switch ask {
                case .removeOriginal: try await sync.removePlainLibrary()
                case .restoreOriginal: try await sync.restoreOriginal()
                case .useOther: try await sync.useLibraryInICloud()
                }
            } catch { errorMessage = EncryptedSyncStore.describe(error) }
        }
    }

    private var isAsking: Binding<Bool> { Binding { asked != nil } set: { if !$0 { asked = nil } } }
    private var hasError: Binding<Bool> { Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } } }
}

/// When sync's own files on this device can't be opened. The library is fine:
/// it only doesn't sync.
private struct SyncStateFailure: View {
    let error: any Error
    @Environment(EncryptedSyncStore.self) private var sync
    @State private var asksToStartAgain = false

    var body: some View {
        Form {
            Section {
                Text("Your library is on this device and works as usual, but sync can’t be opened. "
                    + EncryptedSyncStore.describe(error))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try Again") { Task { await sync.reopen() } }
            }
            if error as? SyncError == .unreadableCopy {
                Section {
                    Button("Set Up Sync Again…", role: .destructive) { asksToStartAgain = true }
                } footer: {
                    Text("This happens when the app was moved here from another device.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Sync")
        .confirmationDialog("Set up sync again on this device?", isPresented: $asksToStartAgain, titleVisibility: .visible) {
            Button("Set Up Again", role: .destructive) { Task { await sync.reopen(startingAgain: true) } }
        } message: {
            Text("Then join your other devices again. The library in sync takes the place of this one, and a copy of this one goes to "
                + "backups first.")
        }
    }
}

/// Offers sync above `content`, the top of the first page, once the library has
/// more than the first launch's rough amounts (SyncKit's `SyncOfferView`). A
/// library in iCloud Drive has a banner instead.
///
/// The offer opens its sheets itself, so it's there, without any room, also
/// while there's nothing to offer: turning on sync ends the offer before its
/// sheet is done.
struct SyncOffer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if library.location?.kind == .local, library.library.openStartingEstimates.isEmpty {
                SyncOfferView(model: sync.model)
                    .padding(.bottom, sync.model.offersSync ? spacing : 0)
            }
            content
        }
    }
}

#Preview("Sync") {
    NavigationStack { SyncPage() }
        .previewEnvironment()
}
