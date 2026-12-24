import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// Spending lines (PLANNER.md, "Spending lines"): without dates they change
/// no result, with dates they come on top for their days; and the budget a
/// check-in keeps.
struct SpendingLineTests {
    /// Born 1966-01-01, 59 on the start date.
    static let library = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                        [SampleAccount(id: "broker", balance: 200_000)])

    static func line(_ id: SpendingLineID, _ working: Decimal, _ retired: Decimal, from: CalendarDate? = nil,
                     until: CalendarDate? = nil) -> PlanSpendingLine {
        PlanSpendingLine(id: id, working: working, retired: retired, from: from, until: until)
    }

    /// The plan retires in the middle of 2028.
    static func worker(_ lines: [PlanSpendingLine] = []) -> PlanDocument {
        var plan = Sample.plan(retire: .age(62), endAge: 66, working: "20000", retired: "10000", equityReturn: "0",
                               work: [WorkPhase(from: "2020-01-01", until: .retirement, netIncome: 30_000)])
        plan.spending.lines = lines
        return plan
    }

    // MARK: - The simulation

    /// The same answer, chances, paths and searches with lines that add up
    /// to the totals, on the example library's plans.
    @Test(arguments: ["base", "part-time-from-50"] as [PlanID])
    func linesWithoutDatesChangeNothing(_ id: PlanID) async throws {
        let library = try Fixtures.exampleLibrary()
        var plain = try #require(library.plans[id])
        plain.spending.lines = []
        plain.simulation.runs = 200
        var lined = plain
        lined.spending.lines = [
            Self.line("home", lined.spending.working / 3, lined.spending.retired / 4),
            Self.line("groceries", lined.spending.working * 2 / 3, lined.spending.retired * 3 / 4),
        ]
        let options = PlannerOptions(solveCoastAge: true)
        let a = try await Planner.run(plan: plain, library: library, options: options)
        let b = try await Planner.run(plan: lined, library: library, options: options)
        #expect(a.answer == b.answer)
        #expect(a.successCurve == b.successCurve)
        #expect(a.fan == b.fan)
        #expect(a.expectedPath == b.expectedPath)
        #expect(a.issues == b.issues)
    }

    @Test func aLineWithDatesIsSpentOnItsDays() async throws {
        // 100 of 365 days of 2027 at 3,650 a year while working.
        let lines = [Self.line("loan", 3650, 0, from: "2027-01-01", until: "2027-04-10")]
        let years = try await Sample.run(Self.worker(lines), Self.library).expectedPath.years
        #expect(close(years[0].spending, 20_000))
        #expect(close(years[1].spending, 21_000))
        #expect(close(years[1].endAssets, 200_000 + 10_000 + 9_000))
    }

    /// The working amount before the day work stops, and the retired one
    /// from it: born in July, work stops halfway through 2028.
    @Test func theAmountChangesTheDayWorkStops() async throws {
        let library = Sample.library(birth: "1966-07-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 200_000)])
        let plain = try await Sample.run(Self.worker(), library).expectedPath.years
        let lined = try await Sample.run(Self.worker([Self.line("loan", 3660, 7320, until: "2028-12-31")]), library)
            .expectedPath.years
        // 2028 has 182 days before 1 July and 184 from it.
        #expect(close(lined[2].spending - plain[2].spending, 1820 + 3680))
        #expect(close(lined[3].spending, plain[3].spending))
    }

    /// Phase factors and the flexible level move the plan's own spending,
    /// not a line with dates.
    @Test func factorsLeaveALineWithDates() async throws {
        var plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0")
        plan.spending.phases = [SpendingPhase(fromAge: 60, factor: d("0.5"))]
        plan.spending.lines = [Self.line("loan", 0, 2000, until: "2027-12-31")]
        let years = try await Sample.run(plan, Self.library).expectedPath.years
        #expect(zip(years.map(\.spending), [7000, 7000, 5000, 5000]).allSatisfy { close($0, $1) })
    }

    /// The guardrails count it in what's drawn: 4,000 of 100,000 and a loan
    /// of 3,000 until 2027 make a first rate of 7%, and 4% of what's left
    /// after it ends never cuts.
    @Test func theGuardrailsCountALineWithDates() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 100_000)])
        var plan = Sample.plan(retire: .age(59), endAge: 70, retired: "4000", equityReturn: "0")
        plan.spending.flexible = FlexibleSpending()
        let without = try await Sample.run(plan, library).expectedPath.years
        plan.spending.lines = [Self.line("loan", 0, 3000, until: "2027-12-31")]
        let with = try await Sample.run(plan, library).expectedPath.years
        #expect(without.contains { ($0.spendingLevel ?? 1) < 1 })
        #expect(with.prefix(6).allSatisfy { $0.spendingLevel == 1 })
        #expect(close(with[0].spending, 7000) && close(with[2].spending, 4000))
    }

    @Test func whatALineGetsWrong() {
        func codes(_ lines: [PlanSpendingLine]) -> [String] {
            Planner.validate(plan: Self.worker(lines), library: Self.library).map(\.code)
                .filter { $0.contains("pending") }
        }
        #expect(codes([Self.line("home", 20_000, 10_000)]).isEmpty)
        #expect(codes([Self.line("home", -1, 0)]) == ["planner.negativeSpending"])
        #expect(codes([Self.line("home", 1, 1, from: "2027-01-01", until: "2026-12-31")])
            == ["planner.spendingLineDates"])
        #expect(codes([Self.line("home", 1, 1), Self.line("home", 2, 2)]) == ["planner.spendingLineIDs"])
        #expect(codes([Self.line("home", 20_001, 1)]) == ["planner.spendingLinesAboveTotal"])
        // On top of the totals, there's nothing to add up to.
        #expect(codes([Self.line("home", 90_000, 90_000, until: "2045-01-01")]).isEmpty)
    }

    // MARK: - What the plan saves

    @Test func savingWhileWorkingCountsLinesWithDates() {
        let plan = Self.worker([Self.line("loan", 6000, 6000, until: "2027-06-30")])
        #expect(plan.workingSaving(on: "2026-06-30")?.saving == 4000)
        #expect(plan.workingSaving(on: "2027-07-01")?.saving == 10_000)
        #expect(plan.spendingWhileWorking(on: "2026-06-30", earliestAge: nil, birthDate: "1966-01-01") == 26_000)
    }

    /// Saving nothing more follows the spending: the pay drops when the loan
    /// ends, so nothing is saved after it either.
    @Test func coastingFollowsALineThatEnds() {
        let plan = Planner.coasting(Self.worker([Self.line("loan", 6000, 6000, until: "2027-06-30")]),
                                    from: "2025-12-31")
        #expect(plan.work.map(\.from) == ["2020-01-01", "2027-07-01"])
        #expect(plan.work.map(\.until) == [.date("2027-06-30"), .retirement])
        #expect(plan.work.map(\.netIncome) == [26_000, 20_000])
        #expect(Planner.coasting(Self.worker(), from: "2025-12-31").work.map(\.netIncome) == [20_000])
    }

    // MARK: - The month's budget

    /// Each category's part of the group's lines, those spent that month.
    @Test func aGroupsBudgetDividesBetweenItsCategories() {
        var home = Self.line("home", 2400, 1200)
        home.categories = ["energy": 1000, "internet": 600]
        var mortgage = Self.line("mortgage", 9600, 9600, until: "2027-06-16")
        mortgage.group = "home"
        mortgage.categories = ["rent": 9600]
        let plan = Self.worker([home, mortgage])
        func parts(_ month: YearMonth) -> [CategoryID: Decimal] {
            plan.monthBudget(ofCategoriesIn: "home", for: month, birthDate: "1966-01-01")
        }
        #expect(parts("2027-06") == ["energy": d("83.33"), "internet": 50, "rent": 800])
        #expect(parts("2027-07") == ["energy": d("83.33"), "internet": 50])
        // They divide the spending until work stops.
        #expect(parts("2028-01").isEmpty)
        #expect(plan.monthBudget(ofCategoriesIn: "groceries", for: "2027-06", birthDate: nil).isEmpty)
    }

    @Test func aMonthsBudgetIsATwelfthOfTheLines() throws {
        var mortgage = Self.line("mortgage", 9600, 9600, until: "2027-06-16")
        mortgage.group = "home"
        let plan = Self.worker([Self.line("home", 1200, 600), Self.line("groceries", 5000, 4000), mortgage])
        let june = try #require(plan.monthBudget(for: "2027-06", accounts: ["bank"], birthDate: "1966-01-01"))
        #expect(june.amounts == ["home": 900, "groceries": d("416.67")])
        #expect(june.rest == 1150)
        #expect(june.accounts == ["bank"])
        // It ended before the 16th of July.
        let july = try #require(plan.monthBudget(for: "2027-07", accounts: [], birthDate: "1966-01-01"))
        #expect(july.amounts["home"] == 100)
        // Retired from 1 January 2028.
        let retired = try #require(plan.monthBudget(for: "2028-01", accounts: [], birthDate: "1966-01-01"))
        #expect(retired.amounts == ["home": 50, "groceries": d("333.33")])
        #expect(retired.rest == 450)
        #expect(Self.worker().monthBudget(for: "2027-06", accounts: [], birthDate: nil) == nil)
    }

    /// A check-in on 2 December keeps November's budget, once: a later
    /// change of the plan, or the answer worked out again, leaves it.
    @Test func aCheckInKeepsTheMonthItClosed() throws {
        var library = Self.library
        library.accounts["bank"] = Account(id: "bank", name: "Bank", kind: .cash, currency: .eur, opened: "2020-01-01")
        library.accounts["old"] = Account(id: "old", name: "Old", kind: .cash, currency: .eur, opened: "2020-01-01",
                                          closed: "2026-10-31")
        library.upsert(Valuation(account: "bank", date: "2026-10-31", balance: 100))
        library.upsert(Valuation(account: "bank", date: "2026-12-02", balance: 100))
        library.plans["test"] = Self.worker([Self.line("groceries", 6000, 6000)])
        #expect(library.budgetToKeep(for: "test", on: "2026-12-02") == nil)
        library.settings.mainPlan = "test"
        let budget = try #require(library.budgetToKeep(for: "test", on: "2026-12-02"))
        #expect(budget.month == "2026-11")
        #expect(budget.amounts == ["groceries": 500])
        #expect(budget.accounts == ["bank"])
        // Nothing comes before the first check-in, so it closes no month.
        #expect(library.budgetToKeep(for: "test", on: "2025-12-31") == nil)

        // A value recorded a few days later closes nothing.
        library.upsert(Valuation(account: "bank", date: "2026-12-05", balance: 100))
        #expect(library.budgetToKeep(for: "test", on: "2026-12-05") == nil)

        library.record(Headline(date: "2026-12-02", budget: budget, engine: "1", planHash: "a"), for: "test")
        library.plans["test"]?.spending.set(Self.line("groceries", 1200, 1200))
        #expect(library.budgetToKeep(for: "test", on: "2026-12-02") == nil)
        library.record(Headline(date: "2026-12-02", engine: "1", planHash: "b"), for: "test")
        #expect(library.closedBudget(for: "2026-11")?.amounts == ["groceries": 500])
    }
}
