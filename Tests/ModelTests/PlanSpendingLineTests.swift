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

    @Test func aLineWithDatesIsOnTopWhileItsSpent() {
        let spending = Self.spending([Self.groceries, Self.mortgage])
        #expect(spending.total(.working, on: "2045-06-30") == 39_600)
        #expect(spending.total(.working, on: "2045-07-01") == 30_000)
        #expect(spending.total(.retired, on: "2045-06-30") == 37_600)
        let later = Self.spending([PlanSpendingLine(id: "children", working: 4800, retired: 0, from: "2027-09-01")])
        #expect(later.total(.working, on: "2027-08-31") == 30_000)
        #expect(later.total(.working, on: "2027-09-01") == 34_800)
    }
}
