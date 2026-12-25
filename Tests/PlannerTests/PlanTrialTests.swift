import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// Trying a change to a plan (PLANNER.md, "Trying a change").
struct PlanTrialTests {
    static let plan = {
        var plan = Sample.plan(retire: .earliest, endAge: 95, working: "36000", retired: "30000",
                               work: [Sample.work(from: "2026-01-01", net: "50000")],
                               pensions: [PlanPension(name: "State", fromAge: 67, perYear: 12_000)])
        plan.spending.lines = [PlanSpendingLine(id: "home", working: 12_000, retired: 10_000),
                               PlanSpendingLine(id: "eating-out", working: 3_600, retired: 3_600)]
        plan.events = [PlanEvent(name: "Car", timing: .year(2030), amount: -20_000),
                       PlanEvent(name: "Roof", timing: .year(2035), amount: -15_000)]
        return plan
    }()

    /// The trial with `ours` changed, moved onto the plan with `theirs`.
    static func trial(_ ours: (inout PlanDocument) -> Void, onto theirs: (inout PlanDocument) -> Void)
        -> (PlanTrial, Bool) {
        var trial = PlanTrial(plan)
        ours(&trial.draft)
        var other = plan
        theirs(&other)
        let goesOn = trial.rebase(onto: other)
        #expect(trial.saved == other)
        return (trial, goesOn)
    }

    static func setHome(_ plan: inout PlanDocument, _ working: Decimal) {
        plan.spending.set(PlanSpendingLine(id: "home", working: working, retired: 10_000))
    }

    @Test func aChangeMovesTheDay() async throws {
        let library = EarliestMondayTests.library, options = StopDayTests.options
        var trial = PlanTrial(EarliestMondayTests.plan())
        #expect(trial.isEmpty)
        let before = try await Planner.stopDay(of: trial.saved, library: library, options: options)
        #expect(try await Planner.effect(of: trial, library: library, options: options).mondaysSooner == 0)

        trial.draft.spending.add(-1_200)
        #expect(!trial.isEmpty)
        let effect = try await Planner.effect(of: trial, library: library, options: options)
        #expect(effect.before == before && effect.start == "2025-12-31")
        #expect(effect.after == (try await Planner.stopDay(of: trial.draft, library: library, options: options)))
        #expect(try #require(effect.mondaysSooner) > 0)
        #expect(try await Planner.effect(of: trial, library: library, before: before, options: options) == effect)
        trial.draft.spending.add(2_400)
        #expect(try #require(try await Planner.effect(of: trial, library: library, options: options).mondaysSooner) < 0)
    }

