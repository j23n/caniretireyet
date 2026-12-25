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

    @Test func theLineOverTheAccountsSaysHowManyAreEstimated() {
        let one = AccountEstimate(account: "conto", date: "2026-10-31", last: "2026-09-30", basis: .usualMonth,
                                  moves: .moneyInOut, worth: 4900)
        var estimates = CheckInEstimates(date: "2026-10-31", accounts: [one])
        #expect(CheckInWording.left(estimates, of: 5) == "1 of 5 accounts is still estimated")
        #expect(CheckInWording.left(estimates, of: 1) == "Your account is estimated")
        var other = one
        other.account = "fondo"
        estimates = CheckInEstimates(date: "2026-10-31", accounts: [one, other])
        #expect(CheckInWording.left(estimates, of: 5) == "2 of 5 accounts are still estimated")
        #expect(CheckInWording.left(estimates, of: 2) == "All 2 accounts are estimated")
        #expect(CheckInWording.left(nil, of: 5) == "Every number is in")
        #expect(CheckInWording.monthTitle("October", left: 2) == "October as usual")
        #expect(CheckInWording.monthTitle("October", left: 0) == "October")
    }

    @Test func anEstimateSaysWhatItStandsOn() {
        let locale = Locale(identifier: "en_US")
        let conto = Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")
        let loan = Account(id: "loan", name: "Loan", kind: .loan, currency: .eur, opened: "2020-01-01")
        var estimate = AccountEstimate(account: "conto", date: "2026-10-31", last: "2026-09-30", basis: .usualMonth,
                                       moves: .moneyInOut, worth: 4900, cameIn: 3400, spent: 2140)
        #expect(CheckInWording.why(estimate, account: conto, locale: locale).text
            == "You usually spend about €2,140")
        estimate.basis = .lines(38)
        #expect(CheckInWording.why(estimate, account: conto, locale: locale).text
            == "From 38 lines, without the bank's balance")
        estimate.basis = .prices
        estimate.paidIn = 500
        #expect(CheckInWording.why(estimate, account: conto, locale: locale).text
            == "Its latest prices and €500 paid in")
        estimate.basis = .usualMonth
        #expect(CheckInWording.why(estimate, account: loan, locale: locale).text
            == "Your last value and the usual payment")
        let fondo = Account(id: "fondo", name: "Fondo", kind: .pensionFund, currency: .eur, opened: "2020-01-01")
        estimate.moves = .paidIn
        estimate.months = 3
        #expect(CheckInWording.why(estimate, account: fondo, locale: locale).text
            == "Your last value and €500 paid in over 3 months")
        #expect(CheckInWording.longer(LongerSaving(account: "fondo", amount: 500, months: 3), account: fondo,
                                      locale: locale).text == "Counts 3 months of Fondo: €500.")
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

    @Test func theSavedLineSaysHowManyAreDone() {
        let locale = Locale(identifier: "en_US")
        var groups = CheckInGroups(date: "2026-10-31", from: "2026-09-30", money: [], investments: [],
                                   typed: [TypedCheckInAccount(account: "car", last: nil, estimate: 100,
                                                               isUpdated: false)],
                                   others: [])
        let line = CheckInWording.savedLine(on: "2026-10-31", groups: groups, locale: locale)
        #expect(line.hasSuffix(" · 1 account done · change it later from the check-in\u{2019}s date menu"))
        groups.typed = [TypedCheckInAccount(account: "car", last: nil, estimate: nil, isUpdated: false)]
        #expect(CheckInWording.savedLine(on: "2026-10-31", groups: groups, locale: locale)
            .contains("0 of 1 account done"))
    }
}
