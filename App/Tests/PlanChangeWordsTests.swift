import Foundation
import Glance
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// *With this change*'s words (UI.md, "With this change"): how far the date
/// moved, and the tiles' pills.
struct PlanChangeWordsTests {
    private let english = Locale(identifier: "en_US")

    private func answer(_ earliest: CalendarDate, age: Int) -> RetirementAnswer {
        RetirementAnswer(confidence: 0.9, earliestAge: age, earliestDate: earliest)
    }

    @Test func theDateMovesInMonthsAndYears() throws {
        let base = answer("2050-06-15", age: 62)
        #expect(try #require(PlanDateMove(from: base, to: answer("2050-06-20", age: 62))).words == "Same date")
        #expect(try #require(PlanDateMove(from: base, to: answer("2051-06-15", age: 63))).words == "A year later")
        #expect(try #require(PlanDateMove(from: base, to: answer("2048-06-15", age: 60))).words == "2 years sooner")
        #expect(try #require(PlanDateMove(from: base, to: answer("2050-07-15", age: 62))).words == "A month later")
        // Across a year's end.
        let december = answer("2050-12-14", age: 62)
        let move = try #require(PlanDateMove(from: december, to: answer("2051-02-15", age: 63)))
        #expect(move.months == 2)
        #expect(move.words == "2 months later")
        // No date on either side: nothing to compare.
        #expect(PlanDateMove(from: base, to: RetirementAnswer(confidence: 0.9)) == nil)
    }

    @Test func aQuickRunIsComparedByTheBirthdayOnBothSides() throws {
        var full = answer("2050-06-22", age: 52)
        full.earliestMonday = "2050-04-18"
        // The quick run found the same age, so the date hasn't moved.
        #expect(try #require(PlanDateMove(from: full, to: answer("2050-06-22", age: 52))).words == "Same date")
        var sooner = full
        sooner.earliestMonday = "2050-02-07"
        #expect(try #require(PlanDateMove(from: full, to: sooner)).words == "2 months sooner")
        #expect(PlanChangeSummary.dateAndAge(full, locale: english) == "April 18, 2050, at 51")
    }

