import Foundation
import Model
@testable import Planner
import Testing
import TestSupport
import Tracker

/// The earliest age with one thing different (PLANNER.md, "Ages without"):
/// saving nothing more (the coast age), without an uncertain windfall, or
/// saving at your pace of the last 12 months.
/// Each search must find what a full scan of the changed plan finds.
struct AgesWithoutTests {
    /// Born 1986, 150,000 in equity growing 4% a year with no volatility,
    /// saving 15,000 a year while working: every run is the same, so success
    /// at an age is all or nothing and never falls with a later age.
    let library = Sample.library(birth: "1986-01-01", on: "2025-12-31",
                                 [SampleAccount(id: "broker", balance: 150_000)])

    func plan(events: [PlanEvent] = []) -> PlanDocument {
        Sample.plan(retire: .earliest, endAge: 80, working: "30000", retired: "32000", equityReturn: "0.04",
                    work: [Sample.work(from: "2026-01-01", net: "45000", growth: "0.01")],
                    contributions: [PlanContribution(account: "broker", perYear: 2_000)], events: events, runs: 40)
    }

    let options = PlannerOptions(maxRetirementAge: 75, solveSustainableSpending: false, solveAssetsNeeded: false)

    @Test func savingNothingCapsPayAtSpendingAndStopsContributions() {
        let coast = Planner.coasting(plan(), from: "2025-12-31")
        #expect(coast.work.map(\.netIncome) == [30_000])
        #expect(coast.work.map(\.realGrowth) == [nil])
        #expect(coast.contributions.isEmpty)
        // Pay below spending when it was entered may have grown past it.
        var grown = plan()
        grown.work[0].from = "2020-01-01"
        grown.work[0].netIncome = 28_000
        grown.work[0].realGrowth = d("0.1")
        grown.work[0].netIncomeYear = 2024
        #expect(Planner.coasting(grown, from: "2025-12-31").work.map(\.netIncome) == [30_000])
        #expect(Planner.coasting(grown, from: "2024-12-31").work.map(\.netIncome) == [28_000])
        // Pay already below spending stays as it is.
        var short = plan()
        short.work[0].netIncome = 25_000
        #expect(Planner.coasting(short, from: "2025-12-31").work.map(\.netIncome) == [25_000])
    }

    @Test func theCoastAgeIsTheEarliestAgeOfThePlanSavingNothing() async throws {
        var withCoast = options
        withCoast.solveCoastAge = true
        let result = try await Planner.run(plan: plan(), library: library, options: withCoast)
        let coast = try #require(result.answer.agesWithout.coast)
        let scanned = try await Planner.run(plan: Planner.coasting(plan(), from: "2025-12-31"), library: library,
                                            options: options)
        #expect(coast.earliestAge == scanned.answer.earliestAge)
        let earliest = try #require(result.answer.earliestAge)
        let coastAge = try #require(coast.earliestAge)
        #expect(coastAge > earliest)
        // The rest of the answer is what it is without the search.
        let without = try await Planner.run(plan: plan(), library: library, options: options)
        #expect(result.answer.earliestAge == without.answer.earliestAge)
        #expect(result.successCurve == without.successCurve)
        #expect(without.answer.agesWithout.isEmpty && without.answer.agesWithout.coast == nil)
        // A check-in records it.
        #expect(result.headline().coastAge == coastAge)
        #expect(without.headline().coastAge == nil)
    }

    @Test func aWindfallThatMayNotComeHasItsOwnAge() async throws {
        let inheritance = PlanEvent(name: "Inheritance", timing: .age(50), amount: 300_000, probability: d("0.98"))
        let expense = PlanEvent(name: "New car", timing: .year(2030), amount: -20_000)
        let certain = PlanEvent(name: "Bonus", timing: .year(2028), amount: 10_000)
        let events = [expense, certain, inheritance]
        #expect(Planner.uncertainWindfalls(plan(events: events)) == [2])

        var withWindfalls = options
        withWindfalls.solveWithoutWindfalls = true
        let result = try await Planner.run(plan: plan(events: events), library: library, options: withWindfalls)
        let without = try #require(result.answer.agesWithout.withoutWindfall(2))
        #expect(result.answer.agesWithout.map(\.change) == [.windfall(index: 2)])
        let scanned = try await Planner.run(plan: Planner.plan(plan(events: events), withoutWindfall: 2),
                                            library: library, options: options)
        #expect(without.earliestAge == scanned.answer.earliestAge)
        let earliest = try #require(result.answer.earliestAge)
        #expect(try #require(without.earliestAge) > earliest)
        // The windfall stays in the plan, never coming.
        #expect(Planner.plan(plan(events: events), withoutWindfall: 2).events[2].probability == 0)
    }

