import Foundation
import Glance
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// The way to your last Monday and what Today says of the other places
/// (UI.md, "Today").
@MainActor
struct TodayGlanceTests {
    private let english = Locale(identifier: "en_US")

    // MARK: The way

    private func flags(_ milestones: [(Decimal, CalendarDate)], _ events: [PlanEvent] = []) -> [WayFlag] {
        WayFlag.flags(milestones: milestones.map {
            ProjectedMilestone(milestone: Milestone(kind: .roundAmount, amount: $0.0), date: $0.1)
        }, events: events, from: "2026-12-25", to: "2040-02-13", birthDate: "1988-04-02",
                      text: PlanMilestoneText(currency: .usd, locale: english))
    }

    @Test func theWayHasWhatThePlanPaysForAndMilestones() {
        let way = flags([(500_000, "2029-06-30"), (1_000_000, "2036-05-31")],
                        [PlanEvent(name: "New car", timing: .year(2032), amount: -32_000, month: 6)])
        #expect(way.map(\.when) == ["mid 2029", "2032", "mid 2036"])
        #expect(way[1].name.text == "New car")
        #expect(way.map(\.share) == way.map(\.share).sorted())
    }

    @Test func flagsLeaveEachOtherRoom() {
        // The car is the plan's, so the milestone beside it gives way.
        let way = flags([(500_000, "2031-06-30"), (600_000, "2027-02-28"), (900_000, "2039-12-31")],
                        [PlanEvent(name: "New car", timing: .age(44), amount: -32_000),
                         PlanEvent(name: "After it", timing: .year(2050), amount: -1),
                         PlanEvent(name: "Unlikely", timing: .year(2036), amount: 9, probability: Decimal(string: "0.2"))])
        #expect(way.map(\.name.text) == ["New car"])
        #expect(way.first?.when == "2032")
    }

    @Test func theHorizonRunsThroughItsCorners() {
        for corner in WayHorizon.corners {
            #expect(abs(WayHorizon.height(at: corner.x) - corner.y) < 0.0001)
        }
        #expect(WayHorizon.height(at: 0.033) > 0.804 && WayHorizon.height(at: 0.033) < 0.84)
    }

    // MARK: The ideas

    /// A finder that says every change is ten Mondays sooner, and counts.
    private func ideas(_ model: AppModel, _ count: Counter) -> IdeaStore {
        IdeaStore(library: model.library) { _, _, before, today in
            await count.add()
            return TrialEffect(before: before ?? .never, after: .monday("2044-03-28"), start: today)
        }
    }

    private actor Counter {
        private(set) var value = 0
        func add() { value += 1 }
    }

    @Test func anIdeaIsWorkedOutOnce() async throws {
        let model = AppModel.preview(), count = Counter()
        let ideas = ideas(model, count)
        let plan = try #require(model.library.mainPlan)
        let shown = TodayIdeas.shown(for: plan, library: model.library)
        #expect(shown.map(\.idea) == [.room, .betterPay, .yearOff])
        let trials = shown.map { IdeaStore.Trial($0) }
        var basis = IdeaStore.Basis(plan: plan, revision: 1, day: nil)
        // Nothing before the plan's own day is known.
        await ideas.find(trials, basis: basis)
        #expect(await count.value == 0)
        basis.day = .monday("2044-06-06")
        await ideas.find(trials, basis: basis)
        await ideas.find(trials, basis: basis)
        #expect(await count.value == 3)
        #expect(ideas.found(.idea(.room), in: plan.id)?.effect?.mondaysSooner == 10)
        #expect(ideas.found(.idea(.child), in: plan.id) == nil)
        // The library changed: again.
        basis.revision = 2
        #expect(ideas.found(.idea(.room), in: plan.id)?.basis != basis)
        await ideas.find(trials, basis: basis)
        #expect(await count.value == 6)
    }

    // MARK: Words

    @Test func aSmallerBudgetSaysWhatItsFor() {
        let words = BudgetWords(settings: PreviewLibrary.us.settings, currency: .usd, locale: english)
        let plan = PreviewLibrary.us.settings.mainPlan.flatMap { PreviewLibrary.us.plans[$0] }
        #expect(plan?.spendLess.map { words.title($0).text } == "Eat out for $50 less a month")
    }

    @Test func theAccountsSayWhatThePlanCounts() {
        let words = AccountsWords(currency: .usd, locale: english)
        let us = PreviewLibrary.us, today: CalendarDate = "2026-12-24"
        let valuator = Valuator(library: us)
        let netWorth = NetWorthGlance(valuator: valuator, asOf: today, historyFrom: today.adding(years: -1))
        let line = words.glance(netWorth, inPlan: InPlan(library: us, valuator: valuator, on: today), today: today)
        #expect(line.text.hasSuffix("in a year, all of it in your plan"))
    }

    @Test func soFarSaysNothingOfAnUnmeasuredYear() {
        #expect(SoFarWords.figure(nil, currency: .usd, locale: english).text == "Your year so far")
        #expect(SoFarWords.line(nil, locale: english).text == "It starts with your first check-in.")
    }
}
