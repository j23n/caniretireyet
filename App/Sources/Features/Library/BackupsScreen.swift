import Model
import Storage
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Settings, then *Files & backups*. What went wrong comes first, when
/// something did: files that couldn't be read, and those a save found changed
/// elsewhere since launch (PLAN.md, "Merging, saving and undo"). Then the
/// backups in `backups/`, each of which can be restored, *Export as CSV…*, and
/// where the library is.
struct BackupsScreen: View {
    @Environment(LibraryStore.self) private var library
    @State private var backups: [Backup] = []
    /// The backup *Restore…* asks about.
    @State private var restoring: Backup?
    @State private var isRestoring = false
    /// What the last restore did, or why it failed.
    @State private var restoreNote: String?
    @State private var restoreFailed = false
    /// Whether every backup shows, not only the newest ``shownBackups``.
    @State private var showsAllBackups = false
    @State private var csvExport: LibraryCSVExport?

    /// How many backups show until *Show All N Backups*, so the page's other
    /// sections stay in sight. A library can have thousands, one for each
    /// import, and a row for each would take long to lay out.
    static let shownBackups = 5

    init() {}

    var body: some View {
        Form {
            if !library.issues.isEmpty {
                Section("Files with problems") {
                    ForEach(Array(library.issues.enumerated()), id: \.offset) { _, issue in
                        Label {
                            VStack(alignment: .leading) {
                                Text(issue.path).font(.app(.callout).monospaced())
                                Text(issue.message).font(.app(.footnote)).foregroundStyle(Palette.secondaryInk)
                            }
                            .privacySensitiveInFeedback()
                        } icon: {
                            Image(systemName: issue.severity == .error ? "xmark.octagon" : "exclamationmark.triangle")
                                .foregroundStyle(issue.severity == .error ? Palette.critical : Palette.warning)
                        }
                    }
                }
            }

            // What two devices changed in a synced library is on the Sync page.
            if !library.saveNotices.isEmpty {
                Section {
                    ForEach(library.saveNotices) { notice in
                        Label {
                            VStack(alignment: .leading, spacing: Metrics.xs) {
                                Text(notice.path).font(.app(.callout).monospaced())
                                Text(notice.summary).font(.app(.footnote)).foregroundStyle(Palette.secondaryInk)
                                Text(notice.date, format: .dateTime.day().month().hour().minute())
                                    .font(.app(.caption))
                                    .foregroundStyle(Palette.mutedInk)
                            }
                            .privacySensitiveInFeedback()
                        } icon: {
                            Image(systemName: "doc.on.doc").foregroundStyle(Palette.warning)
                        }
                    }
                    Button("Clear this list") { library.dismissSaveNotices() }
                } header: {
                    Text("Changed elsewhere")
                } footer: {
                    Text("When the app saves a file that was changed elsewhere, it merges history record by record, and "
                        + "copies any other file to backups before replacing it.")
                }
            }

            Section {
                if backups.isEmpty {
                    Text("No backups yet. The app makes one before an import or an upgrade.")
                        .foregroundStyle(Palette.secondaryInk)
                }
                let newestFirst = Array(backups.reversed())
                ForEach(showsAllBackups ? newestFirst : Array(newestFirst.prefix(Self.shownBackups)),
                        id: \.name) { backup in
                    LabeledContent {
                        HStack(spacing: Metrics.s) {
                            Text(backup.created, format: .dateTime.day().month().year().hour().minute())
                                .privacySensitiveInFeedback()
                            Button("Restore…") { restoring = backup }
                                .textButtonStyle()
                                .disabled(isRestoring)
                        }
                    } label: {
                        Text(backup.label)
                            .privacySensitiveInFeedback()
                    }
                }
                if !showsAllBackups && backups.count > Self.shownBackups {
                    Button("Show All \(backups.count) Backups") { showsAllBackups = true }
                }
                if let restoreNote {
                    Text(restoreNote)
                        .font(.app(.footnote))
                        .foregroundStyle(restoreFailed ? Palette.critical : Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            } header: {
                Text("Backups")
            } footer: {
                Text("Copies in the library's backups folder. Restoring one puts its files back as they were, after "
                    + "copying them as they are now to a new backup. Safe to delete.")
            }

            Section {
                Button("Export as CSV…") {
                    csvExport = LibraryCSVExport(library: library.library, asOf: library.asOfDate)
                }
                .disabled(library.hasNoAccounts)
            } footer: {
                Text("Everything in your library, as files a spreadsheet opens.")
            }

            Section("Library") {
                LibraryLocationRows()
                LabeledContent("Status", value: statusText)
                if let saved = library.lastSavedAt {
                    LabeledContent("Last saved") {
                        Text(saved, format: .dateTime.day().month().hour().minute())
                    }
                }
                if let synced = library.lastSyncedAt {
                    LabeledContent("Last change from elsewhere") {
                        Text(synced, format: .dateTime.day().month().hour().minute())
                    }
                }
                if let reason = library.readOnlyReason {
                    Text(LibraryStoreError.readOnly(reason).message)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                NavigationLink("About the library's files") { LibraryFilesHelp() }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Files & backups")
        .sheet(item: $csvExport) { LibraryCSVExportSheet(export: $0) }
        .task(id: library.revision) {
            backups = await library.backups()
        }
        .refreshable {
            await library.reloadAll()
        }
        .confirmationDialog("Restore this backup?", isPresented: isConfirmingRestore, titleVisibility: .visible,
                            presenting: restoring) { backup in
            Button("Restore", role: .destructive) {
                Task { await restore(backup) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text(Self.restoreQuestion(for: backup))
        }
    }

    private var isConfirmingRestore: Binding<Bool> {
        Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } })
    }

    /// Restores `backup` (``LibraryStore/restore(_:)``) and says how it went.
    private func restore(_ backup: Backup) async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await library.restore(backup)
            restoreFailed = false
            restoreNote = "Restored the \(backup.label) backup of \(Self.dateText(backup.created)): "
                + "\(Wording.count(backup.files.count, "file")) put back."
        } catch {
            restoreFailed = true
            restoreNote = "The backup couldn't be restored. \(LibraryStore.describe(error))"
        }
        backups = await library.backups()
    }

    /// What restoring `backup` does, in the confirmation.
    static func restoreQuestion(for backup: Backup) -> String {
        let date = dateText(backup.created)
        var sentences: [String] = []
        switch backup.files.count {
        case 0: break
        case 1: sentences.append("Its file goes back to how it was on \(date), over any changes made to it since.")
        default:
            sentences.append("Its \(backup.files.count) files go back to how they were on \(date), over any changes "
                + "made to them since.")
        }
        if !backup.absentFiles.isEmpty {
            sentences.append("\(Wording.count(backup.absentFiles.count, "file")) it didn't have will be deleted.")
        }
        sentences.append("The files as they are now are copied to a new backup first.")
        return sentences.joined(separator: " ")
    }

    static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month().year().hour().minute())
    }

