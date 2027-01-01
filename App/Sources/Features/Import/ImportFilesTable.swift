import Foundation
import Importer
import Model
import SwiftUI

// The Files step (UI.md, "Import"): bank and broker files together, each
// with its account, what it covers and its name. A table on the Mac and
// iPad, a list on iPhone. Choosing an account is a sheet
// (`ImportFileAccountSheet`) on both.

// MARK: - Mac and iPad

/// The Files step on the Mac and iPad: "Your files", the table of files, a
/// zone to drop more, and whether an account's files leave gaps.
struct ImportFilesPage: View {
    let model: ImportController
    let isTargeted: Bool
    let addFiles: () -> Void
    let actions: ImportFileActions

    var body: some View {
        let flow = model.flow
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    Text("Your files")
                        .font(.app(.title2).bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Banks and brokers together: a month's or ten years' worth.")
                        .foregroundStyle(Palette.secondaryInk)
                }
                ImportFilesTable(model: model, rows: flow.fileRows(), actions: actions)
                ImportDropMoreZone(isTargeted: isTargeted, addFiles: addFiles)
                let notes = flow.betweenFilesNotes()
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: Metrics.s) {
                        ForEach(notes) { ImportBetweenNoteRow(note: $0) }
                    }
                }
                ImportFirstCheckInCard(model: model)
            }
            .padding(.horizontal, 48)
            .padding(.top, 28)
            .padding(.bottom, Metrics.xl)
        }
    }
}

/// What the Files step opens for one of its files.
struct ImportFileActions {
    /// The account sheet.
    let chooseAccount: (Int) -> Void
    /// *How It's Read*.
    let showReading: (Int) -> Void
    /// *Days*.
    let showDays: (Int) -> Void
}

/// The columns of the files table, as shares of its width: Account, File,
/// Covers, Check.
private let importFileColumnWeights: [CGFloat] = [1.7, 2.6, 1.1, 1.2]

/// The files: a card with a line of column titles, then a line per file,
/// and a line per file that can't be read.
private struct ImportFilesTable: View {
    let model: ImportController
    let rows: [ImportFileRow]
    let actions: ImportFileActions

    var body: some View {
        let unreadable = model.flow.unreadableFiles
        VStack(spacing: 0) {
            ImportWeightedColumns(weights: importFileColumnWeights) {
                Text("Account")
                Text("File")
                Text("Covers")
                Text("Check")
            }
            .font(.app(.caption).weight(.semibold))
            .foregroundStyle(Palette.secondaryInk)
            .padding(.horizontal, 18)
            .padding(.vertical, Metrics.s)
            .background(Palette.page.opacity(0.5))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Divider()
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    ImportFileTableRow(model: model, row: row, actions: actions)
                    if row.id != rows.last?.id || !unreadable.isEmpty {
                        Divider()
                    }
                }
                ForEach(Array(unreadable.enumerated()), id: \.offset) { index, file in
                    ImportUnreadableFileRow(name: file.name, reason: file.reason)
                    if index < unreadable.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 0.5)
        }
    }
}

/// One file: its account on a pill, in the warning color while it has
/// none; its name over its bank and lines; what it covers; what was
/// checked in it; and its menu.
private struct ImportFileTableRow: View {
    let model: ImportController
    let row: ImportFileRow
    let actions: ImportFileActions

    var body: some View {
        ImportWeightedColumns(weights: importFileColumnWeights) {
            Button {
                actions.chooseAccount(row.id)
            } label: {
                PillLabel(row.accountName ?? "Choose Account", isPersonal: !row.needsAccount)
                    .tint(row.needsAccount ? Palette.warning : Palette.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.needsAccount ? "Choose the account of \(row.name)" : "Account of \(row.name)")
            .accessibilityValue(row.accountName ?? "")
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(Text(verbatim: row.name))
                Text(row.detail)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
            }
            .privacySensitiveInFeedback()
            Text(row.covers ?? "—")
                .foregroundStyle(row.covers == nil ? Palette.mutedInk : Palette.ink)
                .privacySensitiveInFeedback()
            HStack(spacing: Metrics.s) {
                ImportFileCheckLabel(check: row.check)
                Spacer(minLength: 0)
                Menu {
                    ImportFileMenuItems(model: model, row: row, actions: actions)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(Palette.secondaryInk)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More for \(row.name)")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Metrics.m)
        .background(row.needsAccount ? Palette.warning.opacity(0.08) : Color.clear)
        .contentShape(Rectangle())
        .contextMenu {
            ImportFileMenuItems(model: model, row: row, actions: actions)
        }
    }
}

/// A file that can't be read: its name and why, across the table.
private struct ImportUnreadableFileRow: View {
    let name: String
    let reason: String

    var body: some View {
        HStack(spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Label("Can't be read: \(reason)", systemImage: "exclamationmark.triangle.fill")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.warning)
                    .lineLimit(2)
            }
            .privacySensitiveInFeedback()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, Metrics.m)
    }
}

/// The Check cell: "Adds up" or "All read", a warning when something
/// doesn't, or "No balance".
private struct ImportFileCheckLabel: View {
    let check: ImportFileCheck?

    var body: some View {
        switch check {
        case .addsUp?, .allRead?:
            Text(check?.text ?? "")
                .fontWeight(.semibold)
                .foregroundStyle(Palette.positive)
        case .breaks?, .unread?:
            Label(check?.text ?? "", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.warning)
        case .noColumn?:
            Text(check?.text ?? "")
                .foregroundStyle(Palette.secondaryInk)
        case nil:
            Text(verbatim: "—")
                .foregroundStyle(Palette.mutedInk)
        }
    }
}

/// A file's menu: its account, *How It's Read…*, *Days…*, and *Remove*.
struct ImportFileMenuItems: View {
    let model: ImportController
    let row: ImportFileRow
    let actions: ImportFileActions

