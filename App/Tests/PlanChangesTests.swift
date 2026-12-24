import Foundation
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// What the new design's What if, Something ahead and Pick your own date
/// say (UI.md, "What if" and the two after it).
@MainActor
struct PlanChangesTests {
    private let english = Locale(identifier: "en_US")

    @Test func anIdeaInWords() {
        func detail(_ change: PlanIdea.Change) -> String {
            IdeaWords.detail(change, currency: "USD", locale: english).text
        }
        #expect(detail(.pay(Decimal(-2) / 10, from: 2028)) == "from 2028, 20% less pay")
        #expect(detail(.pay(Decimal(1) / 10, from: 2027)) == "from 2027, 10% more pay")
        #expect(detail(.noPay(in: 2031)) == "2031, no pay for a year")
        #expect(detail(.cost(400, until: 2046)) == "$400 a month until 2046")
        #expect(detail(.income(400, until: nil)) == "$400 a month")
        #expect(detail(.once(60_000, in: 2036)) == "$60,000 in 2036")
    }

    @Test func whatAnIdeaDoesInWords() {
        func moved(_ before: StopDay, _ after: StopDay) -> String {
            IdeaWords.moved(TrialEffect(before: before, after: after, start: "2026-09-30"), locale: english)
        }
        #expect(moved(.monday("2042-10-27"), .monday("2045-12-18")) == "3.1 years later")
        #expect(moved(.monday("2042-10-27"), .monday("2042-09-29")) == "4 weeks sooner")
        #expect(moved(.monday("2042-10-27"), .monday("2042-10-27")) == "Same date")
        #expect(moved(.monday("2042-10-27"), .never) == "No date works with it")
        #expect(moved(.never, .monday("2042-10-27")) == "There's no date without it")
        #expect(IdeaWords.day(.monday("2045-12-18"), locale: english) == "Dec 2045")
    }

    /// Tapping an idea tries it, and tapping it again ends the trial.
    @Test func anIdeaGoesInAndOut() throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "plan-changes-tests")
        let trials = TrialStore(library: model.library, plans: model.plans, delay: .zero)
        let birthDate = try #require(model.library.settings.person?.birthDate)
        func option(_ idea: PlanIdea) throws -> PlanIdea.Option {
            let plan = try #require(trials.plan("base"))
            return try #require(plan
                .ideas(start: plan.startDate(in: model.library.library, today: model.library.asOfDate),
                       birthDate: birthDate)
                .first { $0.idea == idea })
        }
        for idea in PlanIdea.allCases {
            let added = try option(idea)
            trials.change("base") { $0 = added.with }
            let tried = try option(idea)
            #expect(tried.isIn && trials.trial != nil)
            trials.change("base") { $0 = tried.without }
            #expect(trials.trial == nil)
        }
    }

    @Test func amountsAheadFollowThePlan() {
        func plan(_ spending: Decimal) -> PlanDocument {
            PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest),
                         spending: PlanSpending(working: spending, retired: spending))
        }
        #expect(AheadAmounts.limit(plan(36_000)) == 200_000)
        #expect(AheadAmounts.step(plan(36_000)) == 1_000)
        #expect(AheadAmounts.first(.once, plan: plan(36_000)) == 12_000)
        #expect(AheadAmounts.first(.monthly, plan: plan(36_000)) == 150)
        #expect(AheadAmounts.limit(plan(0)) == 10_000 && AheadAmounts.first(.once, plan: plan(0)) == 50)
    }

    @Test func theDaySaidOnce() {
        let start: CalendarDate = "2026-09-30"
        let moved = TrialEffect(before: .monday("2044-03-21"), after: .monday("2044-06-06"), start: start)
        #expect(AheadWords.stop(moved, locale: english) == "You’d stop on June 6, 2044.")
        // Its headline has the day already.
        #expect(AheadWords.stop(TrialEffect(before: .never, after: .monday("2044-06-06"), start: start)) == nil)
    }

    @Test func aPickedDayAgainstThePlans() {
        #expect(PickDayWords.when("2038-05-17", plan: .monday("2044-03-21")) == "in 2038, sooner than 2044")
        #expect(PickDayWords.when("2050-05-16", plan: .monday("2044-03-21")) == "in 2050, later than 2044")
        #expect(PickDayWords.when("2044-05-16", plan: .monday("2044-03-21")) == "in 2044, as in your plan")
        #expect(PickDayWords.when("2044-05-16", plan: .never) == "in 2044")
        #expect(PickDayWords.ages(currentAge: 38, endAge: 95) == 39...75)
        #expect(PickDayWords.ages(currentAge: 72, endAge: 95) == 73...82)
        #expect(PickDayWords.ages(currentAge: 94, endAge: 95) == 95...96)
    }

    @Test func theWaysThatAreEnoughComeFirst() {
        var ways = WaysToStop(day: "2038-05-17", chance: 0.319, works: false)
        ways.spendLess = 640
        ways.moreToday = 327_000
        #expect(PickDayWords.cards(ways).map(\.title)
            == ["Spend less, for good", "Or have this much more today", "Or change nothing and hope"])
        #expect(PickDayWords.cards(ways).last?.figure == .chance(31))
        ways.spendLess = nil
        ways.moreToday = nil
        #expect(PickDayWords.cards(ways).map(\.title) == ["Change nothing and hope"])
        var works = WaysToStop(day: "2050-05-16", chance: 0.97, works: true)
        works.spendMore = 300
        #expect(PickDayWords.cards(works).map(\.figure) == [.amount(300), .chance(97)])
    }
}
