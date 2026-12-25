import Foundation
import Model

/// Changing a plan's budgets a step at a time (UI.md, "Change Budget").
/// Amounts are a year's.
extension PlanSpending {
    /// `amount` a step up or down: 10 a month, or 20 above 600. The step
    /// nearest to `saved` is `saved` itself, so going back ends where it began.
    public static func step(_ amount: Decimal, up: Bool, saved: Decimal) -> Decimal {
        let isLarge = up ? amount >= 7_200 : amount > 7_200
        let step: Decimal = isLarge ? 240 : 120
        let next = max(0, up ? amount + step : amount - step)
        return amount != saved && abs(next - saved) <= step / 2 ? saved : next
    }

    /// The lines without dates of `group`, which are its budget.
    private func budgetLines(of group: CategoryID) -> [PlanSpendingLine] {
        lines.filter { $0.effectiveGroup == group && !$0.isDated }
    }

    /// The part of `group`'s budget until you stop that's for `category`;
    /// for `nil`, the part that isn't divided between categories.
    public func budget(of category: CategoryID?, in group: CategoryID) -> Decimal {
        budgetLines(of: group).reduce(0) { sum, line in
            sum + (category.map { line.categories[$0] ?? 0 } ?? line.undivided)
        }
    }

    /// Whether `group`'s budget after you stop goes along with a change of
    /// the one until then: the two are the same, in `saved` too if it has
    /// the group. Stepping onto the other amount doesn't tie them together.
    private func goesAlong(_ group: CategoryID, _ saved: PlanSpending) -> Bool {
        func isSame(_ spending: PlanSpending) -> Bool {
            spending.amount(of: group, .working) == spending.amount(of: group, .retired)
        }
        return isSame(self) && (saved.budgetLines(of: group).isEmpty || isSame(saved))
    }

    /// Sets `group`'s budget until you stop. Its categories keep their
    /// proportions: those of `saved`, unless they were changed on their own.
    /// The budget after you stop goes along while the two are the same, in
    /// `saved` too.
    public mutating func setBudget(_ amount: Decimal, of group: CategoryID, from saved: PlanSpending) {
        let now = self.amount(of: group, .working)
        let goesAlong = self.goesAlong(group, saved)
        var inProportion = saved
        inProportion.setAmount(now, of: group, .working)
        let isDivided = !budgetLines(of: group).allSatisfy(\.categories.isEmpty)
        let isAsSaved = !isDivided
            || inProportion.budgetLines(of: group).map(\.categories) == budgetLines(of: group).map(\.categories)
        setAmount(amount, of: group, .working, from: isAsSaved ? saved : self)
        if goesAlong { setAmount(amount, of: group, .retired, from: saved) }
        removeEmptyLines(of: group, notIn: saved)
    }

    /// Sets the part of `group`'s budget that's for `category`, or for `nil`
    /// the undivided part, and moves the group's budget by as much. The
    /// budget after you stop goes along while the two are the same, in
    /// `saved` too. A group without a budget gets one, which goes again when
    /// it spends nothing and `saved` doesn't have it.
    public mutating func setBudget(_ amount: Decimal, of category: CategoryID?, in group: CategoryID,
                                   from saved: PlanSpending) {
        let amount = max(0, amount)
        guard !budgetLines(of: group).isEmpty else {
            guard amount > 0 else { return }
            setAmount(amount, of: group, .working)
            setAmount(amount, of: group, .retired)
            if let category, var line = budgetLines(of: group).first {
                line.categories = [category: amount]
                set(line)
            }
            return
        }
        let goesAlong = self.goesAlong(group, saved)
        var left = amount - budget(of: category, in: group)
        // The line that has the category first; what one line can't give comes from the next.
        let order = budgetLines(of: group).sorted { a, b in
            guard let category else { return false }
            return a.categories[category] != nil && b.categories[category] == nil
        }
        for var line in order where left != 0 {
            let part = category.map { line.categories[$0] ?? 0 } ?? line.undivided
            let change = max(-part, left)
            left -= change
            line.working += change
            if let category { line.categories[category] = part + change }
            if goesAlong { line.retired = max(0, line.retired + change) }
            if let category, part + change == 0,
               saved.lines.first(where: { $0.id == line.id })?.categories[category] == nil {
                line.categories[category] = nil
            }
            set(line)
        }
        removeEmptyLines(of: group, notIn: saved)
    }

    private mutating func removeEmptyLines(of group: CategoryID, notIn saved: PlanSpending) {
        for line in budgetLines(of: group) where line.working == 0 && line.retired == 0 {
            if !saved.lines.contains(where: { $0.id == line.id }) { removeLine(line.id) }
        }
    }

    /// Sets the budgets after you stop. With `following`, each is the one in
    /// `saved` with as much more or less as the budget until then, down to
    /// zero; without, it's the one in `saved`. A group `saved` has no budget
    /// for keeps what it was given.
    public mutating func setRetired(following: Bool, from saved: PlanSpending) {
        func later(_ now: Decimal, _ before: Decimal, _ retired: Decimal) -> Decimal {
            following ? max(0, retired + now - before) : retired
        }
        let rest = later(self.rest(.working), saved.rest(.working), saved.rest(.retired))
        for group in groups where !saved.budgetLines(of: group).isEmpty {
            setAmount(later(amount(of: group, .working), saved.amount(of: group, .working),
                            saved.amount(of: group, .retired)), of: group, .retired, from: saved)
        }
        setRest(rest, .retired, from: saved)
    }

    /// Whether a group has a budget. A line with dates, such as something
    /// that's paid every month from a year on, isn't one.
    public var hasBudgets: Bool { lines.contains { !$0.isDated } }

    /// Divides the spending until you stop between groups: `amounts` and
    /// `rest`, for no group in particular, are a month's. The total becomes
    /// their sum. After you stop the total stays, divided the same way.
    /// Lines with dates stay too. Each line is rounded down to the cent, so
    /// they never add up to more than the total.
    public mutating func divide(into amounts: [CategoryID: Decimal], rest: Decimal) {
        let total = amounts.values.reduce(rest, +) * 12
        lines.removeAll { !$0.isDated }
        working = total
        guard total > 0 else { return }
        for (group, amount) in amounts.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }) where amount > 0 {
            var later = amount * 12 * retired / total, cents = Decimal()
            NSDecimalRound(&cents, &later, 2, .down)
            var line = PlanSpendingLine(id: freeID(for: group), working: amount * 12, retired: cents)
            if line.effectiveGroup != group { line.group = group }
            lines.append(line)
        }
    }

    /// Sets what no line is for ("Everything else"), and moves the total by
    /// as much. What it is after you stop goes along with a change until
    /// then while the two are the same, in `saved` too.
    public mutating func setRest(_ amount: Decimal, _ stage: Stage = .working, from saved: PlanSpending) {
        guard stage == .working else {
            retired = max(0, retired + max(0, amount) - rest(.retired))
            return
        }
        let change = max(0, amount) - rest(.working)
        let goesAlong = rest(.working) == rest(.retired) && saved.rest(.working) == saved.rest(.retired)
        if goesAlong { retired = max(0, retired + change) }
        working = max(0, working + change)
    }
}

private extension PlanSpendingLine {
    /// What its categories leave of ``working``.
    var undivided: Decimal { max(0, categories.values.reduce(working, -)) }
}
