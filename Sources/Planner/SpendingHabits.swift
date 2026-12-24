import Foundation
import Model
import Tracker

/// What you've been spending a month on each group of categories lately
/// (PLANNER.md, "What you usually spend"), in the base currency.
public struct SpendingHabits: Hashable, Sendable {
    /// The months averaged, oldest first.
    public var months: [YearMonth]
    /// A month's average for each group with spending in them, to the cent.
    public var groups: [CategoryID: Decimal]
    /// The same for each category that isn't a group.
    public var categories: [CategoryID: Decimal]

    public init(months: [YearMonth], groups: [CategoryID: Decimal], categories: [CategoryID: Decimal] = [:]) {
        self.months = months
        self.groups = groups
        self.categories = categories
    }

    /// The fewest months that say anything about a habit.
    public static let fewestMonths = 3
    /// The most averaged: a whole year, so a summer trip counts once.
    public static let mostMonths = 12
}

extension SpendingHabits {
    /// The averages of those of `months` whose spending is nearly all sorted
    /// into groups. A month with more than a tenth of its spending unsorted,
    /// or with an account whose spending isn't known, says too little about
    /// its groups, so it's left out. `nil` with fewer than three left.
    public init?(_ months: [BudgetMonth]) {
        let sorted = months.filter { $0.spent > 0 && $0.notSorted * 10 <= $0.spent && $0.unrecorded.isEmpty }
        guard sorted.count >= Self.fewestMonths else { return nil }
        var groups: [CategoryID: Decimal] = [:]
        var categories: [CategoryID: Decimal] = [:]
        for month in sorted {
            for entry in month.spending.entries {
                groups[entry.category, default: 0] += entry.amount
                for part in month.spending.categories(in: entry.category) where part.category != entry.category {
                    categories[part.category, default: 0] += part.amount
                }
            }
        }
        func averages(_ totals: [CategoryID: Decimal]) -> [CategoryID: Decimal] {
            totals.mapValues { ($0 / Decimal(sorted.count)).rounded(scale: 2) }.filter { $0.value > 0 }
        }
        self.init(months: sorted.map(\.month).sorted(), groups: averages(groups), categories: averages(categories))
    }

    /// The months to average in `library`, the latest first: a year of them,
    /// up to the one its latest check-in closed.
    public static func months(in library: Library) -> [YearMonth] {
        guard let last = library.latestClosedMonth else { return [] }
        return (0..<mostMonths).map { last.adding(months: -$0) }
    }
}

extension Valuator {
    /// What's usually spent in `library` (``SpendingHabits/init(_:)``).
    public func spendingHabits(in library: Library) -> SpendingHabits? {
        SpendingHabits(SpendingHabits.months(in: library).map { budgetMonth($0, in: library) })
    }
}

/// A group you usually spend less on than the plan says, so the plan could
/// count on it.
public struct SpareBudget: Hashable, Sendable {
    public var group: CategoryID
    /// What the plan spends on it a month.
    public var budget: Decimal
    /// What you've been spending on it a month.
    public var usual: Decimal

    /// What's left of it in a usual month.
    public var spare: Decimal { budget - usual }

    public init(group: CategoryID, budget: Decimal, usual: Decimal) {
        self.group = group
        self.budget = budget
        self.usual = usual
    }
}

extension PlanSpending {
    /// What the lines of `group` without dates spend a year.
    public func amount(of group: CategoryID, _ stage: Stage) -> Decimal {
        lines.filter { $0.effectiveGroup == group && !$0.isDated }.reduce(0) { $0 + $1[stage] }
    }

