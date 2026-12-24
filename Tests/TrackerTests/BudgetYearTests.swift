import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// A year of budget months, and a month against its budget (PROGRESS.md,
/// "The budget month").
struct BudgetYearTests {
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

    private static func month(_ month: YearMonth) -> BudgetMonth {
        Valuator(library: library).budgetMonth(month, in: library)
    }

    private static let year = BudgetYear(year: 2026, months: [month("2026-02"), month("2026-01")])

    @Test func aYearAddsItsMonthsUp() {
        let year = Self.year
        #expect(year.months.map(\.month) == ["2026-01", "2026-02"])
        #expect(year.cameIn == 4_000)
        #expect(year.wentOut == 1_375)
        #expect(year.kept == 2_625)
        #expect(year.keptShare == d("0.65625"))
        #expect(year.notSorted == 60)
        #expect(!year.isEmpty)
        #expect(BudgetYear(year: 2025, months: [Self.month("2025-12")]).isEmpty)
        #expect(BudgetYear(year: 2025, months: []).keptShare == nil)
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

    @Test func aMonthAgainstItsBudget() {
        let budget = MonthBudget(month: "2026-01", amounts: ["groceries": 120, "travel": 300, "home": 0], rest: 200,
                                 accounts: [])
        let uses = Self.month("2026-01").uses(of: budget)
        #expect(uses.groups.map(\.category) == ["groceries", "travel"])
        #expect(uses.groups.map(\.use) == [BudgetUse(spent: 100, budget: 120), BudgetUse(spent: 0, budget: 300)])
        // Coffee's 40, and 60 not sorted.
        #expect(uses.rest == BudgetUse(spent: 100, budget: 200))
        #expect(uses.restGroups == ["eating-out"])
    }

    @Test func withoutARestThereIsNone() {
        let all = MonthBudget(month: "2026-02", amounts: ["groceries": 400, "travel": 10, "home": 800], accounts: [])
        let uses = Self.month("2026-02").uses(of: all)
        #expect(uses.rest == nil && uses.restGroups.isEmpty)
        #expect(uses.groups.map(\.category) == ["home", "groceries", "travel"])
    }

    @Test func aGroupsCategoriesAgainstTheirParts() {
        var library = Self.library
        library.upsert(Self.line("2026-01-12", "g", -10, "eating-out"))
        let month = Valuator(library: library).budgetMonth("2026-01", in: library)
        let uses = month.uses(in: "eating-out", of: ["coffee": 30, "restaurants": 90, "bars": 0])
        #expect(uses.map(\.category) == ["coffee", "eating-out", "restaurants"])
        #expect(uses.map(\.use) == [BudgetUse(spent: 40, budget: 30), BudgetUse(spent: 10, budget: 0),
                                    BudgetUse(spent: 0, budget: 90)])
        #expect(month.uses(in: "travel", of: [:]).isEmpty)
    }

    @Test func theMonthsToGoTo() {
        #expect(Self.library.budgetMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        #expect(Library().budgetMonths(today: "2026-11-20") == "2026-11"..."2026-11")
        // Records of an account off budget don't give the budget more months.
        var library = Self.library
        library.accounts["fund"] = Account(id: "fund", name: "Fund", kind: .brokerage, currency: .eur,
                                           opened: "2018-01-01")
        library.upsert(Valuation(account: "fund", date: "2018-01-31", cash: 100))
        #expect(library.budgetMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        // Nor do those of one that records trades, which no month counts.
        library.accounts["cash"] = Account(id: "cash", name: "Cash", kind: .cash, currency: .eur,
                                           opened: "2018-01-01", valuation: .trades)
        library.upsert(Valuation(account: "cash", date: "2018-01-31", cash: 100))
        #expect(library.budgetMonths(today: "2026-11-20") == "2026-01"..."2026-02")
        library.upsert(Valuation(account: "conto", date: "2025-11-30", balance: 100))
        #expect(library.budgetMonths(today: "2026-11-20") == "2025-11"..."2026-02")
    }

    /// Reading the records once counts each month as on its own.
    @Test func monthsTogetherAreTheMonthsAlone() throws {
        for library in [Self.library, try Fixtures.exampleLibrary()] {
            let valuator = Valuator(library: library)
            let months = (1...12).compactMap { YearMonth(year: 2026, month: $0) }
            #expect(valuator.budgetMonths(months, in: library) == months.map { valuator.budgetMonth($0, in: library) })
        }
    }
}
