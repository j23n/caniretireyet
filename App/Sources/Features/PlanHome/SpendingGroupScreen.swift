import Charts
import Model
import Planner
import SwiftUI
import Tracker

/// One group of the main plan's spending (UI.md, "A group of spending"):
/// how much longer you work to pay for it, its budget until you stop and
/// after, and what was spent on it this month and in the last year. Moving
/// a budget tries it (``TrialStore``).
struct SpendingGroupScreen: View {
    let group: CategoryID

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    private var category: SpendingCategory {
        guard let saved, let plan = trials.plan(saved.id) else { return library.settings.category(group) }
        return library.settings.category(group, in: plan.spending)
    }
    private var tint: BlockTint { BlockTint(category) }
    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved, let plan = trials.plan(saved.id) {
                    let month = budgets.month(budgets.latestMonth)
                    header(plan, saved: saved)
                    sliders(plan, saved: saved)
                    parts(plan, month: month)
                    spent(plan, month: month)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .personalNavigationTitle(category.name, hidden: "Spending")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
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
                Text(verbatim: category.name)
                    .font(.app(.title).bold())
                    .privacySensitiveInFeedback(!category.isBuiltIn)
            }
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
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
                AmountSentenceText(dated(line))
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

    /// "Mortgage: 780 € a month until 31 Jan 2045", a line on top of the budget.
    private func dated(_ line: PlanSpendingLine) -> AmountSentence {
        let amount = AmountFormat.amount(line.working / 12, currency: library.settings.baseCurrency, locale: locale)
        var sentence: AmountSentence = "\(line.name ?? category.name): \(amount: amount) a month"
        if let from = line.from { sentence.append(words: " from \(AmountFormat.mediumDate(from, locale: locale))") }
        if let until = line.until {
            sentence.append(words: " until \(AmountFormat.mediumDate(until, locale: locale))")
        }
        return sentence
    }

    // MARK: This month

    /// The group's categories this month, each against its part of the budget.
    @ViewBuilder
    private func parts(_ plan: PlanDocument, month: BudgetMonth) -> some View {
        let uses = uses(plan, month: month)
        if uses.count > 1 {
            VStack(alignment: .leading, spacing: Metrics.l) {
                ForEach(uses) { part in
                    BudgetUseRow(category: part.category, use: part.use, tint: tint)
                }
            }
            .calmCard()
        }
    }

    private struct Part: Identifiable {
        var category: SpendingCategory
        var use: BudgetUse
        var id: CategoryID { category.id }
    }

    private func uses(_ plan: PlanDocument, month: BudgetMonth) -> [Part] {
        var budget: [CategoryID: Decimal] = [:]
        for line in plan.spending.lines where line.effectiveGroup == group {
            for (id, amount) in line.categories { budget[id, default: 0] += amount / 12 }
        }
        var spent: [CategoryID: Decimal] = [:]
        for entry in month.spending.categories(in: group) { spent[entry.category] = entry.amount }
        return Set(budget.keys).union(spent.keys)
            .map { id in
                Part(category: library.settings.category(id),
                     use: BudgetUse(spent: spent[id] ?? 0, budget: budget[id] ?? 0))
            }
            .sorted { ($1.use.spent, $0.category.id) < ($0.use.spent, $1.category.id) }
    }

    /// The month's total against the budget, the year's months and the
    /// month's latest payments.
    private func spent(_ plan: PlanDocument, month: BudgetMonth) -> some View {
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
                HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                    Text(verbatim: AmountFormat.shortDate(line.line.date, locale: locale))
                        .foregroundStyle(Palette.secondaryInk)
                    Text(verbatim: line.line.text.isEmpty ? "No text" : line.line.text)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    Spacer(minLength: Metrics.s)
                    AmountText(line.spent, precision: .cents)
                        .foregroundStyle(Palette.ink)
                }
                .font(.app(.callout))
                .privacySensitiveInFeedback()
                .accessibilityElement(children: .combine)
            }
        }
        .calmCard()
    }

    private func monthName(_ month: YearMonth) -> some View {
        Text(verbatim: AmountFormat.monthName(month.firstDay, locale: locale))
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
