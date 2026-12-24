import Foundation
import Model
import Tracker

extension PlanDocument {
    /// Whether work has stopped by `date`: on the birthday at the plan's
    /// retirement age, or, when it looks for the earliest age, when no work
    /// phase lasts until then. Without a birth date a fixed age hasn't come.
    public func hasStoppedWork(by date: CalendarDate, birthDate: CalendarDate?) -> Bool {
        if let age = retirement.age.age { return birthDate.map { $0.adding(years: age) <= date } ?? false }
        return work.allSatisfy { phase in phase.until.date.map { $0 < date } ?? false }
    }

    /// The month's budget (PLANNER.md, "Spending lines"): a twelfth of a
    /// year's spending on each group, to the cent, and of what no line says.
    /// A line with dates counts in the months whose 16th it's spent on. Once
    /// work has stopped it's the spending in retirement, with its phase
    /// factor on the lines without dates. `nil` without lines: a plan with
    /// totals alone has no budget.
    ///
    /// - Parameter accounts: the accounts on budget.
    public func monthBudget(for month: YearMonth, accounts: [AccountID], birthDate: CalendarDate?) -> MonthBudget? {
        guard !spending.lines.isEmpty else { return nil }
        let middle = month.firstDay.adding(days: 15)
        let isRetired = hasStoppedWork(by: middle, birthDate: birthDate)
        let stage: PlanSpending.Stage = isRetired ? .retired : .working
        let factor = isRetired ? birthDate.map { spending.factor(atAge: $0.wholeYears(to: middle)) } ?? 1 : 1
        var amounts: [CategoryID: Decimal] = [:]
        for line in spending.lines where line.isInForce(on: middle) {
            amounts[line.effectiveGroup, default: 0] += line[stage] * (line.isDated ? 1 : factor)
        }
        let rest = (spending.rest(stage) * factor / 12).rounded(scale: 2)
        return MonthBudget(month: month, amounts: amounts.mapValues { ($0 / 12).rounded(scale: 2) },
                           rest: rest == 0 ? nil : rest, accounts: accounts)
    }

    /// How the month's budget for `group` divides between its categories,
    /// as far as its lines say (``Model/PlanSpendingLine/categories``): a
    /// month's amount for each. Empty once work has stopped, since the lines
    /// divide the spending until then.
    public func monthBudget(ofCategoriesIn group: CategoryID, for month: YearMonth, birthDate: CalendarDate?)
        -> [CategoryID: Decimal] {
        let middle = month.firstDay.adding(days: 15)
        guard !hasStoppedWork(by: middle, birthDate: birthDate) else { return [:] }
        var amounts: [CategoryID: Decimal] = [:]
        for line in spending.lines where line.effectiveGroup == group && line.isInForce(on: middle) {
            for (category, amount) in line.categories { amounts[category, default: 0] += amount }
        }
        return amounts.mapValues { ($0 / 12).rounded(scale: 2) }
    }
}

extension Library {
    /// The budget to keep with `plan`'s headline of the check-in on `date`
    /// (``Model/Headline/budget``): the last month that check-in closed, as
    /// the plan and the accounts have it now. `nil` for a plan that isn't the
    /// main one, or has no spending lines, when the check-in closed no month
    /// (the first one never does), and when it kept a budget already: working
    /// its answer out again doesn't open a closed month.
    public func budgetToKeep(for plan: PlanID, on date: CalendarDate) -> MonthBudget? {
        guard settings.mainPlan == plan, let document = plans[plan],
              headlines(for: plan).first(where: { $0.date == date })?.budget == nil,
              let previous = checkInDates.last(where: { $0 < date }),
              let month = BudgetMonth.closed(after: previous, through: date) else { return nil }
        let onBudget = accounts.values.filter { account in
            account.isOnBudget && account.opened <= month.lastDay
                && (account.closed.map { $0 >= month.firstDay } ?? true)
        }
        return document.monthBudget(for: month, accounts: onBudget.map(\.id), birthDate: settings.person?.birthDate)
    }
}
