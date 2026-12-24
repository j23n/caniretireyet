import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The new design's Accounts (UI.md, "The Accounts screen"): its sentences,
/// each kind's look, and the bands over time. A made-up household.
struct AccountsHomeTests {
    private let words = AccountsHomeWords(currency: "USD", locale: Locale(identifier: "en_US"))

    private static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "carta", name: "Carta", kind: .creditCard, currency: .eur, opened: "2020-01-01"),
            Account(id: "casa", name: "Casa", kind: .property, currency: .eur, opened: "2020-01-01"),
            Account(id: "vecchio", name: "Vecchio", kind: .cash, currency: .eur, opened: "2020-01-01",
                    closed: "2026-01-31"),
        ])
        for (account, date, balance): (AccountID, CalendarDate, Decimal) in [
            ("conto", "2026-08-31", 1_000), ("casa", "2026-08-31", 200_000), ("carta", "2026-08-31", -1_500),
            ("conto", "2026-09-30", 3_000), ("casa", "2026-09-30", 210_000),
        ] {
            library.upsert(Valuation(account: account, date: date, balance: balance))
        }
        return library
    }

    @Test func howItChanged() {
        #expect(words.change(3652, since: "2026-10", today: "2026-11-30").text == "$3,652 more than in October")
        #expect(words.change(-20, since: "2025-12", today: "2026-01-20").text == "$20 less than in December 2025")
        #expect(words.change(Decimal(string: "0.3") ?? 0, since: "2026-10", today: "2026-11-30").text
            == "The same as in October")
        #expect(words.changeInAYear(39_150).text == "$39,150 more than a year ago")
    }

    @Test func whatItPaysForAndWhatsOwed() {
        #expect(words.paysForLife(186_550, of: 341_150)?.text
            == "$186,550 of it can pay for a life without work.")
        #expect(words.paysForLife(500, of: 500) == nil && words.paysForLife(0, of: 500) == nil)
        #expect(words.owed(6000)?.text == "What you owe on loans, $6,000, is taken off.")
        #expect(words.owed(0) == nil)
    }

    @Test func aPartBelowZeroIsNamed() {
        let words = AccountsHomeWords(currency: .eur, locale: Locale(identifier: "en_US"))
        let have = Valuator(library: Self.library()).whatYouHave(on: "2026-08-31")
        #expect(words.belowZero(have).map(\.text) == ["Cash: €500 below zero, which is taken off too."])
    }

    @Test func eachKindsLook() {
        #expect(AccountsHomeWords.name(.home, homeHasMortgage: true) == "Home, your part")
        #expect(AccountsHomeWords.emoji(.cash as AccountKind) == "💳")
        #expect(AccountsHomeWords.color(.creditCard as AccountKind) == .grey)
        #expect(AccountsHomeWords.color(.cash as AccountKind) == .yellow)
        // No two parts share a color.
        #expect(Set(HavePart.allCases.map { AccountsHomeWords.color($0) }).count == HavePart.allCases.count)
    }

    /// Cash owed more than it had in August, so it has no height then.
    @Test func theBandsStandOnEachOther() {
        let valuator = Valuator(library: Self.library())
        let bands = HaveBands(valuator.whatYouHad(through: "2026-09-30")).bands
        let parts = bands.map(\.part)
        #expect(parts == [.home, .cash])
        #expect(bands.first?.points.map(\.high) == [200_000, 210_000])
        #expect(bands.last?.points.map(\.low) == [200_000, 210_000])
        #expect(bands.last?.points.map(\.high) == [200_000, 211_500])
        #expect(HaveBands([]).bands.isEmpty)
    }

    @Test func theAccountsOfAPart() {
        let library = Self.library()
        #expect(Set(library.accounts(in: .cash, on: "2026-09-30").map(\.id)) == ["conto", "carta"])
        #expect(library.accounts(in: .pension, on: "2026-09-30").isEmpty)
    }
}
