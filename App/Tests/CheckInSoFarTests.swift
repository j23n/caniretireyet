import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The check-in's month so far (UI.md, "Check-in"), on the example library's
/// latest check-in.
struct CheckInSoFarTests {
    @Test func theBarsPartsAddUpToTheChange() throws {
        let library = PreviewLibrary.library
        let valuator = Valuator(library: library)
        let date = PreviewLibrary.latestCheckIn
        let from = try #require(valuator.checkInGroups(on: date, in: library).from)
        let rate = valuator.savingsRate(from: from.adding(days: 1), through: date)
        let change = valuator.change(from: from, to: date)
        let split = valuator.savedSplit(of: change)
        let soFar = CheckInSoFar(rate: rate, split: split)
        let markets = split.market + split.other
        #expect(soFar.markets == markets)
        // Decimal division leaves differences in the last of its 38 digits.
        let gap = abs(soFar.netSaved + soFar.markets + soFar.lost - change.total.change)
        let tolerance = Decimal(sign: .plus, exponent: -6, significand: 1)
        #expect(gap < tolerance)
        #expect(soFar.saved == rate?.saved ?? 0)
        let amounts = soFar.wentTo.map(\.amount)
        let sorted = amounts.sorted(by: >)
        #expect(amounts == sorted)
        #expect(!amounts.contains(0))
    }

    @Test func theLineOverTheAccountsSaysHowManyAreToGo() {
        #expect(CheckInWording.toGo(5, of: 5) == "5 accounts to go")
        #expect(CheckInWording.toGo(2, of: 5) == "2 of 5 accounts to go")
        #expect(CheckInWording.toGo(1, of: 1) == "1 account to go")
    }

    @Test func aMissingNumberSaysItsLastOne() {
        let locale = Locale(identifier: "en_US")
        var account = Account(id: "a", name: "A", kind: .cash, currency: .usd, opened: "2020-01-01")
        var missing = MissingNumber(account: "a", date: "2026-12-31", last: "2026-11-30", asks: .spending, worth: 13_852)
        func last() -> String { CheckInWording.last(missing, account: account, locale: locale).text }
        #expect(last() == "$13,852 on Nov 30")
        missing.lines = 42
        #expect(last() == "42 lines, without the bank's balance")
        missing.lines = 0
        missing.asks = .holdings
        #expect(last() == "$13,852 at Dec 31 prices")
        missing.asks = .worth
        account.tags = ["estimate"]
        #expect(last() == "About $13,852, from setup")
        #expect(CheckInWording.longer(LongerSaving(account: "a", amount: 500, months: 3), account: account,
                                      locale: locale).text == "Counts 3 months of A: $500.")
    }

    /// Whole units that add up to the rounded change, 1,001.
    @Test func theBarsPartsAreWholeAndStillAddUp() {
        let split = ValueChange(start: 0, market: Decimal(string: "0.4") ?? 0, saved: Decimal(string: "1000.4") ?? 0,
                                other: 0, end: Decimal(string: "1000.8") ?? 0)
        let text = CheckInSoFar(rate: nil, split: split).split(currency: .usd, locale: Locale(identifier: "en_US")).text
        #expect(text == "saved +$1,000 · markets +$1")
    }

    @Test func withoutAMonthItsAllZero() {
        let soFar = CheckInSoFar(rate: nil, split: nil)
        #expect(soFar.saved == 0)
        #expect(soFar.rate == nil)
        #expect(soFar.wentTo.isEmpty)
        let split = soFar.split(currency: .eur, locale: Locale(identifier: "en_US"))
        #expect(split.parts.count > 1)
    }
}
