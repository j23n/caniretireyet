import Model
import SwiftUI
import Tracker

/// A month on ``BudgetScreen``: what came in, went out and was kept, where
/// it went as blocks, by group or by category, and each group against its
/// budget.
struct BudgetMonthView: View {
    let month: BudgetMonth
    /// The plan whose budgets count, with the change being tried.
    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    var body: some View {
        if month.isEmpty {
            empty
        } else {
            let budget = budgets.budget(for: month.month, plan: plan)
            let uses = budget.map(month.uses(of:))
            BudgetTiles(cameIn: month.cameIn, wentOut: month.wentOut, kept: month.kept)
            blocks(uses)
            BudgetNotes(notes: BudgetScreenWords.notes(month, locale: locale) { id in
                library.library.accounts[id]?.name ?? id.rawValue
            })
            if let uses {
                againstBudget(uses)
            } else if let plan {
                // A plan with one total for all its spending.
                DivideBudgetCard(plan: plan, title: "No group has a budget yet")
            }
            regular
        }
    }

    @ViewBuilder
    private var regular: some View {
        // They're as of the latest month, so an earlier one doesn't say them.
        if month.month == budgets.latestMonth, case let payments = budgets.regularPayments, !payments.isEmpty {
            let words = RegularPaymentWords(settings: library.settings, currency: library.baseCurrency, locale: locale)
            CalmRow(RegularPaymentWords.title(payments), emoji: "📆", detail: words.row(payments)) {
                navigation.budgetPath.append(BudgetPage.regular)
            }
            .calmCard()
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("Nothing is recorded in this month.")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Text("Bring in your bank’s files to see where the money went.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Bring In Files…") { navigation.startImport() }
                .buttonStyle(.calm(.quiet))
                .disabled(!library.canEdit)
        }
        .calmCard()
    }

    // MARK: Where it went

    /// The blocks that aren't a group of spending.
    private enum Other: String {
        case kept = "budget:kept"
        case tax = "budget:tax"
        case notSorted = "budget:not-sorted"
    }

    /// The groups with spending, in the library's order: blocks take the
    /// order of their amounts themselves, unless amounts are hidden.
    private var groups: [CategorySpending.Entry] {
        let order = library.settings.allGroups.map(\.id)
        func place(_ entry: CategorySpending.Entry) -> Int { order.firstIndex(of: entry.category) ?? order.count }
        return month.spending.entries.filter { $0.amount > 0 }
            .sorted { (place($0), $0.category) < (place($1), $1.category) }
    }

    private func category(_ id: CategoryID) -> SpendingCategory {
        plan.map { library.settings.category(id, in: $0.spending) } ?? library.settings.category(id)
    }

    private func categories(of group: CategoryID) -> [CategorySpending.Entry] {
        month.spending.categories(in: group).filter { $0.amount > 0 }
    }