    /// Spends `amount` a year on `group` in `stage`, and moves the total by
    /// as much. Its lines without dates, and the categories they're divided
    /// between, keep the proportions they have in `saved` (this spending
    /// when `nil`), so dragging a budget to zero and back loses none. A
    /// group without a line gets one, which goes again when it spends
    /// nothing and `saved` doesn't have it.
    public mutating func setAmount(_ amount: Decimal, of group: CategoryID, _ stage: Stage,
                                   from saved: PlanSpending? = nil) {
        let saved = saved ?? self
        let amount = max(0, amount)
        func isBudget(_ line: PlanSpendingLine) -> Bool { line.effectiveGroup == group && !line.isDated }
        let ids = lines.filter(isBudget).map(\.id)
        guard let first = ids.first else {
            guard amount > 0 else { return }
            var line = PlanSpendingLine(id: freeID(for: group), working: 0, retired: 0)
            if line.effectiveGroup != group { line.group = group }
            line[stage] = amount
            set(line)
            return
        }
        let was = saved.lines.filter(isBudget)
        let before = was.reduce(Decimal(0)) { $0 + $1[stage] }
        var left = amount
        for id in ids.reversed() {
            guard var line = lines.first(where: { $0.id == id }) else { continue }
            let old = was.first { $0.id == id }
            let share: Decimal
            if amount == before, let old {
                share = old[stage]
            } else if id == first {
                // The first takes what rounding leaves of the others.
                share = left
            } else {
                share = before == 0 ? 0 : (amount * (old?[stage] ?? 0) / before).rounded(scale: 2)
            }
            left -= share
            if stage == .working, let old, old.working > 0 {
                line.categories = share == old.working ? old.categories
                    : old.categories.mapValues { ($0 * share / old.working).rounded(scale: 2) }
            }
            line[stage] = share
            if old == nil, line.working == 0, line.retired == 0 {
                removeLine(id)
            } else {
                set(line)
            }
        }
    }

    /// The group's own ID, or the first free one like it: a line with dates may have the group's.
    private func freeID(for group: CategoryID) -> SpendingLineID {
        let taken = Set(lines.map(\.id.rawValue))
        var id = group.rawValue
        var number = 2
        while taken.contains(id) {
            id = "\(group.rawValue)-\(number)"
            number += 1
        }
        return SpendingLineID(rawValue: id)
    }

    /// Says what the totals are for, from what you usually spend: a line for
    /// each group, the largest first, without changing the totals or any
    /// result. When you usually spend more than the total they're scaled down
    /// to it; what they leave of it is everything else. In retirement each
    /// keeps its share of the total. Does nothing to a plan that has lines.
    public mutating func addLines(from habits: SpendingHabits, groupOf: (CategoryID) -> CategoryID) {
        guard lines.isEmpty, working > 0 else { return }
        let usual = habits.groups.values.reduce(0, +) * 12
        guard usual > 0 else { return }
        let scale = min(1, working / usual)
        for (group, average) in habits.groups.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }) {
            func yearly(_ monthly: Decimal) -> Decimal { (monthly * 12 * scale).roundedDown() }
            let amount = yearly(average)
            let parts = habits.categories.filter { groupOf($0.key) == group }.mapValues(yearly)
            lines.append(PlanSpendingLine(
                id: SpendingLineID(rawValue: group.rawValue), working: amount,
                retired: (amount * retired / working).roundedDown(), categories: parts))
        }
    }

    /// The group with the most to spare against `habits`: at least a
    /// twentieth of its budget, and a hundredth of all spending. A group
    /// nothing was spent on, or with lines that start or end, says nothing.
    public func spareBudget(_ habits: SpendingHabits) -> SpareBudget? {
        let dated = Set(lines.filter(\.isDated).map(\.effectiveGroup))
        return groups.filter { !dated.contains($0) }.compactMap { group -> SpareBudget? in
            let budget = (amount(of: group, .working) / 12).rounded(scale: 2)
            guard let usual = habits.groups[group] else { return nil }
            let found = SpareBudget(group: group, budget: budget, usual: usual)
            return found.spare * 20 >= budget && found.spare * 1200 >= working && found.spare > 0 ? found : nil
        }
        .max { ($0.spare, $1.group) < ($1.spare, $0.group) }
    }

    /// Counts on it: the group's lines say what you usually spend, and in
    /// retirement change in proportion.
    public mutating func countOn(_ spare: SpareBudget) {
        guard spare.budget > 0 else { return }
        let retired = (amount(of: spare.group, .retired) * spare.usual / spare.budget).rounded(scale: 2)
        setAmount(spare.usual * 12, of: spare.group, .working)
        setAmount(retired, of: spare.group, .retired)
    }
}

private extension Decimal {
    /// Down to the cent, so parts never add up to more than the whole.
    func roundedDown() -> Decimal {
        var input = self
        var result = Decimal()
        NSDecimalRound(&result, &input, 2, .down)
        return result
    }
}
