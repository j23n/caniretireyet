import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Confirming an estimated number, or typing over it (UI.md, "Check-in").
struct CheckInNumberFormTests {
    private let locale = Locale(identifier: "en_US")
    private let conto = Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")

    private var estimate: AccountEstimate {
        AccountEstimate(account: "conto", date: "2026-10-31", last: "2026-09-30", basis: .usualMonth,
                        moves: .moneyInOut, opening: 4000, worth: 4900, cameIn: 3000, spent: 2100)
    }

    @Test func untouchedItIsTheEstimate() {
        let form = CheckInNumberForm(estimate, of: conto, locale: locale)
        #expect(form.fields == [.worth, .cameIn, .spent, .tax])
        #expect(form.isAsEstimated)
        #expect(form.number(locale: locale) == estimate)
    }

    /// 200 less than estimated was most likely spent, until spending is
    /// typed itself.
    @Test func spendingFollowsTheBalanceUntilItsTyped() throws {
        var form = CheckInNumberForm(estimate, of: conto, locale: locale)
        form.type("4700", in: .worth, locale: locale)
        var number = try #require(form.number(locale: locale))
        #expect(number.worth == 4700)
        #expect(number.spent == 2300)
        #expect(number.moved == 0)
        form.type("2000", in: .spent, locale: locale)
        form.type("4600", in: .worth, locale: locale)
        number = try #require(form.number(locale: locale))
        #expect(number.spent == 2000)
        #expect(number.moved == -400)
    }

    @Test func whatCantBeReadIsNoNumber() {
        var form = CheckInNumberForm(estimate, of: conto, locale: locale)
        form.type("abc", in: .worth, locale: locale)
        #expect(form.number(locale: locale) == nil)
    }

    @Test func anAccountWithTradesAsksOnlyWhatWasPaidIn() throws {
        var broker = estimate
        broker.moves = .paidIn
        broker.basis = .prices
        broker.recordsTrades = true
        broker.worth = 12_500
        broker.paidIn = 500
        var form = CheckInNumberForm(broker, of: Account(id: "broker", name: "Broker", kind: .brokerage,
                                                         currency: .eur, opened: "2020-01-01"), locale: locale)
        #expect(form.fields == [.paidIn])
        form.type("800", in: .paidIn, locale: locale)
        #expect(try #require(form.number(locale: locale)).worth == 12_800)
    }
}
