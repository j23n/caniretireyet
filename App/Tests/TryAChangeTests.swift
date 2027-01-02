import Foundation
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// Ahead's words while something is tried (UI.md, "Try a change", "What
/// your plan says" and "Your life ahead").
@MainActor
struct TryAChangeTests {
    private let english = Locale(identifier: "en_US")
    private let plan = PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest),
                                    spending: PlanSpending(working: 60_000, retired: 48_000))

    @Test func theDoorsSayWhatThePlanHas() {
        var plan = plan
        var words = TryDoorWords(plan: plan, stocksToday: 0.834, locale: english)
        #expect(words.detail(.mix) == "83% in stocks today")
        #expect(words.short(.mix) == "83% in stocks")
        #expect(words.detail(.howSure) == "Now 9 of 10 futures")
        plan.portfolio.targetMix = [.equity: 0.7, .bonds: 0.3]
        words = TryDoorWords(plan: plan, stocksToday: 0.834, locale: english)
        #expect(words.detail(.mix) == "70% in stocks until you stop")
        words = TryDoorWords(plan: self.plan, stocksToday: nil, locale: english)
        #expect(words.short(.mix) == nil)
    }

    @Test func whatsTriedInWords() {
        let words = TriedWords(currency: "USD", birthYear: 1988, locale: english)
        func line(_ change: TriedChange) -> [String] {
            let line = words.line(change)
            return [line.title, line.detail.text]
        }
        #expect(line(.stop(age: 49)) == ["Stop at 49", "A day you pick"])
        #expect(line(.stop(age: nil)) == ["Stop as early as you can", "Instead of at the age you set"])
        #expect(line(.workingSpending(from: 5_000, to: 4_800)) == ["Your spending", "$5,000 → $4,800 a month"])
        #expect(line(.confidence(Decimal(85) / 100)) == ["How sure it has to be", "In 85 of 100 futures"])
        let car = PlanEvent(name: "A car", timing: .year(2031), amount: -25_000)
        #expect(line(.event(car)) == ["A car", "$25,000 in 2031"])
        #expect(words.year(.event(car)) == 2031)
        #expect(words.year(.flexible(true)) == nil)
    }

    @Test func aLeverSaysWhatWasPlannedOnceMoved() throws {
        let model = AppModel.preview()
        let words = LeverWords(currency: "EUR", locale: english)
        let levers = try #require(model.trials.levers("base"))
        #expect(words.planned(.spending, levers: levers) == nil)
        let spending = levers.value(.spending)
        model.trials.move("base") { $0.setting(.spending, to: spending + 100) }
        let moved = try #require(model.trials.levers("base"))
        #expect(words.planned(.spending, levers: moved)?.text.hasPrefix("As planned: ") == true)
        #expect(words.value(.spending, levers: moved) != words.value(.spending, levers: levers))
        model.trials.undo()
    }

    @Test func theAnswersLine() {
        func line(_ day: StopDay?, before: StopDay? = nil) -> String? {
            AheadWords.line(LastMondayChange(day: day, before: before, start: "2026-11-30", birthDate: "1988-05-04"),
                            plan: plan, locale: english)
        }
        #expect(line(nil) == nil)
        #expect(line(.monday("2040-02-13")) == "In 9 of 10 futures your money lasts to \(plan.effectiveEndAge).")
        #expect(line(.monday("2040-11-12"), before: .monday("2040-02-13"))
                == "Was February 13, 2040, at 51. In 9 of 10 futures your money lasts to \(plan.effectiveEndAge).")
        #expect(line(.never) == "No day works in 9 of 10 futures yet. Try a change to find one.")
    }

    @Test func yourPickIsTheAgeThePlanSets() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "try-a-change-tests")
        var plan = try #require(model.library.library.plans["base"])
        let results = try #require(await model.plans.run("base"))
        let pick = try #require(AheadWords.pick(of: plan, results: results))
        // The day picking the age on Ahead says, the first Monday at 55.
        #expect(pick.day == "2043-04-13")
        #expect(AheadWords.dated(pick.day, birthDate: "1988-04-12", locale: english) == "April 13, 2043, at 55")
        // Results that stop at another age don't say how sure this one is.
        plan.retirement.age = .age(60)
        #expect(AheadWords.pick(of: plan, results: results) == nil)
        plan.retirement.age = .earliest
        #expect(AheadWords.pick(of: plan, results: results) == nil)
    }

    @Test func thePlansNumbersInWords() async throws {
        let model = AppModel.preview(planEngine: PreviewPlanEngine(delay: .zero), defaults: "try-a-change-tests")
        var results = try #require(await model.plans.run("base"))
        results.headline.sustainableSpending = 53_400
        results.headline.earliestAge = 51
        func words(coast: Int?) -> PlanNumberWords {
            PlanNumberWords(results: results, coastAge: coast, currency: "USD", locale: english)
        }
        #expect(words(coast: 65).figure(.coast).text == "65")
        #expect(words(coast: 65).caption(.coast) == "is when you could stop")
        #expect(words(coast: nil).figure(.coast).text == "No age yet")
        #expect(words(coast: 65).coasting().contains("work 14 years longer"))
        #expect(words(coast: 51).coasting().hasSuffix("just as early."))
        #expect(words(coast: 65).spare(planned: 4_000).text == "Your plan spends $4,000, so $450 a month is spare.")
        #expect(words(coast: 65).spare(planned: 4_500).text
                == "Your plan spends $4,500, which is $50 a month too much.")
        #expect(PlanNumberWords.outOf(0.8) == "8 of 10")
        #expect(PlanNumberWords.outOf(0.5) == "5 of 10")
    }
}
