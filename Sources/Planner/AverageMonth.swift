import Foundation
import Model
import Tracker

/// What a month cost on average in the last year, as the plan's spending
/// counts it (PLANNER.md, "What you usually spend"): what the plan has on
/// its own is left out. In the base currency.
public struct AverageMonth: Hashable, Sendable {
    /// The months averaged, oldest first.
    public var months: [YearMonth]
    /// What a month cost, to the cent, without ``leftOut``.
    public var spent: Decimal
    /// What a month cost that the plan has on its own, to the cent: costs
    /// with dates, and payments on a loan or mortgage it counts.
    public var leftOut: Decimal

    public init(months: [YearMonth], spent: Decimal, leftOut: Decimal = 0) {
        self.months = months
        self.spent = spent
        self.leftOut = leftOut
    }

    /// The fewest months that say anything about a usual one.
    public static let fewestMonths = 3
    /// The most averaged: a whole year, so a summer trip counts once.
    public static let mostMonths = 12

    /// ``spent`` to the ten, which the plan takes.
    public var offered: Decimal { spent.rounded(scale: -1) }
}

extension AverageMonth {
    /// The average of those of `months` whose spending is known, for `plan`.
    /// A month with an account whose spending isn't known, a card whose
    /// statement is missing, or an amount that couldn't be converted is left
    /// out. `nil` with fewer than three left.
    ///
    /// - Parameter accounts: the library's accounts, by ID.
    public init?(_ months: [BudgetMonth], for plan: PlanDocument, accounts: [AccountID: Account]) {
        let known = months.filter {
            $0.spent > 0 && $0.unrecorded.isEmpty && $0.cardsWaiting.isEmpty && $0.unconverted.isEmpty
        }
        guard known.count >= Self.fewestMonths else { return nil }
        let ownDebts = Set(accounts.values.filter {
            ($0.kind == .loan || $0.kind == .mortgage) && $0.includedInPlan && !plan.portfolio.exclude.contains($0.id)
        }.map(\.id))
        var spent: Decimal = 0
        var leftOut: Decimal = 0
        for month in known {
            let own = min(month.spent, plan.ownCosts(in: month.month, spent: month.spent)
                + max(0, month.paid(to: ownDebts)))
            spent += month.spent - own
            leftOut += own
        }
        func average(_ total: Decimal) -> Decimal { (total / Decimal(known.count)).rounded(scale: 2) }
        self.init(months: known.map(\.month).sorted(), spent: average(spent), leftOut: average(leftOut))
    }

    /// The months to average in `library`, the latest first: the year up to
    /// the last whole month of its bank lines, or without lines up to the
    /// one its latest check-in closed.
    public static func months(in library: Library) -> [YearMonth] {
        let whole = library.wholeMonths(mostMonths)
        guard whole.isEmpty, let last = library.latestClosedMonth else { return whole }
        return (0..<mostMonths).map { last.adding(months: -$0) }
    }
}

extension BudgetMonth {
    /// What the month's lines paid to `debts`.
    fileprivate func paid(to debts: Set<AccountID>) -> Decimal {
        lines.reduce(0) { sum, line in
            guard let other = line.line.otherAccount, debts.contains(other) else { return sum }
            return sum + line.spent
        }
    }
}

extension PlanDocument {
    /// What the plan has on its own in `month`, on top of its spending: a
    /// month of the lines with dates in force, and the costs of events known
    /// to be in it, unless the month didn't spend as much.
    fileprivate func ownCosts(in month: YearMonth, spent: Decimal) -> Decimal {
        let day = month.firstDay.adding(days: 14)
        let lines = spending.lines.filter { $0.isDated && $0.isInForce(on: day) }.reduce(0) { $0 + $1.working } / 12
        let events = events.filter { $0.timing == .year(month.year) && $0.month == month.month && -$0.amount <= spent }
            .reduce(Decimal(0)) { $0 + max(0, -$1.amount) }
        return lines + events
    }
}

extension PlanSpending {
    /// Spends what `month` offers while working. Spending in retirement goes
    /// along while the two are the same, and stays when it was set apart.
    public mutating func setWorking(from month: AverageMonth) {
        let isOne = retired == working
        working = month.offered * 12
        if isOne { retired = working }
    }
}

extension Valuator {
    /// The average month of `library` for `plan`
    /// (``AverageMonth/init(_:for:accounts:)``).
    public func averageMonth(in library: Library, for plan: PlanDocument) -> AverageMonth? {
        AverageMonth(budgetMonths(AverageMonth.months(in: library), in: library), for: plan,
                     accounts: accounts)
    }
}
