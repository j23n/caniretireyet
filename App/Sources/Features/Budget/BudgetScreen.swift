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
    @Environment(FilesStore.self) private var files
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var width: CGFloat = 0
    /// Whether the column gives pay its jobs, though little waits for one.
    @State private var givesJobs = false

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

    /// The pay to give jobs beside the page: while new pay waits, or once
    /// it's asked for.
    private var givesBeside: PayPlan? {
        guard let pay = payBeside, pay.isWaiting || givesJobs else { return nil }
        return pay
    }

    /// The pay whose jobs have room beside the page: not while a budget is
    /// being tried, which the column shows then.
    private var payBeside: PayPlan? {
        guard changesBeside, navigation.budgetPlace.part == .month, trials.trial == nil,
              let pay = budgets.payPlan, pay.payMonth != nil else { return nil }
        return pay
    }

    /// Whether the column beside the page shows what `sheet` would.
    private func isBeside(_ sheet: BudgetSheet) -> Bool {
        switch sheet {
        case .giveJobs: payBeside != nil
        case .change: changesBeside && payBeside?.isWaiting != true
        default: false
        }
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
                        Group {
                            if let pay = givesBeside {
                                GiveJobsColumn(plan: pay)
                            } else {
                                ChangeBudgetColumn(planID: saved.id)
                            }
                        }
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
            ToolbarItem(placement: .primaryAction) { paidInCashButton }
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
            guard let sheet, isBeside(sheet) else { return }
            givesJobs = sheet == .giveJobs
            navigation.budgetSheet = nil
        }
        .onChange(of: library.settings.payJobs) { givesJobs = false }
        .keepsPlanUpToDate()
    }

    /// *Paid in Cash*: the one kind of spending that's typed. The Mac's
    /// toolbar has its name too.
    private var paidInCashButton: some View {
        Button("Paid in Cash", systemImage: "plus") { navigation.payInCash() }
            #if os(macOS)
            .labelStyle(.titleAndIcon)
            #endif
            .disabled(!library.canEdit)
            .help("Type what you paid in cash")
    }

    @ViewBuilder
    private var nothing: some View {
        ContentUnavailableView {
            Label("No spending yet", systemImage: AppSymbol.budget)
        } description: {
            Text("Budget shows where your money goes, from your bank’s transactions.")
        } actions: {
            Button("Add Files…") { files.pick() }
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
        let back = shown > range.lowerBound ? { navigation.budgetPlace.month = shown.previous } : nil
        let on = shown < range.upperBound ? { navigation.budgetPlace.month = shown.next } : nil
        // What's left is what there is now, so only the latest month has it.
        let pay = budgets.payPlan.flatMap { $0.month == shown ? $0 : nil }
        if let pay {
            PayPlanCards(plan: pay, month: month, result: result,
                         words: PayJobWords(library: library, budgets: budgets, locale: locale),
                         givesBeside: givesBeside != nil, back: back, on: on)
            unsorted(month)
        } else {
            BudgetMonthCard(month: month, result: result, words: words, upTo: upTo(shown), back: back, on: on)
        }
        if pay != nil {
            EmptyView()
        } else if month.isEmpty {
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

    /// The day the files go to, for a month they end in: what came after it isn't here yet.
    private func upTo(_ month: YearMonth) -> CalendarDate? {
        let records = library.records
        let ends = records.accounts.values.filter { $0.isOnBudget && $0.isOpen(on: month.lastDay) }
            .compactMap { records.coverage(of: $0.id).map(\.last).max() }
        return ends.min().flatMap { month.contains($0) && $0 < month.lastDay ? $0 : nil }
    }

    /// What still has to be sorted, which ``BudgetRowsCard`` says otherwise.
    @ViewBuilder
    private func unsorted(_ month: BudgetMonth) -> some View {
        if let left = words.notSorted([month]) {
            HStack(spacing: Metrics.m) {
                AmountSentenceText(left)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Sort \(SortQueue.unsorted(month).count)") { navigation.budgetSheet = .sort([month.month]) }
                    .buttonStyle(.bordered)
            }
            .onCard()
        }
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
        let hasRegular = !budgets.regularPayments.isEmpty
        let offersJobs = library.settings.payJobs != nil || plan?.spending.hasBudgets == true
        if hasRegular || offersJobs {
            CardRows {
                if hasRegular {
                    Button { navigation.budgetSheet = .regular } label: {
                        EmojiRow("Regular payments", emoji: "🔁", tint: CategoryTint(.violet),
                                 detail: RegularPaymentWords(settings: library.settings,
                                                             currency: library.settings.baseCurrency, locale: locale)
                                     .row(budgets.regularPayments))
                    }
                    .buttonStyle(.plain)
                }
                if offersJobs {
                    Button { navigation.budgetSheet = .payJobs } label: {
                        EmojiRow("Give pay a job", emoji: "💵", tint: CategoryTint(.green), detail: payJobsDetail)
                    }
                    .buttonStyle(.plain)
                }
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

    private var payJobsDetail: AmountSentence {
        guard let since = library.settings.payJobs?.since else { return "Off. Say what your pay is for once it’s in" }
        return AmountSentence("On since \(words.month(since))")
    }

    private func planCard(_ plan: PlanDocument) -> some View {
        let hasStopped = plan.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate)
        let shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
        return Card("Your plan uses this budget") {
            AmountSentenceText(words.plan(plan.spending[hasStopped ? .retired : .working] / 12, stop: shown.day,
                                          hasStopped: hasStopped))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if library.settings.payJobs != nil {
                Text("Giving pay a job doesn’t change the budget.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            case .payJobs: PayJobsScreen()
            case .giveJobs: GiveJobsScreen()
            case .move(let move): MoveMoneyScreen(move: move)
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
