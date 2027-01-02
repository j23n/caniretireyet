import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Your months (IMPORT.md, "Your months"): each cash or savings account's
/// money in and out up to each check-in, and where it stands. A made-up
/// current account with lines in January, a savings account with typed
/// totals, and February still to come.
struct MoneyMonthsTests {
    static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ statementClass: StatementClass,
                     confirmed: Bool = true) -> BankLine {
        BankLine(account: "conto", date: date, id: id, amount: amount, statementClass: statementClass,
                 confirmed: confirmed ? true : nil)
    }

    static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "risparmio", name: "Risparmio", kind: .savings, currency: .eur, opened: "2020-01-01"),
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 1000))
        library.upsert(Valuation(account: "risparmio", date: "2025-12-31", balance: 5000))
        library.upsert(Valuation(account: "conto", date: "2026-01-31", balance: 1600, moneyIn: 3000,
                                 moneyOut: 900))
        library.upsert(Valuation(account: "risparmio", date: "2026-01-31", balance: 6500, moneyIn: 0,
                                 moneyOut: 0))
        library.upsert(Valuation(account: "broker", date: "2026-01-15", balance: 20000))
        for line in [
            line("2026-01-05", "rent", -900, .spending),
            line("2026-01-15", "save", -1500, .transfer),
            line("2026-01-27", "pay", 3000, .income, confirmed: false),
            line("2026-02-03", "shop", -40, .spending, confirmed: false),
        ] {
            library.upsert(line)
        }
        return library
    }

    @Test func eachCheckInHasEveryCashAccountsMonth() throws {
        let months = Self.library().moneyMonths(next: "2026-02-28")
        // The brokerage's own value isn't a check-in of these accounts.
        #expect(months.map(\.through) == ["2026-02-28", "2026-01-31", "2025-12-31"])
        #expect(months.map(\.isCheckedIn) == [false, true, true])

        let january = months[1]
        #expect(january.from == "2025-12-31")
        #expect(january.accounts.map(\.account) == ["conto", "risparmio"])
        let conto = january.accounts[0]
        #expect(conto.opening == 1000)
        #expect(conto.closing == 1600)
        #expect(conto.lines.count == 3)
        #expect(conto.status == .toCheck(1))
        #expect(january.accounts[1].status == .typed)
        #expect(january.toDo.map(\.account) == ["conto"])

        // February's lines wait for the bank's balance; savings has nothing yet.
        let february = months[0]
        #expect(february.accounts[0].status == .needsBalance)
        #expect(february.accounts[0].opening == 1600)
        #expect(february.accounts[1].status == .notDone)
        #expect(!AccountMonth.Status.needsBalance.isDone)

        // The first values have nothing before them.
        #expect(months[2].accounts.map(\.status) == [.balanceOnly, .balanceOnly])
    }

    /// Sort's "The same for the others" counts a month's own days: after the
    /// value before, or from the first line's calendar month.
    @Test func aMonthsDaysStartAfterTheValueBeforeOrWithItsFirstLinesMonth() throws {
        var library = Self.library()
        let january = try #require(library.accountMonth(of: "conto", through: "2026-01-31"))
        #expect(january.startsAfter == "2025-12-31")
        // A value in the middle of a month starts the next one there.
        library.upsert(Valuation(account: "conto", date: "2026-01-10", balance: 100))
        #expect(library.accountMonth(of: "conto", through: "2026-01-31")?.startsAfter == "2026-01-10")

        library.accounts["new"] = Account(id: "new", name: "New", kind: .cash, currency: .eur, opened: "2026-01-01")
        for (date, id) in [("2026-01-05", "first"), ("2026-02-10", "second"), ("2026-02-20", "later")]
            as [(CalendarDate, BankLineID)] {
            library.upsert(BankLine(account: "new", date: date, id: id, amount: -10, statementClass: .spending))
        }
        let first = try #require(library.accountMonth(of: "new", through: "2026-02-14"))
        #expect(first.from == nil)
        #expect(first.startsAfter == "2025-12-31")
        #expect(first.through == "2026-02-14")
        #expect(first.lines.map(\.id) == ["first", "second"])
    }

    @Test func aMonthOffByALineSaysByHowMuch() throws {
        var library = Self.library()
        library.upsert(Self.line("2026-01-20", "fee", d("-35.05"), .spending))
        let conto = try #require(library.accountMonth(of: "conto", through: "2026-01-31"))
        #expect(conto.status == .off(d("35.05")))
    }

    @Test func confirmingTheLastLineChecksTheMonth() throws {
        var library = Self.library()
        var pay = try #require(library.line(BankLineKey(account: "conto", date: "2026-01-27", id: "pay")))
        pay.confirmed = true
        library.save([pay])
        let conto = try #require(library.accountMonth(of: "conto", through: "2026-01-31"))
        #expect(conto.status == .checked)
        #expect(conto.status.isDone)
    }

    @Test func aLimitKeepsTheNewestMonths() {
        let library = Self.library()
        let all = library.moneyMonths(next: "2026-02-28")
        #expect(library.moneyMonths(next: "2026-02-28", limit: 2) == Array(all.prefix(2)))
        #expect(library.moneyMonths(next: "2026-02-28", limit: 9) == all)
    }

    /// A value between two check-ins splits the account's month in two.
    @Test func theLinesBeforeAnUpdateStayInTheirPart() throws {
        var library = Self.library()
        library.upsert(Valuation(account: "risparmio", date: "2026-02-18", balance: 6480, betweenCheckIns: true))
        for (date, id) in [("2026-02-10", "early"), ("2026-02-20", "late")] as [(CalendarDate, BankLineID)] {
            library.upsert(BankLine(account: "risparmio", date: date, id: id, amount: -10, text: "Made up",
                                    statementClass: .spending))
        }
        let month = try #require(library.moneyMonths(next: "2026-02-28").first)
        let parts = month.parts.filter { $0.account == "risparmio" }
        #expect(parts.map(\.through) == ["2026-02-18", "2026-02-28"])
        #expect(parts.map { $0.lines.map(\.id) } == [["early"], ["late"]])
        #expect(month.accounts.count { $0.account == "risparmio" } == 1)
        // Without lines before it, the value adds no part.
        library.removeLineRecord(BankLineKey(account: "risparmio", date: "2026-02-10", id: "early"))
        #expect(library.moneyMonths(next: "2026-02-28").first?.earlierParts.isEmpty == true)
    }

    /// Lines before an account's first value can't be checked against a
    /// balance: the month is done once they're all confirmed.
    @Test func theFirstMonthIsDoneOnceItsLinesAreChecked() throws {
        var library = Self.library()
        library.accounts["nuovo"] = Account(id: "nuovo", name: "Nuovo", kind: .cash, currency: .eur,
                                            opened: "2026-01-01")
        library.upsert(Valuation(account: "nuovo", date: "2026-01-31", balance: 200))
        var shop = BankLine(account: "nuovo", date: "2026-01-10", id: "shop", amount: -50,
                            statementClass: .spending)
        library.upsert(shop)
        let month = try #require(library.accountMonth(of: "nuovo", through: "2026-01-31"))
        #expect(month.status == .firstMonth(1))
        #expect(!month.status.isDone)

        shop.confirmed = true
        library.upsert(shop)
        #expect(library.accountMonth(of: "nuovo", through: "2026-01-31")?.status == .firstMonth(0))
        #expect(library.accountMonth(of: "nuovo", through: "2026-01-31")?.status.isDone == true)
    }

    /// The check-ins with months are the days with a value of
    /// a cash or savings account or a tax pot; a value of another account
    /// alone, or of a trades account, isn't one.
    @Test func moneyCheckInsAreTheDaysWithAValueOfAnAccountWithMonths() {
        var library = Library(settings: LibrarySettings(baseCurrency: .eur))
        let accounts = [
            Account(id: "bank", name: "Bank", kind: .cash, currency: .eur, opened: "2026-01-01"),
            Account(id: "fund", name: "Fund", kind: .pensionFund, currency: .eur, opened: "2026-01-01"),
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2026-01-01",
                    valuation: .trades),
        ]
        for account in accounts { library.accounts[account.id] = account }
        library.upsert(Valuation(account: "bank", date: "2026-08-31", balance: 10000))
        library.upsert(Valuation(account: "fund", date: "2026-08-31", balance: 5000))
        library.upsert(Valuation(account: "fund", date: "2026-09-15", balance: 5100))
        library.upsert(Valuation(account: "broker", date: "2026-09-20", cash: 0))
        library.upsert(Valuation(account: "bank", date: "2026-09-30", balance: 9000))
        let valuator = Valuator(library: library)
        #expect(valuator.checkInDates() == ["2026-08-31", "2026-09-15", "2026-09-20", "2026-09-30"])
        #expect(valuator.moneyCheckInDates() == ["2026-08-31", "2026-09-30"])
        #expect(valuator.moneyCheckInDates(through: "2026-09-29") == ["2026-08-31"])
        #expect(library.moneyCheckInDates == valuator.moneyCheckInDates())
        #expect(library.moneyMonths().map(\.through) == ["2026-09-30", "2026-08-31"])
        // A tax pot has months, but the plan leaves it out.
        library.accounts["pot"] = Account(id: "pot", name: "Pot", kind: .taxPot, currency: .eur, opened: "2026-01-01")
        library.upsert(Valuation(account: "pot", date: "2026-09-10", balance: 300))
        let withPot = Valuator(library: library)
        #expect(withPot.moneyCheckInDates() == ["2026-08-31", "2026-09-10", "2026-09-30"])
        #expect(withPot.moneyCheckInDates(in: .planAssets) == ["2026-08-31", "2026-09-30"])
    }
}
