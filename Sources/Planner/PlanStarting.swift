import Foundation
import Model

/// A first plan from what someone takes home and spends a month, and the
/// age they'd like to retire at (UI.md, "Empty states and first launch"),
/// as the app's onboarding asks.
extension PlanDocument {
    /// Spends `spendingPerMonth` a month while working and in retirement,
    /// when it's given and not negative (0 included), and, when
    /// `payPerMonth` is given and above 0, has one work phase in place of
    /// any others, from 1 January of `asOf`'s year until retirement, paying
    /// it after tax; starting with the year also covers the days after a
    /// check-in earlier this year. Amounts are in the base currency;
    /// the plan stores them a year.
    public mutating func setMonthly(payPerMonth: Decimal?, spendingPerMonth: Decimal?, asOf: CalendarDate) {
        if let spendingPerMonth, spendingPerMonth >= 0 {
            spending.working = spendingPerMonth * 12
            spending.retired = spendingPerMonth * 12
        }
        if let payPerMonth, payPerMonth > 0 {
            let start = CalendarDate(year: asOf.year, month: 1, day: 1) ?? asOf
            work = [WorkPhase(from: start, until: .retirement, netIncome: payPerMonth * 12,
                              netIncomeYear: asOf.year)]
        }
    }

    /// Retires at `age` when it's given and above 0; else the plan keeps its
    /// retirement age (a new plan's is `earliest`, which the planner finds).
    public mutating func setRetirementAge(_ age: Int?) {
        if let age, age > 0 {
            retirement.age = .age(age)
        }
    }
}
