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
        #expect(CalmMonthlySlider.limit(for: 0) == 1_000)
        #expect(CalmMonthlySlider.limit(for: 500) == 1_000)
        #expect(CalmMonthlySlider.limit(for: 900) == 2_000)
    }

    @Test func howSureInWords() {
        func words(_ chance: Double, _ age: Int?, _ day: StopDay) -> String {
            HowSureWords.caption(StopChance(day: "2058-04-01", chance: chance, runsOutAt: age), day: day, endAge: 95,
                                 locale: english)
        }
        #expect(words(0.9, 78, .monday("2058-04-01"))
                == "In the orange ones the money runs out, around age 78. In the others it lasts past 95.")
        #expect(words(1, nil, .now) == "The money lasts past 95 in all of them.")
        #expect(words(0.4, 78, .never).hasPrefix(
            "No day is sure enough, so this is the last one tried, April 1, 2058. In the orange ones"))
        #expect(HowSureWords.other(.monday("2043-09-28"), isOn: false, locale: english)
                == "With it you could stop on September 28, 2043.")
        #expect(HowSureWords.other(nil, isOn: true, locale: english) == nil)
    }

    @Test func theMixInWords() {
        func words(_ held: Double, _ wanted: Double, _ move: Double) -> String {
            MixWords.today(held: held, wanted: wanted, move: move, currency: "EUR", locale: english).text
        }
        #expect(words(0.83, 0.8, 1_523) == "You hold 83% shares today. Move €1,500 out of shares to match.")
        #expect(words(0.7, 0.8, -12_345) == "You hold 70% shares today. Move €12,000 into shares to match.")
        #expect(words(0.804, 0.8, 1_523) == "You hold 80% shares today, which matches.")
        #expect(MixWords.badYear(-0.19, locale: english) == "a bad year: 19% down")
        #expect(MixWords.badYear(0.01, locale: english) == "a bad year: 1% up")
    }

    @Test func howItsGoingInWords() {
        let entry = StopDayHistory.Entry(month: "2026-01", date: "2026-01-31", day: .monday("2044-08-15"))
        var last = StopDayHistory.Entry(month: "2026-11", date: "2026-11-30", day: .monday("2044-03-21"), weeks: -8,
                                        causes: [.plan, .saved(1_402)])
        #expect(GoingWords.before(StopDayHistory(entries: [entry, last]), locale: english)
                == "In January it was August 15, 2044")
        #expect(GoingWords.before(StopDayHistory(entries: [last]), locale: english) == nil)
        #expect(GoingWords.causes(last.causes, currency: "EUR", locale: english)?.text
                == "The plan changed, you added €1,402")
        #expect(GoingWords.move(last.weeks) == "8 weeks sooner" && GoingWords.move(0) == "The same day")
        #expect(GoingWords.symbol(-8) == "arrow.down" && GoingWords.symbol(3) == "arrow.up")
        last.day = .never
        #expect(GoingWords.day(last, locale: english) == "No date")
        #expect(GoingWords.month("2025-11", today: "2026-01-05", locale: english) == "November 2025")
        #expect(GoingWords.month("2026-01", today: "2026-01-05", locale: english) == "January")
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

/// The blocks of the Plan screen.
struct GroupBlocksTests {
    /// Rent until a day is a line on top of the group's budget: its block
    /// is as large as what it costs now.
    @Test func aDatedLineCountsWhileItIsInForce() throws {
        var plan = try #require(PreviewLibrary.library.plans.values.first)
        plan.spending.lines = [
            PlanSpendingLine(id: "groceries", working: 6000, retired: 6000),
            PlanSpendingLine(id: "home", working: 12000, retired: 0, until: "2090-01-01"),
            PlanSpendingLine(id: "travel", working: 90000, retired: 0, until: "2020-01-01"),
        ]
        let blocks = GroupBlocks(plan: plan, results: nil, settings: LibrarySettings(), locale: .current)
        #expect(!blocks.areTimes)
        #expect(blocks.groups.map(\.id).sorted() == ["groceries", "home"])
        #expect(SideChoice.group(nil, in: blocks.groups, hidesAmounts: false) == "home")
    }
}
