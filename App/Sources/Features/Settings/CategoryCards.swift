import Foundation
import Importer
import Model

/// What the categories' page lists (``CategoriesScreen``): a card for each
/// group with its categories, and what's hidden. Free of SwiftUI so it can
/// be tested on Linux.
struct CategoryCards: Hashable, Sendable {
    struct Card: Hashable, Sendable, Identifiable {
        var group: SpendingCategory
        var categories: [SpendingCategory]

        var id: CategoryID { group.id }
    }

    /// The groups to choose from, in the library's order.
    var cards: [Card]
    /// Groups and categories that aren't offered. A hidden group's own
    /// categories are hidden with it, so they aren't named.
    var hidden: [SpendingCategory]

    init(_ settings: LibrarySettings) {
        cards = settings.visibleGroups.map { group in
            Card(group: group, categories: settings.categories(in: group.id).filter { !$0.isHidden })
        }
        let shown = Set(cards.map(\.id))
        hidden = settings.allCategories.filter { category in
            guard category.isHidden else { return false }
            let group = settings.group(of: category.id)
            return group == category.id || shown.contains(group)
        }
    }

    /// "34 categories in 9 groups".
    var summary: String {
        let categories = cards.reduce(0) { $0 + $1.categories.count }
        let groups = Wording.count(cards.count, "group")
        return categories == 0 ? groups : "\(Wording.count(categories, "category", plural: "categories")) in \(groups)"
    }
}

/// What a remembered rule does, in words.
struct RuleWords {
    let settings: LibrarySettings
    let accounts: [AccountID: Account]

    /// "Groceries", "Income", "Moved to Conto deposito".
    func what(_ rule: RememberedRule) -> String {
        switch rule.statementClass {
        case .spending: rule.category.map { settings.category($0).name } ?? "Spending"
        case .transfer: rule.account.flatMap { accounts[$0]?.name }.map { "Moved, \($0)" } ?? "Moved"
        case .ignore: "Not counted"
        case .oneOff: "One-off"
        case .income: "Income"
        case .interest: "Interest"
        case .tax: "Tax"
        default: rule.statementClass.rawValue
        }
    }

    func emoji(_ rule: RememberedRule) -> String {
        switch rule.statementClass {
        case .spending: rule.category.map { settings.category($0).effectiveEmoji } ?? "❔"
        case .transfer: "🔁"
        case .ignore: "➖"
        case .oneOff: "🎁"
        case .tax: "🏛️"
        default: "💰"
        }
    }

    /// The group whose color it has; `nil` for one that isn't spending, or
    /// isn't sorted.
    func group(_ rule: RememberedRule) -> SpendingCategory? {
        guard rule.statementClass == .spending, let category = rule.category else { return nil }
        return settings.category(settings.group(of: category))
    }
}
