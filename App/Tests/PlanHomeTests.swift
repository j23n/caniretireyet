import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// What the new design's Plan shows (UI.md, "The Plan screen").
@MainActor
struct PlanHomeTests {
    private let english = Locale(identifier: "en_US")

    @Test func theDayInWords() {
        #expect(StopDayShown(day: .monday("2044-03-21")).title(locale: english) == "March 21, 2044")
        #expect(StopDayShown(day: .now).title(locale: english) == "Today")
        #expect(StopDayShown(day: .never).title(locale: english) == "No date yet")
        #expect(StopDayShown(age: 55).title(locale: english) == "At 55")
        #expect(StopDayShown().title(locale: english) == nil)
    }

    @Test func aRecordedAnswerHasADayOrItsAge() {
        func shown(_ headline: Headline) -> StopDayShown {
            StopDayShown(RetirementAnswer(recorded: headline, birthDate: nil))
        }
        let old = Headline(date: "2026-09-30", confidence: 0.9, earliestAge: 53, engine: "x", planHash: "x",
                           readiness: 0.3)
        #expect(shown(old) == StopDayShown(age: 53))
        var new = old
        new.earliestMonday = "2042-06-02"
        #expect(shown(new) == StopDayShown(day: .monday("2042-06-02"), age: 53))
    }

    @Test func theTrialsDayShowsWhileItsTried() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-home-tests")
        let trials = TrialStore(library: model.library, plans: model.plans, delay: .zero) { _, _, before, today in
            TrialEffect(before: before ?? .never, after: .monday("2044-03-28"), start: today)
        }
        let saved = try #require(await model.plans.run("base")?.headline.earliestMonday)
        #expect(StopDayShown.of("base", trials: trials, plans: model.plans).day == .monday(saved))
        trials.change("base") { $0.spending.add(-1_200) }
        let deadline = Date().addingTimeInterval(5)
        while trials.outcome.effect == nil, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(StopDayShown.of("base", trials: trials, plans: model.plans).day == .monday("2044-03-28"))
        trials.undo()
        #expect(StopDayShown.of("base", trials: trials, plans: model.plans).day == .monday(saved))
    }

    @Test func groupTimesAreFoundOnceForThePlansResults() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-home-tests")
        await model.plans.findGroupTimes(of: "base")
        #expect(model.plans.results(of: "base") == nil)
        _ = await model.plans.run("base")
        await model.plans.findGroupTimes(of: "base")
        let groups = try #require(model.plans.results(of: "base")?.groupTimes).map(\.group)
        #expect(groups == model.library.library.plans["base"]?.spending.groups)
        #expect(model.plans.staleReasons(of: "base").isEmpty)
    }

    @Test func aBudgetInWords() {
        func words(_ spent: Decimal, _ budget: Decimal) -> String {
            BudgetWords.standing(BudgetUse(spent: spent, budget: budget), currency: "EUR", locale: english).text
        }
        #expect(words(510, 520) == "on budget")
        #expect(words(565, 520) == "€45 over")
        #expect(words(400, 520) == "€120 left")
    }

    @Test func theSlidersEndStaysAhead() {
        #expect(CalmSlider.limit(for: 0) == 1_000)
        #expect(CalmSlider.limit(for: 500) == 1_000)
        #expect(CalmSlider.limit(for: 900) == 2_000)
    }

    @Test func theMonthsFollowTheLibrary() throws {
        let model = AppModel.preview(defaults: "plan-home-tests")
        let budgets = model.budgets
        #expect(budgets.latestMonth == model.library.library.latestBudgetMonth(today: .today()))
        let months = budgets.months(3, through: "2026-09")
        #expect(months.map(\.month) == ["2026-07", "2026-08", "2026-09"])
        let before = budgets.month("2026-09")
        try model.library.update { library in
            for id in library.accounts.keys { library.accounts[id]?.includeIn = IncludeIn(budget: false) }
        }
        // A closed month keeps the accounts it was closed with.
        #expect(budgets.month("2026-09") == before)
        try model.library.update { $0.months["2026-09"]?.lines.removeAll() }
        #expect(budgets.month("2026-09") != before)
    }
}
