import Foundation
import Model
import Tracker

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

    /// What a month of pay and spending is in the plan, as first launch set
    /// them (``setMonthly(payPerMonth:spendingPerMonth:asOf:)``); no pay
    /// once you've stopped working.
    public var monthlyPay: Decimal? { work.first?.netIncome.map { $0 / 12 } }
    public var monthlySpending: Decimal { spending.working / 12 }

    /// Whether `month` says something else than the plan: pay or spending
    /// more than a twentieth away.
    public func differs(from month: TypicalMonth) -> Bool {
        func isFar(_ plan: Decimal, _ real: Decimal) -> Bool { abs(plan - real) * 20 > max(plan, real) }
        if isFar(monthlySpending, month.spent) { return true }
        guard let pay = monthlyPay, month.cameIn > 0 else { return false }
        return isFar(pay, month.cameIn)
    }

    /// Takes pay and spending from `month`, to the ten, in place of what
    /// was guessed. Spending in retirement stays when it was set apart, and
    /// a plan without work gets none.
    public mutating func setMonthly(from month: TypicalMonth, asOf: CalendarDate) {
        let retired = spending.retired == spending.working ? nil : spending.retired
        setMonthly(payPerMonth: work.isEmpty ? nil : month.cameIn.rounded(scale: -1),
                   spendingPerMonth: month.spent.rounded(scale: -1), asOf: asOf)
        if let retired { spending.retired = retired }
    }

    /// Retires at `age` when it's given and above 0; else the plan keeps its
    /// retirement age (a new plan's is `earliest`, which the planner finds).
    public mutating func setRetirementAge(_ age: Int?) {
        if let age, age > 0 {
            retirement.age = .age(age)
        }
    }
}