    @ViewBuilder
    private func blocks(_ uses: BudgetMonth.Uses?) -> some View {
        let groups = self.groups
        let count = groups.reduce(0) { $0 + categories(of: $1.category).count }
        // Categories say more only when a group has several.
        let hasCategories = count > groups.count
        VStack(alignment: .leading, spacing: Metrics.m) {
            if hasCategories, navigation.budgetPlace.showsCategories {
                NestedBlockMap(groups: groups.map { categoryBlocks($0.category) } + others.map { [$0] }, height: 520,
                               open: open)
            } else {
                BlockMap(blocks: groups.map { block($0, uses) } + others, height: 380, open: open)
            }
            if hasCategories {
                @Bindable var navigation = navigation
                Picker("Blocks", selection: $navigation.budgetPlace.showsCategories) {
                    Text(verbatim: Wording.count(groups.count, "group")).tag(false)
                    Text(verbatim: "All \(count) categories").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    private func block(_ entry: CategorySpending.Entry, _ uses: BudgetMonth.Uses?) -> Block {
        let use = uses?.groups.first { $0.category == entry.category }?.use
        return Block(category(entry.category), area: entry.amount.doubleValue, value: .amount(entry.amount),
                     spokenDetail: use.map { BudgetScreenWords.spoken($0, currency: month.currency, locale: locale) })
    }

    /// A group's categories in the group's color.
    private func categoryBlocks(_ group: CategoryID) -> [Block] {
        let tint = BlockTint(category(group))
        return categories(of: group).map { entry in
            let category = category(entry.category)
            return Block(id: category.id.rawValue, name: category.name, emoji: category.effectiveEmoji, tint: tint,
                         area: entry.amount.doubleValue, value: .amount(entry.amount), isPersonal: !category.isBuiltIn)
        }
    }

    /// What's kept, tax, and what no category explains.
    private var others: [Block] {
        func block(_ id: Other, _ name: String, _ emoji: String, _ tint: BlockTint, _ amount: Decimal) -> Block? {
            amount > 0 ? Block(id: id.rawValue, name: name, emoji: emoji, tint: tint, area: amount.doubleValue,
                               value: .amount(amount)) : nil
        }
        return [block(.notSorted, "Not sorted", "❔", .neutral, month.notSorted),
                block(.tax, "Tax", "🏛️", .neutral, month.tax),
                block(.kept, "You kept", "🌴", .kept, month.kept)].compactMap { $0 }
    }

    /// A group opens its page, and so does a category. What's kept opens the
    /// year, tax its transactions, and what isn't sorted the page to sort it.
    private func open(_ block: Block) {
        switch Other(rawValue: block.id) {
        case .kept:
            navigation.budgetPlace.year = month.month.year
            navigation.budgetPlace.part = .year
        case .tax: showTransactions(.tax)
        case .notSorted:
            // What no transaction says can't be sorted, only looked at.
            if SortQueue.unsorted(month).isEmpty {
                showTransactions(.notSorted)
            } else {
                navigation.budgetPath.append(BudgetPage.sort(month.month))
            }
        case nil:
            open(month.spending.group(of: CategoryID(rawValue: block.id)))
        }
    }

    private func showTransactions(_ filter: BudgetLineFilter) {
        navigation.budgetPlace.month = month.month
        navigation.budgetPlace.filter = filter
        navigation.budgetPlace.search = ""
        navigation.budgetPlace.part = .transactions
    }

    private func open(_ group: CategoryID) {
        navigation.budgetPath.append(PlanPage.group(group, month: month.month))
    }

    // MARK: The budget

    private func againstBudget(_ uses: BudgetMonth.Uses) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(spacing: Metrics.s) {
                Text(verbatim: BudgetScreenWords.heading(keepsBudget: budgets.keepsBudget(month.month),
                                                         isLatest: month.month >= budgets.latestMonth))
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.s)
                Button("Change") { navigation.budgetPath.append(BudgetPage.change) }
                    .buttonStyle(.calm(.quiet))
                    .accessibilityLabel("Change your budget")
            }
            VStack(alignment: .leading, spacing: Metrics.s) {
                ForEach(ordered(uses.groups)) { group in
                    row(group)
                }
                if let rest = uses.rest {
                    BudgetUseRow(name: "Everything else", emoji: "🧺", use: rest, tint: .neutral)
                        .padding(.vertical, Metrics.xs)
                }
            }
            .calmCard()
            if let others = BudgetScreenWords.others(uses.restGroups.map { category($0).name }) {
                AmountSentenceText(AmountSentence(others))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The most spent first, or in the library's order while amounts are
    /// hidden, since an order by them gives them away.
    private func ordered(_ groups: [BudgetMonth.GroupUse]) -> [BudgetMonth.GroupUse] {
        guard redactionReasons.hidesAmounts else { return groups }
        let order = library.settings.allCategories.map(\.id)
        func place(_ group: BudgetMonth.GroupUse) -> Int { order.firstIndex(of: group.category) ?? order.count }
        return groups.sorted { (place($0), $0.category) < (place($1), $1.category) }
    }

    private func row(_ group: BudgetMonth.GroupUse) -> some View {
        let category = category(group.category)
        let tint = BlockTint(category)
        let parts = navigation.budgetPlace.showsCategories
            ? ordered(budgets.parts(of: group.category, in: month, plan: plan)) : []
        return VStack(alignment: .leading, spacing: Metrics.s) {
            Button {
                open(group.category)
            } label: {
                BudgetUseRow(category: category, use: group.use, tint: tint)
                    .padding(.vertical, Metrics.xs)
                    .frame(minHeight: Calm.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if parts.count > 1 {
                ForEach(parts) { part in
                    BudgetUseRow(category: self.category(part.category), use: part.use, tint: tint)
                        .padding(.leading, Metrics.xl)
                }
            }
        }
    }
}
