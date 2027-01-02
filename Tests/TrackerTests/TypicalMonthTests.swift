import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// The typical month a bank file shows (docs/UI.md, "After an import").
struct TypicalMonthTests {
    /// Pay on the 1st and spending on the 28th, from January.
    private func library(spent: [Decimal], firstDay: Int = 1) -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")])
        for (index, amount) in spent.enumerated() {
            let pay = CalendarDate(year: 2026, month: index + 1, day: index == 0 ? firstDay : 1)!
            library.upsert(BankLine(account: "conto", date: pay, id: BankLineID("in\(index)"),
                                    amount: 3000, statementClass: .income))
            library.upsert(BankLine(account: "conto", date: pay.startOfMonth.adding(days: 27),
                                    id: BankLineID("out\(index)"),
                                    amount: -amount, statementClass: .spending))
        }
        return library
    }

    private func typical(_ library: Library) -> TypicalMonth? {
        Valuator(library: library).typicalMonth(in: library)
    }

    @Test func itsTheMiddleMonth() throws {
        let month = try #require(typical(library(spent: [1900, 4500, 2100])))
        #expect(month.cameIn == 3000)
        #expect(month.spent == 2100)
        #expect(month.months == ["2026-01", "2026-02", "2026-03"])
    }

    @Test func aMonthTheFileStartsOrEndsWithinIsLeftOut() throws {
        var library = library(spent: [200, 2000, 2100], firstDay: 20)
        library.upsert(BankLine(account: "conto", date: "2026-04-08", id: "apr", amount: -50,
                                statementClass: .spending))
        #expect(typical(library)?.months == ["2026-02", "2026-03"])
    }

    @Test func theLastWholeMonthIsOver() {
        // March's lines reach its 28th, and April has only begun.
        var library = library(spent: [1900, 4500, 2100])
        #expect(library.lastWholeMonth(today: "2026-04-02") == "2026-03")
        // Within March it's February, even once its lines reach the end.
        #expect(library.lastWholeMonth(today: "2026-03-30") == "2026-02")
        library.upsert(BankLine(account: "conto", date: "2026-04-08", id: "apr", amount: -50,
                                statementClass: .spending))
        #expect(library.latestSpendingMonth(today: "2026-04-10") == "2026-04")
        #expect(library.lastWholeMonth(today: "2026-04-10") == "2026-03")
    }

    @Test func withoutAWholeMonthItsTheLatest() {
        var library = library(spent: [])
        #expect(library.lastWholeMonth(today: "2026-04-10") == "2026-04")
        library.upsert(BankLine(account: "conto", date: "2026-03-08", id: "mar", amount: -50,
                                statementClass: .spending))
        #expect(library.lastWholeMonth(today: "2026-04-10") == "2026-03")
    }

    @Test func aFewDaysSayNothing() {
        var library = library(spent: [])
        #expect(typical(library) == nil)
        library.upsert(BankLine(account: "conto", date: "2026-04-08", id: "apr", amount: -50,
                                statementClass: .spending))
        #expect(typical(library) == nil)
    }
}
