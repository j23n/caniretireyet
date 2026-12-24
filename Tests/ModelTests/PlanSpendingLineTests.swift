import Foundation
import Model
import Testing
import TestSupport

/// A plan's spending lines (PLANNER.md, "Spending lines"): the file's keys,
/// what the totals leave, and changing one.
struct PlanSpendingLineTests {
    static let groceries = PlanSpendingLine(id: "groceries", working: 6000, retired: 5000)
    static let mortgage = PlanSpendingLine(id: "mortgage", name: "Mortgage", group: "home", working: 9600,
                                           retired: 9600, until: "2045-06-30")

    static func spending(_ lines: [PlanSpendingLine]) -> PlanSpending {
        PlanSpending(working: 30_000, retired: 28_000, lines: lines)
    }

    @Test func aLineKeepsItsKeys() throws {
        let text = #"""
            {"categories":{"rent":"4800"},"emoji":"🏢","from":"2027-01-01","group":"home","id":"flat","name":"Flat","retired":"0",\#
            "until":"2030-12-31","working":"7200.5"}
            """#
        let line = try JSONDecoder().decode(PlanSpendingLine.self, from: Data(text.utf8))
        #expect(line.effectiveGroup == "home")
        #expect(line.working == d("7200.5"))
        #expect(line.categories == ["rent": 4800])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(String(decoding: try encoder.encode(line), as: UTF8.self) == text)
        // One with only what's needed writes nothing else.
        #expect(String(decoding: try encoder.encode(Self.groceries), as: UTF8.self)
            == #"{"id":"groceries","retired":"5000","working":"6000"}"#)
        #expect(Self.groceries.effectiveGroup == "groceries")
    }

    /// A line apart from the library's groups is shown with its own name and emoji.
    @Test func aLineApartHasItsOwnNameAndEmoji() {
        let settings = LibrarySettings(baseCurrency: .eur)
        let dog = PlanSpendingLine(id: "dog", name: "A dog", emoji: "🐕", working: 1200, retired: 1200,
                                   from: "2027-01-01")
        let spending = Self.spending([Self.groceries, Self.mortgage, dog])
        #expect(settings.category("dog", in: spending).name == "A dog")
        #expect(settings.category("dog", in: spending).effectiveEmoji == "🐕")
        #expect(settings.category("home", in: spending) == settings.category("home"))
        #expect(settings.category("boat", in: spending) == .unlisted("boat"))
    }

    @Test func theRestIsTheTotalLessTheLinesWithoutDates() {
        let spending = Self.spending([Self.groceries, Self.mortgage])
        #expect(spending.rest(.working) == 24_000)
        #expect(spending.rest(.retired) == 23_000)
        #expect(Self.spending([PlanSpendingLine(id: "travel", working: 40_000, retired: 0)]).rest(.working) == 0)
    }

    @Test func aLineWithDatesIsOnTopWhileItsSpent() {
        let spending = Self.spending([Self.groceries, Self.mortgage])
        #expect(spending.total(.working, on: "2045-06-30") == 39_600)
        #expect(spending.total(.working, on: "2045-07-01") == 30_000)
        #expect(spending.total(.retired, on: "2045-06-30") == 37_600)
        let later = Self.spending([PlanSpendingLine(id: "children", working: 4800, retired: 0, from: "2027-09-01")])
        #expect(later.total(.working, on: "2027-08-31") == 30_000)
        #expect(later.total(.working, on: "2027-09-01") == 34_800)
    }

    /// Lines that already add up to more than the total: a change still moves
    /// the total by as much, and saving a line as it is changes nothing.
    @Test func aLineMovesATotalItExceedsByAsMuch() {
        var home = PlanSpendingLine(id: "home", working: 12_000, retired: 9_000)
        var spending = PlanSpending(working: 10_000, retired: 10_000, lines: [home])
        spending.set(home)
        #expect(spending.working == 10_000 && spending.retired == 10_000)
        home.working = 12_500
        spending.set(home)
        #expect(spending.working == 10_500)
        spending.removeLine("home")
        #expect(spending.working == 0 && spending.retired == 1_000)
    }

    @Test func changingALineMovesTheTotals() {
        var spending = Self.spending([Self.groceries])
        var cheaper = Self.groceries
        cheaper.working = 5400
        spending.set(cheaper)
        #expect(spending.lines == [cheaper])
        #expect(spending.working == 29_400 && spending.retired == 28_000)
        #expect(spending.rest(.working) == 24_000)
        spending.set(PlanSpendingLine(id: "travel", working: 3000, retired: 4000))
        #expect(spending.working == 32_400 && spending.retired == 32_000)
        spending.removeLine("travel")
        #expect(spending.working == 29_400 && spending.retired == 28_000)
        // Without a line there's nothing to remove.
        spending.removeLine("travel")
        #expect(spending.working == 29_400)
    }

    /// Giving a line an end takes it out of the totals, and what's spent
    /// today stays the same.
    @Test func aLineThatEndsLeavesTheTotals() {
        var spending = Self.spending([PlanSpendingLine(id: "home", working: 9600, retired: 9600)])
        spending.set(PlanSpendingLine(id: "home", working: 9600, retired: 9600, until: "2045-06-30"))
        #expect(spending.working == 20_400 && spending.retired == 18_400)
        #expect(spending.total(.working, on: "2026-10-01") == 30_000)
        #expect(spending.total(.working, on: "2046-10-01") == 20_400)
    }
}
