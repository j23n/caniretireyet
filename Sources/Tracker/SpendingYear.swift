import Foundation
import Model

/// A calendar year of the spending accounts (PROGRESS.md, "A month of
/// spending"): its months next to each other, and what they add up to.
public struct SpendingYear: Hashable, Sendable {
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
    public var months: [SpendingMonth]

    public init(year: Int, months: [SpendingMonth]) {
        self.year = year
        self.months = months.sorted { $0.month < $1.month }
    }

    public var cameIn: Decimal { months.reduce(0) { $0 + $1.cameIn } }
    public var wentOut: Decimal { months.reduce(0) { $0 + $1.wentOut } }
    /// What was kept: below zero when more went out than came in.
    public var kept: Decimal { cameIn - wentOut }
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

extension Library {
    /// The months Spending can go to: from the first with a line
    /// or a value of a spending account to the one they open on
    /// (``latestSpendingMonth(today:)``).
    public func spendingMonths(today: CalendarDate) -> ClosedRange<YearMonth> {
        let last = latestSpendingMonth(today: today)
        let counted = Set(accounts.values.filter(\.countsInSpending).map(\.id))
        let first = months.filter { _, file in
            file.lines.contains { counted.contains($0.account) }
                || file.valuations.contains { counted.contains($0.account) }
        }.keys.min() ?? last
        return min(first, last)...last
    }
}
