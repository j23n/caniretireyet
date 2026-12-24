import Foundation
import Glance
import Model
import Testing
import TestSupport
import Tracker

private let english = Locale(identifier: "en_US")

private func group(_ id: CategoryID, _ spent: Decimal, of budget: Decimal? = nil) -> GroupGlance {
    GroupGlance(id: id, name: id.rawValue, emoji: "🛒", color: .green, spent: spent, budget: budget)
}

struct BudgetGlanceTests {
    @Test func aMonthIsAsBudgetShowsIt() throws {
        let library = try Fixtures.exampleLibrary()
        let id = library.latestBudgetMonth(today: "2026-09-30")
        let month = Valuator(library: library).budgetMonth(id, in: library)
        let unspent = try #require(library.settings.allGroups.last { month.spending.amount(of: $0.id) == 0 }?.id)
        let budget = MonthBudget(month: id, amounts: ["groceries": 520, unspent: 90, "home": 0], rest: 100,
                                 accounts: [])
        let glance = try #require(BudgetGlance(month, budget: budget, settings: library.settings, plan: nil))
        #expect(glance.month == id)
        #expect(glance.kept == month.kept)
        #expect(glance.spent == month.spent)
        #expect(glance.budget == 710)
        for group in glance.groups {
            #expect(group.spent == month.spending.amount(of: group.id))
            #expect(group.budget == budget.amounts[group.id].flatMap { $0 > 0 ? $0 : nil })
        }
        // Every group with either, in the library's order.
        let order = library.settings.allGroups.map(\.id)
        let places = glance.groups.compactMap { order.firstIndex(of: $0.id) }
        #expect(places == places.sorted())
        #expect(places.count > 2 && glance.groups.contains { $0.id == unspent && $0.spent == 0 })
    }

    @Test func anEmptyMonthHasNone() {
        let library = Library(settings: LibrarySettings(baseCurrency: .eur))
        let month = Valuator(library: library).budgetMonth("2026-12", in: library)
        #expect(BudgetGlance(month, budget: nil, settings: library.settings, plan: nil) == nil)
    }

    /// Rent is spent whole every month: that's nothing to keep an eye on.
    @Test func theClosestAreOverOrNearlySpentAndThenOnBudget() {
        let month = BudgetGlance(month: "2026-12", groups: [
            group("home", 780, of: 780), group("groceries", 393, of: 565), group("eating-out", 262, of: 250),
            group("travel", 300, of: 250), group("shopping", 160, of: 180), group("health", 40),
            group("bills", 0, of: 90),
        ], kept: 0, spent: 1935, budget: 2115)
        #expect(month.closest(3).map(\.id) == ["travel", "shopping", "groceries"])
        #expect(month.closest(9).map(\.id) == ["travel", "shopping", "groceries", "bills", "eating-out", "home"])
    }

    @Test func aGroupStandsLeftOverOrOnBudget() {
        #expect(group("a", 75, of: 100).standing == .left(25, share: 0.25))
        #expect(group("a", 125, of: 100).standing == .over(25, share: 0.25))
        #expect(group("a", 98, of: 100).standing == .onBudget)
        #expect(group("a", 98).standing == nil)
        // More came back than was spent.
        #expect(group("a", -20, of: 100).standing == .left(120, share: 1))
        #expect(group("a", 125, of: 100).shareLeft == 0)
        #expect(group("a", 75, of: 100).shareLeft == 0.25)
    }

    @Test func theDaysToGoAreThisMonthsOnly() {
        let month = BudgetGlance(month: "2026-12", groups: [], kept: 0, spent: 70, budget: 100)
        #expect(month.daysToGo(on: "2026-12-23") == 8)
        #expect(month.daysToGo(on: "2026-12-31") == 0)
        #expect(month.daysToGo(on: "2027-01-01") == nil)
        #expect(month.shareLeft == 0.3)
        #expect(BudgetGlance(month: "2026-12", groups: [], kept: 0, spent: 70).shareLeft == nil)
    }
}

struct StopGlanceTests {
    private func stop(_ answer: RetirementAnswer) -> StopGlance {
        StopGlance(answer, birthDate: "1989-03-02", today: "2026-12-23", locale: english)
    }

    @Test func theDayIsTheMondayThePlanScreenShows() {
        let stop = stop(RetirementAnswer(confidence: 0.9, earliestAge: 55, earliestDate: "2044-04-01",
                                         earliestMonday: "2044-03-21"))
        #expect(stop.lead == "You can stop on")
        #expect(stop.title == GlanceText.lastMonday("2044-03-21", locale: english))
        #expect(stop.shortTitle == GlanceText.shortLastMonday("2044-03-21", locale: english))
        #expect(stop.wait == "In 17 years, at 55")
    }

    @Test func withoutADayItSaysWhatItKnows() {
        let age = stop(RetirementAnswer(confidence: 0.9, earliestAge: 55))
        #expect((age.lead, age.title, age.shortTitle, age.wait) == ("You can stop", "At 55", "At 55", nil))
        let none = stop(RetirementAnswer(confidence: 0.9, earliestAge: nil))
        #expect((none.lead, none.title, none.wait) == ("With this plan", "No date yet", nil))
        let now = stop(RetirementAnswer(confidence: 0.9, earliestAge: 37, earliestMonday: "2026-12-21",
                                        canRetireNow: true))
        #expect((now.lead, now.title, now.wait) == ("You can stop", "Today", nil))
    }
}

struct NewDesignSnapshotTests {
    private let plain = GlanceSnapshot(currency: .eur, netWorth: nil, allocation: [], retirement: nil,
                                       checkIn: CheckInGlance(last: "2026-11-30", next: "2026-12-31"))

    /// An app from before the new design writes neither.
    @Test func aSnapshotWithoutTheNewFieldsReads() throws {
        let data = try GlanceFile.data(for: plain)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("budget") && !text.contains("usesNewDesign"))
        let read = try #require(GlanceFile.snapshot(from: data))
        #expect(read.budget == nil && read.usesNewDesign == nil)
    }

    @Test func theBudgetRoundTrips() throws {
        var snapshot = plain
        snapshot.usesNewDesign = true
        snapshot.budget = BudgetGlance(month: "2026-12", groups: [group("home", 780, of: 780), group("health", 12.5)],
                                       kept: -40, tax: 10, notSorted: 3, spent: 795.5, budget: 1900)
        #expect(GlanceFile.snapshot(from: try GlanceFile.data(for: snapshot)) == snapshot)
    }

    @Test func everyLinkReadsBack() {
        for link in GlanceLink.allCases { #expect(GlanceLink(url: link.url) == link) }
        #expect(GlanceLink.cash.url.absoluteString == "caniretireyet://paid-in-cash")
        #expect(GlanceLink.budget.url.absoluteString == "caniretireyet://budget")
    }
}
