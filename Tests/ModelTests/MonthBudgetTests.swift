import Foundation
import Model
import Testing

/// The budget a closed month keeps (``MonthBudget``).
struct MonthBudgetTests {
    private static let november = MonthBudget(month: "2026-11", amounts: ["groceries": 520, "travel": 300],
                                              accounts: ["joint", "bank"])

    @Test func isWrittenWithTheAnswer() throws {
        let headline = Headline(date: "2026-12-02", budget: Self.november, engine: "1", planHash: "a")
        let json = try JSONValue(encoding: headline)
        #expect(json.objectValue?["budget"] == [
            "month": "2026-11", "amounts": ["groceries": "520", "travel": "300"], "accounts": ["bank", "joint"],
        ])
        #expect(try JSONDecoder().decode(Headline.self, from: JSONEncoder().encode(headline)) == headline)
        #expect(Self.november.total == 820)
        let byHand = #"{"month": "2026-11", "amounts": {"groceries": 520, "travel": 300}, "accounts": ["joint", "bank"]}"#
        #expect(try JSONDecoder().decode(MonthBudget.self, from: Data(byHand.utf8)) == Self.november)
    }

    /// An answer worked out again for the same check-in keeps the budget.
    @Test func anAnswerRecordedAgainKeepsIt() {
        var library = Library()
        library.record(Headline(date: "2026-12-02", budget: Self.november, engine: "1", planHash: "a"), for: "base")
        library.record(Headline(date: "2026-12-02", earliestAge: 55, engine: "2", planHash: "b"), for: "base")
        #expect(library.headlines(for: "base").map(\.earliestAge) == [55])
        #expect(library.closedBudget(for: "2026-11") == Self.november)
        #expect(library.closedBudget(for: "2026-12") == nil)
    }

    /// The latest check-in that closed the month counts, and the main
    /// plan's before another's.
    @Test func theMainPlansLatestCounts() {
        var library = Library()
        library.settings.mainPlan = "base"
        var other = Self.november
        other.amounts = ["groceries": 1]
        library.record(Headline(date: "2026-12-05", budget: other, engine: "1", planHash: "a"), for: "old")
        #expect(library.closedBudget(for: "2026-11") == other)
        library.record(Headline(date: "2026-11-30", budget: other, engine: "1", planHash: "a"), for: "base")
        library.record(Headline(date: "2026-12-02", budget: Self.november, engine: "1", planHash: "a"), for: "base")
        #expect(library.closedBudget(for: "2026-11") == Self.november)
    }
}
