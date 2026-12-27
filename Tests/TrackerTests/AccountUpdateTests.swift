import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Bringing accounts up to date between two check-ins (docs/UI.md,
/// "Update"), on a made-up library last checked in at the end of November.
struct AccountUpdateTests {
    private static let today: CalendarDate = "2026-12-26"

    private static func library() -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [
                Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01"),
                Account(id: "savings", name: "Savings", kind: .savings, currency: .eur, opened: "2020-01-01"),
                Account(id: "pension", name: "Pension", kind: .pensionFund, currency: .eur, opened: "2020-01-01"),
                Account(id: "bank", name: "Bank", kind: .cash, currency: .eur, opened: "2020-01-01"),
                Account(id: "loan", name: "Loan", kind: .loan, currency: .eur, opened: "2020-01-01"),
                Account(id: "home", name: "Home", kind: .property, currency: .eur, opened: "2020-01-01"),
                Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur, opened: "2020-01-01"),
            ],
            instruments: [Instrument(id: "world", name: "World", kind: .etf, currency: .eur, unit: .share,
                                     assetClasses: .single(.equity))])
        library.upsert(Trade(account: "broker", date: "2026-09-10", id: "buy", type: .buy, instrument: "world",
                             quantity: 10, price: 50, amount: -500, settlement: .external))
        library.upsert(PriceRecord(instrument: "world", date: "2026-09-10", price: 50, currency: .eur))
        library.upsert(PriceRecord(instrument: "world", date: "2026-12-26", price: 60, currency: .eur))
        for (index, date) in (["2026-07-31", "2026-08-31", "2026-09-30"] as [CalendarDate]).enumerated() {
            library.upsert(Valuation(account: "pension", date: date, balance: 9000 + 500 * Decimal(index),
                                     saved: index == 0 ? nil : 400))
        }
        for date in ["2026-10-31", "2026-11-30"] as [CalendarDate] {
            library.upsert(Valuation(account: "savings", date: date, balance: 3000, moneyIn: 0, moneyOut: 0))
            library.upsert(Valuation(account: "bank", date: date, balance: 1000, moneyIn: 2000, moneyOut: 2000))
        }
        library.upsert(Valuation(account: "loan", date: "2026-11-30", balance: -5000))
        library.upsert(Valuation(account: "home", date: "2025-06-30", balance: 200_000))
        library.upsert(Valuation(account: "wallet", date: "2026-11-30", balance: 40))
        return library
    }

    private static func update(_ account: AccountID, in library: Library, on date: CalendarDate = today) throws
        -> AccountUpdate {
        try #require(Valuator(library: library).accountUpdate(of: account, on: date, in: library))
    }

    @Test func whatAnAccountAsksFollowsWhatIsKnownOfIt() throws {
        let library = Self.library()
        let asked = try ["broker", "savings", "pension", "bank", "loan", "home", "wallet"].map {
            try Self.update(AccountID(rawValue: $0), in: library).question
        }
        #expect(asked == [.transactions, .balance, .worth, .statement, .balance, .worth, .count])
    }

    @Test func pricesMoveWhatTheAppKnows() throws {
        let update = try Self.update("broker", in: Self.library())
        #expect(update.last == "2026-09-10")
        #expect(update.worth == 600)
        #expect(update.pricesChange == 100)
    }

    @Test func aPensionIsUsuallyPaidInByTheMonth() throws {
        let update = try Self.update("pension", in: Self.library())
        #expect(update.balance == 10_000)
        #expect(update.usuallyPaidIn == 1200)
    }

    // MARK: No transactions

    @Test func noTransactionsKeepsPricesMovingAndAddsNoCheckIn() throws {
        var library = Self.library()
        let before = library
        #expect(Valuator(library: library).staleness(of: "broker", on: Self.today) != nil)
        let saved = library.recordNoTransactions(of: "broker", on: Self.today)
        let record = try #require(saved)
        #expect(library.accounts["broker"]?.noTradesThrough == Self.today)
        #expect(library.allValuations == before.allValuations)
        let valuator = Valuator(library: library)
        #expect(valuator.staleness(of: "broker", on: Self.today) == nil)
        #expect(valuator.staleness(of: "broker", on: "2027-03-01")?.lastValuation == Self.today)
        #expect(try Self.update("broker", in: library, on: "2026-12-31").last == Self.today)
        library.undo(record)
        #expect(library == before)
    }

    /// What you said covers the trades until then, not one recorded for an
    /// earlier day, nor a later one.
    @Test func noTransactionsHoldsUntilTheNextTrade() {
        var library = Self.library()
        library.recordNoTransactions(of: "broker", on: Self.today)
        library.upsert(Trade(account: "broker", date: "2027-01-10", id: "more", type: .deposit, amount: 100))
        let valuator = Valuator(library: library)
        #expect(valuator.upToDateThrough(of: "broker", on: "2026-09-05") == nil)
        #expect(valuator.upToDateThrough(of: "broker", on: "2026-11-30") == "2026-11-30")
        #expect(valuator.upToDateThrough(of: "broker", on: "2027-01-05") == Self.today)
        #expect(valuator.upToDateThrough(of: "broker", on: "2027-02-01") == "2027-01-10")
    }

    @Test func aCheckInDoesNotAskAgainForNoTransactions() {
        var library = Self.library()
        func estimated(_ library: Library, on date: CalendarDate) -> [AccountID] {
            let valuator = Valuator(library: library)
            return valuator.checkInEstimates(valuator.checkInGroups(on: date, in: library), in: library)
                .accounts.map(\.account)
        }
        #expect(estimated(library, on: Self.today).contains("broker"))
        library.recordNoTransactions(of: "broker", on: Self.today)
        #expect(!estimated(library, on: Self.today).contains("broker"))
        #expect(estimated(library, on: "2026-12-31").contains("broker"))
        library.askAgain(about: "pension", on: Self.today)
        #expect(!estimated(library, on: "2026-12-31").contains("pension"))
    }

    @Test func anAccountWithListedHoldingsKeepsThem() throws {
        var library = Self.library()
        library.accounts["broker"]?.valuation = .balance
        library.upsert(Valuation(account: "broker", date: "2026-09-10", cash: 5,
                                 positions: [Position(instrument: "world", quantity: 10)]))
        #expect(try Self.update("broker", in: library).question == .transactions)
        library.recordNoTransactions(of: "broker", on: Self.today)
        let value = try #require(library.valuations(for: "broker").last)
        #expect(value.date == Self.today)
        #expect(value.positions == [Position(instrument: "world", quantity: 10)])
        #expect(value.cash == 5)
        #expect(value.saved == 0)
    }

    // MARK: Balances

    @Test func theSameBalanceIsAValueBetweenCheckIns() throws {
        var library = Self.library()
        let before = library
        let saved = library.recordNoTransactions(of: "savings", on: Self.today)
        let record = try #require(saved)
        let value = try #require(library.valuations(for: "savings").last)
        #expect(value == Valuation(account: "savings", date: Self.today, balance: 3000, moneyIn: 0, moneyOut: 0,
                                   interest: 0, source: .manual, betweenCheckIns: true))
        #expect(library.latestCheckInDate == "2026-11-30")
        #expect(library.moneyCheckInDates.last == "2026-11-30")
        #expect(library.latestValuationDate == Self.today)
        #expect(Valuator(library: library).checkInDates().last == "2026-11-30")
        library.undo(record)
        #expect(library == before)
    }

    @Test func aTypedBalanceSaysWhatMoved() throws {
        var library = Self.library()
        library.recordBalance(3120, interest: 20, of: "savings", on: Self.today)
        library.recordBalance(11_500, paidIn: 1200, of: "pension", on: Self.today)
        library.recordBalance(-4800, of: "loan", on: Self.today)
        let savings = try #require(library.valuations(for: "savings").last)
        #expect(savings.interest == 20)
        #expect(library.accounts["savings"]?.values == .typed)
        #expect(library.valuations(for: "pension").last?.saved == 1200)
        let loan = try #require(library.valuations(for: "loan").last)
        #expect(loan.saved == nil && loan.moneyIn == nil)
        for id in ["savings", "pension", "loan"] as [AccountID] {
            #expect(library.accounts[id]?.acceptsTypedValues == true)
            #expect(!library.typedValuesTurnOffTrends(library.accounts[id] ?? Account(
                id: id, name: "", kind: .cash, currency: .eur, opened: "2020-01-01")))
        }
    }

    @Test func undoGivesBackTheValueThatWasThere() throws {
        var library = Self.library()
        library.recordBalance(3100, of: "savings", on: Self.today)
        let once = library
        let saved = library.recordBalance(3200, interest: 5, of: "savings", on: Self.today)
        let record = try #require(saved)
        library.undo(record)
        #expect(library == once)
    }

    @Test func undoLeavesALaterChangeAlone() throws {
        var library = Self.library()
        let saved = library.recordNoTransactions(of: "broker", on: Self.today)
        let record = try #require(saved)
        library.accounts["broker"]?.name = "New name"
        library.undo(record)
        #expect(library.accounts["broker"]?.name == "New name")
        #expect(library.accounts["broker"]?.noTradesThrough == nil)
    }

    @Test func totalsWithoutTransactionsCountInTheMonth() throws {
        var library = Self.library()
        library.recordTotals(balance: 1500, cameIn: 2400, spent: 1700, of: "bank", on: Self.today)
        let value = try #require(library.valuations(for: "bank").last)
        #expect(value.moneyIn == 2400 && value.moneyOut == 1700)
        #expect(value.betweenCheckIns)
        #expect(library.accounts["bank"]?.values == nil)
    }

    // MARK: Asking later

    @Test func noNewValueYetAsksAMonthLater() throws {
        var library = Self.library()
        let before = library
        let saved = library.askAgain(about: "pension", on: Self.today)
        let record = try #require(saved)
        #expect(library.accounts["pension"]?.asksAgain == "2027-01-26")
        let valuator = Valuator(library: library)
        #expect(valuator.staleness(of: "pension", on: "2027-01-25") == nil)
        #expect(valuator.staleness(of: "pension", on: "2027-01-26")?.lastValuation == "2026-09-30")
        library.undo(record)
        #expect(library == before)
        library.askAgain(about: "pension", on: Self.today)
        library.recordBalance(10_100, of: "pension", on: Self.today)
        #expect(library.accounts["pension"]?.asksAgain == nil)
    }

    // MARK: Check-ins

    @Test func aNewValueToUpdateIsBetweenCheckInsAfterTheFirst() {
        var library = Self.library()
        let last = library.latestCheckInDate
        library.upsert(library.valueToUpdate(of: "savings", on: Self.today))
        #expect(library.valuations(for: "savings").last?.date == Self.today)
        #expect(library.latestCheckInDate == last)
        // A check-in's value stays one.
        library.makeCheckIn(on: Self.today)
        #expect(!library.valueToUpdate(of: "savings", on: Self.today).betweenCheckIns)
        // Without a check-in yet, it's the first.
        #expect(!Library().valueToUpdate(of: "savings", on: Self.today).betweenCheckIns)
    }

    @Test func aCheckInOnTheSameDayMakesItsValuesItsOwn() {
        var library = Self.library()
        library.recordNoTransactions(of: "savings", on: Self.today)
        library.makeCheckIn(on: Self.today)
        #expect(library.latestCheckInDate == Self.today)
    }

    /// Two parts of a month say as much as one: the usual month stays.
    @Test func aMonthInTwoPartsIsOneUsualMonth() throws {
        func usual(_ library: Library) throws -> AccountEstimate {
            let valuator = Valuator(library: library)
            let estimates = valuator.checkInEstimates(valuator.checkInGroups(on: "2027-01-31", in: library), in: library)
            return try #require(estimates["bank"])
        }
        var whole = Self.library()
        whole.upsert(Valuation(account: "bank", date: "2026-12-31", balance: 1300, moneyIn: 2300, moneyOut: 2000))
        var parts = Self.library()
        parts.recordTotals(balance: 500, cameIn: 1000, spent: 1500, of: "bank", on: "2026-12-18")
        parts.upsert(Valuation(account: "bank", date: "2026-12-31", balance: 1300, moneyIn: 1300, moneyOut: 500))
        #expect(try usual(parts) == usual(whole))
    }

    @Test func theLinesBeforeAnUpdateStayInTheirMonth() throws {
        var library = Self.library()
        library.recordTotals(balance: 500, cameIn: 1000, spent: 1500, of: "bank", on: "2026-12-18")
        for (date, id) in [("2026-12-10", "early"), ("2026-12-20", "late")] as [(CalendarDate, BankLineID)] {
            library.upsert(BankLine(account: "bank", date: date, id: id, amount: -10, text: "Made up",
                                    statementClass: .spending))
        }
        let month = try #require(library.moneyMonths(next: "2026-12-31").first)
        let bank = month.parts.filter { $0.account == "bank" }
        #expect(bank.map(\.through) == ["2026-12-18", "2026-12-31"])
        #expect(bank.map { $0.lines.map(\.id) } == [["early"], ["late"]])
        #expect(month.accounts.count { $0.account == "bank" } == 1)
        #expect(month.toDo.contains { $0.through == "2026-12-18" })
        // Without lines before it, an update adds no part.
        library.removeLineRecord(BankLineKey(account: "bank", date: "2026-12-10", id: "early"))
        #expect(library.moneyMonths(next: "2026-12-31").first?.earlierParts.isEmpty == true)
    }

    // MARK: Month by month

    @Test func eachAccountStandsSomewhereInTheMonth() {
        var library = Self.library()
        library.recordNoTransactions(of: "broker", on: Self.today)
        library.askAgain(about: "pension", on: Self.today)
        let standings = Valuator(library: library).accountStandings(after: "2026-11-30", through: Self.today)
        let states = Dictionary(uniqueKeysWithValues: standings.map { ($0.account, $0.state) })
        #expect(states == ["broker": .new, "savings": .old, "pension": .asksLater("2027-01-26"), "bank": .old,
                           "loan": .old, "home": .keeps, "wallet": .old])
        #expect(standings.first { $0.account == "broker" }?.worth == 600)
        let november = Valuator(library: library).accountStandings(after: "2026-10-31", through: "2026-11-30")
        #expect(november.first { $0.account == "pension" }?.state == .old)
        #expect(november.first { $0.account == "bank" }?.state == .new)
    }
}