    @Test func aPickSaysHowSureItIsAndLeavesTheDay() async throws {
        let library = EarliestMondayTests.library, options = StopDayTests.options
        var trial = PlanTrial(EarliestMondayTests.plan())
        let day = try await Planner.stopDay(of: trial.saved, library: library, options: options)
        let birthDate = try #require(library.settings.person?.birthDate)
        let age = birthDate.wholeYears(to: try #require(day.date)) - 3
        trial.draft.retirement.age = .age(age)
        let effect = try await Planner.effect(of: trial, library: library, options: options)
        #expect(effect.mondaysSooner == 0)
        let pick = try #require(effect.pick)
        #expect(pick.day == Planner.monday(atAge: age, birthDate: birthDate, start: effect.start))
        #expect(pick.chance < trial.saved.simulation.effectiveConfidence.doubleValue)
        // An age the saved plan has isn't picked by the trial.
        trial = PlanTrial(trial.draft)
        trial.draft.spending.add(-1_200)
        #expect(try await Planner.effect(of: trial, library: library, options: options).pick == nil)
    }

    @Test func mondaysCountFromTodayAndNotToNever() {
        func sooner(_ before: StopDay, _ after: StopDay) -> Int? {
            TrialEffect(before: before, after: after, start: "2025-12-31").mondaysSooner
        }
        #expect(sooner(.monday("2030-01-07"), .monday("2029-12-17")) == 3)
        #expect(sooner(.monday("2029-12-17"), .monday("2030-01-07")) == -3)
        // The Mondays of 5, 12 and 19 January aren't worked.
        #expect(sooner(.monday("2026-01-26"), .now) == 3)
        #expect(sooner(.now, .now) == 0)
        #expect(sooner(.never, .monday("2030-01-07")) == nil && sooner(.now, .never) == nil)
    }

    @Test func otherValuesAreTheSavedPlans() {
        let (trial, goesOn) = Self.trial({ $0.retirement.age = .age(60) }, onto: {
            $0.name = "Renamed"
            $0.work[0].netIncome = 55_000
            $0.endAge = 99
        })
        #expect(goesOn)
        #expect(trial.draft.retirement.age == .age(60) && trial.draft.name == "Renamed")
        #expect(trial.draft.work[0].netIncome == 55_000 && trial.draft.endAge == 99)

        // Where both changed one value, the trial's counts; the rest of the item is the saved plan's.
        let (both, _) = Self.trial({ $0.work[0].netIncome = 40_000 }, onto: {
            $0.work[0].netIncome = 55_000
            $0.work[0].realGrowth = Decimal(string: "0.02")
        })
        #expect(both.draft.work == [{ () -> WorkPhase in
            var phase = Self.plan.work[0]
            phase.netIncome = 40_000
            phase.realGrowth = Decimal(string: "0.02")
            return phase
        }()])
    }

    /// Keeping the trial saves its draft, which leaves nothing to try.
    @Test func aKeptTrialIsEmpty() {
        let (trial, goesOn) = Self.trial({ Self.setHome(&$0, 9_000) }, onto: { Self.setHome(&$0, 9_000) })
        #expect(goesOn && trial.isEmpty)
        let (unchanged, _) = Self.trial({ _ in }, onto: { Self.setHome(&$0, 9_000) })
        #expect(unchanged.isEmpty)
    }

    /// Each side's lines move the totals, and what no line is for, 20,400
    /// while working, stays.
    @Test func totalsFollowTheLinesOfBoth() {
        let (trial, _) = Self.trial({ Self.setHome(&$0, 9_000) }, onto: {
            $0.spending.set(PlanSpendingLine(id: "eating-out", working: 4_800, retired: 3_600))
            $0.spending.set(PlanSpendingLine(id: "travel", working: 2_000, retired: 4_000))
        })
        let spending = trial.draft.spending
        #expect(spending.lines.map(\.id) == ["home", "eating-out", "travel"])
        #expect(spending.lines.map(\.working) == [9_000, 4_800, 2_000])
        #expect(spending.working == 36_200 && spending.rest(.working) == 20_400)
        #expect(spending.retired == 34_000)

        let (total, _) = Self.trial({ $0.spending.working = 30_000 }, onto: { Self.setHome(&$0, 13_000) })
        #expect(total.draft.spending.working == 31_000 && total.draft.spending.rest(.working) == 14_400)
    }

    @Test func listsTakeTheItemsOfBoth() {
        let boat = PlanEvent(name: "Boat", timing: .year(2032), amount: -9_000)
        let trip = PlanEvent(name: "Trip", timing: .year(2028), amount: -4_000)
        let (trial, goesOn) = Self.trial({ $0.events.insert(boat, at: 1) }, onto: {
            $0.events.append(trip)
            $0.events[1].amount = -18_000
        })
        #expect(goesOn)
        #expect(trial.draft.events.map(\.name) == ["Car", "Boat", "Roof", "Trip"])
        #expect(trial.draft.events[2].amount == -18_000)

        // One the trial takes away stays away, and one the saved plan lost isn't back.
        let (gone, _) = Self.trial({ $0.events.remove(at: 0) }, onto: { $0.events.remove(at: 1) })
        #expect(gone.draft.events.isEmpty)
        // The same one added on both sides is there once.
        let (twins, _) = Self.trial({ $0.events.append(boat) }, onto: { $0.events += [trip, boat] })
        #expect(twins.draft.events.map(\.name) == ["Car", "Roof", "Trip", "Boat"])
    }

    /// A plan leaves out an empty list.
    @Test func theOnlyItemOfAListCanGo() {
        var one = Self.plan
        one.events.removeLast()
        var trial = PlanTrial(one)
        trial.draft.events[0].amount = -1
        var none = one
        none.events = []
        let goesOn = trial.rebase(onto: none)
        #expect(!goesOn && trial.isEmpty)

        var other = one
        other.events.append(PlanEvent(name: "Trip", timing: .year(2028), amount: -4_000))
        trial = PlanTrial(one)
        trial.draft.events = []
        let moved1 = trial.rebase(onto: other)
        #expect(moved1)
        #expect(trial.draft.events.map(\.name) == ["Trip"])

        // And the first of a list both add to.
        trial = PlanTrial(none)
        trial.draft.events = one.events
        let moved2 = trial.rebase(onto: other)
        #expect(moved2)
        #expect(trial.draft.events.map(\.name) == ["Car", "Trip"])
    }

    @Test func aTrialEndsWhenWhatItChangedIsGone() {
        let (line, goesOn) = Self.trial({ Self.setHome(&$0, 9_000) }, onto: { $0.spending.removeLine("home") })
        #expect(!goesOn && line.isEmpty)
        let (event, stays) = Self.trial({ $0.events[0].amount = -1; $0.endAge = 90 }, onto: { $0.events.remove(at: 0) })
        #expect(!stays && event.isEmpty)
        // Something it left alone doesn't end it.
        let (other, isOn) = Self.trial({ $0.events[0].amount = -1 }, onto: { $0.events.remove(at: 1) })
        #expect(isOn && other.draft.events.map(\.amount) == [-1])
    }
}
