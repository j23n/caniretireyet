import Foundation
import Model

/// A calendar year of the accounts on budget (PROGRESS.md, "The budget
/// month"): its months next to each other, and what they add up to.
public struct BudgetYear: Hashable, Sendable {
    /// One group's spending in each of the year's ``months``.
    public struct Row: Hashable, Sendable, Identifiable {
        public var group: CategoryID
        /// What each month spent on it, below zero when more came back.
        public var amounts: [Decimal]

        public var id: CategoryID { group }
        public var total: Decimal { amounts.reduce(0, +) }
        /// Each month's amount as a share of the largest: 0...1.
        public var shares: [Double] {
            let largest = amounts.max() ?? 0
            return amounts.map { largest > 0 ? max(0, ($0 / largest).doubleValue) : 0 }
        }
    }

    public var year: Int
    /// The months counted, in order: January to the last one with something
    /// to show.
    public var months: [BudgetMonth]

    public init(year: Int, months: [BudgetMonth]) {
        self.year = year
        self.months = months.sorted { $0.month < $1.month }
    }

    public var cameIn: Decimal { months.reduce(0) { $0 + $1.cameIn } }
    public var wentOut: Decimal { months.reduce(0) { $0 + $1.wentOut } }
    /// What was kept: below zero when more went out than came in.
    public var kept: Decimal { cameIn - wentOut }
    /// ``kept`` as a share of what came in; `nil` when nothing did.
    public var keptShare: Decimal? { cameIn > 0 ? kept / cameIn : nil }
    /// Spending no category explains, over the year.
    public var notSorted: Decimal { months.reduce(0) { $0 + $1.notSorted } }
    public var isEmpty: Bool { months.allSatisfy(\.isEmpty) }

    /// The groups with spending in the year, the most spent first.
    public var rows: [Row] {
        Set(months.flatMap { $0.spending.entries.map(\.category) })
            .map { group in Row(group: group, amounts: months.map { $0.spending.amount(of: group) }) }
            .sorted { ($1.total, $0.group) < ($0.total, $1.group) }
    }
}

extension BudgetMonth {
    /// A group's spending, or a category's, against its budget.
    public struct GroupUse: Hashable, Sendable, Identifiable {
        public var category: CategoryID
        public var use: BudgetUse

        public init(category: CategoryID, use: BudgetUse) {
            self.category = category
            self.use = use
        }

        public var id: CategoryID { category }
    }

    /// The month against its budget.
    public struct Uses: Hashable, Sendable {
        /// Each group with a budget, the most spent first.
        public var groups: [GroupUse]
        /// What was spent on the groups without one, on nothing sorted, and
        /// what the budget has for no group in particular. `nil` without
        /// either.
        public var rest: BudgetUse?
        /// The groups in ``rest`` with spending, the most spent first.
        public var restGroups: [CategoryID]
    }

    /// The month's spending against `budget`. Its parts add up to ``spent``
    /// and to the budget's total.
    public func uses(of budget: MonthBudget) -> Uses {
        let planned = budget.amounts.filter { $0.value > 0 }
        let groups = Self.sorted(planned.map { group, amount in
            GroupUse(category: group, use: BudgetUse(spent: spending.amount(of: group), budget: amount))
        })
        let others = spending.entries.filter { planned[$0.category] == nil && $0.amount != 0 }
        let rest = BudgetUse(spent: spent - groups.reduce(0) { $0 + $1.use.spent }, budget: budget.rest ?? 0)
        return Uses(groups: groups, rest: rest.spent == 0 && rest.budget == 0 ? nil : rest,
                    restGroups: others.map(\.category))
    }

    /// What `group`'s spending splits into, each category against its part
    /// of `budgets`, the most spent first. A category with neither isn't
    /// there.
    public func uses(in group: CategoryID, of budgets: [CategoryID: Decimal]) -> [GroupUse] {
        var uses = budgets.filter { $0.value > 0 }.mapValues { BudgetUse(spent: 0, budget: $0) }
        for entry in spending.categories(in: group) where entry.amount != 0 {
            uses[entry.category, default: BudgetUse(spent: 0, budget: 0)].spent = entry.amount
        }
        return Self.sorted(uses.map { GroupUse(category: $0.key, use: $0.value) })
    }

    private static func sorted(_ uses: [GroupUse]) -> [GroupUse] {
        uses.sorted { ($1.use.spent, $1.use.budget, $0.category) < ($0.use.spent, $0.use.budget, $1.category) }
    }
}

extension Library {
    /// The months the budget's screens can go to: from the first with a line
    /// or a value of an account on budget, now or when a month was closed,
    /// to the one they open on (``latestBudgetMonth(today:)``).
    public func budgetMonths(today: CalendarDate) -> ClosedRange<YearMonth> {
        let last = latestBudgetMonth(today: today)
        let closed = Set(projections.keys.flatMap { headlines(for: $0) }.flatMap { $0.budget?.accounts ?? [] })
        let counted = Set(accounts.values
            .filter { $0.kind.keepsBankLines && $0.valuationMode == .balance }
            .filter { $0.isOnBudget || closed.contains($0.id) }.map(\.id))
        let first = months.filter { _, file in
            file.lines.contains { counted.contains($0.account) }
                || file.valuations.contains { counted.contains($0.account) }
        }.keys.min() ?? last
        return min(first, last)...last
    }
}
