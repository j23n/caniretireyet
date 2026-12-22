import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// So far's cash flow over its periods, who paid, and a category's page
/// (UI.md, "Where your money went"). A made-up current account: pay of
/// 1,000 a month from November 2025 to March 2026, and groceries every month.
struct CashFlowDataTests {
    private static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        let ends: [CalendarDate] = ["2025-11-30", "2025-12-31", "2026-01-31", "2026-02-28", "2026-03-31"]
        library.upsert(Valuation(account: "conto", date: "2025-10-31", balance: 1000))
        for (index, end) in ends.enumerated() {
            let spent = Decimal(100 * (index + 1))
            library.upsert(Valuation(account: "conto", date: end, balance: 1000, moneyIn: 1000, moneyOut: 1000))
            library.upsert(BankLine(account: "conto", date: end, id: "pay", amount: 900, text: "Stipendio ACME",
                                    statementClass: .income))
            library.upsert(BankLine(account: "conto", date: end, id: "shop", amount: -spent,
                                    text: index == 4 ? "LIDL Milano 12" : "Esselunga Milano 34",
                                    statementClass: .spending, category: "groceries"))
            library.upsert(BankLine(account: "conto", date: end, id: "cash", amount: -50, text: "Prelievo",
                                    statementClass: .spending))
        }
        return library
    }

    private static func options() throws -> [CashFlowOption] {
        let library = library()
        let valuator = Valuator(library: library)
        let rate = try #require(valuator.savingsRate(from: "2026-01-01", through: "2026-03-31"))
        return CashFlowOption.options(year: 2026, rate: rate, end: "2026-03-31", isLatest: true, library: library,
                                      valuator: valuator)
    }

    @Test func aYearOffersItsLatestMonthAndTwelveMonths() throws {
        let options = try Self.options()
        let march = try #require(YearMonth(year: 2026, month: 3))
        #expect(options.map(\.period) == [.year(2026), .month(march), .lastTwelveMonths])
        #expect(options.map { $0.flow.categories.amount(of: "groceries") } == [1200, 500, 1500])
        #expect(options.map(\.months.count) == [12, 1, 12])
        #expect(options[2].months.last == march)
        #expect(options[1].aMonth(500) == 500)
    }

    @Test func aPastYearHasNoTwelveMonths() throws {
        let library = Self.library()
        let valuator = Valuator(library: library)
        let rate = try #require(valuator.savingsRate(from: "2025-01-01", through: "2025-12-31"))
        let options = CashFlowOption.options(year: 2025, rate: rate, end: "2025-12-31", isLatest: false,
                                             library: library, valuator: valuator)
        #expect(options.count == 2)
    }

    /// The lines name 900 of the 1,000 a month that came in; the rest is
    /// other income.
    @Test func theIncomeLinesNameTheirSource() throws {
        let year = try #require(try Self.options().first)
        let sources = try #require(IncomeSource.sources(year.flow))
        #expect(sources.named == [IncomeSource(name: "Stipendio ACME", amount: 2700)])
        #expect(sources.rest == 300)
        let chart = try #require(CashFlowLayout(year.flow))
        #expect(chart.nodes(in: 0).map(\.role) == [.income("Stipendio ACME"), .otherIncome])
        #expect(chart.nodes(in: 1).map(\.role) == [.cameIn])

        var short = year.flow
        short.pay = WhatMoved.Pay(moneyIn: 100, pension: 0, tax: 0, saved: 0)
        #expect(IncomeSource.sources(short) == nil)
    }

    @Test func aCategorysPageComparesWithTheYearBefore() throws {
        let library = Self.library()
        let before = CashFlowOption.yearBefore(2026, library: library, valuator: Valuator(library: library))
        let options = try Self.options()
        let page = CategoryDetail("groceries", option: options[0], before: before)
        #expect(page.total == 1200)
        // 90 days: 1,200 × 365 ÷ 1,080.
        #expect(page.aMonth == Decimal(string: "405.56"))
        // 300 over the 61 days recorded in 2025.
        #expect(page.aMonthBefore == Decimal(string: "149.59"))
        #expect(page.share == Decimal(1200) / Decimal(3000))
        #expect(page.places == [NamedLines(name: "Esselunga Milano", amount: 700, lines: 2),
                                NamedLines(name: "LIDL Milano", amount: 500, lines: 1)])
        #expect(page.otherPlaces == nil)
        #expect(CategoryDetail("groceries", option: options[1], before: before).aMonthBefore == nil)

        let notSorted = CategoryDetail(nil, option: options[0], before: before)
        #expect(notSorted.total == 1800)
        #expect(notSorted.lines.count == 3)
    }

    /// A line of late December that January's value counts is in January.
    @Test func aLineIsInTheMonthOfTheValueThatCountsIt() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2025-12-15", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-01-15", balance: 960, moneyIn: 0, moneyOut: 40))
        library.upsert(BankLine(account: "conto", date: "2025-12-20", id: "a", amount: -40, statementClass: .spending,
                                category: "groceries"))
        let spending = Valuator(library: library)
            .categorySpending(in: library, from: "2026-01-01", through: "2026-12-31")
        let january = try #require(YearMonth(year: 2026, month: 1))
        #expect(CategoryLinesByMonth.months(spending.lines).map(\.month) == [january])
    }

    @Test func onlyTheLargestPlacesAreNamed() {
        let groups = NamedLines.grouped([("Coop", 5), ("coop", 10), ("", 3), ("Lidl", 20)])
        #expect(groups == [NamedLines(name: "Lidl", amount: 20, lines: 1), NamedLines(name: "Coop", amount: 15, lines: 2),
                           NamedLines(name: "No text", amount: 3, lines: 1)])
    }
}
