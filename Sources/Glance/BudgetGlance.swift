import Foundation
import Model
import Tracker

/// A month against its budget, for the widgets (UI.md, "Widgets"): what each
/// group spent, what's put aside for later and what's left over.
public struct BudgetGlance: Hashable, Sendable, Codable {
    /// The latest month with something to show, which needn't be the
    /// calendar's.
    public var month: YearMonth
    /// Every group with spending or a budget, the largest budget first.
    public var groups: [GroupGlance]
    /// What was spent on everything else.
    public var rest: Decimal
    /// Everything spent, without tax.
    public var spent: Decimal
    /// The month's whole budget; `nil` without one.
    public var budget: Decimal?
    /// What the budget has left, below zero when it went over
    /// (`BudgetResult.leftOver`); `nil` without one.
    public var leftOver: Decimal?
    /// What was kept for the groups that save up.
    public var putAside: Decimal

    public init(month: YearMonth, groups: [GroupGlance], rest: Decimal = 0, spent: Decimal, budget: Decimal? = nil,
                leftOver: Decimal? = nil, putAside: Decimal = 0) {
        self.month = month
        self.groups = groups
        self.rest = rest
        self.spent = spent
        self.budget = budget
        self.leftOver = leftOver
        self.putAside = putAside
    }

    /// One written before the snapshot had ``rest``, ``leftOver`` and
    /// ``putAside`` reads too: what's left over is the budget less what was
    /// spent.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let spent = try values.decode(Decimal.self, forKey: .spent)
        let budget = try values.decodeIfPresent(Decimal.self, forKey: .budget)
        self.init(month: try values.decode(YearMonth.self, forKey: .month),
                  groups: try values.decode([GroupGlance].self, forKey: .groups),
                  rest: try values.decodeIfPresent(Decimal.self, forKey: .rest) ?? 0,
                  spent: spent,
                  budget: budget,
                  leftOver: try values.decodeIfPresent(Decimal.self, forKey: .leftOver) ?? budget.map { $0 - spent },
                  putAside: try values.decodeIfPresent(Decimal.self, forKey: .putAside) ?? 0)
    }

    /// `month` as Budget shows it, against `result`; `nil` for one with
    /// nothing recorded. `spending` is the plan's, whose lines apart from the
    /// library's categories have their own name and emoji.
    public init?(_ month: BudgetMonth, result: BudgetResult?, settings: LibrarySettings,
                 spending: PlanSpending? = nil) {
        guard !month.isEmpty else { return nil }
        func glance(_ id: CategoryID, _ spent: Decimal, _ budget: Decimal?) -> GroupGlance {
            let category = spending.map { settings.category(id, in: $0) } ?? settings.category(id)
            return GroupGlance(id: id, name: category.name, emoji: category.effectiveEmoji,
                               color: category.effectiveColor, spent: spent, budget: budget)
        }
        var groups = (result?.rows ?? []).compactMap { row -> GroupGlance? in
            // One that saves up has what's saved to spend, too.
            let budget = row.use.budget + (row.filling?.before ?? 0)
            guard let id = row.category, budget > 0 || row.use.spent > 0 else { return nil }
            return glance(id, row.use.spent, budget > 0 ? budget : nil)
        }
        groups += month.spending.entries
            .filter { entry in entry.amount > 0 && !groups.contains { $0.id == entry.category } }
            .sorted { ($1.amount, $0.category) < ($0.amount, $1.category) }
            .map { glance($0.category, $0.amount, nil) }
        let hasBudget = (result?.budget ?? 0) > 0
        self.init(month: month.month, groups: groups, rest: month.spent - groups.reduce(0) { $0 + $1.spent },
                  spent: month.spent, budget: hasBudget ? result?.budget : nil,
                  leftOver: hasBudget ? result?.leftOver : nil, putAside: result?.putAside ?? 0)
    }

    /// How much of the whole budget is left, from 0 to 1; `nil` without one.
    public var shareLeft: Double? {
        guard let budget, let leftOver else { return nil }
        return GroupGlance.share(left: leftOver, of: budget)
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
    /// What it had to spend, with what's saved up; `nil` without a budget.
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
