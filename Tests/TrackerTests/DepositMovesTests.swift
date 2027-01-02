import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// The deposits that money moved to a trades account gets (docs/TRADES.md,
/// "Money moved to the account"). Made up: the current account moved 1,500
/// to the broker on 3 October.
struct DepositMovesTests {
    private static func library() -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [
                Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
                Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                        valuation: .trades),
            ],
            instruments: [
                Instrument(id: "vwce", name: "VWCE", kind: .etf, currency: .eur, unit: .share,
                           assetClasses: .single(.equity)),
            ])
        library.upsert(Valuation(account: "conto", date: "2026-09-30", balance: 5000))
        library.upsert(Valuation(account: "broker", date: "2026-09-30", cash: d("1203.10")))
        library.upsert(BankLine(account: "conto", date: "2026-10-03", id: "move", amount: -1500,
                                text: "Bonifico a Broker", statementClass: .transfer, otherAccount: "broker",
                                confirmed: true))
        library.upsert(Trade(account: "broker", date: "2026-10-06", id: "buy", type: .buy, instrument: "vwce",
                             quantity: 12, price: d("119.20"), fees: d("2.95")))
        return library
    }

    /// Saving a line that moves money to the broker adds its deposit, so
    /// it counts as saved at once; saving it as something else takes the
    /// deposit away again.
    @Test func savingAMoveKeepsItsDeposit() throws {
        var library = Self.library()
        var line = try #require(library.lines(for: "conto").first)
        library.save([line])
        let deposit = try #require(Self.deposits(library).first)
        #expect(deposit.amount == 1500)
        #expect(deposit.date == "2026-10-03")

        library.save([line])
        #expect(Self.deposits(library).count == 1)

        line.statementClass = .spending
        line.otherAccount = nil
        library.save([line])
        #expect(Self.deposits(library).isEmpty)
    }

    /// Money moved back from the broker is its withdrawal.
    @Test func savingMoneyMovedBackKeepsItsWithdrawal() throws {
        var library = Self.library()
        var back = BankLine(account: "conto", date: "2026-10-20", id: "back", amount: 500,
                            statementClass: .transfer, otherAccount: "broker", confirmed: true)
        library.save([back])
        let withdrawal = try #require(library.trades(for: "broker").first { $0.type == .withdrawal })
        #expect(withdrawal.amount == -500)
        #expect(withdrawal.date == "2026-10-20")

        back.statementClass = .income
        back.otherAccount = nil
        library.save([back])
        #expect(library.trades(for: "broker").allSatisfy { $0.type != .withdrawal })
    }

    /// A move whose amount changes gets a deposit of the new amount.
    @Test func aChangedAmountChangesTheDeposit() throws {
        var library = Self.library()
        var line = try #require(library.lines(for: "conto").first)
        library.save([line])
        line.amount = -1600
        library.save([line])
        let amounts: [Decimal?] = Self.deposits(library).map(\.amount)
        #expect(amounts == [1600])
    }

    /// Removing the line takes its deposit away too.
    @Test func removingAMoveTakesItsDepositAway() throws {
        var library = Self.library()
        var line = try #require(library.lines(for: "conto").first)
        library.save([line])
        line.removed = true
        library.save([line])
        #expect(Self.deposits(library).isEmpty)
    }

    /// The same move typed by hand and read from the statement: removing
    /// the typed line gives its deposit to the statement's.
    @Test func removingADuplicateKeepsTheOthersDeposit() throws {
        var library = Self.library()
        var typed = BankLine(account: "conto", date: "2026-10-03", id: "typed", amount: -1500,
                             statementClass: .transfer, otherAccount: "broker", confirmed: true, source: .manual)
        library.save([typed])
        #expect(Self.deposits(library).count == 1)

        typed.removed = true
        library.save([typed])
        #expect(Self.deposits(library).count == 1)
    }

    /// The deposit the statement's import added for a move goes when the
    /// line is changed to spending.
    @Test func theImportsDepositGoesWithItsMove() throws {
        var library = Self.library()
        var line = try #require(library.lines(for: "conto").first)
        var deposit = Trade(account: "broker", date: "2026-10-03", type: .deposit, amount: 1500, source: .import)
        deposit.id = TradeID.stable(for: deposit)
        library.upsert(deposit)
        library.save([line])
        #expect(Self.deposits(library).count == 1)

        line.statementClass = .spending
        line.otherAccount = nil
        library.save([line])
        #expect(Self.deposits(library).isEmpty)
    }

    /// Two moves of one day and amount each take their own deposit away.
    @Test func twoLikeMovesTakeTwoDepositsAway() throws {
        var library = Self.library()
        var first = BankLine(account: "conto", date: "2026-10-10", id: "first", amount: -500,
                             statementClass: .transfer, otherAccount: "broker", confirmed: true)
        var second = first
        second.id = "second"
        library.save([first, second])
        #expect(Self.deposits(library).count == 2)

        first.removed = true
        second.removed = true
        library.save([first, second])
        #expect(Self.deposits(library).isEmpty)
    }

    /// A deposit from the broker's own file is the move's: saving the line
    /// adds none, and saving it as something else leaves it.
    @Test func theBrokersOwnDepositStays() throws {
        var library = Self.library()
        library.upsert(Trade(account: "broker", date: "2026-10-06", id: "dep", type: .deposit, amount: 1500,
                             source: .import))
        var line = try #require(library.lines(for: "conto").first)
        library.save([line])
        let ids: [TradeID] = Self.deposits(library).map(\.id)
        #expect(ids == ["dep"])

        line.statementClass = .spending
        line.otherAccount = nil
        library.save([line])
        let left: [TradeID] = Self.deposits(library).map(\.id)
        #expect(left == ["dep"])
    }

    /// Money moved to an account in another currency gets no deposit.
    @Test func savingAMoveInAnotherCurrencyAddsNone() throws {
        var library = Self.library()
        library.accounts["broker"]?.currency = .usd
        let line = try #require(library.lines(for: "conto").first)
        library.save([line])
        #expect(Self.deposits(library).isEmpty)
    }

    /// A deposit of another amount isn't the line's, however near it is.
    @Test func aDepositOfAnotherAmountDoesNotMatch() throws {
        var library = Self.library()
        library.upsert(Trade(account: "broker", date: "2026-10-06", id: "dep", type: .deposit, amount: 1400))
        library.save([try #require(library.lines(for: "conto").first)])
        #expect(Self.deposits(library).map(\.amount) == [1500, 1400])
    }

    /// One deposit answers one line, the first; the other gets its own.
    @Test func aDepositMatchesOneLine() {
        var library = Self.library()
        library.upsert(Trade(account: "broker", date: "2026-10-01", id: "dep", type: .deposit, amount: 500))
        library.save([("2026-09-28", "early"), ("2026-10-02", "late")].map { (date: CalendarDate, id: BankLineID) in
            BankLine(account: "conto", date: date, id: id, amount: -500, statementClass: .transfer,
                     otherAccount: "broker", confirmed: true)
        })
        let added = Self.deposits(library).filter { $0.amount == 500 }
        #expect(added.map(\.date) == ["2026-10-01", "2026-10-02"])
    }

    private static func deposits(_ library: Library) -> [Trade] {
        library.trades(for: "broker").filter { $0.type == .deposit }
    }
}
