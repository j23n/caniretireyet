import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Where your money went (PROGRESS.md): the spending lines sorted into
/// categories, and the cash flow that splits *Your pay* into them. The
/// example library's current account has September's lines, sorted by hand.
struct CashFlowTests {
    @Test func theLinesOfTheValuesCountedAreSortedIntoTheirCategories() throws {
        let library = try Fixtures.exampleLibrary()
        let valuator = Valuator(library: library)
        let savings = try #require(valuator.savingsRate(overYearEndingOn: "2026-09-30"))
        let spending = valuator.categorySpending(in: library, of: savings)
        #expect(spending.entries.map(\.category) == [
            "children", "shopping", "transport", "groceries", "bills", "health", "eating-out",
        ])
        // The Esselunga line listed twice was removed: only the other two count.
        #expect(spending.amount(of: "groceries") == d("179.6"))
        #expect(spending.entries.first { $0.category == "groceries" }?.lines == 2)
        #expect(spending.amount(of: "home") == 0)
        #expect(spending.sorted == d("2554.65"))
        #expect(spending.lines(in: "groceries").map(\.line.date) == ["2026-09-19", "2026-09-05"])
        #expect(spending.unsortedLines.isEmpty)
        #expect(spending.unconverted.isEmpty)
        // Childcare is in Children & family, and so are the toys that part of what Amazon charged was for.
        #expect(spending.categories(in: "children").map(\.category) == ["childcare", "toys"])
        #expect(spending.amount(of: "toys") == 120 && spending.amount(of: "shopping") == d("459.8"))
        #expect(spending.lines(in: "toys").map(\.spent) == [120])
    }

    /// A line split over categories counts in each, and as one line in a
    /// group that has two of its parts.
    @Test func aSplitLineCountsInEachCategory() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        var line = BankLine(account: "conto", date: "2026-01-05", id: "a", amount: -60, statementClass: .spending)
        line.split(into: [.init(amount: -10, category: "bakery"), .init(amount: -30, category: "supermarket"),
                          .init(amount: -20, category: "clothes")])
        library.upsert(line)
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 1_000))
        library.upsert(Valuation(account: "conto", date: "2026-01-31", balance: 940, moneyIn: 0, moneyOut: 60))
        let spending = Valuator(library: library).categorySpending(in: library, from: "2026-01-01",
                                                                   through: "2026-01-31")
        #expect(spending.entries == [.init(category: "groceries", amount: 40, lines: 1),
                                     .init(category: "shopping", amount: 20, lines: 1)])
        #expect(spending.categories(in: "groceries").map(\.amount) == [30, 10])
        #expect(spending.lines(in: "groceries").map(\.spent) == [40])
    }

    /// A group counts its categories' lines and the lines that name only
    /// the group, and splits into both.
    @Test func aGroupAddsUpItsCategories() {
        func line(_ id: BankLineID, _ category: CategoryID, _ spent: Decimal) -> CategorySpending.Line {
            .init(line: BankLine(account: "conto", date: "2026-01-05", id: id, amount: -spent,
                                 statementClass: .spending, category: category), spent: spent)
        }
        let spending = CategorySpending(
            lines: [line("a", "bakery", 5), line("b", "supermarket", 40), line("c", "groceries", 10),
                    line("d", "rent", 50), line("e", "supermarket", -2)],
            groups: LibrarySettings().categoryGroups)
        #expect(spending.entries == [.init(category: "groceries", amount: 53, lines: 4),
                                     .init(category: "home", amount: 50, lines: 1)])
        #expect(spending.categories(in: "groceries") == [.init(category: "supermarket", amount: 38, lines: 2),
                                                         .init(category: "groceries", amount: 10, lines: 1),
                                                         .init(category: "bakery", amount: 5, lines: 1)])
        #expect(spending.amount(of: "groceries") == 53)
        #expect(spending.amount(of: "supermarket") == 38)
        #expect(spending.lines(in: "groceries").count == 4)
        #expect(spending.lines(in: "bakery").map(\.line.id) == ["a"])
        #expect(spending.sorted == 103)
    }

    @Test func linesOutsideTheValuesCountedArentCounted() throws {
        let library = try Fixtures.exampleLibrary()
        let valuator = Valuator(library: library)
        // August's value doesn't cover September's lines.
        #expect(valuator.categorySpending(in: library, from: "2026-08-01", through: "2026-08-31").isEmpty)
        // Nor does an account left out.
        #expect(valuator.categorySpending(in: library, from: "2026-09-01", through: "2026-09-30",
                                          accounts: ["conto-deposito"]).isEmpty)
    }

    @Test func refundsLowerTheirCategoryAndLinesWithoutOneAreNotSorted() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-01-31", balance: 1820, moneyIn: 1000, moneyOut: 180))
        library.save([
            BankLine(account: "conto", date: "2026-01-05", id: "a", amount: -100, statementClass: .spending,
                     category: "shopping"),
            BankLine(account: "conto", date: "2026-01-09", id: "b", amount: 30, statementClass: .spending,
                     category: "shopping"),
            BankLine(account: "conto", date: "2026-01-12", id: "c", amount: -110, statementClass: .spending),
            BankLine(account: "conto", date: "2026-01-20", id: "d", amount: 1000, statementClass: .income,
                     category: "shopping"),
        ])
        let valuator = Valuator(library: library)
        let spending = valuator.categorySpending(in: library, from: "2026-01-01", through: "2026-01-31")
        #expect(spending.entries == [CategorySpending.Entry(category: "shopping", amount: 70, lines: 2)])
        #expect(spending.unsortedLines.map(\.line.id) == ["c"])
    }

    /// Income lines, and a current account's interest; not a savings
    /// account's interest, a payment out or a removed line.
    @Test func theIncomeLinesSayWhoPaid() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "deposito", name: "Deposito", kind: .savings, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-01-31", balance: 1905, moneyIn: 1005, moneyOut: 100))
        library.upsert(Valuation(account: "deposito", date: "2025-12-31", balance: 500))
        library.upsert(Valuation(account: "deposito", date: "2026-01-31", balance: 502, moneyIn: 0, moneyOut: 0,
                                 interest: 2))
        library.upsert(BankLine(account: "conto", date: "2026-01-27", id: "a", amount: 1000, statementClass: .income))
        library.upsert(BankLine(account: "conto", date: "2026-01-31", id: "b", amount: 5, statementClass: .interest))
        library.upsert(BankLine(account: "conto", date: "2026-01-12", id: "c", amount: -100, statementClass: .spending))
        library.upsert(BankLine(account: "conto", date: "2026-01-27", id: "d", amount: 1000, statementClass: .income,
                                removed: true))
        library.upsert(BankLine(account: "deposito", date: "2026-01-31", id: "e", amount: 2, statementClass: .interest))
        let valuator = Valuator(library: library)
        let rate = try #require(valuator.savingsRate(from: "2026-01-01", through: "2026-01-31"))
        #expect(valuator.cashFlow(in: library, of: rate).incomeLines.map(\.line.id) == ["a", "b"])
        // 31 days: a month is a twelfth of 365.
        #expect(rate.perMonth(310) == d("304.17"))
    }

    @Test func theCashFlowSplitsYourPay() throws {
        let library = try Fixtures.exampleLibrary()
        let valuator = Valuator(library: library)
        let savings = try #require(valuator.savingsRate(overYearEndingOn: "2026-09-30"))
        let flow = valuator.cashFlow(in: library, of: savings)
        #expect(flow.pay == savings.pay)
        #expect(flow.spent == d("9568.95"))
        // 9,568.95 − 2,554.65 sorted.
        #expect(flow.notSorted == d("7014.3"))
        #expect(flow.canBeDrawn)
        #expect(flow.splitsSpending)
        // The current account's −2,030.4 and the savings account's 500.
        #expect(flow.savedByGroup == [
            CashFlow.GroupSaved(group: .cash, amount: d("-1530.4")),
            CashFlow.GroupSaved(group: .investments, amount: d("211.45")),
            CashFlow.GroupSaved(group: .pension, amount: 1325),
            CashFlow.GroupSaved(group: .debts, amount: 1950),
        ])
        #expect(flow.savedByGroup.reduce(Decimal(0)) { $0 + $1.amount } == savings.saved)
        // The cash accounts took out more than they kept: saved isn't split.
        #expect(!flow.splitsSaved)
    }

    @Test func aFlowWithMoreSavedThanCameInCantBeDrawn() {
        let pay = WhatMoved.Pay(moneyIn: 1000, pension: 0, tax: 0, saved: 1500)
        let flow = CashFlow(pay: pay, categories: CategorySpending(lines: []), savedByGroup: [])
        #expect(flow.spent == -500)
        #expect(!flow.canBeDrawn)
        #expect(!flow.splitsSpending)
    }

    @Test func moreSortedThanSpentDoesntSplitSpending() {
        let pay = WhatMoved.Pay(moneyIn: 1000, pension: 0, tax: 0, saved: 950)
        let line = BankLine(account: "conto", date: "2026-01-05", id: "a", amount: -80, statementClass: .spending,
                            category: "shopping")
        let flow = CashFlow(pay: pay, categories: CategorySpending(lines: [.init(line: line, spent: 80)]),
                            savedByGroup: [])
        #expect(flow.notSorted == -30)
        #expect(flow.canBeDrawn)
        #expect(!flow.splitsSpending)
    }

    /// The US example library, for the app's US screenshots, records a
    /// year of the checking account's statements, sorted into categories:
    /// its cash flow can be drawn, and its spending splits.
    @Test func theUSExampleLibrarysYearSplitsIntoCategories() throws {
        let library = try Fixtures.usExampleLibrary()
        let valuator = Valuator(library: library)
        let savings = try #require(valuator.savingsRate(overYearEndingOn: "2026-09-30"))
        let flow = valuator.cashFlow(in: library, of: savings)
        #expect(flow.canBeDrawn)
        #expect(flow.splitsSpending)
        #expect(flow.pay.tax == 2400)
        #expect(flow.categories.entries.first?.category == "home")
        #expect(flow.categories.entries.count == 8)
        #expect(flow.notSorted > 0)
    }
}
