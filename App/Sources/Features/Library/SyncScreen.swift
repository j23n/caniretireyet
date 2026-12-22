import CloudSync
import Model
import Storage
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Library → Sync & backups (PLAN.md, "Resolving conflicts": merges are
/// listed so you can check them). Where the library is, whether it's
/// saving or syncing, the conflicts merged since launch, files that
/// couldn't be read, and the backups in `backups/`, each of which can be
/// restored.
struct SyncScreen: View {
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

    /// How many backups show until *Show All N Backups*: a library can have
    /// thousands, one for each import, and a row for each would take long
    /// to lay out.
    static let shownBackups = 20

    init() {}

    var body: some View {
        Form {
            Section {
                NavigationLink("Encrypted sync") { EncryptedSyncScreen() }
            } footer: {
                Text("Keeps your devices in step through iCloud, encrypted so that only your devices can read it.")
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
            }

            Section {
                if library.mergedConflicts.isEmpty && library.conflictFailures.isEmpty && library.saveNotices.isEmpty {
                    Text("No sync conflicts since the app opened.")
                        .foregroundStyle(Palette.secondaryInk)
                }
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
                ForEach(library.mergedConflicts) { conflict in
                    VStack(alignment: .leading, spacing: Metrics.xs) {
                        Text(conflict.path).font(.app(.callout).monospaced())
                        Text(conflict.summary).font(.app(.footnote)).foregroundStyle(Palette.secondaryInk)
                        Text(conflict.resolvedAt, format: .dateTime.day().month().hour().minute())
                            .font(.app(.caption))
                            .foregroundStyle(Palette.mutedInk)
                    }
                    .privacySensitiveInFeedback()
                }
                ForEach(library.conflictFailures) { failure in
                    Label {
                        VStack(alignment: .leading) {
                            Text(failure.path).font(.app(.callout).monospaced())
                            Text(failure.message).font(.app(.footnote)).foregroundStyle(Palette.secondaryInk)
                        }
                        .privacySensitiveInFeedback()
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.warning)
                    }
                }
                if !library.mergedConflicts.isEmpty || !library.conflictFailures.isEmpty || !library.saveNotices.isEmpty {
                    Button("Clear this list") { library.dismissMergedConflicts() }
                }
            } header: {
                Text("Sync conflicts")
            } footer: {
                Text("When two devices change the same file before it syncs, the app merges them record by record. "
                    + "History keeps every record; for other files the newest version wins. When the app saves a "
                    + "file that was changed elsewhere, it merges history record by record, and copies any other "
                    + "file to backups before replacing it.")
            }

            Section("Files with problems") {
                let issues = library.issues
                if issues.isEmpty {
                    Text("Every file was read without problems.")
                        .foregroundStyle(Palette.secondaryInk)
                }
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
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
                                .buttonStyle(.borderless)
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
        }
        .formStyle(.grouped)
        .navigationTitle("Sync & backups")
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

    private static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month().year().hour().minute())
    }

    private var statusText: String {
        switch library.activity {
        case .idle: library.lastError == nil ? "Up to date" : "Last save failed"
        case .loading: "Loading…"
        case .saving: "Saving…"
        case .syncing: "Merging changes…"
        case .moving: "Moving to iCloud Drive…"
        }
    }
}

/// Where the library is kept, with the actions that go with it: show it in
/// Files or Finder, and for a library on this device, move it into iCloud
/// Drive or switch to the library already there. Used by Settings and the
/// Sync screen.
struct LibraryLocationRows: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EncryptedSyncStore.self) private var encryptedSync
    @State private var isMoving = false
    @State private var isSwitching = false
    @State private var moveError: String?
    /// Why *Show in Files* didn't open the folder.
    @State private var showError: String?

    init() {}

    var body: some View {
        LabeledContent("Location", value: library.location?.kind.description ?? "Not open")
        if let location = library.location {
            if Self.canShow(location) {
                Button(showInFilesTitle) { show(location.url) }
            }
            if let whereText = Self.whereText(location) {
                Text(whereText)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        if let showError {
            Text(showError).font(.app(.footnote)).foregroundStyle(Palette.critical)
        }
        // With encrypted sync on, the library stays on this device: sync
        // keeps it in step, and moving it would empty the folder it syncs.
        if library.location?.kind == .local && library.isICloudAvailable
            && encryptedSync.state != .on && encryptedSync.state != .catchingUp {
            Button {
                Task {
                    isMoving = true
                    defer { isMoving = false }
                    do {
                        try await library.moveToICloud()
                    } catch {
                        moveError = LibraryStore.describe(error)
                    }
                }
            } label: {
                if isMoving {
                    ProgressView()
                } else {
                    Text("Move to iCloud Drive")
                }
            }
            .disabled(isMoving || isSwitching)
            Button {
                Task {
                    isSwitching = true
                    defer { isSwitching = false }
                    moveError = nil
                    do {
                        try await library.useICloudLibrary()
                    } catch {
                        moveError = LibraryStore.describe(error)
                    }
                }
            } label: {
                if isSwitching {
                    ProgressView()
                } else {
                    Text("Use the iCloud Drive Library")
                }
            }
            .disabled(isMoving || isSwitching)
            Text("Moving puts this library in iCloud Drive. If iCloud Drive already has one, use that instead: "
                + "this one then stays on this device.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        if let moveError {
            Text(moveError).font(.app(.footnote)).foregroundStyle(Palette.critical)
                .privacySensitiveInFeedback()
        }
    }

    private var showInFilesTitle: String {
        #if os(macOS)
        return "Show in Finder"
        #else
        return "Show in Files"
        #endif
    }

    /// Whether *Show in Files* or *Show in Finder* is offered. Files only
    /// shows iCloud Drive and the apps' own Documents folders, so on the
    /// iPhone and iPad a library on this device (in Application Support) has
    /// nothing to show.
    static func canShow(_ location: LibraryLocation) -> Bool {
        #if os(macOS)
        return true
        #else
        return location.kind == .iCloud
        #endif
    }

    /// Where to find the library yourself: in iCloud Drive, the folder named
    /// after the app; on this device, nowhere Files can see.
    static func whereText(_ location: LibraryLocation) -> String? {
        switch location.kind {
        case .iCloud:
            return "In Files and Finder: iCloud Drive › Last Monday."
        case .local:
            #if os(macOS)
            return nil
            #else
            return "Files can't show a library kept on this device."
            #endif
        }
    }

    /// The Files app's URL for `folder`: the file URL with its scheme
    /// swapped for `shareddocuments`, still percent-encoded (`Mobile
    /// Documents` has a space).
    static func filesAppURL(for folder: URL) -> URL? {
        let prefix = "file://"
        let file = folder.absoluteString
        guard folder.isFileURL, file.hasPrefix(prefix) else { return nil }
        return URL(string: "shareddocuments://" + file.dropFirst(prefix.count))
    }

    private func show(_ folder: URL) {
        showError = nil
        #if os(macOS)
        // Finder opens the library folder with library.json selected, not
        // the folder's parent.
        let settings = folder.appendingPathComponent(LibraryFile.settings.path)
        let item = FileManager.default.fileExists(atPath: settings.path) ? settings : folder
        NSWorkspace.shared.activateFileViewerSelecting([item])
        #else
        guard let files = Self.filesAppURL(for: folder) else { return }
        Task {
            let opened = await UIApplication.shared.open(files)
            if !opened {
                showError = "Files didn't open. Open the Files app, then iCloud Drive › Last Monday."
            }
        }
        #endif
    }
}

#Preview("Sync") {
    NavigationStack {
        SyncScreen()
    }
    .previewEnvironment()
}
