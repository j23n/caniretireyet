import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Typing an account's number in a check-in, or confirming what it holds
/// (UI.md, "Check-in").
struct CheckInNumberFormTests {
    private let locale = Locale(identifier: "en_US")

    private func form(_ kind: AccountKind, asks: MissingNumber.Asks, worth: Decimal = 4000,
                      movedIn: Decimal = 0) -> CheckInNumberForm {
        CheckInNumberForm(
            MissingNumber(account: "a", date: "2026-10-31", last: "2026-09-30", asks: asks, worth: worth,
                          movedIn: movedIn),
            of: Account(id: "a", name: "A", kind: kind, currency: .eur, opened: "2020-01-01"), locale: locale)
    }

    /// Nothing is filled in, so nothing can be saved by mistake.
    @Test func itStartsEmpty() {
        let form = form(.cash, asks: .spending)
        #expect(form.fields == [.worth, .cameIn, .movedOut])
        #expect(form.fields.allSatisfy { form[$0].isEmpty })
        #expect(form.number == nil)
        #expect(!form.isReady && !form.isConfirmed)
    }

    @Test func whatIsLeftOfACurrentAccountWasSpent() {
        var form = form(.cash, asks: .spending)
        form[.worth] = "4,700"
        // More in it than before, and nothing said to have come in.
        #expect(form.rest == -700 && !form.isReady)
        form[.cameIn] = "3000"
        form[.movedOut] = "500"
        #expect(form.rest == 1800 && form.isReady)
        #expect(form.number == TypedNumber(worth: 4700, cameIn: 3000, movedOut: 500))
        form[.cameIn] = "abc"
        #expect(form.number == nil && !form.isReady)
    }

    @Test func whatIsLeftOfSavingsIsInterest() {
        var form = form(.savings, asks: .interest)
        #expect(form.fields == [.worth, .paidIn])
        form[.worth] = "4520"
        form[.paidIn] = "500"
        #expect(form.rest == 20 && form.isReady)
    }

    @Test func aDebtIsTypedAsWhatsOwed() {
        var form = form(.loan, asks: .worth, worth: -7200)
        #expect(form.fields == [.worth])
        form[.worth] = "7000"
        #expect(form.number == TypedNumber(worth: -7000))
        #expect(form.rest == nil && form.isReady)
    }

    @Test func holdingsAreConfirmedUntilSomethingIsTyped() {
        var form = form(.brokerage, asks: .holdings, worth: 12_000)
        #expect(form.fields == [.paidIn])
        #expect(form.isConfirmed && form.isReady)
        #expect(form.number == TypedNumber(worth: 12_000))
        form[.paidIn] = "800"
        #expect(!form.isConfirmed)
        #expect(form.number == TypedNumber(worth: 12_800, paidIn: 800))
        form[.paidIn] = ""
        #expect(form.isConfirmed)
    }

    /// Money other accounts moved to it is in their lines, so it's filled in.
    @Test func whatOtherAccountsMovedIsPaidIn() {
        let form = form(.brokerage, asks: .holdings, worth: 12_000, movedIn: 700)
        #expect(form[.paidIn] == "700")
        #expect(form.isConfirmed)
        #expect(form.number == TypedNumber(worth: 12_700, paidIn: 700))
    }
}
