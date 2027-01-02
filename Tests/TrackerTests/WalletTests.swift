import Foundation
import Model
import Testing
import Tracker

/// A wallet (ACCOUNTS.md, "The wallet"): cash from the machine moves into
/// it, and what's missing when it's counted was spent. A made-up household.
struct WalletTests {
    /// 15 € on 31 October, and 20 € on 30 November.
    private static func library(_ lines: [BankLine], counted: Decimal = 20) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur, opened: "2026-10-31",
                    values: .typed),
        ])
        library.upsert(Valuation(account: "wallet", date: "2026-10-31", balance: 15, source: .manual))
        library.upsert(Valuation(account: "wallet", date: "2026-11-30", balance: counted, source: .manual))
        library.save(lines)
        return library
    }

    private static let machine = BankLine(account: "conto", date: "2026-11-05", id: "machine", amount: -120,
                                          statementClass: .transfer, otherAccount: "wallet")

    private static func paid(_ amount: Decimal, _ id: BankLineID, _ category: CategoryID?) -> BankLine {
        BankLine(account: "wallet", date: "2026-11-10", id: id, amount: -amount, statementClass: .spending,
                 category: category, confirmed: true, source: .manual)
    }

    private static func november(_ library: Library) -> SpendingMonth {
        Valuator(library: library).spendingMonth("2026-11", in: library)
    }

    private static func value(_ library: Library, _ date: CalendarDate = "2026-11-30") throws -> Valuation {
        try #require(library.valuations(for: "wallet").first { $0.date == date })
    }

    @Test func whatsMissingWasSpent() throws {
        let library = Self.library([Self.machine])
        let value = try Self.value(library)
        #expect(value.moneyOut == 115 && value.moneyIn == 0)
        let first = try Self.value(library, "2026-10-31")
        #expect(first.moneyOut == nil)
        let month = Self.november(library)
        #expect(month.spent == 115 && month.notSorted == 115)
        // From the bank to the wallet is neither spent nor kept.
        #expect(month.moves.isEmpty && month.cameIn == 0 && month.unrecorded.isEmpty)
        #expect(month.lines.map(\.id.id) == ["machine"])
    }

    /// A wallet opens on the day it's added, and takes cash taken out before too.
    @Test func aWalletAddedLaterTakesAnEarlierWithdrawal() {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "old", name: "Old", kind: .savings, currency: .eur, opened: "2020-01-01", closed: "2026-10-31"),
            Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur, opened: "2026-12-01", values: .typed),
        ])
        var line = Self.machine
        line.statementClass = .spending
        line.otherAccount = nil
        library.save([line])
        #expect(Self.november(library).spent == 120)
        #expect(library.accountsToMoveMoney(of: line).map(\.id) == ["wallet"])

        library.upsert(Valuation(account: "wallet", date: "2026-12-01", balance: 50, source: .manual))
        library.save([Self.machine])
        let month = Self.november(library)
        #expect(month.spent == 0 && month.moves.isEmpty)
        // What was counted that day has the cash in it already.
        #expect(library.expectedBalance(ofWallet: "wallet", on: "2026-12-02") == 50)

        // The one it names stays, closed or not.
        line.otherAccount = "old"
        #expect(library.accountsToMoveMoney(of: line).map(\.id) == ["old", "wallet"])
    }

    @Test func whatsPaidInCashIsPartOfIt() throws {
        let library = Self.library([Self.machine, Self.paid(45, "a", "groceries"), Self.paid(40, "b", "eating-out")])
        #expect(try Self.value(library).moneyOut == 115)
        let month = Self.november(library)
        #expect(month.spent == 115 && month.notSorted == 30)
        #expect(month.spending.amount(of: "groceries") == 45)
    }

    /// The bank's file often comes after the count.
    @Test func aBankLineThatComesLater() throws {
        var library = Self.library([Self.paid(10, "a", "groceries")])
        // 5 were expected and 20 are there.
        #expect(try Self.value(library).moneyOut == 10)
        #expect(Self.november(library).unexplained == 15)
        library.save([Self.machine])
        #expect(try Self.value(library).moneyOut == 115)
        #expect(Self.november(library).unexplained == 0)
        var removed = Self.machine
        removed.removed = true
        library.save([removed])
        #expect(try Self.value(library).moneyOut == 10)
        let changedAgain = library.countWallets()
        #expect(changedAgain.isEmpty)
    }

    /// Only a transfer that names the wallet, in its currency, comes into it.
    @Test func whatComesIntoIt() {
        var library = Self.library([Self.machine, Self.paid(12, "a", nil)])
        library.accounts["usd"] = Account(id: "usd", name: "Dollars", kind: .cash, currency: .usd, opened: "2020-01-01")
        library.save([
            BankLine(account: "usd", date: "2026-11-06", id: "d", amount: -50, statementClass: .transfer,
                     otherAccount: "wallet"),
            BankLine(account: "conto", date: "2026-11-07", id: "s", amount: -60, statementClass: .spending),
            BankLine(account: "conto", date: "2026-11-08", id: "back", amount: 30, statementClass: .transfer,
                     otherAccount: "wallet"),
        ])
        #expect(library.linesForBalance(of: "wallet").map(\.amount) == [120, -30, -12])
        #expect(library.linesForBalance(of: "conto") == library.lines(for: "conto"))
        #expect(library.expectedBalance(ofWallet: "wallet", on: "2026-11-05") == 135)
        #expect(library.expectedBalance(ofWallet: "wallet", on: "2026-11-29") == 93)
        #expect(library.expectedBalance(ofWallet: "wallet", on: "2026-11-30") == 20)
        #expect(library.expectedBalance(ofWallet: "wallet", on: "2026-10-01") == nil)
    }

    /// The savings rate counts what was paid in cash, and not the money
    /// taken out for it.
    @Test func spentOnlyOnce() {
        var library = Self.library([Self.machine])
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: 1_000))
        library.upsert(Valuation(account: "conto", date: "2026-11-30", balance: 880))
        library.countLines(of: "conto")
        let summary = Valuator(library: library).moneyInOut(from: "2026-11-01", through: "2026-11-30")
        #expect(summary.moneyOut == 115 && summary.moneyIn == 0)
        #expect(Valuator(library: library).spendingMonth("2026-11", in: library).spent == 115)
    }

    /// Counting it isn't a check-in, and it doesn't have to add up.
    @Test func itsNoBankAccount() {
        let library = Self.library([Self.paid(3, "a", "groceries")], counted: 7)
        #expect(library.moneyCheckInDates.isEmpty)
        #expect(library.moneyMonthAccounts(after: nil, through: "2026-11-30").map(\.id) == ["conto"])
        #expect(library.repeatedPayments().isEmpty)
        #expect(AuditChecks(library: library).lineStretches().isEmpty)
    }

    /// The same amount twice is no question, even where the count would fit
    /// with one of them.
    @Test func paidTwice() {
        let library = Self.library([Self.machine, Self.paid(20, "a", "groceries"), Self.paid(20, "b", "groceries")],
                                   counted: 115)
        #expect(library.repeatedPayments().isEmpty)
    }

    /// Of two counts, the lines don't say which is right.
    @Test func countedOnTwoDevices() {
        var library = Self.library([Self.machine, Self.paid(12, "a", "groceries")], counted: 20)
        #expect(library.balanceThatAddsUp(of: "wallet", on: "2026-11-30", otherBalances: ["2026-11-30": [123]]) == nil)
        library.countMergedLines(of: "wallet", otherBalances: ["2026-11-30": [123]])
        #expect(library.valuations(for: "wallet").last?.balance == 20)
        #expect(library.valuations(for: "wallet").last?.moneyOut == 115)
    }

    @Test func whichWallet() {
        var library = Self.library([])
        #expect(library.wallet(in: .eur, on: "2026-11-01") == "wallet")
        #expect(library.wallet(in: .eur, on: "2026-10-31") == nil)
        #expect(library.wallet(in: .usd, on: "2026-11-01") == nil)
        library.accounts["second"] = Account(id: "second", name: "Second", kind: .wallet, currency: .eur,
                                             opened: "2026-11-10")
        #expect(library.wallet(in: .eur, on: "2026-11-10") == "wallet")
        #expect(library.wallet(in: .eur, on: "2026-11-11") == nil)
    }
}
