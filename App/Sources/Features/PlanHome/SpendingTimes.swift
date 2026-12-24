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
    /// The group whose page is beside the blocks; `nil` opens a tapped one's.
    var chosen: CategoryID?

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        if plan.spending.lines.isEmpty {
            if budgets.spendingHabits != nil {
                DivideBudgetCard(plan: plan, title: "What does each thing cost you in time?")
            }
        } else {
            let times = times
            let blocks = times ?? amounts
            if !blocks.isEmpty {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    BlockMap(blocks: blocks, height: 380, chosen: chosen?.rawValue) { block in
                        let group = CategoryID(rawValue: block.id)
                        if chosen == nil {
                            navigation.planPath.append(PlanPage.group(group))
                        } else {
                            navigation.planGroup = group
                        }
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
}