    private var statusText: String {
        switch library.activity {
        case .idle: library.lastError == nil ? "Up to date" : "Last save failed"
        case .loading: "Loading…"
        case .saving: "Saving…"
        }
    }
}

/// Where the library is kept, and showing it in Finder on the Mac.
struct LibraryLocationRows: View {
    @Environment(LibraryStore.self) private var library

    init() {}

    var body: some View {
        LabeledContent("Location", value: library.folder == nil ? "Not open" : "This device")
        if let folder = library.folder {
            #if os(macOS)
            Button("Show in Finder") { show(folder) }
            #else
            // It's in Application Support, and Files only shows the apps' Documents folders.
            Text("Files can't show a library kept on this device.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
            #endif
        }
    }

    #if os(macOS)
    private func show(_ folder: URL) {
        // Finder opens the library folder with library.json selected, not
        // the folder's parent.
        let settings = folder.appendingPathComponent(LibraryFile.settings.path)
        let item = FileManager.default.fileExists(atPath: settings.path) ? settings : folder
        NSWorkspace.shared.activateFileViewerSelecting([item])
    }
    #endif
}

/// What the library folder is and how its files are organised: the README
/// the app writes into it.
struct LibraryFilesHelp: View {
    var body: some View {
        ScrollView {
            Text(LibraryFolder.readme)
                .font(.app(.callout).monospaced())
                .textSelection(.enabled)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("The library's files")
    }
}

#Preview("Files & backups") {
    NavigationStack {
        BackupsScreen()
    }
    .previewEnvironment()
}
