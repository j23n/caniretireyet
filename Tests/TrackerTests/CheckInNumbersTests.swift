import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// The numbers a check-in still needs (docs/UI.md, "Check-in"), on a
/// made-up library checked in every month through September.
struct CheckInNumbersTests {
    static let ends: [CalendarDate] = ["2026-05-31", "2026-06-30", "2026-07-31", "2026-08-31", "2026-09-30"]

    /// A current account that gets 3,000 and spends about 2,000 a month,
    /// moving 500 to the broker and 100 to the pension fund; August had a
    /// holiday. The broker holds 10 shares, and the loan is paid off by
    /// 200 a month.
    static func library() -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [
                Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
                Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                        valuation: .trades),
                Account(id: "fondo", name: "Fondo", kind: .pensionFund, currency: .eur, opened: "2020-01-01",
                        values: .typed),
                Account(id: "loan", name: "Loan", kind: .loan, currency: .eur, opened: "2020-01-01", values: .typed),
                Account(id: "home", name: "Home", kind: .property, currency: .eur, opened: "2020-01-01",
                        values: .typed),
                Account(id: "car", name: "Car", kind: .belongings, currency: .eur, opened: "2020-01-01",
                        depreciation: d("0.15"), values: .typed),
            ],
            instruments: [Instrument(id: "world", name: "World", kind: .etf, currency: .eur, unit: .share,
                                     assetClasses: .single(.equity))])
        let spent: [Decimal] = [1900, 2000, 2050, 4500, 2010]
        var balance: Decimal = 5000
        for (index, date) in ends.enumerated() {
            if index > 0 { balance += 3000 - spent[index] - 600 }
            library.upsert(Valuation(account: "conto", date: date, balance: balance, moneyIn: 3000,
                                     moneyOut: spent[index]))
            library.upsert(Valuation(account: "fondo", date: date, balance: 10000 + 110 * Decimal(index), saved: 100))
            library.upsert(Valuation(account: "loan", date: date, balance: -8000 + 200 * Decimal(index)))
            library.upsert(Trade(account: "broker", date: date, id: TradeID(rawValue: "d\(index)"), type: .deposit,
                                 amount: 500))
        }
        library.upsert(Trade(account: "broker", date: "2026-05-31", id: "buy", type: .buy, instrument: "world",
                             quantity: 10, price: 50, amount: -500))
        library.upsert(PriceRecord(instrument: "world", date: "2026-05-31", price: 50, currency: .eur))
        library.upsert(PriceRecord(instrument: "world", date: "2026-10-31", price: 60, currency: .eur))
        library.upsert(Valuation(account: "home", date: "2025-01-31", balance: 200000))
        library.upsert(Valuation(account: "car", date: "2025-10-31", balance: 20000))
        return library
    }

    static func missing(_ library: Library, on date: CalendarDate = "2026-10-31") -> [MissingNumber] {
        let valuator = Valuator(library: library)
        return valuator.missingNumbers(valuator.checkInGroups(on: date, in: library))
    }

    private func missing(_ id: AccountID, in library: Library, on date: CalendarDate = "2026-10-31") throws -> MissingNumber {
        try #require(Self.missing(library, on: date).first { $0.account == id })
    }

    @Test func eachAccountShowsItsLastNumber() throws {
        let library = Self.library()
        // The home and the car keep their values by their own rules.
        #expect(Self.missing(library) == [
            MissingNumber(account: "conto", date: "2026-10-31", last: "2026-09-30", asks: .spending, worth: 4040),
            // 10 shares at October's 60, and 2,000 in cash.
            MissingNumber(account: "broker", date: "2026-10-31", last: "2026-09-30", asks: .holdings, worth: 2600),
            MissingNumber(account: "fondo", date: "2026-10-31", last: "2026-09-30", asks: .markets, worth: 10440),
            MissingNumber(account: "loan", date: "2026-10-31", last: "2026-09-30", asks: .worth, worth: -7200),
        ])
        // Two months later it's still the last number, not a guess.
        #expect(try missing("conto", in: library, on: "2026-11-30").worth == 4040)
    }

    @Test func whatIsLeftOfACurrentAccountWasSpent() throws {
        var library = Self.library()
        let conto = try missing("conto", in: library)
        let number = TypedNumber(worth: 4500, cameIn: 3000, movedOut: 600)
        #expect(conto.rest(number) == 1940)
        library.record(number, for: conto)
        let month = try #require(library.accountMonth(of: "conto", through: "2026-10-31"))
        #expect(month.status == .typed)
        #expect(month.value?.balance == 4500)
        #expect(month.value?.moneyIn == 3000)
        #expect(month.value?.moneyOut == 1940)
        #expect(!Self.missing(library).contains { $0.account == "conto" })
    }

    @Test func whatIsLeftOfSavingsIsInterest() throws {
        var library = Self.library()
        library.accounts["conto"]?.kind = .savings
        let conto = try missing("conto", in: library)
        #expect(conto.asks == .interest)
        library.record(TypedNumber(worth: 4560, paidIn: 500), for: conto)
        let value = try #require(library.valuations(for: "conto").last)
        #expect(value.interest == 20)
        #expect(Valuator(library: library).saved(after: "2026-09-30", through: "2026-10-31").byAccount["conto"] == 500)
    }

    @Test func whatIsLeftOfAPensionIsMarkets() throws {
        var library = Self.library()
        let fondo = try missing("fondo", in: library)
        let number = TypedNumber(worth: 10600, paidIn: 100)
        #expect(fondo.rest(number) == 60)
        library.record(number, for: fondo)
        #expect(library.valuations(for: "fondo").last?.saved == 100)
        let loan = try missing("loan", in: library)
        #expect(loan.rest(TypedNumber(worth: -7000)) == nil)
    }

    @Test func aTaxPotAndAStartingEstimateOnlySayWhatTheyreWorth() throws {
        var library = Self.library()
        library.accounts["conto"]?.kind = .taxPot
        let pot = try missing("conto", in: library)
        #expect(pot.asks == .worth)
        library.record(TypedNumber(worth: 4500), for: pot)
        #expect(Self.missing(library).allSatisfy { $0.account != "conto" })
        #expect(library.accountMonth(of: "conto", through: "2026-10-31")?.status.isDone == true)
        library.accounts["fondo"]?.tags = ["estimate"]
        #expect(try missing("fondo", in: library).asks == .worth)
    }

    @Test func linesWithoutABalanceNeedOnlyTheBalance() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-10-10", id: "a", amount: 3000,
                                statementClass: .income))
        library.upsert(BankLine(account: "conto", date: "2026-10-12", id: "b", amount: -1800,
                                statementClass: .spending))
        let conto = try missing("conto", in: library)
        #expect(conto.asks == .worth)
        #expect(conto.lines == 2)
        library.record(TypedNumber(worth: 5240), for: conto)
        #expect(library.accountMonth(of: "conto", through: "2026-10-31")?.value?.moneyOut == 1800)
        #expect(!Self.missing(library).contains { $0.account == "conto" })
    }

    @Test func anAccountWithItsNumberIsntMissing() {
        var library = Self.library()
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: 4100))
        library.upsert(Trade(account: "broker", date: "2026-10-05", id: "oct", type: .deposit, amount: 500))
        #expect(Self.missing(library).map(\.account) == ["fondo", "loan"])
    }

    @Test func confirmingWhatABrokerHoldsIsItsNumber() throws {
        var library = Self.library()
        let broker = try missing("broker", in: library)
        library.record(TypedNumber(worth: broker.worth), for: broker)
        #expect(!Self.missing(library).contains { $0.account == "broker" })
        #expect(Valuator(library: library).value(of: "broker", on: "2026-10-31", in: .account)?.knownValue == 2600)
    }

    @Test func moneyMovedToTheBrokerIsItsDeposit() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-10-06", id: "m", amount: -700,
                                statementClass: .transfer, otherAccount: "broker"))
        let broker = try missing("broker", in: library)
        #expect(broker.movedIn == 700)
        library.record(TypedNumber(worth: 0, paidIn: 700), for: broker)
        // The deposit is the line's own, so nothing is left to add.
        #expect(library.trades(for: "broker").last?.date == "2026-10-06")
        let valuator = Valuator(library: library)
        let month = valuator.brokerageMonth(of: "broker", after: "2026-09-30", through: "2026-10-31", in: library)
        #expect(month?.status == .checked)
    }

    /// Typing another amount keeps the line's deposit and adds the rest, so
    /// the line isn't left to add again.
    @Test func moreThanTheLinesMovedIsADepositOfItsOwn() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-10-31", id: "m", amount: -700,
                                statementClass: .transfer, otherAccount: "broker"))
        for typed in [Decimal(1400), 500] {
            var done = library
            done.record(TypedNumber(worth: 0, paidIn: typed), for: try missing("broker", in: done))
            let trades = done.trades(for: "broker").filter { $0.date == "2026-10-31" }
            #expect(trades.count == 2)
            let month = Valuator(library: done)
                .brokerageMonth(of: "broker", after: "2026-09-30", through: "2026-10-31", in: done)
            #expect(month?.depositsToAdd.isEmpty == true)
            // 2,000 in cash before.
            #expect(Valuator(library: done).tradeCash(of: "broker", on: "2026-10-31") == 2000 + typed)
        }
    }

    /// A pension valued every quarter pays in three months at once, which
    /// the check-in says; one valued at each check-in doesn't.
    @Test func aQuarterlyPensionCountsThreeMonths() throws {
        var library = Self.library()
        library.removeValuation(ValuationKey(account: "fondo", date: "2026-08-31"))
        library.removeValuation(ValuationKey(account: "fondo", date: "2026-09-30"))
        // Money taken out over the three months lowers what was saved, so it's named too.
        for paidIn in [Decimal(300), -900] {
            var done = library
            done.record(TypedNumber(worth: 10000, paidIn: paidIn), for: try missing("fondo", in: done))
            let valuator = Valuator(library: done)
            #expect(valuator.longerSavings(after: "2026-09-30", through: "2026-10-31")
                == [LongerSaving(account: "fondo", amount: paidIn, months: 3)])
            #expect(valuator.saved(after: "2026-09-30", through: "2026-10-31").byAccount["fondo"] == paidIn)
        }
        // Every account's last check-in was two months ago: nothing is longer than the check-in's own.
        for date in ["2026-10-31", "2026-11-30"] as [CalendarDate] {
            var monthly = Self.library()
            monthly.record(TypedNumber(worth: 10700, paidIn: 200), for: try missing("fondo", in: monthly, on: date))
            #expect(Valuator(library: monthly).longerSavings(after: "2026-09-30", through: date).isEmpty)
        }
    }

    /// An account whose file lists its holdings keeps them: the next prices
    /// still move it.
    @Test func confirmingHoldingsKeepsThem() throws {
        var library = Self.library()
        library.accounts["file"] = Account(id: "file", name: "From a file", kind: .pensionFund, currency: .eur,
                                           opened: "2020-01-01")
        library.upsert(Valuation(account: "file", date: "2026-09-30", cash: 50,
                                 positions: [Position(instrument: "world", quantity: 10)], saved: 100))
        let file = try missing("file", in: library)
        #expect(file.asks == .holdings)
        #expect(file.worth == 650)
        library.record(TypedNumber(worth: 650, paidIn: 100), for: file)
        let kept = library.valuations(for: "file").last
        #expect(kept?.positions.first?.quantity == 10)
        #expect(kept?.cash == 150)
        #expect(kept?.saved == 100)

        // More taken out than its cash: only the total is certain.
        library.record(TypedNumber(worth: 650, paidIn: -500), for: file)
        #expect(library.valuations(for: "file").last?.balance == 150)
    }

    @Test func recordingThemAllFinishesTheCheckIn() throws {
        var library = try Fixtures.exampleLibrary()
        let last = try #require(library.latestCheckInDate)
        let next = last.adding(months: 1).endOfMonth
        let missing = Self.missing(library, on: next)
        #expect(!missing.isEmpty)
        for number in missing { library.record(TypedNumber(worth: number.worth), for: number) }
        #expect(Self.missing(library, on: next).isEmpty)
    }
}
