import Foundation
import Model
import TestSupport
import Testing
import Tracker

/// What an account's page says of its history: what went in and what it
/// grew by, what was paid, what came in and went out, and when a debt ends.
struct AccountStoryTests {
    private static let end: CalendarDate = "2026-11-30"

    private func account(_ kind: AccountKind, valuation: ValuationMode? = nil) -> Library {
        Library(accounts: [Account(id: "a", name: "A", kind: kind, currency: .eur, opened: "2025-01-01",
                                   valuation: valuation)])
    }

    private func balance(_ date: CalendarDate, _ amount: Decimal, saved: Decimal? = nil, interest: Decimal? = nil)
        -> Valuation {
        Valuation(account: "a", date: date, balance: amount, saved: saved, interest: interest)
    }

    // MARK: This year

    @Test func aPensionSplitsItsYearIntoWhatWasPaidInAndMarkets() throws {
        var library = account(.pensionFund)
        library.upsert(balance("2025-12-31", 10_000))
        library.upsert(balance("2026-06-30", 11_500, saved: 1_000))
        library.upsert(balance("2026-09-30", 12_100, saved: 500))
        let year = try #require(Valuator(library: library).growthThisYear(of: "a", through: Self.end))
        #expect(year == AccountGrowth(from: "2025-12-31", to: "2026-09-30", putIn: 1_500, growth: 600))
        #expect(year.isFromNewYear)
    }

    @Test func savingsGrowByTheirInterest() throws {
        var library = account(.savings)
        library.upsert(balance("2025-12-31", 5_000))
        library.upsert(balance("2026-01-31", 5_410, interest: 10))
        let year = try #require(Valuator(library: library).growthThisYear(of: "a", through: Self.end))
        #expect(year.putIn == 400)
        #expect(year.growth == 10)
    }

    @Test func anAccountThatStartedThisYearCountsFromItsFirstValue() throws {
        var library = account(.savings)
        library.upsert(balance("2026-03-10", 1_000))
        library.upsert(balance("2026-04-30", 1_200))
        let year = try #require(Valuator(library: library).growthThisYear(of: "a", through: Self.end))
        #expect(year.from == "2026-03-10")
        #expect(!year.isFromNewYear)
        #expect(year.putIn == 200)
    }

    @Test func aYearWithAnUnknownPaymentIsLeftOut() {
        var library = account(.pensionFund)
        library.upsert(balance("2025-12-31", 10_000))
        library.upsert(balance("2026-06-30", 11_500))
        #expect(Valuator(library: library).growthThisYear(of: "a", through: Self.end) == nil)
        #expect(Valuator(library: library).worthWithoutGrowth(of: "a", on: ["2025-12-31", "2026-06-30"]).isEmpty)
    }

    @Test func oneValueHasNoYear() {
        var library = account(.savings)
        library.upsert(balance("2026-03-10", 1_000))
        #expect(Valuator(library: library).growthThisYear(of: "a", through: Self.end) == nil)
    }

    // MARK: The second line

    @Test func withoutMarketsAnAccountHasWhatWasPutIn() {
        var library = account(.pensionFund)
        library.upsert(balance("2025-12-31", 10_000))
        library.upsert(balance("2026-06-30", 11_500, saved: 1_000))
        library.upsert(balance("2026-09-30", 12_100, saved: 500))
        let points = Valuator(library: library).worthWithoutGrowth(
            of: "a", on: ["2025-12-31", "2026-06-30", "2026-09-30"])
        #expect(points.map(\.value) == [10_000, 11_000, 11_500])
    }

