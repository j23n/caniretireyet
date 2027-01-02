import Foundation
import Model
import Planner
import Testing
import TestSupport
import Tracker

/// What a month cost on average, for the plan's spending (PLANNER.md, "What
/// you usually spend").
struct AverageMonthTests {
    /// A current account with pay on the 1st and the spending given on the
    /// 28th, from January 2026, and a mortgage.
    private static func library(spent: [Decimal], mortgage: Decimal = 0, mortgageInPlan: Bool = true) -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [
                Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
                Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01",
                        includeIn: IncludeIn(plan: mortgageInPlan)),
            ])
        for (index, amount) in spent.enumerated() {
            let first = YearMonth("2026-01").adding(months: index).firstDay
            func line(_ id: String, _ day: Int, _ amount: Decimal, _ kind: StatementClass,
                      to other: AccountID? = nil) -> BankLine {
                BankLine(account: "conto", date: first.adding(days: day - 1), id: BankLineID("\(id)\(index)"),
                         amount: amount, statementClass: kind, otherAccount: other)
            }
            library.upsert(line("in", 1, 3_000, .income))
            library.upsert(line("out", 28, -amount, .spending))
            if mortgage > 0 { library.upsert(line("debt", 15, -mortgage, .transfer, to: "mutuo")) }
        }
        return library
    }

    private static func plan(_ spending: PlanSpending = PlanSpending(working: 24_000, retired: 24_000),
                             events: [PlanEvent] = []) throws -> PlanDocument {
        var plan = try #require(Fixtures.exampleLibrary().plans["base"])
        plan.spending = spending
        plan.events = events
        plan.portfolio.exclude = []
        return plan
    }

    private static func average(_ library: Library, _ plan: PlanDocument) -> AverageMonth? {
        Valuator(library: library).averageMonth(in: library, for: plan)
    }

    @Test func itsTheAverageOfTheLastTwelveMonths() throws {
        // January is before the last 12, and a trip in July counts once.
        var spent = [Decimal](repeating: 2_000, count: 13)
        spent[0] = 9_000
        spent[6] = 3_204
        let month = try #require(Self.average(Self.library(spent: spent), Self.plan()))
        #expect(month.months.first == "2026-02" && month.months.last == "2027-01" && month.months.count == 12)
        #expect(month.spent == Decimal(string: "2100.33")! && month.leftOut == 0)
        #expect(month.offered == 2_100)
    }

    @Test func twoMonthsSayNothing() throws {
        #expect(Self.average(Self.library(spent: [2_000, 2_000]), try Self.plan()) == nil)
        #expect(Self.average(Self.library(spent: [2_000, 2_000, 2_300]), try Self.plan())?.spent == 2_100)
        #expect(Self.average(Library(), try Self.plan()) == nil)
    }

    @Test func aMonthTheLinesEndWithinIsLeftOut() throws {
        var library = Self.library(spent: [2_000, 2_000, 2_000])
        library.upsert(BankLine(account: "conto", date: "2026-04-08", id: "apr", amount: -50, statementClass: .spending))
        #expect(Self.average(library, try Self.plan())?.months == ["2026-01", "2026-02", "2026-03"])
    }

    @Test func whatThePlanHasOnItsOwnIsLeftOut() throws {
        let library = Self.library(spent: [2_000, 2_000, 9_500, 2_000])
        // 300 a month until the end of February, and a car in March. The line without dates is part of the total.
        let plan = try Self.plan(PlanSpending(working: 24_000, retired: 20_000, lines: [
            PlanSpendingLine(id: "groceries", working: 4_800, retired: 4_800),
            PlanSpendingLine(id: "nursery", working: 3_600, retired: 3_600, until: "2026-02-28"),
        ]), events: [PlanEvent(name: "Car", timing: .year(2026), amount: -7_500, month: 3),
                     PlanEvent(name: "Boat", timing: .year(2026), amount: -50_000, month: 4)])
        let month = try #require(Self.average(library, plan))
        #expect(month.spent == 1_850 && month.leftOut == 2_025)
    }

    /// As in what the plan has for a month: a cost that starts on the 16th
    /// counts in it, and once work has stopped, what it has in retirement.
    @Test func aCostCountsInAMonthAsInWhatWasPlanned() throws {
        let library = Self.library(spent: [2_000, 2_000, 2_000])
        func line(from: CalendarDate) -> PlanSpending {
            PlanSpending(working: 24_000, retired: 24_000, lines: [
                PlanSpendingLine(id: "nursery", working: 3_600, retired: 1_800, from: from),
            ])
        }
        #expect(Self.average(library, try Self.plan(line(from: "2026-03-16")))?.leftOut == 100)
        #expect(Self.average(library, try Self.plan(line(from: "2026-03-17")))?.leftOut == 0)
        var stopped = try Self.plan(line(from: "2026-03-16"))
        stopped.work = []
        stopped.retirement.age = .earliest
        #expect(Self.average(library, stopped)?.leftOut == 50)
    }

    @Test(arguments: [true, false])
    func paymentsOnADebtThePlanCountsAreLeftOut(inPlan: Bool) throws {
        let library = Self.library(spent: [2_000, 2_000, 2_000], mortgage: 800, mortgageInPlan: inPlan)
        var plan = try Self.plan()
        #expect(Self.average(library, plan)?.spent == (inPlan ? 2_000 : 2_800))
        plan.portfolio.exclude = ["mutuo"]
        #expect(Self.average(library, plan)?.spent == 2_800)
    }

    @Test func spendingInRetirementGoesAlongWhileItsTheSame() {
        let month = AverageMonth(months: ["2026-01"], spent: Decimal(string: "2104.40")!)
        var same = PlanSpending(working: 24_000, retired: 24_000)
        same.setWorking(from: month)
        #expect(same.working == 25_200 && same.retired == 25_200)
        var apart = PlanSpending(working: 24_000, retired: 18_000)
        apart.setWorking(from: month)
        #expect(apart.working == 25_200 && apart.retired == 18_000)
    }
}
