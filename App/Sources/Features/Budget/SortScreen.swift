import Importer
import Model
import SwiftUI
import Tracker

/// Sorting a month's spending into groups, one transaction at a time
/// (UI.md, "Sorting"). A tap sorts it and brings the next.
struct SortScreen: View {
    private struct AlwaysKey: Equatable {
        let line: BankLineKey
        let revision: Int
    }

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var month: YearMonth
    @State private var queue = SortQueue()
    @State private var steps: [SortStep] = []
    @State private var history: CategoryHistory?
    /// *Always do this* as it was set for a transaction: the next one
    /// starts as ``SortStep/startsWithAlways(_:in:)`` says.
    @State private var always: (line: BankLineKey, isOn: Bool)?
    /// How it starts for the transaction shown, which reads every line of
    /// its account.
    @State private var starts = Memo<AlwaysKey, Bool>()
    @State private var error: String?

    /// Whether it's a part of finishing the month, which goes on once
    /// they're sorted.
    private let isMonthEnd: Bool

    init(month: YearMonth, isMonthEnd: Bool = false) {
        _month = State(initialValue: month)
        self.isMonthEnd = isMonthEnd
    }

    var body: some View {
        let month = budgets.month(self.month)
        let current = queue.current(in: month)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let line = current?.line, let account = library.library.accounts[line.account] {
                    card(line, account)
                    choices(line)
                    options(line)
                } else {
                    finished(month)
                }
                if let last = steps.last, last.canUndo(in: library.library) { undo(last) }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle(SortWords.title(SortQueue.unsorted(month).count))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        // What's sorted here says where the next ones go.
        .task(id: library.revision) { history = CategoryHistory(library.library) }
    }

    private var words: TransactionWords {
        TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
    }

    // MARK: The transaction

