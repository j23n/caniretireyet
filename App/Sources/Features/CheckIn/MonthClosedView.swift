import Model
import Planner
import SwiftUI
import Tracker

/// What a month changed, once it's finished (UI.md, "The end of a month"):
/// the day it leads to, what moved what you have, and what stood out. The
/// main plan works the day out first, and the page can be closed meanwhile.
struct MonthClosedView: View {
    let result: CheckInSaveResult
    let done: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        let growth = library.valuator.growthSinceCheckIn(before: result.date)
        let month = MonthEnd.month(after: growth?.from, through: result.date)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                header(month, growth)
                if let run = answerRun, run.isRunning {
                    PlanRunProgressView(progress: plans.progress(of: run.plan, .checkIn) ?? .starting(.full),
                                        isCheckIn: true)
                        .calmCard()
                    note("You can close this. The day is kept once it’s worked out.")
                } else if let why = whyNoDay {
                    note(why).privacySensitiveInFeedback()
                }
                if let growth { blocks(MonthEndPart.parts(of: growth)) }
                if !result.isPast, let history, history.entries.count > 1 {
                    MovesChart(moves: history.moves()).calmCard()
                }
                notes(month, since: growth?.from)
                Button(action: done) { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.calm(.main))
                    .keyboardShortcut(.defaultAction)
                LibraryStatusBanners()
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The day

    private var plan: PlanDocument? { library.mainPlan }
    private var history: StopDayHistory? { plan.map { plans.dayHistory(of: $0.id) } }

    /// The main plan's run for this month's day.
    private var answerRun: CheckInAnswerRun? {
        plans.checkInAnswer.flatMap { $0.date == result.date ? $0 : nil }
    }

    /// "21 March 2044", once it's worked out.
    private var day: String? {
        guard !result.isPast, let headline = answerRun?.headline else { return nil }
        return StopDayShown(headline).title(locale: locale)
    }

    /// Why there's no day. `nil` with one, or while it's worked out.
    private var whyNoDay: String? {
        if result.isPast {
            return "This was an earlier month, so your day stays as it is."
        }
        if plan == nil { return "With a plan, each month ends on the day you could stop." }
        guard day == nil else { return nil }
        if let error = answerRun?.error { return "The day couldn’t be worked out this time: \(error)" }
        return "The day isn’t worked out yet. Plan does it when you open it."
    }

    private func header(_ month: YearMonth, _ growth: HaveGrowth?) -> some View {
        let words = MonthEndWords(locale: locale)
        let name = GoingWords.month(month, locale: locale)
        return VStack(alignment: .leading, spacing: 2) {
            if let day {
                Text(verbatim: name)
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Calm.link)
                Text(verbatim: day)
                    .font(.app(.largeTitle).bold())
                    .foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                if let move = history.flatMap({ MonthEndWords.move($0, on: result.date, locale: locale) }) {
                    Text(verbatim: move)
                        .font(.app(.title3).weight(.semibold))
                        .foregroundStyle(Calm.link)
                }
            } else {
                Text(verbatim: "\(name) is finished")
                    .font(.app(.largeTitle).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            AmountSentenceText(words.have(result.netWorth, change: result.change?.change,
                                          since: growth.map { MonthEnd.month(after: nil, through: $0.from) },
                                          library.baseCurrency))
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
                .padding(.top, Metrics.xs)
        }
        .fixedSize(horizontal: false, vertical: true)
        .privacySensitiveInFeedback()
    }

    // MARK: What moved it

    @ViewBuilder
    private func blocks(_ parts: [MonthEndPart]) -> some View {
        if !parts.isEmpty {
            BlockMap(blocks: parts.map { part in
                Block(id: part.kind.rawValue, name: part.name, emoji: part.emoji, tint: tint(part),
                      area: abs(part.amount).doubleValue, value: .amount(abs(part.amount)))
            }, height: 230)
        }
    }

    private func tint(_ part: MonthEndPart) -> BlockTint {
        switch part.kind {
        case .saved: part.amount < 0 ? BlockTint(.orange) : .kept
        case .markets: BlockTint(part.amount < 0 ? .orange : .violet)
        case .loans: BlockTint(.blue)
        case .pension: BlockTint(.teal)
        case .other: .neutral
        }
    }

    // MARK: What stood out

    /// The group furthest over its budget, the one with the most left, and
    /// the milestones reached.
    @ViewBuilder
    private func notes(_ month: YearMonth, since from: CalendarDate?) -> some View {
        let uses = budgets.budget(for: month, plan: plan).map { budgets.month(month).uses(of: $0).groups } ?? []
        let budget = MonthEndBudgets(uses)
        let milestones = reached(since: from)
        if budget.over != nil || budget.under != nil || !milestones.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.s) {
                if let over = budget.over { group(over, "went over", in: month) }
                if let under = budget.under { group(under, "stayed under", in: month) }
                ForEach(milestones) { milestone in
                    CalmRow("A new milestone", emoji: "🪜", tint: BlockTint(.orange),
                            detail: PlanMilestoneText(currency: library.baseCurrency, locale: locale)
                                .name(milestone.milestone)) {
                        navigation.finishCheckIn { $0.showPlanPage(.going) }
                    }
                    .privacySensitiveInFeedback()
                }
            }
            .calmCard()
        }
    }

    private func group(_ group: BudgetMonth.GroupUse, _ what: String, in month: YearMonth) -> some View {
        let category = plan.map { library.settings.category(group.category, in: $0.spending) }
            ?? library.settings.category(group.category)
        return CalmRow("\(category.name) \(what)", emoji: category.effectiveEmoji, tint: BlockTint(category),
                       detail: MonthEndBudgets.detail(group.use, currency: library.baseCurrency, locale: locale)) {
            navigation.finishCheckIn {
                $0.showBudget(BudgetPlace(month: month))
                $0.budgetPath.append(PlanPage.group(group.category, month: month))
            }
        }
        .privacySensitiveInFeedback(!category.isBuiltIn)
    }

    private func reached(since from: CalendarDate?) -> [ReachedMilestone] {
        guard !result.isPast, let plan, let from else { return [] }
        return plans.planProgress(of: plan.id, document: plan).reached
            .filter { $0.date > from && $0.date <= result.date }
    }
}

#Preview("What changed") {
    let model = AppModel.preview()
    NavigationStack { MonthClosedView(result: CheckInPreviewData.saved) {} }
        .appEnvironment(model)
        .task { model.plans.recordCheckInAnswer(on: CheckInPreviewData.saved.date) }
}

#Preview("What changed in an earlier month") {
    NavigationStack { MonthClosedView(result: CheckInPreviewData.savedInThePast) {} }.previewEnvironment()
}
