import Foundation
import Model
import Tracker

/// A month's money for the new design's widgets (UI.md, "Widgets of the new
/// design"): where it went, and how each group stands against its budget.
public struct BudgetGlance: Hashable, Sendable, Codable {
    /// The latest month with something to show, which needn't be the
    /// calendar's.
    public var month: YearMonth
    /// Every group with spending or a budget, in the library's order.
    public var groups: [GroupGlance]
    /// What came in and wasn't spent; negative when more went out.
    public var kept: Decimal
    public var tax: Decimal
    /// Spending no category explains.
    public var notSorted: Decimal
    /// Everything spent, without tax.
    public var spent: Decimal
    /// The month's whole budget; `nil` without one.
    public var budget: Decimal?

    public init(month: YearMonth, groups: [GroupGlance], kept: Decimal, tax: Decimal = 0, notSorted: Decimal = 0,
                spent: Decimal, budget: Decimal? = nil) {
        self.month = month
        self.groups = groups
        self.kept = kept
        self.tax = tax
        self.notSorted = notSorted
        self.spent = spent
        self.budget = budget
    }

    /// `month` as Budget shows it; `nil` for one with nothing recorded.
    ///
    /// - Parameters:
    ///   - budget: what the month is held against.
    ///   - plan: whose names for categories count.
    public init?(_ month: BudgetMonth, budget: MonthBudget?, settings: LibrarySettings, plan: PlanDocument?) {
        guard !month.isEmpty else { return nil }
        let order = settings.allGroups.map(\.id)
        func place(_ id: CategoryID) -> Int { order.firstIndex(of: id) ?? order.count }
        let budgets = (budget?.amounts ?? [:]).filter { $0.value > 0 }
        let ids = Set(month.spending.entries.filter { $0.amount > 0 }.map(\.category)).union(budgets.keys)
        let groups = ids.sorted { (place($0), $0) < (place($1), $1) }.map { id in
            let category = plan.map { settings.category(id, in: $0.spending) } ?? settings.category(id)
            return GroupGlance(id: id, name: category.name, emoji: category.effectiveEmoji,
                               color: category.effectiveColor, spent: month.spending.amount(of: id),
                               budget: budgets[id])
        }
        let total = budget?.total ?? 0
        self.init(month: month.month, groups: groups, kept: month.kept, tax: month.tax, notSorted: month.notSorted,
                  spent: month.spent, budget: total > 0 ? total : nil)
    }

    /// How much of the whole budget is left, from 0 to 1; `nil` without one.
    public var shareLeft: Double? {
        budget.map { GroupGlance.share(left: $0 - spent, of: $0) }
    }

    /// The groups to keep an eye on, at most `count`: those over their
    /// budget, then those with the smallest share of it left. A group that's
    /// about on budget, such as rent, comes after the others.
    public func closest(_ count: Int) -> [GroupGlance] {
        let ranked = groups.enumerated().compactMap { index, group -> (rank: (Int, Double, Int), group: GroupGlance)? in
            guard let budget = group.budget, budget > 0 else { return nil }
            return ((group.standing == .onBudget ? 1 : 0, ((budget - group.spent) / budget).doubleValue, index), group)
        }
        return ranked.sorted { $0.rank < $1.rank }.prefix(count).map(\.group)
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
    /// `nil` without a budget.
    public var budget: Decimal?

    public init(id: CategoryID, name: String, emoji: String, color: CategoryColor, spent: Decimal,
                budget: Decimal? = nil) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.color = color
        self.spent = spent
        self.budget = budget
    }

    /// Where a group stands against its budget, with the share of the
    /// budget it's from: 0.25 is a quarter.
    public enum Standing: Hashable, Sendable {
        /// Within a twentieth of the budget, over or under.
        case onBudget
        case left(Decimal, share: Double)
        case over(Decimal, share: Double)
    }

    /// `nil` without a budget.
    public var standing: Standing? {
        guard let budget, budget > 0 else { return nil }
        return switch BudgetUse(spent: spent, budget: budget).standing {
        case .onBudget: .onBudget
        case .left(let amount): .left(amount, share: min((amount / budget).doubleValue, 1))
        case .over(let amount): .over(amount, share: (amount / budget).doubleValue)
        }
    }

    /// How much of the budget is left, from 0 to 1; `nil` without one.
    public var shareLeft: Double? {
        budget.map { Self.share(left: $0 - spent, of: $0) }
    }

    static func share(left: Decimal, of budget: Decimal) -> Double {
        budget > 0 ? min(max((left / budget).doubleValue, 0), 1) : 0
    }
}
