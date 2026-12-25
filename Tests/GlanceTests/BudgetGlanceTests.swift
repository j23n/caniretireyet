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
        let filling = FillingUp.Month(month: id, budget: 90, spent: 0, before: 180, saved: 270)
        let result = BudgetResult(month, budget: budget, filling: [unspent: filling])
        let glance = try #require(BudgetGlance(month, result: result, settings: library.settings))
        #expect(glance.month == id)
        #expect((glance.spent, glance.budget) == (month.spent, 710))
        #expect((glance.leftOver, glance.putAside) == (result.leftOver, 90))
        #expect(glance.groups.reduce(glance.rest) { $0 + $1.spent } == month.spent)
        // The largest budget first; one that saves up has what's saved too.
        #expect(glance.groups.prefix(2).map(\.id) == ["groceries", unspent])
        #expect(glance.groups.prefix(2).map(\.budget) == [520, 270])
        #expect(glance.groups.dropFirst(2).allSatisfy { $0.budget == nil && $0.spent > 0 })
        // Without a budget it has what was spent.
        let bare = try #require(BudgetGlance(month, result: nil, settings: library.settings))
        #expect(bare.budget == nil && bare.leftOver == nil && !bare.groups.isEmpty)
    }

    @Test func aLineOfThePlanKeepsItsNameAndEmoji() throws {
        let library = try Fixtures.exampleLibrary()
        let id = library.latestBudgetMonth(today: "2026-09-30")
        let month = Valuator(library: library).budgetMonth(id, in: library)
        let result = BudgetResult(month, budget: MonthBudget(month: id, amounts: ["a-dog-2": 90], accounts: []))
        let spending = PlanSpending(working: 0, retired: 0, lines: [
            PlanSpendingLine(id: "a-dog-2", name: "A dog", emoji: "🐕", working: 1_080, retired: 1_080),
        ])
        let glance = try #require(BudgetGlance(month, result: result, settings: library.settings, spending: spending))
        let dog = try #require(glance.groups.first { $0.id == "a-dog-2" })
        #expect((dog.name, dog.emoji) == ("A dog", "🐕"))
    }

    @Test func anEmptyMonthHasNone() {
        let library = Library(settings: LibrarySettings(baseCurrency: .eur))
        let month = Valuator(library: library).budgetMonth("2026-12", in: library)
        #expect(BudgetGlance(month, result: nil, settings: library.settings) == nil)
    }

    /// Rent is spent whole every month: that's nothing to keep an eye on.
    @Test func theClosestAreOverOrNearlySpentAndThenOnBudget() {
        let month = BudgetGlance(month: "2026-12", groups: [
            group("home", 780, of: 780), group("groceries", 393, of: 565), group("eating-out", 262, of: 250),
            group("travel", 300, of: 250), group("shopping", 160, of: 180), group("health", 40),
            group("bills", 0, of: 90),
        ], spent: 1935, budget: 2115)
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
        let month = BudgetGlance(month: "2026-12", groups: [], spent: 70, budget: 100, leftOver: 30)
        #expect(month.daysToGo(on: "2026-12-23") == 8)
        #expect(month.daysToGo(on: "2026-12-31") == 0)
        #expect(month.daysToGo(on: "2027-01-01") == nil)
        #expect(month.shareLeft == 0.3)
        #expect(BudgetGlance(month: "2026-12", groups: [], spent: 70).shareLeft == nil)
    }
}

struct BudgetSnapshotTests {
    private let plain = GlanceSnapshot(currency: .eur, netWorth: nil, allocation: [], retirement: nil,
                                       checkIn: CheckInGlance(last: "2026-11-30", next: "2026-12-31"))

    /// An app from before budgets writes none.
    @Test func aSnapshotWithoutABudgetReads() throws {
        let data = try GlanceFile.data(for: plain)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("budget"))
        let read = try #require(GlanceFile.snapshot(from: data))
        #expect(read.budget == nil)
    }

    /// A budget from before the snapshot had what's left over.
    @Test func anEarlierBudgetReads() throws {
        let json = #"{"month":"2026-12","groups":[],"kept":100,"tax":0,"notSorted":12,"spent":795.5,"budget":1900}"#
        let read = try JSONDecoder().decode(BudgetGlance.self, from: Data(json.utf8))
        #expect(read == BudgetGlance(month: "2026-12", groups: [], spent: 795.5, budget: 1900, leftOver: 1104.5))
    }

    @Test func theBudgetRoundTrips() throws {
        var snapshot = plain
        snapshot.budget = BudgetGlance(month: "2026-12", groups: [group("home", 780, of: 780), group("health", 12.5)],
                                       rest: 3, spent: 795.5, budget: 1900, leftOver: 1104.5, putAside: 40)
        #expect(GlanceFile.snapshot(from: try GlanceFile.data(for: snapshot)) == snapshot)
    }

    @Test func everyLinkReadsBack() {
        for link in GlanceLink.allCases { #expect(GlanceLink(url: link.url) == link) }
        #expect(GlanceLink.cash.url.absoluteString == "caniretireyet://paid-in-cash")
        #expect(GlanceLink.budget.url.absoluteString == "caniretireyet://budget")
    }
}
