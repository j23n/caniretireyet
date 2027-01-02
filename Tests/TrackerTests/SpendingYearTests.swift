import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// A year of months (PROGRESS.md, "A month of spending").
struct SpendingYearTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal,
                             _ category: CategoryID? = nil) -> BankLine {
        BankLine(account: "conto", date: date, id: id, amount: amount,
                 statementClass: amount > 0 && category == nil ? .income : .spending, category: category)
    }

    private static let library: Library = {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        let lines = [
            line("2026-01-05", "pay1", 3_000), line("2026-01-10", "a", -100, "groceries"),
            line("2026-01-11", "b", -40, "coffee"), line("2026-01-20", "c", -60),
            line("2026-02-05", "pay2", 1_000), line("2026-02-10", "d", -400, "groceries"),
            line("2026-02-12", "e", 25, "travel"), line("2026-02-14", "f", -800, "home"),
        ]
        lines.forEach { library.upsert($0) }
        return library
    }()

    private static func month(_ month: YearMonth) -> SpendingMonth {
        Valuator(library: library).spendingMonth(month, in: library)
    }

    private static let year = SpendingYear(year: 2026, months: [month("2026-02"), month("2026-01")])

    @Test func aYearAddsItsMonthsUp() {
        let year = Self.year
        #expect(year.months.map(\.month) == ["2026-01", "2026-02"])
        #expect(year.cameIn == 4_000)
        #expect(year.wentOut == 1_375)
        #expect(year.kept == 2_625)
        #expect(year.notSorted == 60)
        #expect(!year.isEmpty)
        #expect(SpendingYear(year: 2025, months: [Self.month("2025-12")]).isEmpty)
    }

    @Test func eachGroupIsARow() {
        let rows = Self.year.rows
        #expect(rows.map(\.group) == ["home", "groceries", "eating-out", "travel"])
        #expect(rows.map(\.total) == [800, 500, 40, -25])
        #expect(rows[1].amounts == [100, 400])
        #expect(rows[1].shares == [0.25, 1])
        // More came back than was spent.
        #expect(rows[3].shares == [0, 0])
    }

    @Test func theMonthsToGoTo() {
        #expect(Self.library.spendingMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        #expect(Library().spendingMonths(today: "2026-11-20") == "2026-11"..."2026-11")
        // Records of an account that isn't a spending account don't give it more months.
        var library = Self.library
        library.accounts["fund"] = Account(id: "fund", name: "Fund", kind: .brokerage, currency: .eur,
                                           opened: "2018-01-01")
        library.upsert(Valuation(account: "fund", date: "2018-01-31", cash: 100))
        #expect(library.spendingMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        // Nor do those of one that records trades, which no month counts.
        library.accounts["cash"] = Account(id: "cash", name: "Cash", kind: .cash, currency: .eur,
                                           opened: "2018-01-01", valuation: .trades)
        library.upsert(Valuation(account: "cash", date: "2018-01-31", cash: 100))
        #expect(library.spendingMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        library.upsert(Valuation(account: "conto", date: "2025-11-30", balance: 100))
        #expect(library.spendingMonths(today: "2026-11-20") == "2025-11"..."2026-02")
    }

    /// Reading the records once counts each month as on its own.
    @Test func monthsTogetherAreTheMonthsAlone() throws {
        for library in [Self.library, try Fixtures.exampleLibrary()] {
            let valuator = Valuator(library: library)
            let months = (1...12).compactMap { YearMonth(year: 2026, month: $0) }
            #expect(valuator.spendingMonths(months, in: library) == months.map { valuator.spendingMonth($0, in: library) })
        }
    }
}
