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

    /// The editor says what a move counts as before it's saved, and its month counts it so.
    @Test func whatAMoveCountsAs() {
        for (kind, effect, spent, moved, tax): (AccountKind, MoveEffect, Decimal, Decimal, Decimal) in [
            (.wallet, .neither, 0, 0, 0), (.savings, .saved, 0, 100, 0), (.brokerage, .saved, 0, 100, 0),
            (.loan, .spent, 100, 0, 0), (.creditCard, .paidCard, 100, 0, 0), (.taxPot, .tax, 0, 0, 100),
        ] {
            var library = Self.library()
            library.months = [:]
            library.accounts["other"] = Account(id: "other", name: "Other", kind: kind, currency: .eur,
                                                opened: "2026-12-01")
            var line = BankLine(account: "conto", date: "2026-11-05", id: "move", amount: -100,
                                statementClass: .transfer, otherAccount: "other", confirmed: true)
            library.upsert(line)
            let month = Valuator(library: library).spendingMonth("2026-11", in: library)
            #expect(library.effect(ofMoving: line, to: "other") == effect)
            #expect(month.spent == spent && month.tax == tax, "\(kind)")
            #expect(month.moves.reduce(0) { $0 + $1.amount } == moved, "\(kind)")
            line.amount = 100
            #expect(library.effect(ofMoving: line, to: "other") == .neither)
        }
        let library = Self.library()
        #expect(library.lines(for: "conto").allSatisfy { library.effect(ofMoving: $0, to: nil) == .neither })
    }

    /// The latest of every account together, each as its own month counts it.
    @Test func theLinesOfEveryAccount() {
        let library = Self.library(), valuator = Valuator(library: library)
        let lines = valuator.lines(in: library)
        #expect(lines.map(\.line.id) == ["interest", "pay", "saved", "mortgage", "old"])
        #expect(lines.map(\.spent) == [0, 0, 0, 780, 30])
        #expect(valuator.lines(latest: 2, in: library) == Array(lines.prefix(2)))
    }

    /// Lines of an account that isn't a spending account say what they are, and spend nothing.
    @Test func linesNoMonthCounts() {
        let library = Self.library()
        let lines = Valuator(library: library).lines(of: "deposito", in: library)
        #expect(lines.map(\.kind) == [.cameIn, .moved("conto")] && lines.allSatisfy { $0.spent == 0 })
    }
}
