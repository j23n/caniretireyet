import Foundation
import Glance
import Model
import Testing
import TestSupport
import Tracker

private let english = Locale(identifier: "en_US")

private func group(_ id: CategoryID, _ spent: Decimal) -> GroupGlance {
    GroupGlance(id: id, name: id.rawValue, emoji: "🛒", color: .green, spent: spent)
}

struct BudgetGlanceTests {
    @Test func aMonthIsAsSpendingShowsIt() throws {
        let library = try Fixtures.exampleLibrary()
        let id = library.latestBudgetMonth(today: "2026-09-30")
        let month = Valuator(library: library).budgetMonth(id, in: library)
        let glance = try #require(BudgetGlance(month, settings: library.settings))
        #expect((glance.month, glance.spent) == (id, month.spent))
        #expect(glance.groups.reduce(glance.rest) { $0 + $1.spent } == month.spent)
        let spent = glance.groups.map(\.spent)
        #expect(!spent.isEmpty && spent == spent.sorted(by: >) && spent.allSatisfy { $0 > 0 })
    }

    @Test func anEmptyMonthHasNone() {
        let library = Library(settings: LibrarySettings(baseCurrency: .eur))
        let month = Valuator(library: library).budgetMonth("2026-12", in: library)
        #expect(BudgetGlance(month, settings: library.settings) == nil)
    }

    @Test func theDaysToGoAreThisMonthsOnly() {
        let month = BudgetGlance(month: "2026-12", groups: [], spent: 70)
        #expect(month.daysToGo(on: "2026-12-23") == 8)
        #expect(month.daysToGo(on: "2026-12-31") == 0)
        #expect(month.daysToGo(on: "2027-01-01") == nil)
    }
}

struct BudgetSnapshotTests {
    private let plain = GlanceSnapshot(currency: .eur, netWorth: nil, allocation: [], retirement: nil)

    /// Before there's a month there's none.
    @Test func aSnapshotWithoutAMonthReads() throws {
        let data = try GlanceFile.data(for: plain)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("budget"))
        let read = try #require(GlanceFile.snapshot(from: data))
        #expect(read.budget == nil)
    }

    /// A month from a version with budgets reads, without them.
    @Test func aMonthWithABudgetReads() throws {
        let json = #"{"month":"2026-12","groups":[],"rest":12,"spent":795.5,"budget":1900,"leftOver":1104.5,"putAside":0}"#
        let read = try JSONDecoder().decode(BudgetGlance.self, from: Data(json.utf8))
        #expect(read == BudgetGlance(month: "2026-12", groups: [], rest: 12, spent: 795.5))
    }

    @Test func theMonthRoundTrips() throws {
        var snapshot = plain
        snapshot.budget = BudgetGlance(month: "2026-12", groups: [group("home", 780), group("health", 12.5)],
                                       rest: 3, spent: 795.5)
        #expect(GlanceFile.snapshot(from: try GlanceFile.data(for: snapshot)) == snapshot)
    }

    @Test func everyLinkReadsBack() {
        for link in GlanceLink.allCases { #expect(GlanceLink(url: link.url) == link) }
        #expect(GlanceLink.cash.url.absoluteString == "caniretireyet://paid-in-cash")
        #expect(GlanceLink.budget.url.absoluteString == "caniretireyet://budget")
    }
}
