import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// A check-in's numbers before they're in (docs/UI.md, "Check-in"): the
/// month as usual, on a made-up library checked in every month through
/// September.
struct CheckInEstimatesTests {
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

    static func estimates(_ library: Library, on date: CalendarDate = "2026-10-31") -> CheckInEstimates {
        let valuator = Valuator(library: library)
        return valuator.checkInEstimates(valuator.checkInGroups(on: date, in: library), in: library)
    }

    @Test func aMonthGoesAsUsual() throws {
        let estimates = Self.estimates(Self.library())
        // The home and the car keep their values by their own rules.
        #expect(estimates.accounts.map(\.account) == ["conto", "broker", "fondo", "loan"])

        // 3,000 in, the middle month's 2,030 out (August's holiday doesn't move it), 600 to the others.
        let conto = try #require(estimates["conto"])
        #expect(conto.basis == .usualMonth)
        #expect(conto.months == 1)
        #expect(conto.cameIn == 3000)
        #expect(conto.spent == 2030)
        // 4,040 + 3,000 − 2,030 − 600.
        #expect(conto.worth == 4410)
    }

    @Test func holdingsAreAtTheDatesPricesWithTheUsualDeposit() throws {
        let broker = try #require(Self.estimates(Self.library())["broker"])
        #expect(broker.basis == .prices)
        #expect(broker.paidIn == 500)
        // 10 shares at 60, 2,000 in cash, and October's 500.
        #expect(broker.worth == 3100)
    }

    @Test func aPensionGetsItsUsualContributionAndADebtItsPayment() throws {
        let estimates = Self.estimates(Self.library())
        let fondo = try #require(estimates["fondo"])
        #expect(fondo.moves == .paidIn)
        #expect(fondo.paidIn == 100)
        #expect(fondo.worth == 10540)
        let loan = try #require(estimates["loan"])
        #expect(loan.moves == .none)
        #expect(loan.worth == -7000)
    }

    @Test func aMissedMonthCountsTwice() throws {
        let conto = try #require(Self.estimates(Self.library(), on: "2026-11-30")["conto"])
        #expect(conto.months == 2)
        #expect(conto.cameIn == 6000)
        #expect(conto.spent == 4060)
    }

    @Test func aFewDaysLaterNothingMoved() throws {
        let conto = try #require(Self.estimates(Self.library(), on: "2026-10-08")["conto"])
        #expect(conto.months == 0)
        #expect(conto.basis == .lastValue)
        #expect(conto.worth == 4040)
        #expect(conto.spent == 0)
    }

