import Foundation
import Model

/// Changing a plan's budgets a step at a time (UI.md, "Changing the
/// budget"). Amounts are a year's.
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

    /// Gives `group` a budget of what's usually spent on it, `usual` a month
    /// in `stage` with `categories` of it, out of what no line is for. The
    /// total goes up only by what that can't give. In the other stage it's
    /// the same share of what no line is for then. Does nothing to a group
    /// with a budget.
    public mutating func addBudget(of group: CategoryID, usual: Decimal, categories: [CategoryID: Decimal] = [:],
                                   _ stage: Stage = .working) {
        guard budgetLines(of: group).isEmpty, usual > 0 else { return }
        let other: Stage = stage == .working ? .retired : .working
        let rest = (now: self.rest(stage), other: self.rest(other))
        var line = PlanSpendingLine(id: freeID(for: group), working: 0, retired: 0)
        line[stage] = usual * 12
        line[other] = rest.now > 0 ? (usual * 12 * rest.other / rest.now).rounded(scale: 2) : usual * 12
        // The categories divide the spending until you stop.
        if stage == .working { line.categories = categories.mapValues { $0 * 12 } }
        if line.effectiveGroup != group { line.group = group }
        lines.append(line)
        self[stage] += max(0, line[stage] - rest.now)
        self[other] += max(0, line[other] - rest.other)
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
