import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Net worth as its parts (UI.md, "The Accounts screen"), in a made-up
/// household with a home, its mortgage, a card and a car loan.
struct WhatYouHaveTests {
    private static let kinds: [(AccountID, AccountKind)] = [
        ("casa", .property), ("mutuo", .mortgage), ("conto", .cash), ("carta", .creditCard), ("auto", .belongings),
        ("prestito", .loan), ("fondo", .pensionFund),
    ]

    private static func library(_ values: [(AccountID, CalendarDate, Decimal)]) -> Library {
        var library = Library(accounts: kinds.map {
            Account(id: $0.0, name: $0.0.rawValue, kind: $0.1, currency: .eur, opened: "2020-01-01")
        })
        for (account, date, balance) in values {
            library.upsert(Valuation(account: account, date: date, balance: balance))
        }
        return library
    }

    private static let values: [(AccountID, CalendarDate, Decimal)] = [
        ("casa", "2025-12-31", 300_000), ("mutuo", "2025-12-31", -150_000), ("conto", "2025-12-31", 5_000),
        ("carta", "2025-12-31", -400), ("auto", "2025-12-31", 9_000), ("prestito", "2025-12-31", -6_000),
        ("mutuo", "2026-10-31", -141_000), ("conto", "2026-10-31", 12_000), ("prestito", "2026-10-31", -5_000),
    ]

    @Test func partsAndWhatsOwedAddUpToNetWorth() {
        let valuator = Valuator(library: Self.library(Self.values))
        let have = valuator.whatYouHave(on: "2025-12-31")
        #expect(have.parts == [.home: 150_000, .cash: 4_600, .belongings: 9_000, .pension: 0])
        #expect(have.owed == 6_000 && have.homeHasMortgage)
        #expect(have.total == valuator.total(on: "2025-12-31", in: .netWorth).total)
    }

    /// Without a property, a mortgage is a debt like any other.
    @Test func aMortgageWithoutAHome() {
        var library = Self.library(Self.values)
        library.accounts["casa"] = nil
        let have = Valuator(library: library).whatYouHave(on: "2025-12-31")
        #expect(have.parts[.home] == nil && have.owed == 156_000 && !have.homeHasMortgage)
    }

    @Test func theMonthBefore() {
        let valuator = Valuator(library: Self.library(Self.values))
        #expect(valuator.monthBefore(asOf: "2026-11-20") == "2026-09")
        #expect(valuator.monthBefore(asOf: "2026-01-20") == nil)
        let early = Self.library(Self.values + [("conto", "2026-12-02", 12_500)])
        #expect(Valuator(library: early).monthBefore(asOf: "2026-12-20") == "2026-10")
    }

    @Test func aYearsGrowth() throws {
        let valuator = Valuator(library: Self.library(Self.values))
        let growth = try #require(valuator.growthThisYear(asOf: "2026-10-31"))
        #expect(growth.from == "2025-12-31" && growth.loansPaid == 10_000)
        #expect(growth.saved == 7_000 && growth.markets == 0 && growth.other == 0)
        #expect(valuator.growthThisYear(asOf: "2025-12-31") == nil)
        let library = try Fixtures.exampleLibrary()
        let example = Valuator(library: library)
        let exampleGrowth = try #require(example.growthThisYear(asOf: "2026-10-31"))
        let change = try #require(example.changeThisYear(asOf: "2026-10-31"))
        #expect(abs(exampleGrowth.total - change.total.change) < 1)
    }

    /// A month in which 200 of the 1,250 put aside went into a pension fund,
    /// which markets then moved, and 450 more paid off the mortgage.
    @Test func aMonthsGrowth() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "fondo", name: "Fondo", kind: .pensionFund, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
        ])
        for (account, date, balance): (AccountID, CalendarDate, Decimal) in [
            ("conto", "2026-09-30", 5_000), ("fondo", "2026-09-30", 40_000), ("mutuo", "2026-09-30", -90_000),
            ("conto", "2026-10-31", 6_050), ("mutuo", "2026-10-31", -89_550),
        ] { library.upsert(Valuation(account: account, date: date, balance: balance)) }
        library.upsert(Valuation(account: "fondo", date: "2026-10-31", balance: 40_300, saved: 200))
        let valuator = Valuator(library: library)
        let growth = try #require(valuator.growthSinceCheckIn(before: "2026-10-31"))
        #expect(growth.from == "2026-09-30" && growth.loansPaid == 450)
        #expect(growth.saved == 1_250 && growth.intoPension == 200)
        #expect(growth.markets == 100 && growth.other == 0 && growth.total == 1_800)
        #expect(valuator.growthSinceCheckIn(before: "2026-09-30") == nil)
    }

    /// A loan in dollars, paid off while a dollar was a euro and valued at
    /// the end at half a euro: what was paid counts at the rate it was paid at.
    @Test func aLoanInAnotherCurrency() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "loan", name: "Loan", kind: .loan, currency: "USD", opened: "2020-01-01"),
        ])
        for (date, cash, loan): (CalendarDate, Decimal, Decimal) in [
            ("2025-12-31", 5_000, -6_000), ("2026-06-30", 4_000, -5_000), ("2026-10-31", 4_000, -5_000),
        ] {
            library.upsert(Valuation(account: "conto", date: date, balance: cash))
            library.upsert(Valuation(account: "loan", date: date, balance: loan))
        }
        for (date, rate): (CalendarDate, Decimal) in [("2025-12-31", 1), ("2026-06-30", 1), ("2026-10-31", 2)] {
            library.upsert(FXRecord(base: .eur, quote: "USD", date: date, rate: rate))
        }
        let growth = try #require(Valuator(library: library).growthThisYear(asOf: "2026-10-31"))
        #expect(growth.loansPaid == 1_000 && growth.saved == -1_000)
        #expect(growth.total == 2_500)
    }

    @Test func overTheYears() {
        let valuator = Valuator(library: Self.library([("conto", "2015-01-31", 100), ("conto", "2026-10-31", 200)]))
        let had = valuator.whatYouHad(through: "2026-11-20")
        #expect(had.first?.date == "2016-11-30" && had.last?.date == "2026-11-20")
        #expect(had.count == 42 && had.last?.total == 200)
        #expect(valuator.whatYouHad(years: 1, through: "2026-10-31").count == 13)
        #expect(Valuator(library: Library()).whatYouHad(through: "2026-10-31").isEmpty)
    }
}