    @Test func linesWithoutABalanceLeadToOne() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-10-10", id: "a", amount: 3000,
                                statementClass: .income))
        library.upsert(BankLine(account: "conto", date: "2026-10-12", id: "b", amount: -1800,
                                statementClass: .spending))
        let conto = try #require(Self.estimates(library)["conto"])
        #expect(conto.basis == .lines(2))
        #expect(conto.worth == 5240)
        #expect(conto.spent == 1800)

        library.record(conto)
        #expect(library.accountMonth(of: "conto", through: "2026-10-31")?.value?.moneyOut == 1800)
        #expect(Self.estimates(library)["conto"] == nil)
    }

    @Test func anAccountWithItsNumberIsntEstimated() {
        var library = Self.library()
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: 4100))
        library.upsert(Trade(account: "broker", date: "2026-10-05", id: "oct", type: .deposit, amount: 500))
        #expect(Self.estimates(library).accounts.map(\.account) == ["fondo", "loan"])
    }

    @Test func moneyMovedToTheBrokerIsItsDeposit() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-10-06", id: "m", amount: -700,
                                statementClass: .transfer, otherAccount: "broker"))
        let broker = try #require(Self.estimates(library)["broker"])
        #expect(broker.paidIn == 700)
        library.record(broker)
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
            var broker = try #require(Self.estimates(done)["broker"])
            broker.paidIn = typed
            done.record(broker)
            let trades = done.trades(for: "broker").filter { $0.date == "2026-10-31" }
            #expect(trades.count == 2)
            let month = Valuator(library: done)
                .brokerageMonth(of: "broker", after: "2026-09-30", through: "2026-10-31", in: done)
            #expect(month?.depositsToAdd.isEmpty == true)
            // 2,000 in cash before.
            #expect(Valuator(library: done).tradeCash(of: "broker", on: "2026-10-31") == 2000 + typed)
        }
    }

    /// A check-in a few days after another isn't a month.
    @Test func aFewDaysBetweenTwoValuesArentAUsualMonth() throws {
        var library = Self.library()
        for day in ["2026-09-24", "2026-09-26", "2026-09-28"] as [CalendarDate] {
            library.upsert(Valuation(account: "fondo", date: day, balance: 10430, saved: 0))
        }
        let fondo = try #require(Self.estimates(library)["fondo"])
        #expect(fondo.paidIn == 100)

        // However many there are, the months before them still say it.
        for day in 11...23 {
            library.upsert(Valuation(account: "fondo", date: try #require(CalendarDate(year: 2026, month: 9, day: day)),
                                     balance: 10430, saved: 0))
        }
        #expect(Self.estimates(library)["fondo"]?.paidIn == 100)
    }

    /// A pension valued every quarter pays in three months at once, which
    /// the check-in says; one valued at each check-in doesn't.
    @Test func aQuarterlyPensionCountsThreeMonths() throws {
        var library = Self.library()
        library.removeValuation(ValuationKey(account: "fondo", date: "2026-08-31"))
        library.removeValuation(ValuationKey(account: "fondo", date: "2026-09-30"))
        let estimates = Self.estimates(library)
        #expect(estimates["fondo"]?.months == 3)
        let valuator = Valuator(library: library.with(estimates))
        #expect(valuator.longerSavings(after: "2026-09-30", through: "2026-10-31")
            == [LongerSaving(account: "fondo", amount: 300, months: 3)])

        // Money taken out over the three months lowers what was saved, so it's named too.
        library.upsert(Valuation(account: "fondo", date: "2026-10-31", balance: 9500, saved: -900))
        let out = Valuator(library: library)
        #expect(out.saved(after: "2026-09-30", through: "2026-10-31").byAccount["fondo"] == -900)
        #expect(out.longerSavings(after: "2026-09-30", through: "2026-10-31")
            == [LongerSaving(account: "fondo", amount: -900, months: 3)])

        let monthly = Self.library()
        let usual = Valuator(library: monthly.with(Self.estimates(monthly)))
        #expect(usual.longerSavings(after: "2026-09-30", through: "2026-10-31").isEmpty)
        // Every account's last check-in was two months ago: nothing is longer than the check-in's own.
        let late = Valuator(library: monthly.with(Self.estimates(monthly, on: "2026-11-30")))
        #expect(late.longerSavings(after: "2026-09-30", through: "2026-11-30").isEmpty)
    }

    /// An account whose file lists its holdings keeps them: the next prices
    /// still move it.
    @Test func confirmingHoldingsKeepsThem() throws {
        var library = Self.library()
        library.accounts["file"] = Account(id: "file", name: "From a file", kind: .pensionFund, currency: .eur,
                                           opened: "2020-01-01")
        for (date, quantity) in [("2026-08-31", 8), ("2026-09-30", 10)] as [(CalendarDate, Decimal)] {
            library.upsert(Valuation(account: "file", date: date, cash: 50,
                                     positions: [Position(instrument: "world", quantity: quantity)], saved: 100))
        }
        var estimate = try #require(Self.estimates(library)["file"])
        #expect(estimate.basis == .prices)
        #expect(estimate.held == 650)
        #expect(estimate.worth == 750)
        library.record(estimate)
        let kept = library.valuations(for: "file").last
        #expect(kept?.positions.first?.quantity == 10)
        #expect(kept?.cash == 150)
        #expect(kept?.saved == 100)

        // Worth less than its holdings: only what was typed is certain.
        estimate.worth = 500
        library.record(estimate)
        #expect(library.valuations(for: "file").last?.balance == 500)
    }

    /// Confirming every estimate leaves none, and the net worth is what the
    /// check-in showed.
    @Test func confirmingThemAllFinishesTheCheckIn() {
        var library = Self.library()
        let estimates = Self.estimates(library)
        let shown = Valuator(library: library.with(estimates)).netWorth(on: "2026-10-31").total
        // What it showed: 4,410 + 3,100 + 10,540 − 7,000 + 200,000, and the car at 17,000.
        #expect(shown == 228050)
        for estimate in estimates.accounts { library.record(estimate) }
        #expect(Self.estimates(library).isEmpty)
        #expect(Valuator(library: library).netWorth(on: "2026-10-31").total == shown)
        #expect(library.accountMonth(of: "conto", through: "2026-10-31")?.status == .typed)
    }

    @Test func theExampleLibrarysNextMonthIsEstimated() throws {
        let library = try Fixtures.exampleLibrary()
        let last = try #require(library.latestCheckInDate)
        let next = last.adding(months: 1).endOfMonth
        let estimates = Self.estimates(library, on: next)
        #expect(!estimates.isEmpty)
        let done = library.with(estimates)
        #expect(Self.estimates(done, on: next).isEmpty)
        let before = Valuator(library: library).netWorth(on: last).total
        let after = Valuator(library: done).netWorth(on: next).total
        #expect(abs(after - before) < before / 20)
    }
}
