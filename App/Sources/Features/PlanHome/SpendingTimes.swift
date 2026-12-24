import Model
import Planner
import SwiftUI

/// The groups of a plan's spending as blocks: how much longer you work to
/// pay for each, or a month's budget while that isn't known. A plan with
/// totals alone offers to divide them.
struct SpendingTimes: View {
    let plan: PlanDocument
    let results: PlanResults?
    /// Whether newer results are on their way.
    let isWorking: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        if plan.spending.lines.isEmpty {
            if let habits = budgets.spendingHabits { offer(habits) }
        } else {
            let times = times
            let blocks = times ?? amounts
            if !blocks.isEmpty {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    BlockMap(blocks: blocks, height: 380) { block in
                        navigation.planPath.append(PlanPage.group(CategoryID(rawValue: block.id)))
                    }
                    Text(times == nil ? caption : "How much longer you work to pay for each.")
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Under a month's budgets: whether times are coming.
    private var caption: String {
        let isComing = isWorking || results?.groupTimes == nil && results?.headline.earliestMonday != nil
        return isComing ? "What each costs a month. Working out how much longer you work for it…"
            : "What each costs a month."
    }

    /// The groups the results have times for; `nil` until they do.
    private var times: [Block]? {
        guard let results, let found = results.groupTimes,
              let stop = results.headline.earliestMonday else { return nil }
        let blocks = found.compactMap { time -> Block? in
            guard let weeks = time.weeks(until: stop, from: results.start.date), weeks > 0 else { return nil }
            return Block(library.settings.category(time.group, in: plan.spending), area: Double(weeks), value: .words(
                short: StopWords.length(ofWeeks: weeks, short: true, locale: locale),
                full: StopWords.length(ofWeeks: weeks, locale: locale)))
        }
        return blocks.isEmpty ? nil : blocks
    }

    private var amounts: [Block] {
        plan.spending.groups.compactMap { group in
            let monthly = plan.spending.lines.filter { $0.effectiveGroup == group && $0.isInForce(on: .today()) }
                .reduce(Decimal(0)) { $0 + $1.working } / 12
            guard monthly > 0 else { return nil }
            return Block(library.settings.category(group, in: plan.spending), area: monthly.doubleValue,
                         value: .amount(monthly))
        }
    }

    /// Divides the plan's total by what's usually spent, which leaves the
    /// date as it is.
    private func offer(_ habits: SpendingHabits) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("What does each thing cost you in time?")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Text(verbatim: "Your plan has one total for all your spending. Divide it by what you spent in "
                + "\(Wording.count(habits.months.count, "month")), and see how much longer you work for each group. "
                + "The date stays the same.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Divide It") {
                let groups = library.settings.categoryGroups
                trials.change(plan.id) { $0.spending.addLines(from: habits) { groups[$0] ?? $0 } }
            }
            .buttonStyle(.calm(.quiet))
            .disabled(!library.canEdit)
        }
        .calmCard()
    }
}