    @Test func withoutAnEarliestAgeThereIsNoneWithoutSavingEither() async throws {
        var poor = plan()
        poor.spending.retired = 900_000
        var withCoast = options
        withCoast.solveCoastAge = true
        let result = try await Planner.run(plan: poor, library: library, options: withCoast)
        #expect(result.answer.earliestAge == nil)
        #expect(result.answer.agesWithout.coast == AgeWithout(change: .saving, earliestAge: nil))
    }

    /// The library with check-ins at the end of each month from June to
    /// December 2025, `monthly` paid into the broker at each, so the pace is
    /// 12 times `monthly` a year; on 31 Dec it holds 150,000, as in `library`.
    func pacedLibrary(paying monthly: Decimal) -> Library {
        var balance = 150_000 - 6 * monthly
        var library = Sample.library(birth: "1986-01-01", on: "2025-06-30",
                                     [SampleAccount(id: "broker", balance: balance)])
        for date in ["2025-07-31", "2025-08-31", "2025-09-30", "2025-10-31", "2025-11-30",
                     "2025-12-31"] as [CalendarDate] {
            balance += monthly
            library.upsert(Valuation(account: "broker", date: date, balance: balance, saved: monthly))
        }
        return library
    }

    /// 12,000 a year: 3,000 into a pension fund that opens at 60, and the
    /// rest as cash. The plan's yearly contributions give way to the pace.
    @Test func atThePaceEachWorkingYearSavesThePace() {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 150_000),
            SampleAccount(id: "pension", kind: .pensionFund, balance: 20_000, availableFromAge: 60),
            SampleAccount(id: "tfr", kind: .pensionFund, balance: 10_000, availableFromAge: 60),
        ])
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: [], usualMonth: 1_000, perYear: 12_000, range: nil,
            byAccount: ["broker": 9_000, "pension": 3_000], carriedForward: [],
            isInTodaysMoney: false, isComplete: true)
        var planned = plan()
        planned.contributions = [PlanContribution(account: "tfr", perYear: 1_000),
                                 PlanContribution(account: "broker", perYear: 2_000),
                                 PlanContribution(account: "pension", amount: 5_000, year: 2030)]
        let atPace = Planner.plan(planned, atPace: pace, library: library)
        // Spending 30,000 and the pace, from the start to retirement.
        #expect(atPace.work == [WorkPhase(from: "2025-12-31", until: .retirement, netIncome: 42_000)])
        #expect(atPace.contributions == [PlanContribution(account: "pension", amount: 5_000, year: 2030),
                                         PlanContribution(account: "pension", perYear: 3_000)])
        #expect(atPace.events == planned.events && atPace.pensions == planned.pensions)
    }

    /// What the pace saved into a pre-tax account you can draw today stays
    /// in it, where its withdrawals pay its rate: it isn't saved as taxable
    /// money.
    @Test func atThePaceSavingIntoAPreTaxAccountStaysPreTax() {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 150_000),
            SampleAccount(id: "ira", balance: 20_000, withdrawalTaxRate: d("0.2")),
        ])
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: [], usualMonth: 1_000, perYear: 12_000, range: nil,
            byAccount: ["broker": 8_000, "ira": 4_000], carriedForward: [],
            isInTodaysMoney: false, isComplete: true)
        let atPace = Planner.plan(plan(), atPace: pace, library: library)
        #expect(atPace.contributions == [PlanContribution(account: "ira", perYear: 4_000)])
        #expect(atPace.work == [WorkPhase(from: "2025-12-31", until: .retirement, netIncome: 42_000)])
    }

    /// A pension fund's share of the pace counts an unusual lump sum as a
    /// usual month (952, not 20,000), and the 2,000 saved into an account
    /// the plan excludes isn't the plan's.
    @Test func atThePaceTheShareInThePaceCounts() {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 150_000),
            SampleAccount(id: "pension", kind: .pensionFund, balance: 20_000, availableFromAge: 60),
            SampleAccount(id: "tfr", kind: .pensionFund, balance: 10_000, availableFromAge: 60),
            SampleAccount(id: "house", balance: 5_000),
        ])
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: [], usualMonth: 1_000, perYear: 12_000, range: nil,
            byAccount: ["broker": 9_000, "pension": 20_000, "house": 2_000],
            byAccountInPace: ["broker": 9_048, "pension": 952, "house": 2_000], carriedForward: [], isInTodaysMoney: false, isComplete: true)
        var planned = plan()
        planned.portfolio.exclude = ["house"]
        planned.contributions = [PlanContribution(account: "tfr", perYear: 1_000, until: .date("2030-12-31"))]
        let atPace = Planner.plan(planned, atPace: pace, library: library)
        #expect(atPace.contributions == [PlanContribution(account: "pension", perYear: 952)])
        #expect(atPace.work == [WorkPhase(from: "2025-12-31", until: .retirement, netIncome: 40_000)])
    }

    /// Rent of 6,000 from 38 to 50 is paid on the pace's last day, at 39, so
    /// it's already in the 12,000 pace and the income drops by it. The
    /// pension from 45 starts later, so it adds to the saving.
    @Test func atThePaceIncomePaidWhileWorkingIsNotCountedTwice() {
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: [], usualMonth: 1_000, perYear: 12_000, range: nil,
            byAccount: ["broker": 12_000], carriedForward: [], isInTodaysMoney: false,
            isComplete: true)
        var planned = plan()
        planned.contributions = []
        planned.income = [PlanIncome(name: "Rent", from: .age(38), untilAge: 50, perYear: 6_000),
                          PlanIncome(name: "Annuity", from: .retirement, perYear: 2_000)]
        planned.pensions = [PlanPension(name: "Early", fromAge: 45, perYear: 4_000)]
        let atPace = Planner.plan(planned, atPace: pace, library: library)
        #expect(atPace.work == [WorkPhase(from: "2025-12-31", until: .retirement, netIncome: 36_000)])
        #expect(atPace.spending.working == 30_000)
        #expect(atPace.income == planned.income && atPace.pensions == planned.pensions)
        let errors = Planner.validate(plan: atPace, library: library).filter(\.isError)
        #expect(errors.isEmpty)
    }

    /// Rent of 6,000 from 39, which started on 2025-11-15, is paid in 2 of
    /// the pace's 12 months, so the pace holds 1,000 of it.
    @Test func atThePaceIncomeIsNettedOutByTheShareOfMonthsItWasPaid() {
        let library = Sample.library(birth: "1986-11-15", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 150_000)])
        let months = (0..<12).reversed().map { back in
            SavingPace.Month(end: SavingPace.monthEnd(back, before: "2025-12-31"), saved: 1_000, isUnusual: false)
        }
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: months, usualMonth: 1_000, perYear: 12_000, range: nil,
            byAccount: ["broker": 12_000], carriedForward: [], isInTodaysMoney: false,
            isComplete: true)
        var planned = plan()
        planned.contributions = []
        planned.income = [PlanIncome(name: "Rent", from: .age(39), perYear: 6_000)]
        let atPace = Planner.plan(planned, atPace: pace, library: library)
        #expect(atPace.work == [WorkPhase(from: "2025-12-31", until: .retirement, netIncome: 41_000)])
    }

    /// Taking out 36,000 a year, more than the 30,000 spent while working:
    /// no income, and that spending raised to 36,000, which the plan can run.
    @Test func aPaceTakingOutMoreThanTheSpendingSpendsIt() {
        let pace = SavingPace(
            asOf: "2025-12-31", currency: .eur, months: [], usualMonth: -3_000, perYear: -36_000, range: nil,
            byAccount: ["broker": -36_000], carriedForward: [], isInTodaysMoney: false,
            isComplete: true)
        let atPace = Planner.plan(plan(), atPace: pace, library: library)
        #expect(atPace.work.map(\.netIncome) == [0])
        #expect(atPace.spending.working == 36_000)
        #expect(atPace.contributions.isEmpty)
        let errors = Planner.validate(plan: atPace, library: library).filter(\.isError)
        #expect(errors.isEmpty)
    }

    /// Saving 12,000 a year, less than the plan's 15,000, and 24,000, more:
    /// later and earlier than the plan's own earliest age, each what a full
    /// scan of the plan at the pace finds.
    @Test func thePaceAgeIsTheEarliestAgeOfThePlanAtThePace() async throws {
        var withPace = options
        withPace.solvePaceAge = true
        for (monthly, isLater) in [(Decimal(1_000), true), (2_000, false)] {
            let library = pacedLibrary(paying: monthly)
            let result = try await Planner.run(plan: plan(), library: library, options: withPace)
            let found = try #require(result.answer.agesWithout.pace)
            #expect(result.answer.agesWithout.map(\.change) == [.pace])
            let pace = try #require(Valuator(library: library).savingPace(asOf: "2025-12-31"))
            #expect(pace.perYear == 12 * monthly)
            let scanned = try await Planner.run(plan: Planner.plan(plan(), atPace: pace, library: library),
                                                library: library, options: options)
            #expect(found.earliestAge == scanned.answer.earliestAge)
            let earliest = try #require(result.answer.earliestAge)
            let paceAge = try #require(found.earliestAge)
            #expect(isLater ? paceAge > earliest : paceAge < earliest, "\(monthly): \(paceAge) against \(earliest)")
            // A check-in records it.
            #expect(result.headline().paceAge == paceAge)
        }
    }

    /// With one check-in there's no pace, and no age at it.
    @Test func withoutAPaceThereIsNoPaceAge() async throws {
        var withPace = options
        withPace.solvePaceAge = true
        let result = try await Planner.run(plan: plan(), library: library, options: withPace)
        #expect(result.answer.earliestAge != nil)
        #expect(result.answer.agesWithout.isEmpty)
        #expect(result.headline().paceAge == nil)
    }
}
