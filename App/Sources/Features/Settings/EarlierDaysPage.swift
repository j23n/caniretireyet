import Model
import Storage
import SwiftUI

/// Going back to an earlier day (UI.md, "The Settings page"): the library's
/// backups, newest first, each of which can be restored.
struct EarlierDaysPage: View {
    @Environment(LibraryStore.self) private var library
    /// `nil` until they're read.
    @State private var backups: [Backup]?
    /// The one *Go Back…* asks about.
    @State private var restoring: Backup?
    @State private var isRestoring = false
    @State private var showsAll = false
    /// What the last one did, or why it failed.
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                Text("The app copies the files it’s about to change, such as before it brings in a bank’s file. Going "
                    + "back keeps a copy of today’s files, so you can come forward again.")
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let message {
                    Text(verbatim: message)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                        .calmCard()
                }
                if let backups { list(backups) }
            }
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Earlier days")
        .task(id: library.revision) { backups = await library.backups() }
        .confirmationDialog("Go back to this copy?", isPresented: isAsking, titleVisibility: .visible,
                            presenting: restoring) { backup in
            Button("Go Back", role: .destructive) {
                Task { await restore(backup) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text(verbatim: BackupsScreen.restoreQuestion(for: backup))
        }
    }

    @ViewBuilder
    private func list(_ backups: [Backup]) -> some View {
        if backups.isEmpty {
            Text("No copies yet.")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .calmCard()
        } else {
            let newestFirst = Array(backups.reversed())
            VStack(alignment: .leading, spacing: Metrics.m) {
                ForEach(showsAll ? newestFirst : Array(newestFirst.prefix(BackupsScreen.shownBackups)),
                        id: \.name) { backup in
                    row(backup)
                }
                if !showsAll, backups.count > BackupsScreen.shownBackups {
                    Button("Show All \(backups.count)") { showsAll = true }
                        .buttonStyle(.calm(.quiet))
                }
            }
            .calmCard()
        }
    }

    private func row(_ backup: Backup) -> some View {
        HStack(spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: BackupsScreen.dateText(backup.created))
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: SettingsWords.copy(backup.label))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
            Spacer(minLength: Metrics.s)
            Button("Go Back…") { restoring = backup }
                .buttonStyle(.calm(.quiet))
                .fixedSize()
                .disabled(isRestoring)
        }
    }

    private var isAsking: Binding<Bool> {
        Binding { restoring != nil } set: { if !$0 { restoring = nil } }
    }

    private func restore(_ backup: Backup) async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await library.restore(backup)
            message = "You’re back at \(BackupsScreen.dateText(backup.created)). "
                + "\(Wording.count(backup.files.count, "file")) went back."
        } catch {
            message = "It couldn’t go back. \(LibraryStore.describe(error))"
        }
        backups = await library.backups()
    }
}

#Preview("Earlier days") {
    NavigationStack { EarlierDaysPage() }.previewEnvironment()
}
