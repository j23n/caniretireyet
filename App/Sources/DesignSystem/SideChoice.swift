import Model
import Planner
import Tracker

/// What a page's second column shows (``CalmPage``): the one chosen, while
/// it's there, or one to begin with.
enum SideChoice {
    /// Begins with the group with the largest budget, or the plan's first
    /// while amounts are hidden, since the largest gives them away.
    static func group(_ chosen: CategoryID?, in spending: PlanSpending, hidesAmounts: Bool) -> CategoryID? {
        let groups = spending.groups
        if let chosen, groups.contains(chosen) { return chosen }
        guard !hidesAmounts else { return groups.first }
        let amounts = groups.map { spending.amount(of: $0, .working) }
        guard let largest = amounts.max(), let index = amounts.firstIndex(of: largest) else { return nil }
        return groups[index]
    }

    /// Begins with the first of the transactions as they're listed.
    static func line(_ chosen: BankLineKey?, in lines: [BudgetLine]) -> BankLineKey? {
        if let chosen, lines.contains(where: { $0.id == chosen }) { return chosen }
        return lines.first?.id
    }
}
