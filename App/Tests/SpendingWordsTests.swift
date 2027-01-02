import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// What Spending says (UI.md, "Spending"), on the US example library.
@MainActor
struct SpendingWordsTests {
    private let words = SpendingWords(settings: LibrarySettings(), currency: "USD", locale: Locale(identifier: "en_US"),
                                    today: "2026-11-30")

    private func months(_ months: [YearMonth]) -> [SpendingMonth] {
        Valuator(library: PreviewLibrary.us).spendingMonths(months, in: PreviewLibrary.us)
    }

    @Test func theRowsAddUpToWhatTheMonthCost() throws {
        let month = try #require(months(["2026-11"]).first)
        let rows = SpendingRow.rows([month])
        #expect(!rows.isEmpty && rows.reduce(0) { $0 + $1.amount } == month.spent)
        let categories = rows.filter { $0.category != nil }.map(\.amount)
        #expect(categories == categories.sorted(by: >))
        // What has no category comes last.
        #expect(rows.dropLast().allSatisfy { $0.category != nil })
    }

    @Test func aYearsRowsAreAMonthOnAverage() {
        let months = months(["2026-10", "2026-11"])
        let spent = months.reduce(0) { $0 + $1.spent }
        let rows = SpendingRow.rows(months).reduce(0) { $0 + $1.amount }
        #expect(abs(rows - spent / 2) < Decimal(string: "0.01") ?? 0)
        #expect(SpendingRow.rows([]).isEmpty)
    }

    @Test func aBarIsAShareOfTheLargest() {
        #expect(SpendingRow(category: nil, amount: 50).share(of: 200) == 0.25)
        // More came back than was spent, and nothing at all.
        #expect(SpendingRow(category: nil, amount: -50).share(of: 200) == 0)
        #expect(SpendingRow(category: nil, amount: 0).share(of: 0) == 0)
        #expect(words.name(nil) == "No category yet")
    }

    @Test func whatAYearCost() {
        let year = SpendingYear(year: 2026, months: months(["2026-10", "2026-11"]))
        let spent = year.months.reduce(0) { $0 + $1.spent }
        #expect(words.spent(in: year)?.text == "\(words.amount(spent)) spent, \(words.amount(spent / 2)) a month")
        // The months before the first record don't count.
        let empty = months(["1999-01"])
        #expect(words.spent(in: SpendingYear(year: 1999, months: empty)) == nil)
    }

    @Test func whatWasPlanned() throws {
        let month = try #require(months(["2026-11"]).first)
        #expect(words.planned(nil, in: month).text == "in November")
        let more = month.spent + 100
        #expect(words.planned(more, in: month).text == "of \(words.amount(more)) planned for November")
        let less = month.spent - 100
        #expect(words.planned(less, in: month).text == "in November, \(words.amount(less)) was planned")
    }

    @Test func aMonthsName() {
        #expect(words.month("2026-11") == "November" && words.month("2025-11") == "November 2025")
        #expect(SpendingWords.letter("2026-11", locale: words.locale) == "N")
    }
}
