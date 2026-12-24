import Model
import Planner
import SwiftUI

/// The groups of a plan's spending as blocks: how much longer you work to
/// pay for each, or a month's budget while that isn't known. A plan with
/// totals alone offers to divide them.
struct SpendingTimes: View {
    let plan: PlanDocument
    let blocks: GroupBlocks
    let results: PlanResults?
    /// Whether newer results are on their way.
    let isWorking: Bool
    /// The group whose page is beside the blocks; `nil` opens a tapped one's.
    var chosen: CategoryID?

    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        if plan.spending.lines.isEmpty {
            if budgets.spendingHabits != nil {
                DivideBudgetCard(plan: plan, title: "What does each thing cost you in time?")
            }
        } else if !blocks.blocks.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.s) {
                BlockMap(blocks: blocks.blocks, height: 380, chosen: chosen?.rawValue) { block in
                    let group = CategoryID(rawValue: block.id)
                    if chosen == nil {
                        navigation.planPath.append(PlanPage.group(group))
                    } else {
                        navigation.planGroup = group
                    }
                }
                Text(blocks.areTimes ? "How much longer you work to pay for each." : caption)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Under a month's budgets: whether times are coming.
    private var caption: String {
        let isComing = isWorking || results?.groupTimes == nil && results?.headline.earliestMonday != nil
        return isComing ? "What each costs a month. Working out how much longer you work for it…"
            : "What each costs a month."
    }
}

/// The blocks of a plan's groups: the time each costs, or its budget a
/// month until the results have times.
struct GroupBlocks {
    let blocks: [Block]
    /// Whether the blocks are times.
    let areTimes: Bool

    init(plan: PlanDocument, results: PlanResults?, settings: LibrarySettings, locale: Locale) {
        let times = Self.times(plan, results, settings, locale)
        blocks = times ?? Self.amounts(plan, settings)
        areTimes = times != nil
    }

    /// For ``SideChoice``.
    var groups: [SideChoice.Group] {
        blocks.map { SideChoice.Group(id: CategoryID(rawValue: $0.id), area: $0.area) }
    }

    /// The groups the results have times for; `nil` until they do.
    private static func times(_ plan: PlanDocument, _ results: PlanResults?, _ settings: LibrarySettings,
                              _ locale: Locale) -> [Block]? {
        guard let results, let found = results.groupTimes,
              let stop = results.headline.earliestMonday else { return nil }
        let blocks = found.compactMap { time -> Block? in
            guard let weeks = time.weeks(until: stop, from: results.start.date), weeks > 0 else { return nil }
            return Block(settings.category(time.group, in: plan.spending), area: Double(weeks), value: .words(
                short: StopWords.length(ofWeeks: weeks, short: true, locale: locale),
                full: StopWords.length(ofWeeks: weeks, locale: locale)))
        }
        return blocks.isEmpty ? nil : blocks
    }

    private static func amounts(_ plan: PlanDocument, _ settings: LibrarySettings) -> [Block] {
        plan.spending.groups.compactMap { group in
            let monthly = plan.spending.lines.filter { $0.effectiveGroup == group && $0.isInForce(on: .today()) }
                .reduce(Decimal(0)) { $0 + $1.working } / 12
            guard monthly > 0 else { return nil }
            return Block(settings.category(group, in: plan.spending), area: monthly.doubleValue,
                         value: .amount(monthly))
        }
    }
}