    private func card(_ line: BankLine, _ account: Account) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            LineOrStack(Text(verbatim: line.suggestedPhrase.isEmpty ? TransactionWords.title(of: line, in: words.accounts)
                             : line.suggestedPhrase)
                            .fixedSize(horizontal: false, vertical: true),
                        TransactionAmount(amount: line.amount, currency: account.currency), spread: true)
                .font(.app(.title2).bold())
            Text(verbatim: "\(words.day(line.date, today: .today())), \(account.name)")
                .foregroundStyle(Palette.secondaryInk)
            if line.text != line.suggestedPhrase, !line.text.isEmpty {
                Text(verbatim: line.text)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.app(.callout))
        .foregroundStyle(Palette.ink)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
        .calmCard()
    }

    // MARK: Where it goes

    @ViewBuilder
    private func choices(_ line: BankLine) -> some View {
        let suggestion = history?.suggestion(for: line)
        VStack(spacing: Metrics.s) {
            if let suggestion {
                SuggestionTile(category: library.settings.category(suggestion.category),
                               group: library.settings.category(library.settings.group(of: suggestion.category)),
                               reason: SortWords.reason(suggestion)) { sort(line, into: suggestion.category) }
            }
            GroupTiles(groups: library.settings.visibleGroups.filter { $0.id != suggestion?.category }) {
                sort(line, into: $0)
            }
        }
        .disabled(!library.canEdit)
    }

    @ViewBuilder
    private func options(_ line: BankLine) -> some View {
        if let detail = TransactionWords.always(similar: similar(line), remembers: remembers(line)) {
            Toggle(isOn: Binding(get: { isAlways(line) }, set: { always = (line.key, $0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Always do this for \(line.suggestedPhrase)")
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    Text(verbatim: detail)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(.app(.body))
            .toggleStyle(.switch)
            .tint(Calm.accent)
            .calmCard()
        }
        FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
            NavigationLink("Split It", value: BudgetPage.split(line.key))
            NavigationLink("Something Else…", value: BudgetPage.transaction(line.key))
            Button("Later") { queue.putOff(line.key) }
        }
        .buttonStyle(.calm(.quiet))
    }

    private func isAlways(_ line: BankLine) -> Bool {
        if let always, always.line == line.key { return always.isOn }
        return starts.value(for: AlwaysKey(line: line.key, revision: library.revision)) {
            SortStep.startsWithAlways(line, in: library.library)
        }
    }

    private func similar(_ line: BankLine) -> Int {
        let month = line.date.yearMonth
        return library.library.lines(of: line.account, matching: line.suggestedPhrase, after: month.previous.lastDay,
                                     through: month.lastDay)
            .filter { $0.key != line.key && !$0.isConfirmed }
            .count
    }

    private func remembers(_ line: BankLine) -> Bool {
        !line.suggestedPhrase.isEmpty && library.library.statementProfile(for: line.account) != nil
    }

    private func sort(_ line: BankLine, into category: CategoryID) {
        let always = isAlways(line) && !line.suggestedPhrase.isEmpty
        change {
            var step: SortStep?
            try library.update { step = SortStep(line, into: category, always: always, library: &$0) }
            if let step { steps.append(step) }
        }
    }

    // MARK: Taking the last one back

    private func undo(_ step: SortStep) -> some View {
        let category = library.settings.category(step.category)
        let name = step.before.first?.suggestedPhrase ?? ""
        return LineOrStack(
            Text(verbatim: "\(name) went to \(category.effectiveEmoji) \(category.name)"
                    + (step.before.count > 1 ? ", and \(step.before.count - 1) more" : ""))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(),
            Button("Undo") {
                change {
                    try library.update { step.undo(in: &$0) }
                    steps.removeLast()
                }
            }
            .buttonStyle(.calm(.quiet))
            .disabled(!library.canEdit),
            spread: true)
            .font(.app(.callout))
    }

    // MARK: Nothing left

    private func finished(_ month: BudgetMonth) -> some View {
        let putOff = queue.putOff(in: month)
        let range = budgets.monthRange
        let earlier = SortQueue.earlier(than: self.month, in: budgets.months(12, through: self.month)
            .filter { range.contains($0.month) })
        let closes = closesMonth(month.month)
        return VStack(alignment: .leading, spacing: Metrics.l) {
            if putOff == 0, !month.isEmpty {
                MonthSortedView(month: month)
            } else {
                VStack(alignment: .leading, spacing: Metrics.l) {
                    Text(verbatim: putOff == 0 ? "🎉" : "🕰️")
                        .font(.app(.largeTitle))
                        .accessibilityHidden(true)
                    Text(verbatim: SortWords.done(putOff: putOff))
                        .font(.app(.title2).bold())
                        .foregroundStyle(Palette.ink)
                }
                .calmCard()
            }
            if putOff > 0 || earlier != nil {
                FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                    if putOff > 0 {
                        Button("Sort Them Now") { queue.startAgain() }
                    }
                    if let earlier {
                        Button(SortWords.more(earlier, today: .today(), locale: locale)) {
                            self.month = earlier.month
                            queue.startAgain()
                        }
                        .privacySensitiveInFeedback()
                    }
                }
                .buttonStyle(.calm(.quiet))
            }
            if closes {
                Button { navigation.finishMonth() } label: { Text("See What Changed").frame(maxWidth: .infinity) }
                    .buttonStyle(.calm(.main))
            }
            Button { dismiss() } label: { Text("Done").frame(maxWidth: .infinity) }
                .buttonStyle(.calm(closes ? .quiet : .main))
        }
    }

    /// Whether finishing `month` comes next: its check-in is due, and this
    /// page isn't a part of it already.
    private func closesMonth(_ month: YearMonth) -> Bool {
        guard !isMonthEnd, checkIn.status.isActive else { return false }
        let date = checkIn.date ?? checkIn.suggestedDate
        return MonthEnd.month(after: checkIn.status.lastCheckIn, through: date) == month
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

/// The category suggested, in its group's color, with why.
private struct SuggestionTile: View {
    let category: SpendingCategory
    let group: SpendingCategory
    let reason: String
    let choose: () -> Void

    var body: some View {
        let tint = BlockTint(group)
        let shape = RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
        Button(action: choose) {
            HStack(spacing: Metrics.l) {
                Text(verbatim: category.effectiveEmoji)
                    .font(.app(.largeTitle))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: category.name)
                        .font(.app(.title3).bold())
                        .privacySensitiveInFeedback(!category.isBuiltIn)
                    Text(verbatim: reason)
                        .font(.app(.callout))
                        .privacySensitiveInFeedback()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint.ink)
            .padding(Metrics.l)
            .background(tint.surface, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// The groups to choose from, four in a row.
struct GroupTiles: View {
    let groups: [SpendingCategory]
    let choose: (CategoryID) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.s),
                                 count: dynamicTypeSize.isAccessibilitySize ? 2 : 4), spacing: Metrics.s) {
            ForEach(groups) { group in
                GroupTile(group: group, isChosen: false) { choose(group.id) }
            }
        }
    }
}

#Preview("Sorting") {
    NavigationStack { SortScreen(month: "2026-09") }.previewEnvironment()
}
