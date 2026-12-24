import Foundation
import Model
@testable import Planner
import TestSupport
import Testing
import Tracker

/// How sure a day is, the mix until you stop and after, and how the day
/// moved from month to month.
@Suite struct CertaintyTests {
    private let options = PlannerOptions(today: "2026-09-30")

    // MARK: How sure

    @Test func theFirstDayJustReachesTheLevel() async throws {
        let library = try Fixtures.exampleLibrary()
        let plan = try #require(library.plans["base"])
        let stop = try await Planner.stopDay(of: plan, library: library, options: options)
        let found = try await Planner.chance(ofStopping: stop, plan: plan, library: library, options: options)
        #expect(found.day == stop.date)
        #expect(found.chance >= 0.9 && found.chance < 0.92)
        #expect(found.worksOf100 == 90 || found.worksOf100 == 91)
        let age = try #require(found.runsOutAt)
        #expect(age > 60 && age < plan.effectiveEndAge)
        // The week before misses it.
        let before = StopDay.monday(found.day.adding(days: -7))
        let missed = try await Planner.chance(ofStopping: before, plan: plan, library: library, options: options)
        #expect(missed.chance < 0.9 && missed.worksOf100 == 89)
    }

    @Test func withoutADayItsTheLastOneTried() async throws {
        let library = try Fixtures.exampleLibrary()
        var plan = try #require(library.plans["base"])
        plan.spending = PlanSpending(working: 90_000, retired: 90_000)
        #expect(try await Planner.stopDay(of: plan, library: library, options: options) == .never)
        let found = try await Planner.chance(ofStopping: .never, plan: plan, library: library, options: options)
        #expect(found.chance < 0.9)
        #expect(found.day > "2055-01-01")
    }

    @Test func hundredFuturesRoundDown() {
        func works(_ chance: Double) -> Int { StopChance(day: "2044-03-21", chance: chance, runsOutAt: nil).worksOf100 }
        #expect(works(0.9) == 90)
        #expect(works(0.8999) == 89)
        #expect(works(0.29) == 29)
        #expect(works(1) == 100)
    }

