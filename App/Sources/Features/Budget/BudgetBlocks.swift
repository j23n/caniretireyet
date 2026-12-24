import Foundation
import Model
import Tracker

/// A month's blocks: each group with spending, then what isn't sorted, tax
/// and what was kept.
struct BudgetBlocks {
    let month: BudgetMonth
    let settings: LibrarySettings
    /// The plan whose names for categories count.
    var plan: PlanDocument?
    var locale: Locale = .current

    /// The blocks that aren't a group of spending.
    enum Other: String {
        case kept = "budget:kept"
        case tax = "budget:tax"
        case notSorted = "budget:not-sorted"
    }

    /// The groups with spending, in the library's order: blocks take the
    /// order of their amounts themselves, unless amounts are hidden.
    var groups: [CategorySpending.Entry] {
        let order = settings.allGroups.map(\.id)
        func place(_ entry: CategorySpending.Entry) -> Int { order.firstIndex(of: entry.category) ?? order.count }
        return month.spending.entries.filter { $0.amount > 0 }
            .sorted { (place($0), $0.category) < (place($1), $1.category) }
    }

    func category(_ id: CategoryID) -> SpendingCategory {
        plan.map { settings.category(id, in: $0.spending) } ?? settings.category(id)
    }

    func categories(of group: CategoryID) -> [CategorySpending.Entry] {
        month.spending.categories(in: group).filter { $0.amount > 0 }
    }

    func block(_ entry: CategorySpending.Entry, _ uses: BudgetMonth.Uses?) -> Block {
        let use = uses?.groups.first { $0.category == entry.category }?.use
        return Block(category(entry.category), area: entry.amount.doubleValue, value: .amount(entry.amount),
                     spokenDetail: use.map { BudgetScreenWords.spoken($0, currency: month.currency, locale: locale) })
    }

    /// A group's categories in the group's color.
    func categoryBlocks(_ group: CategoryID) -> [Block] {
        let tint = BlockTint(category(group))
        return categories(of: group).map { entry in
            let category = category(entry.category)
            return Block(id: category.id.rawValue, name: category.name, emoji: category.effectiveEmoji, tint: tint,
                         area: entry.amount.doubleValue, value: .amount(entry.amount), isPersonal: !category.isBuiltIn)
        }
    }

    /// What's kept, tax, and what no category explains.
    var others: [Block] {
        func block(_ id: Other, _ name: String, _ emoji: String, _ tint: BlockTint, _ amount: Decimal) -> Block? {
            amount > 0 ? Block(id: id.rawValue, name: name, emoji: emoji, tint: tint, area: amount.doubleValue,
                               value: .amount(amount)) : nil
        }
        return [block(.notSorted, "Not sorted", "❔", .neutral, month.notSorted),
                block(.tax, "Tax", "🏛️", .neutral, month.tax),
                block(.kept, "You kept", "🌴", .kept, month.kept)].compactMap { $0 }
    }
}
