import Charts
import Model
import Planner
import SwiftUI
import Tracker

/// One group of spending (UI.md, "A group of spending"): how much longer you
/// work to pay for it, its budget in the main plan until you stop and after,
/// and what was spent on it in `month` (the latest one when `nil`) and the
/// eleven before. Moving a budget tries it (``TrialStore``).
struct SpendingGroupScreen: View {
    let group: CategoryID
    var month: YearMonth?

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            SpendingGroupView(group: group, month: month)
                .padding(.horizontal, layout.gutter)
                .padding(.vertical, Metrics.s)
                .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .personalNavigationTitle(trials.category(group, in: library).name, hidden: "Spending")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

private extension TrialStore {
    /// A group or a category as the main plan has it, with the change being tried.
    func category(_ id: CategoryID, in library: LibraryStore) -> SpendingCategory {
        guard let saved = library.mainPlan ?? library.sortedPlans.first, let plan = plan(saved.id) else {
            return library.settings.category(id)
        }
        return library.settings.category(id, in: plan.spending)
    }
}

/// What ``SpendingGroupScreen`` shows, which is also beside the Plan
/// screen's blocks where there's room.
struct SpendingGroupView: View {
    let group: CategoryID
    var month: YearMonth?

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    private var category: SpendingCategory { trials.category(group, in: library) }
    private var tint: BlockTint { BlockTint(category) }
    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        let month = budgets.month(self.month ?? budgets.latestMonth)
        VStack(alignment: .leading, spacing: Metrics.l) {
            if let saved, let plan = trials.plan(saved.id) {
                header(plan, saved: saved)
                // A plan with one total has no budget for a group.
                if !plan.spending.lines.isEmpty { sliders(plan, saved: saved) }
                parts(plan, month: month)
                spent(plan, month: month)
            } else {
                name.foregroundStyle(tint.ink).padding(Metrics.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius,
                                                                   style: .continuous))
                parts(nil, month: month)
                spent(nil, month: month)
            }
        }
    }

    // MARK: How long you work for it

    private func header(_ plan: PlanDocument, saved: PlanDocument) -> some View {
        let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
        let results = plans.results(of: saved.id)
        let without = results?.groupTimes?.first { $0.group == group }?.without
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .top) {
                Text(verbatim: category.effectiveEmoji)
                    .font(.app(.largeTitle))
                    .accessibilityHidden(true)
                Spacer(minLength: Metrics.s)
                if let title = shown.title(locale: locale) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("You can stop")
                        Text(verbatim: title).fontWeight(.semibold)
                    }
                    .font(.app(.subheadline))
                    .privacySensitiveInFeedback()
                }
            }
            if let without, let results, let weeks = weeks(without, plan: plan, saved: saved, shown: shown,
                                                           results: results) {
                Text(verbatim: weeks > 0 ? StopWords.length(ofWeeks: weeks, locale: locale) : "No time")
                    .font(.app(.largeTitle).bold())
                    .contentTransition(.numericText())
                    .privacySensitiveInFeedback()
                Text(verbatim: sentence(without))
                    .font(.app(.callout))
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            } else {
                name
            }
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(verbatim: category.name)
            .font(.app(.title).bold())
            .privacySensitiveInFeedback(!category.isBuiltIn)
    }

    /// How much longer you work for the group. While only its budget differs
    /// from the plan the results are for, the day without it stays, so its
    /// time follows the budget; with other changes it's the results'.
    private func weeks(_ without: StopDay, plan: PlanDocument, saved: PlanDocument, shown: StopDayShown,
                       results: PlanResults) -> Int? {
        guard let stop = results.headline.earliestMonday else { return nil }
        var (tried, kept) = (plan, plans.calculatedPlan(of: saved.id) ?? saved)
        kept.name = tried.name
        tried.spending.removeGroup(group)
        kept.spending.removeGroup(group)
        let day = tried == kept ? shown.day ?? .monday(stop) : .monday(stop)
        return without.weeks(until: day, from: results.start.date)
    }

    private func sentence(_ without: StopDay) -> String {
        switch without {
        case .now: "Without it you could stop today."
        case .monday(let date): "Without it you could stop on \(AmountFormat.longDate(date, locale: locale))."
        case .never: "Without it there's still no date."
        }
    }

    // MARK: The budget

    private func sliders(_ plan: PlanDocument, saved: PlanDocument) -> some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            slider("Budget until you stop", .working, plan: plan, saved: saved)
            slider("After that", .retired, plan: plan, saved: saved)
            ForEach(plan.spending.lines.filter { $0.effectiveGroup == group && $0.isDated }) { line in
                AmountSentenceText(BudgetWords.dated(line, name: category.name,
                                                     currency: library.settings.baseCurrency, locale: locale))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .calmCard()
        .disabled(!library.canEdit)
    }

    private func slider(_ title: String, _ stage: PlanSpending.Stage, plan: PlanDocument, saved: PlanDocument)
        -> some View {
        let before = saved.spending.amount(of: group, stage)
        return CalmMonthlySlider(title: title, amount: plan.spending.amount(of: group, stage) / 12,
                                 limit: CalmMonthlySlider.limit(for: before / 12), tint: tint.solid) { amount in
            // The step nearest the saved budget is that budget, so dragging back ends the trial.
            let yearly = amount > 0 && abs(amount * 12 - before) <= 60 ? before : amount * 12
            trials.change(saved.id) { $0.spending.setAmount(yearly, of: group, stage, from: saved.spending) }
        }
    }

    // MARK: The month

    /// The group's categories in the month, each against its part of the budget.
    @ViewBuilder
    private func parts(_ plan: PlanDocument?, month: BudgetMonth) -> some View {
        let uses = budgets.parts(of: group, in: month, plan: plan)
        if uses.count > 1 {
            VStack(alignment: .leading, spacing: Metrics.l) {
                ForEach(uses) { part in
                    BudgetUseRow(category: library.settings.category(part.category), use: part.use, tint: tint)
                }
            }
            .calmCard()
        }
    }

    /// The month's total against the budget, the year's months and the
    /// month's latest payments.
    private func spent(_ plan: PlanDocument?, month: BudgetMonth) -> some View {
        let budget = budgets.budget(for: month.month, plan: plan)?.amounts[group] ?? 0
        let use = BudgetUse(spent: month.spending.amount(of: group), budget: budget)
        let lines = month.spending.lines(in: group).sorted { $0.line.date > $1.line.date }
        return VStack(alignment: .leading, spacing: Metrics.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    monthName(month.month)
                    Spacer(minLength: Metrics.s)
                    total(use)
                }
                VStack(alignment: .leading, spacing: 2) {
                    monthName(month.month)
                    total(use)
                }
            }
            GroupMonthsChart(months: budgets.months(12, through: month.month), group: group, budget: budget,
                             tint: tint)
            ForEach(lines.prefix(5), id: \.line.key) { line in
                NavigationLink(value: BudgetPage.transaction(line.line.key)) {
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                        Text(verbatim: AmountFormat.shortDate(line.line.date, locale: locale))
                            .foregroundStyle(Palette.secondaryInk)
                        Text(verbatim: TransactionWords.title(of: line.line, in: library.library.accounts))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        Spacer(minLength: Metrics.s)
                        AmountText(line.spent, precision: .cents)
                            .foregroundStyle(Palette.ink)
                    }
                    .font(.app(.callout))
                    .privacySensitiveInFeedback()
                    .frame(minHeight: Calm.touchTarget)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
            }
            if lines.count > 5 {
                Button {
                    navigation.showBudget(BudgetPlace(part: .transactions, month: month.month,
                                                      showsCategories: navigation.budgetPlace.showsCategories,
                                                      filter: .category(group)))
                } label: {
                    Text(verbatim: "All \(lines.count) Transactions")
                }
                .buttonStyle(.calm(.quiet))
            }
        }
        .calmCard()
    }

    private func monthName(_ month: YearMonth) -> some View {
        Text(verbatim: GoingWords.month(month, locale: locale))
            .font(.app(.headline))
            .foregroundStyle(Palette.ink)
            .privacySensitiveInFeedback()
    }

    /// "276 € of 200 €, 76 € over".
    private func total(_ use: BudgetUse) -> some View {
        let currency = library.settings.baseCurrency
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        var sentence = AmountSentence.amount(text(use.spent))
        if use.budget > 0 {
            sentence += " of \(amount: text(use.budget)), "
            sentence += BudgetWords.standing(use, currency: currency, locale: locale)
        }
        return AmountSentenceText(sentence)
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
    }
}

/// A group's months as bars, with the budget as a line across them.
private struct GroupMonthsChart: View {
    let months: [BudgetMonth]
    let group: CategoryID
    let budget: Decimal
    let tint: BlockTint

    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    var body: some View {
        let hides = redactionReasons.hidesAmounts
        let shown = Array(months.drop { $0.isEmpty })
        if shown.count > 1 {
            Chart {
                ForEach(shown, id: \.month) { month in
                    BarMark(x: .value("Month", month.month.firstDay.dateValue, unit: .month),
                            y: .value("Spent", max(0, month.spending.amount(of: group).doubleValue)),
                            width: .ratio(0.7))
                        .foregroundStyle(tint.solid.opacity(month.month == shown.last?.month ? 1 : 0.45))
                        .cornerRadius(5)
                        .spokenValueHidden(hides)
                }
                if budget > 0 {
                    RuleMark(y: .value("Budget", budget.doubleValue))
                        .foregroundStyle(Palette.ink)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .spokenValueHidden(hides)
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.narrow).locale(locale), centered: true)
                }
            }
            .frame(height: 110)
            .privacySensitiveInFeedback()
        }
    }
}

#Preview("A group") {
    NavigationStack { SpendingGroupScreen(group: "groceries") }.previewEnvironment()
}