    /// A plan that stops at an age of its own has two days: the earliest it
    /// could, and the one it's set to, which is the chart's.
    @MainActor
    @Test func aSetAgeSaysBothDays() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-change-words-tests")
        var plan = try #require(model.library.library.plans["base"])
        let results = try #require(await model.plans.run("base"))
        let set = try #require(PlanResultsText.setAge(in: plan, results: results, locale: english))
        #expect(set.hasPrefix("Stopping on April 13, 2043, at 55: "))
        #expect(DecadesChart.stopLabel("2051-03-27", age: 63, locale: english) == "Mar 27, 2051, at 63")
        plan.retirement.age = .earliest
        #expect(PlanResultsText.setAge(in: plan, results: results, locale: english) == nil)
    }

    /// The chart marks the day its page says, not the one a quick run with
    /// a tried change found.
    @MainActor
    @Test func theChartMarksThePagesDay() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-chart-day-tests")
        let plan = try #require(model.library.library.plans["base"])
        let results = try #require(await model.plans.run("base"))
        try #require(!plan.planRetiresEarliest)
        let told = DecadesChart.marked(plan: plan, results: results, lastMonday: .monday("2049-05-24"),
                                       birthDate: "1988-04-12")
        #expect(told?.date == "2049-05-24")
        #expect(told?.age == 61)
        // Without an answer on the page, it's the one in the results.
        let own = DecadesChart.marked(plan: plan, results: results, lastMonday: nil, birthDate: "1988-04-12")
        #expect(own == LastMonday(results.headline))
        // "No date works yet" and "You could stop today" have no day to mark.
        for day in [StopDay.never, .now] {
            #expect(DecadesChart.marked(plan: plan, results: results, lastMonday: day, birthDate: "1988-04-12") == nil)
        }
    }

    /// Futures that stop as early as the plan can mark the page's day; ones
    /// drawn to another age keep that age's.
    @MainActor
    @Test func theChartMarksTheEarliestStopOnly() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-chart-day-tests")
        var plan = try #require(model.library.library.plans["base"])
        var results = try #require(await model.plans.run("base"))
        plan.retirement.age = .earliest
        results.headline.earliestAge = results.details.focus.age
        let told = DecadesChart.marked(plan: plan, results: results, lastMonday: .monday("2049-05-24"),
                                       birthDate: "1988-04-12")
        #expect(told?.date == "2049-05-24")
        results.headline.earliestAge = results.details.focus.age + 3
        let drawn = DecadesChart.marked(plan: plan, results: results, lastMonday: .monday("2049-05-24"),
                                        birthDate: "1988-04-12")
        #expect(drawn == results.stop(in: plan))
        #expect(drawn?.age == results.details.focus.age)
    }

    /// What's worked out for a birthday doesn't name its age beside a day
    /// that comes before it.
    @MainActor
    @Test func spendingIsFromTheDayYouStop() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-change-words-tests")
        var plan = try #require(model.library.library.plans["base"])
        var results = try #require(await model.plans.run("base"))
        #expect(PlanResultsText.spendingFrom(results, in: plan) == "from 55")
        plan.retirement.age = .earliest
        results.headline.earliestAge = results.details.focus.age
        results.headline.earliestMonday = "2042-11-10"
        #expect(PlanResultsText.spendingFrom(results, in: plan) == "once you stop")
        results.headline.earliestMonday = nil
        #expect(PlanResultsText.spendingFrom(results, in: plan) == "from 55")
    }

    /// A chapter's years go by the day you stop, as its ages do.
    @MainActor
    @Test func theChaptersYearsAreTheDaysOwn() async throws {
        let preview = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-change-words-tests")
        let library = preview.library.library
        var plan = try #require(library.plans["base"])
        var results = try #require(await preview.plans.run("base"))
        plan.retirement.age = .earliest
        results.headline.earliestAge = results.details.focus.age
        results.headline.earliestMonday = "2042-11-10"
        let model = try #require(PlanChaptersModel(plan: plan, library: library, results: results,
                                                   today: preview.library.asOfDate))
        let retired = try #require(model.chapters.chapters.firstIndex { $0.isRetired })
        #expect(model.agesAndYears(ofChapterAt: retired).hasPrefix("54 to "))
        #expect(model.agesAndYears(ofChapterAt: retired).contains(", 2042 to "))
        #expect(model.agesAndYears(ofChapterAt: retired - 1).contains(" to 54, "))
        #expect(model.agesAndYears(ofChapterAt: retired - 1).hasSuffix(" to 2042"))
        #expect(model.span(ofChapterAt: retired).contains(" · 2042 to "))
    }

    @Test func aPillSaysSameAsNowWhenTheRoundedValuesMatch() {
        let words = { (change: PlanChangeTile.Change) in
            PlanChangeTile.words(change, currency: .eur, locale: english)
        }
        let same = words(.share(from: 0.81, to: 0.84))
        #expect(same.text == "Same as now")
        #expect(same.direction == 0)
        let up = words(.share(from: 0.8, to: 0.9))
        #expect(up.text == "▲ from 8 in 10")
        #expect(up.direction == 1)
        #expect(!up.isAmount)
        #expect(words(.share(from: 0.9, to: 0.7)).text == "▼ from 9 in 10")

        let cents = words(.amount(Decimal(string: "0.4") ?? 0, good: true))
        #expect(cents.text == "Same as now")
        #expect(!cents.isAmount)
        let less = words(.amount(-500, good: true))
        #expect(less.text == "▼ " + AmountFormat.amount(500, currency: .eur, locale: english))
        #expect(less.direction == -1)
        #expect(less.good == true)
        #expect(less.isAmount)
    }
}
