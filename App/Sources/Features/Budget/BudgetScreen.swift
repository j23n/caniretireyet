import Model
import Planner
import SwiftUI
import Tracker

/// Budget (UI.md, "Budget"): a month's or a year's spending against the main
/// plan's budgets, by category, and a month in retirement. Its budgets have the change being tried,
/// which the bar at the bottom undoes or keeps (``TrialBar``). Where there's
/// room, changing them is a column beside it.
struct BudgetScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var width: CGFloat = 0

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    private var words: BudgetWords {
        BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                    spending: saved?.spending)
    }

    /// Whether no spending is recorded yet.
    private var isEmpty: Bool { budgets.years.allSatisfy(\.isEmpty) }

    /// Whether changing the budget has a column of its own.
    private var changesBeside: Bool {
        guard layout.isWide, width - 2 * layout.gutter >= 820, let saved else { return false }
        return saved.spending.hasBudgets
    }

    var body: some View {
        @Bindable var navigation = navigation
        ScrollView {
            Group {
                if isEmpty, saved == nil {
                    nothing
                } else if changesBeside, let saved {
                    HStack(alignment: .top, spacing: Metrics.m) {
                        page
                        ChangeBudgetColumn(planID: saved.id)
                            .frame(width: 330)
                    }
                } else {
                    page
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: changesBeside ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            // Outside the page's own limit, which the column lifts.
            .measuringPageWidth($width)
        }
        .background(Palette.page)
        .navigationTitle("Budget")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        .safeAreaInset(edge: .bottom) {
            if !changesBeside {
                TrialBar(inMondays: true)
                    .padding(.horizontal, layout.gutter)
                    .padding(.bottom, Metrics.s)
            }
        }
        .sheet(item: $navigation.budgetSheet) { sheet in
            BudgetSheetView(sheet: sheet)
        }
        .onChange(of: navigation.budgetSheet) { _, sheet in
            // It's on the page already.
            if sheet == .change, changesBeside { navigation.budgetSheet = nil }
        }
        .keepsPlanUpToDate()
    }

    @ViewBuilder
    private var nothing: some View {
        ContentUnavailableView {
            Label("No spending yet", systemImage: AppSymbol.budget)
        } description: {
            Text("Budget shows where your money goes, from your bank’s transactions.")
        } actions: {
            Button("Import a File…") { navigation.startImport() }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 360)
    }

    private var page: some View {
        @Bindable var navigation = navigation
        let plan = saved.flatMap { trials.plan($0.id) }
        return VStack(alignment: .leading, spacing: Metrics.m) {
            Picker("Show", selection: $navigation.budgetPlace.part) {
                Text("Month").tag(BudgetPlace.Part.month)
                Text("Year").tag(BudgetPlace.Part.year)
                if plan != nil { Text("Retirement").tag(BudgetPlace.Part.retirement) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: layout.isWide ? 330 : .infinity)
            .frame(maxWidth: .infinity)
            switch navigation.budgetPlace.part {
            case .retirement:
                if let plan { RetirementMonth(plan: plan) }
            case .month, .year:
                if isEmpty {
                    nothing
                } else if navigation.budgetPlace.part == .month {
                    month(plan)
                } else {
                    year(plan)
                }
            }
        }
    }

    // MARK: A month

    private var shownMonth: YearMonth {
        let range = budgets.monthRange
        guard let month = navigation.budgetPlace.month else { return range.upperBound }
        return min(max(month, range.lowerBound), range.upperBound)
    }

    @ViewBuilder
    private func month(_ plan: PlanDocument?) -> some View {
        let shown = shownMonth, range = budgets.monthRange
        let month = budgets.month(shown)
        let result = budgets.result(shown, plan: plan)
        BudgetMonthCard(month: month, result: result, words: words,
                        back: shown > range.lowerBound ? { navigation.budgetPlace.month = shown.previous } : nil,
                        on: shown < range.upperBound ? { navigation.budgetPlace.month = shown.next } : nil)
        if month.isEmpty {
            Card {
                Text("Nothing was recorded this month.")
                    .foregroundStyle(Palette.secondaryInk)
            }
        } else {
            BudgetRowsCard(rows: result.flatMap { hasBudgets($0) ? BudgetRow.rows($0, fullAt: library.settings.fullAt) : nil }
                               ?? BudgetRow.rows([month]),
                           months: [month], period: "this month", words: words)
        }
        MissingCard(notes: words.missing(month, accounts: library.library.accounts))
        cards(plan)
    }

    // MARK: A year

    @ViewBuilder
    private func year(_ plan: PlanDocument?) -> some View {
        let years = budgets.years
        if let index = years.firstIndex(where: { $0.year == navigation.budgetPlace.year }) ?? years.indices.last {
            let year = years[index]
            let results = budgets.results(year.months.map(\.month), plan: plan)
            let hasBudgets = results.last.map(hasBudgets) ?? false
            BudgetYearCard(year: year, results: results, words: words,
                           back: index > 0 ? { navigation.budgetPlace.year = years[index - 1].year } : nil,
                           on: index < years.count - 1 ? { navigation.budgetPlace.year = years[index + 1].year } : nil,
                           open: { month in
                navigation.budgetPlace.month = month
                navigation.budgetPlace.part = .month
            })
            BudgetRowsCard(rows: hasBudgets ? BudgetRow.rows(results, fullAt: library.settings.fullAt) : BudgetRow.rows(year.months),
                           months: year.months, period: "a month", words: words)
            MissingCard(notes: words.missing(year))
            cashFlow(year.year)
        }
        cards(plan)
    }

    /// *Where your money went*, in a year with money in and out recorded.
    @ViewBuilder
    private func cashFlow(_ year: Int) -> some View {
        if let saved,
           let progress = plans.planProgress(of: saved.id, document: saved).years.first(where: { $0.year == year }),
           let pay = progress.pay {
            YearCashFlow(year: progress, rate: pay, currency: library.settings.baseCurrency)
                .id(year)
        }
    }

    private func hasBudgets(_ result: BudgetResult) -> Bool { result.rows.contains { $0.category != nil && $0.use.budget > 0 } }

    // MARK: Under the categories

    @ViewBuilder
    private func cards(_ plan: PlanDocument?) -> some View {
        if !budgets.regularPayments.isEmpty {
            CardRows {
                Button { navigation.budgetSheet = .regular } label: {
                    EmojiRow("Regular payments", emoji: "🔁", tint: CategoryTint(.violet),
                             detail: RegularPaymentWords(settings: library.settings,
                                                         currency: library.settings.baseCurrency, locale: locale)
                                 .row(budgets.regularPayments))
                }
                .buttonStyle(.plain)
            }
        }
        if trials.trial == nil {
            if let plan {
                if !plan.spending.hasBudgets {
                    firstBudget
                } else {
                    if let habits = budgets.spendingHabits, navigation.budgetPlace.part == .year {
                        SpareBudgetCard(planID: plan.id, habits: habits, words: words, offersChange: !changesBeside)
                    }
                    if !changesBeside, navigation.budgetPlace.part == .month { planCard(plan) }
                }
            } else {
                noPlan
            }
        }
    }

    private func planCard(_ plan: PlanDocument) -> some View {
        let hasStopped = plan.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate)
        let shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
        return Card("Your plan uses this budget") {
            AmountSentenceText(words.plan(plan.spending[hasStopped ? .retired : .working] / 12, stop: shown.day,
                                          hasStopped: hasStopped))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Change Budget") { navigation.budgetSheet = .change }
                .buttonStyle(.borderedProminent)
                .disabled(!library.canEdit)
        }
    }

    /// The plan has one total for everything.
    private var firstBudget: some View {
        Card("Give each category a budget") {
            Text(budgets.spendingHabits == nil
                 ? "Your plan has one amount for all your spending. Divide it between categories to see each against its budget."
                 : "Your plan has one amount for all your spending. Start from what you usually spend on each category.")
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Set Budgets") { navigation.budgetSheet = .change }
                .buttonStyle(.borderedProminent)
                .disabled(!library.canEdit)
        }
    }

    private var noPlan: some View {
        Card("Budgets belong to a plan") {
            Text("With a plan, each category gets a budget, and you see what it does to the day you can stop.")
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Go to Ahead") { navigation.showPlan() }
                .buttonStyle(.bordered)
        }
    }
}

/// A sheet over Budget.
private struct BudgetSheetView: View {
    let sheet: BudgetSheet

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            switch sheet {
            case .category(let id): BudgetCategoryScreen(category: id)
            case .change: ChangeBudgetScreen()
            case .sort(let months): SortScreen(months: months)
            case .regular: RegularPaymentsScreen()
            case .categories:
                CategoriesScreen()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 620)
        #endif
    }
}

/// What the amounts above leave out, if anything.
private struct MissingCard: View {
    let notes: [AmountSentence]

    var body: some View {
        if !notes.isEmpty {
            Card {
                ForEach(notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(Palette.accent)
                            .accessibilityHidden(true)
                        AmountSentenceText(note)
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.app(.footnote))
                }
            }
        }
    }
}

#Preview("Budget") {
    NavigationStack { BudgetScreen() }.previewEnvironment()
}

#Preview("Budget, nothing recorded") {
    NavigationStack { BudgetScreen() }.previewEnvironment(PreviewLibrary.empty)
}