    @Test func anAnswerHasADayUnlessItsOld() {
        #expect(StopDay(RetirementAnswer(confidence: 0.9, canRetireNow: true)) == .now)
        #expect(StopDay(RetirementAnswer(confidence: 0.9, earliestAge: 55, earliestMonday: "2044-03-21"))
                == .monday("2044-03-21"))
        #expect(StopDay(RetirementAnswer(confidence: 0.9)) == .never)
        #expect(StopDay(RetirementAnswer(confidence: 0.9, earliestAge: 55)) == nil)
    }

    // MARK: The mix

    private func mixes(_ portfolio: PlanPortfolio, stopAge: Int = 55) -> StageMixes {
        StageMixes(saved: portfolio, today: [.equity: 0.7, .bonds: 0.2, .cash: 0.1], currentAge: 38, stopAge: stopAge)
    }

    @Test func afterFollowsUntilItsSet() {
        let saved = PlanPortfolio()
        let mixes = mixes(saved)
        var draft = saved
        #expect(mixes.mix(of: draft, .working)[.equity] == 0.7 && mixes.mix(of: draft, .retired)[.equity] == 0.7)
        mixes.setShares(85, in: .working, of: &draft)
        // The rest keeps its proportions.
        #expect(draft.targetMix == [.equity: 0.85, .bonds: 0.1, .cash: 0.05])
        #expect(mixes.mix(of: draft, .retired) == draft.targetMix)
        mixes.setShares(40, in: .retired, of: &draft)
        #expect(draft.targetMixByAge == [TargetMixStep(fromAge: .retirement,
                                                       mix: [.equity: 0.4, .bonds: 0.4, .cash: 0.2])])
        #expect(mixes.mix(of: draft, .working)[.equity] == 0.85)
        mixes.setShares(85, in: .retired, of: &draft)
        #expect(draft.targetMixByAge.isEmpty)
        mixes.setShares(70, in: .working, of: &draft)
        #expect(draft == saved)
    }

    @Test func allSharesAndBackKeepsTheRest() {
        let mixes = mixes(PlanPortfolio())
        var draft = PlanPortfolio()
        mixes.setShares(100, in: .working, of: &draft)
        #expect(draft.targetMix == [.equity: 1])
        mixes.setShares(40, in: .working, of: &draft)
        #expect(draft.targetMix == [.equity: 0.4, .bonds: 0.4, .cash: 0.2])
        // A plan that's all shares gets bonds.
        let shares = PlanPortfolio(targetMix: [.equity: 1])
        var other = shares
        self.mixes(shares).setShares(80, in: .working, of: &other)
        #expect(other.targetMix == [.equity: 0.8, .bonds: 0.2])
    }

    @Test func thePlansOwnStepsStay() {
        let steps = [TargetMixStep(fromAge: .age(30), mix: [.equity: 0.9, .bonds: 0.1]),
                     TargetMixStep(fromAge: .age(50), mix: [.equity: 0.8, .bonds: 0.2]),
                     TargetMixStep(fromAge: .age(70), mix: [.equity: 0.3, .bonds: 0.7])]
        let saved = PlanPortfolio(targetMix: [.equity: 1], targetMixByAge: steps)
        let mixes = mixes(saved)
        #expect(mixes.mix(of: saved, .working)[.equity] == 0.9)
        // At 55 the step at 50 is in force.
        #expect(mixes.mix(of: saved, .retired)[.equity] == 0.8)
        #expect(mixes.changesWithAge(in: saved).map(\.age) == [50, 70])
        var draft = saved
        mixes.setShares(60, in: .retired, of: &draft)
        #expect(draft.targetMixByAge.map(\.fromAge) == [.age(30), .age(50), .retirement, .age(70)])
        mixes.setShares(80, in: .retired, of: &draft)
        #expect(draft == saved)
        // The step in force now becomes the plan's mix once it's changed.
        mixes.setShares(95, in: .working, of: &draft)
        #expect(draft.targetMix == [.equity: 0.95, .bonds: 0.05])
        #expect(draft.targetMixByAge.map(\.fromAge) == [.age(50), .age(70)])
        mixes.setShares(90, in: .working, of: &draft)
        #expect(draft == saved)
    }

    @Test func aBadYearIsOneInTwenty() throws {
        let assumptions = try #require(try Fixtures.exampleLibrary().plans["base"]).assumptions
        let shares = Planner.badYear(of: [.equity: 1], assumptions: assumptions)
        let mixed = Planner.badYear(of: [.equity: 0.5, .bonds: 0.5], assumptions: assumptions)
        #expect(shares < -0.15 && shares > -0.35)
        #expect(mixed > shares && mixed < 0)
        #expect(Planner.badYear(of: [:], assumptions: assumptions) == 0)
        // Without volatility every year is like any other.
        var calm = assumptions
        calm.returns[.equity]?.volatility = 0
        #expect(Planner.badYear(of: [.equity: 1], assumptions: calm)
            == Planner.growth(of: [.equity: 1], assumptions: calm))
        // Half the years are at or below the typical one.
        #expect(Planner.growth(of: [.equity: 1], assumptions: assumptions) > shares)
    }

    @Test func whatToMoveOutOfShares() {
        let start = StartingMix(date: "2026-09-30", currency: "EUR", accessible: [.equity: 81_000, .bonds: 19_000],
                                all: [:])
        #expect(abs((start.sharesToMove(toMatch: [.equity: 0.8, .bonds: 0.2]) ?? 0) - 1_000) < 0.01)
        #expect((start.sharesToMove(toMatch: [.equity: 0.9, .bonds: 0.1]) ?? 0) < 0)
        #expect(StartingMix(date: "2026-09-30", currency: "EUR", accessible: [:], all: [:])
            .sharesToMove(toMatch: [.equity: 1]) == nil)
    }

    // MARK: How it's going

    private func headline(_ date: CalendarDate, _ monday: CalendarDate?, age: Int? = 55, plan: String = "a",
                          engine: String = "1", readiness: Decimal = 0.3) -> Headline {
        Headline(date: date, confidence: 0.9, earliestAge: age, earliestMonday: monday, engine: engine, planHash: plan,
                 readiness: readiness)
    }

    /// Being able to stop today, month after month, isn't a later day each time.
    @Test func todayIsTheSameDayEveryMonth() throws {
        let history = StopDayHistory([
            headline("2026-05-31", "2026-07-06"), headline("2026-06-30", nil, readiness: 1),
            headline("2026-07-31", nil, readiness: 1.1),
        ], valuator: Valuator(library: try Fixtures.exampleLibrary()))
        #expect(history.entries.map(\.day) == [.monday("2026-07-06"), .now, .now])
        #expect(history.entries.map(\.weeks) == [nil, -1, 0])
        #expect(history.moves().last == StopDayHistory.Move(month: "2026-07", from: -1, to: -1))
    }

    @Test func theDayMovesFromMonthToMonth() throws {
        let library = try Fixtures.exampleLibrary()
        let history = StopDayHistory([
            headline("2026-04-30", nil),
            headline("2026-06-02", "2044-06-06"),
            headline("2026-06-30", "2044-05-09", plan: "b"),
            headline("2026-07-31", "2044-05-23", plan: "b"),
            headline("2026-08-31", nil, age: nil, plan: "b"),
            headline("2026-09-29", "2044-05-02", plan: "b", engine: "2"),
            headline("2026-09-30", "2044-04-25", plan: "b", engine: "2"),
        ], valuator: Valuator(library: library))
        #expect(history.entries.map(\.month) == ["2026-05", "2026-06", "2026-07", "2026-08", "2026-09"])
        #expect(history.entries.map(\.weeks) == [nil, -4, 2, nil, nil])
        #expect(history.entries[1].causes.first == .plan)
        #expect(history.entries[3].day == .never)
        #expect(history.entries[4].causes.first == .calculations && history.entries[4].date == "2026-09-30")
        #expect(history.reference?.month == "2026-05")
        // Between two ways of calculating nothing says how far it moved.
        let updated = StopDayHistory([headline("2026-06-30", "2044-05-09"),
                                      headline("2026-07-31", "2044-05-02", engine: "2")],
                                     valuator: Valuator(library: library))
        #expect(updated.entries.last?.weeks == nil && updated.entries.last?.causes.first == .calculations)
        #expect(history.moves() == [StopDayHistory.Move(month: "2026-06", from: 0, to: -4),
                                    StopDayHistory.Move(month: "2026-07", from: -4, to: -2)])
        let last = try #require(history.entries[2].causes.last)
        let change = Valuator(library: library).change(from: "2026-06-30", to: "2026-07-31", in: .planAssets).total
        #expect(last == (abs(change.saved) >= abs(change.market) ? .saved(change.saved) : .markets(change.market)))
    }

    @Test func oneMonthHasNothingToCompare() throws {
        let library = try Fixtures.exampleLibrary()
        let history = StopDayHistory([headline("2026-09-30", "2044-06-06")], valuator: Valuator(library: library))
        #expect(history.entries.count == 1 && history.reference == nil && history.moves().isEmpty)
        #expect(StopDayHistory(library.headlines(for: "base"), valuator: Valuator(library: library))
            .entries.map(\.weeks) == [nil, -2])
    }
}
