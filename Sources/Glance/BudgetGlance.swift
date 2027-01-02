import Foundation
import Model
import Tracker

/// What a month cost, for the widgets (UI.md, "Widgets").
public struct BudgetGlance: Hashable, Sendable, Codable {
    /// The latest month with something to show, which needn't be the
    /// calendar's.
    public var month: YearMonth
    /// Every group with spending, the most spent first.
    public var groups: [GroupGlance]
    /// What was spent without a group.
    public var rest: Decimal
    /// Everything spent, without tax.
    public var spent: Decimal

    public init(month: YearMonth, groups: [GroupGlance], rest: Decimal = 0, spent: Decimal) {
        self.month = month
        self.groups = groups
        self.rest = rest
        self.spent = spent
    }

    /// `month` as Spending shows it; `nil` for one with nothing recorded.
    public init?(_ month: BudgetMonth, settings: LibrarySettings) {
        guard !month.isEmpty else { return nil }
        let groups = month.spending.entries.filter { $0.amount > 0 }
            .sorted { ($1.amount, $0.category) < ($0.amount, $1.category) }
            .map { entry in
                let category = settings.category(entry.category)
                return GroupGlance(id: category.id, name: category.name, emoji: category.effectiveEmoji,
                                   color: category.effectiveColor, spent: entry.amount)
            }
        self.init(month: month.month, groups: groups, rest: month.spent - groups.reduce(0) { $0 + $1.spent },
                  spent: month.spent)
    }

    /// The days left of ``month`` after `today`; `nil` once it's over.
    public func daysToGo(on today: CalendarDate) -> Int? {
        today.yearMonth == month ? today.days(to: month.lastDay) : nil
    }
}

/// A group of spending in a month.
public struct GroupGlance: Hashable, Sendable, Codable, Identifiable {
    public var id: CategoryID
    public var name: String
    public var emoji: String
    public var color: CategoryColor
    public var spent: Decimal

    public init(id: CategoryID, name: String, emoji: String, color: CategoryColor, spent: Decimal) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.color = color
        self.spent = spent
    }
}
