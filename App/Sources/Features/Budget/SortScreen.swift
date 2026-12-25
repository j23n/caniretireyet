import Importer
import Model
import SwiftUI
import Tracker

/// Sorting the spending that has no category, one transaction at a time
/// (UI.md, "Sorting"), over the months Budget shows.
struct SortScreen: View {
    let months: [YearMonth]

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var queue = SortQueue()
    @State private var steps: [SortStep] = []
    @State private var history: CategoryHistory?
    /// What's chosen for the transaction shown, once it is.
    @State private var choice: Choice?
    @State private var splits: Splitting?
    @State private var newCategory: NewCategoryDraft?
    @State private var error: String?
    /// How many there were to sort when it opened.
    @State private var total: Int?

    /// The transaction being split.
    private struct Splitting: Identifiable {
        let id: BankLineKey
    }

    private struct Choice: Equatable {
        let line: BankLineKey
        var category: CategoryID?
        var similar: Bool
        var remembers: Bool
    }

    var body: some View {
        let shown = budgets.months(months)
        let line = queue.current(in: shown)?.line
        let left = SortQueue.unsorted(shown).count
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let line, let account = library.library.accounts[line.account] {
                    sorting(line, account)
                } else {
                    finished(shown)
                }
                if let last = steps.last, last.canUndo(in: library.library) { undo(last) }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle(line == nil ? "Sort" : SortWords.position(left: left - queue.putOff(in: shown),
                                                                   of: max(total ?? left, left)))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .navigationDestination(for: BankLineKey.self) { BankLineScreen(key: $0) }
        .sheet(item: $splits) { splitting in
            NavigationStack { SplitScreen(key: splitting.id) }
                .fullHeightSheet()
        }
        .newCategoryAlert($newCategory) { id in
            if let line { update(line) { $0.category = id } }
        }
        .onAppear { total = total ?? left }
        // What's sorted here says where the next ones go.
        .task(id: library.revision) { history = CategoryHistory(library.library) }
    }

    // MARK: The transaction

