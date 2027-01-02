import Importer
import Model
import SwiftUI
import Tracker

/// Sorting the spending that has no category (UI.md, "Sorting"): all of it
/// on one page, over the months given. A tap on a transaction's check says
/// yes to its suggestion; a tap on its row opens a sheet to choose
/// (``SortCategoryScreen``). What's sorted stays in the list, and the last
/// step floats over the page with *Undo*.
struct SortScreen: View {
    let months: [YearMonth]
    /// Lists these alone, where a page shows only some of the months'.
    var only: Set<BankLineKey>?
    /// The days whose transactions like one go along, when they aren't the
    /// whole ``months``: an account's month can start in the middle of one.
    var within: SortDays?

    @Environment(LibraryStore.self) private var library
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(\.dismiss) private var dismiss
    @State private var list = SortList()
    @State private var steps: [SortStep] = []
    @State private var history: CategoryHistory?
    @State private var open: Open?
    @State private var error: String?

    /// The transaction whose sheet is open.
    private struct Open: Identifiable {
        let id: BankLineKey
    }

    private var unsorted: [MonthLine] {
        SortQueue.unsorted(spendingStore.months(months)).filter { only?.contains($0.id) ?? true }
    }

    var body: some View {
        let unsorted = unsorted
        let rows = list.rows(unsorted: unsorted, library: library.library, history: history)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text(verbatim: SortWords.title(left: unsorted.count))
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                if !unsorted.isEmpty {
                    note("\(InputWords.tap) the check to say yes, or the row to choose something else.")
                }
                if !rows.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            if row.id != rows.first?.id { Divider() }
                            SortRowView(row: row, accept: { accept([row]) }, open: { open = Open(id: row.id) })
                        }
                    }
                    .cardSurface()
                    .disabled(!library.canEdit)
                }
                if unsorted.isEmpty {
                    Label("All of your spending here has a category.", systemImage: "checkmark")
                        .foregroundStyle(Palette.good)
                } else {
                    note("The transactions you leave count under No category yet.")
                }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.page)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom(rows.filter { $0.suggestion != nil }) }
        .navigationTitle("Sort")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .sheet(item: $open) { open in
            if let row = rows.first(where: { $0.id == open.id }),
               let account = library.library.accounts[row.line.account] {
                NavigationStack {
                    SortCategoryScreen(row: row, account: account, days: days) { try settle(row.line, $0) }
                }
                #if os(macOS)
                .frame(minWidth: 440, minHeight: 560)
                #else
                .presentationDetents([.fraction(0.8), .large])
                #endif
            }
        }
        .onAppear { follow() }
        // What's sorted here says where the next ones go.
        .onChange(of: library.revision) { _, _ in follow() }
    }

    private func follow() {
        list.add(unsorted)
        history = CategoryHistory(library.library)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The bottom

    /// The last step with *Undo*, over the button that says yes to every
    /// suggestion while there are some.
    @ViewBuilder
    private func bottom(_ suggested: [SortList.Row]) -> some View {
        VStack(spacing: 0) {
            if let last = steps.last, library.canEdit, last.canUndo(in: library.library) {
                FloatingPill(text: AmountSentence(last.words), isPersonal: true) { undo(last) }
            }
            if !suggested.isEmpty {
                Button { accept(suggested) } label: {
                    Text(verbatim: SortWords.accept(suggested.count)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!library.canEdit)
                .padding(.horizontal, Metrics.l)
                .padding(.vertical, Metrics.s)
                .background(.bar)
            }
        }
    }

    // MARK: Steps

    /// The days whose transactions like it go along.
    private var days: SortDays {
        if let within { return within }
        let first = months.min() ?? spendingStore.latestMonth, last = months.max() ?? first
        return SortDays(after: first.previous.lastDay, through: last.lastDay)
    }

    private func accept(_ rows: [SortList.Row]) {
        change {
            var step: SortStep?
            try library.update { step = SortStep(accepting: rows, library: &$0) }
            took(step)
        }
    }

    /// Saves what the sheet says and closes it.
    private func settle(_ line: BankLine, _ edit: MonthLineEdit) throws {
        let days = days
        var step: SortStep?
        try library.update { step = SortStep(line, edit, after: days.after, through: days.through, library: &$0) }
        took(step)
        error = nil
        open = nil
    }

    private func took(_ step: SortStep?) {
        guard let step else { return }
        steps.append(step)
        AccessibilityNotification.Announcement(step.words).post()
    }

    private func undo(_ step: SortStep) {
        change {
            try library.update { step.undo(in: &$0) }
            steps.removeLast()
        }
    }

    private func change(_ save: () throws -> Void) {
        do {
            try save()
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// The days whose transactions like it can be sorted with one.
struct SortDays: Hashable, Sendable {
    let after: CalendarDate
    let through: CalendarDate
}

/// A transaction in the list: who it's from and the amount, under them its
/// category, with a question mark while it's only suggested, and the day.
/// At the end, the check.
private struct SortRowView: View {
    let row: SortList.Row
    let accept: () -> Void
    let open: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var check: CGFloat = 30

    /// What the row says of its category.
    private struct What {
        var emoji: String?
        var words: String
        var tint: CategoryTint
        /// Whether a tap is needed to choose one.
        var isOpen = false
    }

    var body: some View {
        let what = what
        HStack(spacing: 0) {
            Button(action: open) { about(what) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens it to choose a category.")
            mark(what)
                .frame(width: 54)
        }
        .frame(minHeight: 68)
    }

    private var what: What {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        if row.isSorted {
            let line = words.what(row.line)
            return What(emoji: line.emoji, words: line.words, tint: line.group.map { CategoryTint($0) } ?? .neutral)
        }
        guard let suggested = row.suggestion?.category else {
            return What(emoji: nil, words: "Choose", tint: .neutral, isOpen: true)
        }
        let category = library.settings.category(suggested)
        let group = library.settings.category(library.settings.group(of: suggested))
        return What(emoji: category.effectiveEmoji, words: "\(category.name)?", tint: CategoryTint(group))
    }

    private var title: String { TransactionWords.title(of: row.line, in: library.library.accounts) }

    private func about(_ what: What) -> some View {
        let lines = dynamicTypeSize.isAccessibilitySize ? 3 : 1
        return HStack(spacing: Metrics.m) {
            Text(verbatim: what.emoji ?? "?")
                .font(.app(.title3).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .frame(width: tile, height: tile)
                .background(what.tint.surface,
                            in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(verbatim: title)
                        .fontWeight(.medium)
                        .lineLimit(lines)
                    Spacer(minLength: 0)
                    AmountText(-row.line.amount, currency: library.library.accounts[row.line.account]?.currency,
                               precision: .cents)
                        .layoutPriority(1)
                }
                .foregroundStyle(Palette.ink)
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(verbatim: what.words)
                        .fontWeight(.semibold)
                        .foregroundStyle(what.isOpen ? Palette.accent : what.tint.ink)
                        .lineLimit(lines)
                    Spacer(minLength: 0)
                    Text(verbatim: AmountFormat.shortDate(row.line.date, relativeTo: .today(), locale: locale))
                        .foregroundStyle(Palette.secondaryInk)
                        .layoutPriority(1)
                }
                .font(.app(.subheadline))
            }
            .multilineTextAlignment(.leading)
        }
        .padding(.leading, Metrics.m)
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }

    /// A check to tap for the suggestion, a filled one once it's sorted, or
    /// where there's nothing to say yes to the way to choose.
    @ViewBuilder
    private func mark(_ what: What) -> some View {
        if row.isSorted {
            circle
                .foregroundStyle(.white)
                .background(Palette.good, in: Circle())
                .accessibilityLabel("Sorted")
        } else if what.isOpen {
            RowChevron()
        } else {
            Button(action: accept) {
                circle
                    .foregroundStyle(Palette.accent)
                    .overlay { Circle().strokeBorder(Palette.accent, lineWidth: 1.5) }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Yes, \(title) was for \(what.words.dropLast())"))
        }
    }

    private var circle: some View {
        Image(systemName: "checkmark")
            .font(.app(.footnote).bold())
            .frame(width: check, height: check)
    }
}

#Preview("Sorting") {
    NavigationStack { SortScreen(months: ["2026-09"]) }.previewEnvironment()
}
