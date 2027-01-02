import Foundation
import Model
import Tracker

extension PlanDocument {
    /// What the plan has for a month like `month`, to set beside what it
    /// cost (PLANNER.md, "A month that's over"): a twelfth of a year's
    /// spending, the costs with dates in force on its 16th among it, and what
    /// was paid on a loan or mortgage the plan pays on its own, which the
    /// month counts as spent. Once work has stopped it's the spending in
    /// retirement, with its phase factor. To the cent, in the base currency.
    ///
    /// - Parameter accounts: the library's accounts, by ID.
    public func plannedSpending(in month: SpendingMonth, accounts: [AccountID: Account],
                                birthDate: CalendarDate?) -> Decimal {
        let middle = month.month.firstDay.adding(days: 15)
        let isRetired = hasStoppedWork(by: middle, birthDate: birthDate)
        let stage: PlanSpending.Stage = isRetired ? .retired : .working
        let factor = isRetired ? birthDate.map { spending.factor(atAge: $0.wholeYears(to: middle)) } ?? 1 : 1
        let dated = spending.total(stage, on: middle) - spending[stage]
        let year = spending[stage] * factor + dated
        return (year / 12).rounded(scale: 2) + max(0, month.paid(to: ownDebts(accounts)))
    }

    /// The loans and mortgages the plan pays on its own, on top of its
    /// spending.
    func ownDebts(_ accounts: [AccountID: Account]) -> Set<AccountID> {
        Set(accounts.values.filter {
            ($0.kind == .loan || $0.kind == .mortgage) && $0.includedInPlan && !portfolio.exclude.contains($0.id)
        }.map(\.id))
    }
}

extension SpendingMonth {
    /// What the month's lines paid to `debts`.
    func paid(to debts: Set<AccountID>) -> Decimal {
        lines.reduce(0) { sum, line in
            guard let other = line.line.otherAccount, debts.contains(other) else { return sum }
            return sum + line.spent
        }
    }
}