    @ViewBuilder
    private func sorting(_ line: BankLine, _ account: Account) -> some View {
        let suggestion = history?.suggestion(for: line)
        let choice = choice(for: line, suggestion: suggestion)
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                LineOrStack(
                    Text(verbatim: TransactionWords.title(of: line, in: library.library.accounts))
                        .font(.app(.headline))
                        .fixedSize(horizontal: false, vertical: true),
                    AmountText(line.amount, currency: account.currency, precision: .cents, signed: true)
                        .font(.app(.title3).bold()),
                    spread: true)
                    .foregroundStyle(Palette.ink)
                Text(verbatim: "\(AmountFormat.mediumDate(line.date, locale: locale)) · \(account.name)")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
        }
        Card("Category") {
            CategoryChoice(selection: Binding { choice.category } set: { category in
                update(line) { $0.category = category }
            }, add: { newCategory = NewCategoryDraft() })
            if let suggestion, choice.category == suggestion.category {
                Text(verbatim: SortWords.reason(suggestion))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .disabled(!library.canEdit)
        toggles(line, choice)
        HStack(spacing: Metrics.s) {
            Button { queue.putOff(line.key) } label: { Text("Skip").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
            Button { save(line, choice) } label: { Text("Save and Next").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .disabled(choice.category == nil || !library.canEdit)
        }
        .controlSize(.large)
        FlowRows(spacing: Metrics.xl, lineSpacing: Metrics.s) {
            Button("Split…") { splits = Splitting(id: line.key) }
            NavigationLink("It wasn’t spending…", value: line.key)
        }
        .buttonStyle(.borderless)
        .frame(maxWidth: .infinity)
        .padding(.top, Metrics.xs)
    }

    @ViewBuilder
    private func toggles(_ line: BankLine, _ choice: Choice) -> some View {
        let others = similar(line), remembers = canRemember(line)
        if others > 0 || remembers {
            Card {
                if others > 0 {
                    Toggle(isOn: Binding { choice.similar } set: { isOn in update(line) { $0.similar = isOn } }) {
                        Text(verbatim: "The same for \(others == 1 ? "the other one" : "the \(others) others") from "
                            + line.suggestedPhrase)
                            .privacySensitiveInFeedback()
                    }
                }
                if others > 0, remembers { Divider() }
                if remembers {
                    Toggle("Remember it for the next import",
                           isOn: Binding { choice.remembers } set: { isOn in update(line) { $0.remembers = isOn } })
                }
            }
            .toggleStyle(.rowSwitch)
            .disabled(!library.canEdit)
        }
    }

    /// What's chosen for `line`: as it was set, else the suggestion.
    private func choice(for line: BankLine, suggestion: CategoryHistory.Suggestion?) -> Choice {
        if let choice, choice.line == line.key { return choice }
        let always = SortStep.startsWithAlways(line, in: library.library)
        return Choice(line: line.key, category: suggestion?.category, similar: always, remembers: always)
    }

    private func update(_ line: BankLine, _ edit: (inout Choice) -> Void) {
        var next = choice(for: line, suggestion: history?.suggestion(for: line))
        edit(&next)
        choice = next
    }

    /// The days whose transactions like it go along.
    private var days: (after: CalendarDate, through: CalendarDate) {
        let first = months.min() ?? budgets.latestMonth, last = months.max() ?? first
        return (first.previous.lastDay, last.lastDay)
    }

    private func similar(_ line: BankLine) -> Int {
        guard !line.suggestedPhrase.isEmpty else { return 0 }
        return library.library.lines(of: line.account, matching: line.suggestedPhrase, after: days.after,
                                     through: days.through)
            .filter { $0.key != line.key && !$0.isConfirmed }
            .count
    }

    private func canRemember(_ line: BankLine) -> Bool {
        !line.suggestedPhrase.isEmpty && library.library.statementProfile(for: line.account) != nil
    }

    private func save(_ line: BankLine, _ choice: Choice) {
        guard let category = choice.category else { return }
        change {
            var step: SortStep?
            try library.update {
                step = SortStep(line, into: category, similar: choice.similar && similar(line) > 0,
                                remembers: choice.remembers && canRemember(line), after: days.after,
                                through: days.through, library: &$0)
            }
            if let step { steps.append(step) }
        }
    }

    // MARK: Taking the last one back

    private func undo(_ step: SortStep) -> some View {
        let category = library.settings.category(step.category)
        let name = step.before.first.map { TransactionWords.title(of: $0, in: library.library.accounts) } ?? ""
        let others = step.before.count - 1
        return LineOrStack(
            Text(verbatim: "\(name) went to \(category.name)" + (others > 0 ? ", and \(others) more" : "") + ".")
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(),
            Button("Undo") {
                change {
                    try library.update { step.undo(in: &$0) }
                    steps.removeLast()
                }
            }
            .buttonStyle(.borderless)
            .disabled(!library.canEdit),
            spread: true)
            .font(.app(.footnote))
            .padding(.horizontal, Metrics.l)
    }

    // MARK: Nothing left

    private func finished(_ shown: [BudgetMonth]) -> some View {
        let putOff = queue.putOff(in: shown)
        return VStack(spacing: Metrics.l) {
            ContentUnavailableView {
                Label(SortWords.done(putOff: putOff), systemImage: putOff == 0 ? "checkmark.circle" : "clock")
            } description: {
                Text(putOff == 0 ? "All of your spending here has a category."
                     : "The ones you skipped count under Everything else until they have a category.")
            } actions: {
                if putOff > 0 {
                    Button("Sort Them Now") { queue.startAgain() }
                        .buttonStyle(.bordered)
                }
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 320)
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

#Preview("Sorting") {
    NavigationStack { SortScreen(months: ["2026-09"]) }.previewEnvironment()
}
