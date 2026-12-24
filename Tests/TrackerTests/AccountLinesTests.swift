import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// An account's bank lines and its months, in a made-up household.
struct AccountLinesTests {
    private static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "deposito", name: "Deposito", kind: .savings, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
            Account(id: "vecchio", name: "Vecchio", kind: .cash, currency: .eur, opened: "2020-01-01",
                    closed: "2026-10-15"),
        ])
        for (account, date, id, amount, kind, other, removed): (AccountID, CalendarDate, BankLineID, Decimal,
                                                                StatementClass, AccountID?, Bool?) in [
            ("conto", "2025-12-20", "old", -30, .spending, nil, nil),
            ("conto", "2026-11-02", "mortgage", -780, .transfer, "mutuo", nil),
            ("conto", "2026-11-03", "twice", -780, .transfer, "mutuo", true),
            ("conto", "2026-11-27", "pay", 3_000, .income, nil, nil),
            ("deposito", "2026-11-05", "saved", 500, .transfer, "conto", nil),
            ("deposito", "2026-11-30", "interest", 12, .interest, nil, nil),
        ] {
            library.upsert(BankLine(account: account, date: date, id: id, amount: amount, statementClass: kind,
                                    otherAccount: other, removed: removed, confirmed: true))
        }
        for (account, date, balance): (AccountID, CalendarDate, Decimal) in [
            ("conto", "2026-08-31", 1_000), ("conto", "2026-10-31", 1_500), ("conto", "2026-11-20", 1_700),
            ("vecchio", "2026-08-31", 90),
        ] {
            library.upsert(Valuation(account: account, date: date, balance: balance))
        }
        return library
    }

    @Test func itsLinesAsTheirMonthsCountThem() {
        let library = Self.library(), valuator = Valuator(library: library)
        let lines = valuator.lines(of: "conto", in: library)
        #expect(lines.map(\.line.id) == ["pay", "mortgage", "old"])
        // A payment to the mortgage is spent, which its class doesn't say.
        #expect(lines.map(\.kind) == [.cameIn, .spent("rent"), .spent(nil)])
        #expect(lines.map(\.spent) == [0, 780, 30])
        #expect(valuator.lines(of: "conto", latest: 2, in: library) == Array(lines.prefix(2)))
        #expect(valuator.lines(of: "mutuo", in: library).isEmpty)
    }

    /// Lines of an account off budget say what they are, and spend nothing.
    @Test func linesNoMonthCounts() {
        let library = Self.library()
        let lines = Valuator(library: library).lines(of: "deposito", in: library)
        #expect(lines.map(\.kind) == [.cameIn, .moved("conto")] && lines.allSatisfy { $0.spent == 0 })
    }

    @Test func itsMonths() {
        let valuator = Valuator(library: Self.library())
        #expect(valuator.monthValues(of: "conto", through: "2026-11-25", count: 12) == [
            MonthValue(month: "2026-08", value: 1_000), MonthValue(month: "2026-09", value: 1_000),
            MonthValue(month: "2026-10", value: 1_500), MonthValue(month: "2026-11", value: 1_700),
        ])
        #expect(valuator.monthValues(of: "conto", through: "2026-11-25", count: 2).map(\.month)
            == ["2026-10", "2026-11"])
        #expect(valuator.monthValues(of: "conto", through: "2026-07-31", count: 12).isEmpty)
        #expect(valuator.monthValues(of: "mutuo", through: "2026-11-25", count: 12).isEmpty)
    }

    @Test func howMuchItChanged() {
        let valuator = Valuator(library: Self.library())
        #expect(valuator.change(of: "conto", since: "2026-10", on: "2026-11-25") == 200)
        #expect(valuator.change(of: "conto", since: "2026-07", on: "2026-11-25") == nil)
        #expect(valuator.change(of: "conto", since: "2026-11", on: "2026-11-25") == nil)
        #expect(valuator.change(of: "vecchio", since: "2026-10", on: "2026-11-25") == nil)
        #expect(valuator.change(of: "mutuo", since: "2026-10", on: "2026-11-25") == nil)
    }
}