    var body: some View {
        Button("Choose Account…") {
            actions.chooseAccount(row.id)
        }
        Button("How It's Read…") {
            actions.showReading(row.id)
        }
        if row.offersDays {
            Button("Days…") {
                actions.showDays(row.id)
            }
        }
        Divider()
        Button("Remove", role: .destructive) {
            model.flow.remove(file: row.id)
        }
    }
}

/// Where to drop more files, under the table, or add them.
private struct ImportDropMoreZone: View {
    let isTargeted: Bool
    let addFiles: () -> Void

    var body: some View {
        HStack(spacing: Metrics.xs) {
            Text("Drop more files here, or")
                .foregroundStyle(isTargeted ? Palette.accent : Palette.secondaryInk)
            Button("Add Files…", action: addFiles)
                .textButtonStyle()
        }
        .frame(maxWidth: .infinity)
        .frame(height: 60)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isTargeted ? Palette.accent : Palette.border,
                              style: StrokeStyle(lineWidth: isTargeted ? 2 : 1.5, dash: [6, 4]))
        }
    }
}

/// A line under the files: a check when there are no gaps or overlaps, or
/// a warning.
private struct ImportBetweenNoteRow: View {
    let note: ImportBetweenNote

    var body: some View {
        Label {
            Text(note.text)
                .fontWeight(note.isProblem ? .regular : .medium)
                .foregroundStyle(note.isProblem ? Palette.warning : Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(note.isProblem)
        } icon: {
            Image(systemName: note.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(note.isProblem ? Palette.warning : Palette.positive)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - iPhone

/// The Files step on the iPhone: a row per file, *Add Files…*, and what's
/// between an account's files.
struct ImportFilesList: View {
    let model: ImportController
    let addFiles: () -> Void
    let actions: ImportFileActions

    var body: some View {
        let flow = model.flow
        let rows = flow.fileRows()
        let notes = flow.betweenFilesNotes()
        Form {
            Section {
                ForEach(rows) { row in
                    ImportFileCompactRow(row: row) { actions.chooseAccount(row.id) }
                        .contextMenu {
                            ImportFileMenuItems(model: model, row: row, actions: actions)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                model.flow.remove(file: row.id)
                            }
                        }
                }
                Button(action: addFiles) {
                    Label("Add Files…", systemImage: "plus.circle.fill")
                }
            } footer: {
                if !notes.isEmpty {
                    VStack(alignment: .leading, spacing: Metrics.s) {
                        ForEach(notes) { ImportBetweenNoteRow(note: $0) }
                    }
                    .font(.app(.subheadline))
                    .padding(.top, Metrics.s)
                }
            }
            let unreadable = flow.unreadableFiles
            if !unreadable.isEmpty {
                Section("Can't be read") {
                    ForEach(Array(unreadable.enumerated()), id: \.offset) { _, file in
                        StatusBanner(.warning, file.name, message: file.reason, personal: .title)
                    }
                }
            }
            if let first = flow.firstCheckIn {
                Section {
                    ImportFirstCheckInPicker(model: model, first: first, isRow: true)
                } header: {
                    Text(ImportFirstCheckInCard.title(first))
                        .privacySensitiveInFeedback()
                } footer: {
                    VStack(alignment: .leading, spacing: Metrics.xs) {
                        Text(verbatim: first.note)
                        if let summary = ImportCheckInCheck.summary(first.before) {
                            AmountSentenceText(summary)
                        }
                    }
                }
                if !first.after.isEmpty || !first.added.isEmpty {
                    Section("After your first check-in") {
                        ImportAfterFirstCheckIn(first: first)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One file on the iPhone: its account, or "Choose Account" in the warning
/// color, with what it covers at the end, over its name on a line of its
/// own. Tapping it opens the account sheet.
private struct ImportFileCompactRow: View {
    let row: ImportFileRow
    let chooseAccount: () -> Void

    var body: some View {
        Button(action: chooseAccount) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(verbatim: row.accountName ?? "Choose Account")
                        .fontWeight(.semibold)
                        .foregroundStyle(row.needsAccount ? Palette.warning : Palette.ink)
                        .lineLimit(1)
                        .privacySensitiveInFeedback(!row.needsAccount)
                    Image(systemName: "chevron.down")
                        .font(.app(.caption).weight(.semibold))
                        .foregroundStyle(row.needsAccount ? Palette.warning : Palette.secondaryInk)
                        .accessibilityHidden(true)
                    Spacer(minLength: Metrics.s)
                    if let covers = row.covers {
                        Text(covers)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback()
                    }
                }
                Text(verbatim: row.name)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .privacySensitiveInFeedback()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Chooses its account")
    }
}

// MARK: - Layout

/// Its children side by side, each a share of the width by its weight,
/// centered on the row's height: the Files table's columns. Like
/// ``EqualColumns``, the columns never depend on what the children would
/// like to be.
struct ImportWeightedColumns: Layout {
    var weights: [CGFloat]
    var spacing: CGFloat = Metrics.l
    /// The width when the parent offers none.
    private static let fallbackWidth: CGFloat = 800

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? Self.fallbackWidth
        let widths = columnWidths(width, count: subviews.count)
        let height = zip(subviews, widths).map { subview, width in
            subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(bounds.width, count: subviews.count)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: nil))
            x += width + spacing
        }
    }

    private func columnWidths(_ width: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        let used = (0..<count).map { $0 < weights.count ? weights[$0] : 1 }
        let total = used.reduce(0, +)
        let free = max(0, width - spacing * CGFloat(count - 1))
        return used.map { total > 0 ? free * $0 / total : 0 }
    }
}
