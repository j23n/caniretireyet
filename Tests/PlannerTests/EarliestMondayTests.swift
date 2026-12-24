import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// The first Monday you could stop on (PLANNER.md, "The earliest Monday").
struct EarliestMondayTests {
    static let library = Sample.library(birth: "1976-05-20", on: "2025-12-31",
                                        [SampleAccount(id: "broker", balance: 300_000)])
    /// With the plan's runs, so the ages and the Mondays share every future.
    static let options = {
        var options = PlannerOptions(maxRetirementAge: 70, solveSustainableSpending: false, solveAssetsNeeded: false,
                                     solveEarliestMonday: true)
        options.mondayRuns = 500
        return options
    }()

    static func plan(volatility: String = "0.15", retired: String = "24000", net: String = "50000",
                     confidence: String = "0.9") -> PlanDocument {
        Sample.plan(retire: .earliest, endAge: 85, working: "20000", retired: retired, equityReturn: "0.04",
                    volatility: volatility, work: [Sample.work(from: "2026-01-01", net: net)],
                    pensions: [PlanPension(fromAge: 67, perYear: 12_000)], runs: 500, confidence: confidence)
    }

    static func model(_ plan: PlanDocument) throws -> PlanModel {
        try #require(PlanInterpreter.interpret(plan: plan, library: library, options: options).0)
    }

    @Test func stoppingOnABirthdayIsThePlanAtThatAge() throws {
        let model = try Self.model(Self.plan())
        for age in [50, 55, 62] {
            let byAge = AgeSchedule(model: model, age: age)
            let byDay = AgeSchedule(model: model, retiring: model.retirementDate(forAge: age))
            #expect(byAge.retirementAge == byDay.retirementAge)
            #expect(byAge.regularIncome == byDay.regularIncome)
            #expect(byAge.fixedSpending == byDay.fixedSpending && byAge.retiredUnit == byDay.retiredUnit)
        }
    }

    @Test func theMondayReachesTheLevelAndTheOneBeforeMisses() async throws {
        let result = try await Sample.run(Self.plan(), Self.library, options: Self.options)
        let monday = try #require(result.answer.earliestMonday)
        let birthday = try #require(result.answer.earliestDate)
        #expect(monday == monday.mondayOnOrBefore)
        // The birthday at the earliest age reaches the level, and the one before doesn't.
        #expect(monday > birthday.adding(years: -1) && monday <= birthday.adding(days: 6))

        let model = try Self.model(Self.plan())
        let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge, runs: 500)
        func success(_ date: CalendarDate) async throws -> Double {
            let lasts = try await engine.successes(schedule: AgeSchedule(model: model, retiring: date),
                                                   runs: Array(0..<500), spending: model.spending.retired)
            return Double(lasts.count { $0 }) / Double(lasts.count)
        }
        #expect(try await success(monday) >= 0.9)
        #expect(try await success(monday.adding(days: -7)) < 0.9)
        #expect(result.headline(date: "2025-12-31").earliestMonday == monday)
    }

    /// Without growth or tax: 100,100 saved, 20,000 a year spent for the 16
    /// years 2026 to 2041, and pay of 50,000 a year. The pay has to bring
    /// 219,900: four years, and 146 of the 365 days of 2030 (145.3), which
    /// end on Sunday 26 May.
    @Test func theDayWorkedOutByHand() async throws {
        let library = Sample.library(birth: "1976-05-20", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 100_100)])
        let plan = Sample.plan(retire: .earliest, endAge: 65, working: "20000", retired: "20000", equityReturn: "0",
                               work: [Sample.work(from: "2026-01-01", net: "50000")], runs: 20)
        let answer = try await Sample.run(plan, library, options: Self.options).answer
        #expect(answer.earliestAge == 55)
        #expect(answer.earliestDate == "2031-05-20")
        #expect(answer.earliestMonday == "2030-05-27")
    }

    /// Settled runs say what simulating them says, for plans with taxes,
    /// locked accounts and pensions; a later day that costs more, or
    /// changes the mix, settles nothing.
    @Test func settledRunsSayWhatSimulatingThemSays() async throws {
        var taxed = Self.plan()
        taxed.tax = PlanTax(investmentRate: d("0.26"), wealthRate: d("0.002"), wealthAllowance: 5_000)
        taxed.portfolio.unrealizedGainShare = d("0.3")
        taxed.contributions = [PlanContribution(account: "pension", perYear: 6_000)]
        taxed.events = [PlanEvent(name: "Gift", timing: .year(2033), amount: 60_000, probability: d("0.5"))]
        var changing = taxed
        changing.portfolio.targetMixByAge = [TargetMixStep(fromAge: .retirement, mix: [.equity: d("0.5"), .cash: d("0.5")])]
        let dear = Self.plan(retired: "8000", net: "10000")
        let library = Sample.library(birth: "1976-05-20", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 250_000),
            SampleAccount(id: "pension", kind: .pensionFund, balance: 60_000, availableFromAge: 62, withdrawalTaxRate: d("0.15")),
        ])
        for (name, plan, settles) in [("taxed", taxed, true), ("changing", changing, false), ("dear", dear, false)] {
            let model = try #require(PlanInterpreter.interpret(plan: plan, library: library, options: Self.options).0)
            let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge, runs: 300)
            let days: [CalendarDate] = ["2031-05-26", "2034-05-22", "2032-11-29", "2032-01-05", "2032-12-06"]
            var tried: [(schedule: AgeSchedule, lasts: [Bool])] = []
            for day in days {
                let schedule = AgeSchedule(model: model, retiring: day)
                let lasts = try await engine.successes(schedule: schedule, after: tried)
                let simulated = try await engine.successes(schedule: schedule, runs: Array(0..<300),
                                                           spending: model.spending.retired)
                #expect(lasts == simulated, "\(name) \(day)")
                tried.append((schedule, lasts))
            }
            #expect(tried[1].schedule.isNeverWorse(than: tried[0].schedule, spending: model.spending.retired) == settles,
                    "\(name)")
        }
    }

    @Test func noMondayWhenYouCanStopNowOrNever() async throws {
        let now = try await Sample.run(Self.plan(retired: "5000"), Self.library, options: Self.options).answer
        #expect(now.canRetireNow && now.earliestMonday == nil)
        let never = try await Sample.run(Self.plan(retired: "90000", net: "21000"), Self.library, options: Self.options)
            .answer
        #expect(never.earliestAge == nil && never.earliestMonday == nil)
    }

    @Test func nothingElseChanges() async throws {
        var plain = Self.options
        plain.solveEarliestMonday = false
        let without = try await Sample.run(Self.plan(), Self.library, options: plain)
        #expect(without.answer.earliestMonday == nil)
        var with = try await Sample.run(Self.plan(), Self.library, options: Self.options)
        with.answer.earliestMonday = nil
        #expect(with.answer == without.answer)
        #expect(with.fan == without.fan)
    }
}
