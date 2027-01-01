import Model
import RecordStorage
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

/// Settings, then *Backups*: the readable copies of the library that this
/// device keeps (docs/RECORDS.md, "Backups"), each of which can be restored or
/// shared, and *Export as CSV…*.
struct BackupsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var backups: [RecordBackup] = []
    /// The backup that *Restore…* asks about.
    @State private var restoring: RestoreFrom?
    @State private var choosesFile = false
    @State private var isRestoring = false
    /// What the last restore did, or why it failed.
    @State private var note: (text: String, failed: Bool)?
    @State private var csvExport: LibraryCSVExport?
    /// An earlier version's folder that *Bring It In* asks about.
    @State private var bringing: URL?
    @State private var choosesFolder = false
    /// What came out different in the folder, until it's used anyway or left.
    @State private var differing: Differing?

    private struct Differing: Identifiable {
        let id = UUID()
        var folder: URL
        var differences: [LibraryConversion.Difference]
    }

    /// A backup, or a copy of one that's kept elsewhere.
    private struct RestoreFrom {
        var file: URL
        var name: String
    }

    init() {}

    var body: some View {
        Form {
            Section {
                if backups.isEmpty {
                    Text("No backup yet.")
                        .foregroundStyle(Palette.secondaryInk)
                }
                ForEach(backups) { row($0) }
                Button("Restore from a File…") { choosesFile = true }
                    .disabled(isRestoring || !library.canEdit)
                #if os(macOS)
                if let first = backups.first {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([first.url]) }
                }
                #endif
                if let note {
                    Text(note.text)
                        .font(.app(.footnote))
                        .foregroundStyle(note.failed ? Palette.critical : Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            } header: {
                Text("Backups")
            } footer: {
                Text("One a day, for the last seven days. Each has everything, and isn’t encrypted.")
            }

            Section {
                Button("Export as CSV…") {
                    csvExport = LibraryCSVExport(library: library.library, asOf: library.asOfDate)
                }
                .disabled(library.hasNoAccounts)
            } footer: {
                Text("Everything in your library, as files a spreadsheet opens.")
            }

            Section {
                if let folder = library.formerLibrary {
                    Button("Bring In This Device’s Old Files…") { bringing = folder }
                        .disabled(isRestoring || !library.canEdit)
                }
                Button("Bring In a Folder…") { choosesFolder = true }
                    .disabled(isRestoring || !library.canEdit)
                    .fileImporter(isPresented: $choosesFolder, allowedContentTypes: [.folder]) { result in
                        if case .success(let folder) = result { bringing = folder }
                    }
                    .confirmationDialog("Replace your library with these files?", isPresented: asksToBringIn, titleVisibility: .visible,
                                        presenting: bringing) { folder in
                        Button("Replace", role: .destructive) {
                            Task { await bringIn(folder, accepting: false) }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: { _ in
                        Text("A backup of how it is now is kept first. The files stay as they are.")
                    }
            } header: {
                Text("From an earlier version")
            } footer: {
                Text("Earlier versions kept your library as a folder of files.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Backups")
        .sheet(item: $csvExport) { LibraryCSVExportSheet(export: $0) }
        .sheet(item: $differing) { found in
            ConversionDifferencesView(differences: found.differences) {
                differing = nil
            } accept: {
                differing = nil
                await bringIn(found.folder, accepting: true)
            }
        }
        .task { backups = await library.backups() }
        .fileImporter(isPresented: $choosesFile, allowedContentTypes: [.json]) { result in
            if case .success(let file) = result { restoring = RestoreFrom(file: file, name: file.lastPathComponent) }
        }
        .confirmationDialog("Go back to this backup?", isPresented: asks, titleVisibility: .visible,
                            presenting: restoring) { from in
            Button("Restore", role: .destructive) {
                Task { await restore(from) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { from in
            Text("Your library goes back to how it was in \(from.name). A backup of how it is now is kept first.")
        }
    }

    private func row(_ backup: RecordBackup) -> some View {
        LabeledContent {
            HStack(spacing: Metrics.m) {
                ShareLink(item: backup.url) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                Button("Restore…") { restoring = RestoreFrom(file: backup.url, name: "the backup of \(day(backup))") }
                    .textButtonStyle()
                    .disabled(isRestoring || !library.canEdit)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(day(backup))
                if let reason = backup.reason {
                    Text(reason.prefix(1).uppercased() + reason.dropFirst())
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .privacySensitiveInFeedback()
        }
    }

    private func day(_ backup: RecordBackup) -> String { AmountFormat.mediumDate(backup.date, locale: locale) }

    private var asks: Binding<Bool> {
        Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } })
    }

    private var asksToBringIn: Binding<Bool> {
        Binding(get: { bringing != nil }, set: { if !$0 { bringing = nil } })
    }

    private func bringIn(_ folder: URL, accepting: Bool) async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            let differences = try await library.bringIn(folder: folder, accepting: accepting)
            if differences.isEmpty || accepting {
                note = ("Your library is the one from the folder now.", false)
            } else {
                differing = Differing(folder: folder, differences: differences)
            }
        } catch {
            note = ("The folder couldn’t be brought in. \(LibraryStore.describe(error))", true)
        }
        backups = await library.backups()
    }

    private func restore(_ from: RestoreFrom) async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await library.restore(from: from.file)
            note = ("Your library is back to how it was in \(from.name).", false)
        } catch {
            note = ("The backup couldn’t be restored. \(LibraryStore.describe(error))", true)
        }
        backups = await library.backups()
    }
}

#Preview("Backups") {
    NavigationStack {
        BackupsScreen()
    }
    .previewEnvironment()
}
