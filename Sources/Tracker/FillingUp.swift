import Foundation
import Model

/// A group that saves up (``Model/SpendingCategory/fillsUpSince``;
/// PROGRESS.md, "Filling up"): what its budget leaves each month is kept for
/// later, up to ``fullAt``, and a month that spends more takes it from what's
/// saved first. In the base currency.
public struct FillingUp: Hashable, Sendable {
    /// What one month did to what's saved.
    public struct Month: Hashable, Sendable, Identifiable {
        public var month: YearMonth
        public var budget: Decimal
        public var spent: Decimal
        /// What was saved when the month began.
        public var before: Decimal
        /// What's saved once it's over.
        public var saved: Decimal

        public var id: YearMonth { month }
        /// What the month added to what's saved.
        public var putAside: Decimal { max(0, saved - before) }
        /// What of the month's spending was paid from what was saved.
        public var taken: Decimal { max(0, before - saved) }
        /// What was spent beyond the budget and everything saved.
        public var over: Decimal { max(0, spent - budget - before) }
        /// What the budget left once it was full.
        public var leftOver: Decimal { max(0, before + budget - spent - saved) }
    }

    /// The months since it saves up, in order, without a gap.
    public var months: [Month]
    /// What it saves up at most; `nil` for no limit.
    public var fullAt: Decimal?

    /// Works `months` out, each a month's budget for the group and what was
    /// spent on it, in order from the first that saves up.
    public init(months: [(month: YearMonth, budget: Decimal, spent: Decimal)], fullAt: Decimal? = nil) {
        self.fullAt = fullAt
        var saved: Decimal = 0
        self.months = months.map { month, budget, spent in
            let before = saved
            saved = max(0, before + budget - spent)
            // A lower limit doesn't take away what's saved already.
            if let fullAt { saved = min(saved, max(fullAt, before)) }
            return Month(month: month, budget: budget, spent: spent, before: before, saved: saved)
        }
    }

    /// What's saved now.
    public var saved: Decimal { months.last?.saved ?? 0 }

    public var isFull: Bool { fullAt.map { saved >= $0 } ?? false }

    /// The month it's full, when its budget stays and nothing is spent;
    /// `nil` when it's full, has no limit or gets nothing.
    public var fullIn: YearMonth? {
        guard let fullAt, let last = months.last, last.budget > 0, saved < fullAt else { return nil }
        let months = (fullAt - saved) / last.budget
        // Beyond a lifetime it never gets there.
        guard months <= 1_200 else { return nil }
        return last.month.adding(months: Int(months.doubleValue.rounded(.up)))
    }
}

/// A budget month's result: what was spent of the budget, what was put aside
/// for later, and what's left over.
public struct BudgetResult: Hashable, Sendable {
    /// A group, or everything else, in the month.
    public struct Row: Hashable, Sendable, Identifiable {
        /// `nil` for everything else.
        public var category: CategoryID?
        public var use: BudgetUse
        /// What the month did to what it saves up; `nil` for one that starts
        /// over every month.
        public var filling: FillingUp.Month?

        public var id: String { category?.rawValue ?? "" }

        /// What it went over its budget by, what was saved up included.
        /// Zero when it's about on budget (``BudgetUse/standing``).
        public var over: Decimal {
            if let filling { return filling.over }
            if case .over(let amount) = use.standing { return amount }
            return 0
        }
    }

    public var month: YearMonth
    /// The groups with a budget, the largest budget first, then everything
    /// else.
    public var rows: [Row]
    /// What the month had to spend.
    public var budget: Decimal
    public var spent: Decimal

    public init(_ month: BudgetMonth, budget: MonthBudget, filling: [CategoryID: FillingUp.Month] = [:]) {
        let uses = month.uses(of: budget)
        self.month = month.month
        self.budget = budget.total
        spent = month.spent
        rows = uses.groups
            .map { Row(category: $0.category, use: $0.use, filling: filling[$0.category]) }
            .sorted { ($1.use.budget, $0.id) < ($0.use.budget, $1.id) }
        if let rest = uses.rest { rows.append(Row(category: nil, use: rest)) }
    }

    private var fillings: [FillingUp.Month] { rows.compactMap(\.filling) }

    /// What the month put aside for later.
    public var putAside: Decimal { fillings.reduce(0) { $0 + $1.putAside } }
    /// What of its spending was saved up before.
    public var taken: Decimal { fillings.reduce(0) { $0 + $1.taken } }
    /// What the budget has left: below zero when it went over. What's put
    /// aside isn't left over, and what was saved up before doesn't count
    /// against the month.
    public var leftOver: Decimal { budget + taken - spent - putAside }

    /// The groups the month put something aside for.
    public var savedFor: [CategoryID] {
        rows.filter { ($0.filling?.putAside ?? 0) > 0 }.compactMap(\.category)
    }

    /// The group that went over the most, and by how much.
    public var mostOver: (category: CategoryID, amount: Decimal)? {
        rows.compactMap { row in row.category.map { (category: $0, amount: row.over) } }
            .filter { $0.amount > 0 }
            .max { ($0.amount, $1.category) < ($1.amount, $0.category) }
    }
}
