import Model
import Tracker

/// What a page's second column shows (``CalmPage``): the one chosen, while
/// it's there, or one to begin with.
enum SideChoice {
    /// A group with a block, and the block's share of the map.
    struct Group {
        var id: CategoryID
        var area: Double
    }

    /// Begins with the group with the largest block, or the first one while
    /// amounts are hidden, since the largest gives them away.
    static func group(_ chosen: CategoryID?, in groups: [Group], hidesAmounts: Bool) -> CategoryID? {
        if let chosen, groups.contains(where: { $0.id == chosen }) { return chosen }
        guard !hidesAmounts, let largest = groups.map(\.area).max() else { return groups.first?.id }
        return groups.first { $0.area == largest }?.id
    }

    /// Begins with the first of the transactions as they're listed.
    static func line(_ chosen: BankLineKey?, in lines: [BudgetLine]) -> BankLineKey? {
        if let chosen, lines.contains(where: { $0.id == chosen }) { return chosen }
        return lines.first?.id
    }
}