    @Test func whatWasPaidIsTheCostOfWhatsHeldAndItsCash() throws {
        var library = account(.brokerage, valuation: .trades)
        library.instruments["world"] = Instrument(id: "world", name: "World", kind: .etf, currency: .eur, unit: .share,
                                                  assetClasses: .single(.equity))
        library.upsert(PriceRecord(instrument: "world", date: "2026-01-10", price: 100, currency: .eur))
        library.upsert(PriceRecord(instrument: "world", date: Self.end, price: 130, currency: .eur))
        library.upsert(Trade(account: "a", date: "2026-01-09", id: "in", type: .deposit, amount: 1_200))
        library.upsert(Trade(account: "a", date: "2026-01-10", id: "buy", type: .buy, instrument: "world",
                             quantity: 10, price: 100))
        let valuator = Valuator(library: library)
        #expect(valuator.paid(for: "a", on: Self.end) == 1_200)
        #expect(valuator.value(of: "a", on: Self.end)?.knownValue == 1_500)
        let year = try #require(valuator.growthThisYear(of: "a", through: Self.end))
        #expect(year.growth == 300)
    }

    @Test func aBalanceWasntPaidFor() {
        var library = account(.pensionFund)
        library.upsert(balance("2025-12-31", 10_000))
        #expect(Valuator(library: library).paid(for: "a", on: Self.end) == nil)
    }

    // MARK: In and out

    @Test func aMonthWithTwoValuesAddsThemUp() {
        var library = account(.cash)
        library.upsert(balance("2026-09-30", 1_000))
        library.upsert(Valuation(account: "a", date: "2026-10-15", balance: 2_500, moneyIn: 2_000, moneyOut: 500))
        library.upsert(Valuation(account: "a", date: "2026-10-31", balance: 1_800, moneyIn: 0, moneyOut: 300))
        library.upsert(Valuation(account: "a", date: "2026-11-30", balance: 2_000, moneyIn: 2_000, moneyOut: 1_800))
        let valuator = Valuator(library: library)
        #expect(valuator.moneyMonths(of: "a", through: Self.end, limit: 12) == [
            AccountMoneyMonth(month: "2026-10", cameIn: 2_000, wentOut: 800, moved: -400),
            AccountMoneyMonth(month: "2026-11", cameIn: 2_000, wentOut: 1_800, moved: 0),
        ])
        #expect(valuator.moneyMonths(of: "a", through: Self.end, limit: 1).map(\.month) == ["2026-11"])
    }

    // MARK: Debts

    @Test func aDebtEndsAtThePaceOfItsLastYear() throws {
        var library = account(.mortgage)
        library.upsert(balance("2025-09-30", -20_000))
        library.upsert(balance("2025-11-30", -12_000))
        library.upsert(balance("2026-11-30", -6_000))
        let valuator = Valuator(library: library)
        // 6.000 in the last year and 6.000 to go: a year from now, whatever was paid before.
        #expect(valuator.paidOff("a", asOf: Self.end) == "2027-11-30")
        #expect(valuator.growthThisYear(of: "a", through: Self.end)?.putIn == 6_000)
    }

    @Test func aDebtThatGrowsOrIsNewHasNoEnd() {
        var library = account(.loan)
        library.upsert(balance("2026-10-31", -5_000))
        library.upsert(balance("2026-11-30", -4_000))
        #expect(Valuator(library: library).paidOff("a", asOf: Self.end) == nil)
        library.upsert(balance("2025-11-30", -3_000))
        #expect(Valuator(library: library).paidOff("a", asOf: Self.end) == nil)
    }

    // MARK: The example library

    @Test func theUSExampleReadsAsItsMockupDid() throws {
        let valuator = Valuator(library: try Fixtures.usExampleLibrary())
        let brokerage = try #require(valuator.growthThisYear(of: "brokerage", through: Self.end))
        #expect(brokerage.putIn == 11_000)
        #expect(brokerage.growth.rounded(scale: 0) == 10_719)
        let savings = try #require(valuator.growthThisYear(of: "savings", through: Self.end))
        #expect(savings.putIn == 4_400)
        #expect(savings.growth == Decimal(string: "1013.06"))
        let checking = try #require(valuator.moneyMonths(of: "checking", through: Self.end, limit: 12).last)
        #expect(checking.cameIn == 6_100)
        #expect(checking.moved == -1_400)
    }
}
