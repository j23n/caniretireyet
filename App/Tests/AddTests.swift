import Foundation
import Model
import Testing
@testable import CanIRetireYet

/// What the "+" of the new design offers (UI.md, "Adding").
struct AddTests {
    private let today: CalendarDate = "2026-11-15"

    private static func library() -> Library {
        Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "casa", name: "Casa", kind: .property, currency: .eur, opened: "2020-01-01",
                    values: .typed),
            Account(id: "vecchia", name: "Vecchia casa", kind: .property, currency: .eur, opened: "2020-01-01",
                    closed: "2026-10-31", values: .typed),
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                    valuation: .trades),
            Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur, opened: "2020-01-01",
                    values: .typed),
        ])
    }

    /// A balance and a trade need an account, and something ahead a plan.
    @Test func offersWhatTheLibraryHasAPlaceFor() {
        #expect(AddChoice.allCases.filter { $0.isOffered(in: Library(), on: today) } == [.files, .cash, .account])
        #expect(AddChoice.allCases.filter { $0.isOffered(in: Self.library(), on: today) }
            == [.files, .cash, .balance, .trade, .account])
        #expect(AddChoice.somethingAhead.isOffered(in: PreviewLibrary.library, on: today))
    }

    @Test func theAccountsItCanBeFor() {
        let library = Self.library()
        #expect(AddChoice.balance.accounts(in: library, on: today).map(\.id) == ["casa"])
        #expect(AddChoice.cash.accounts(in: library, on: today).map(\.id) == ["wallet"])
        #expect(AddChoice.trade.accounts(in: library, on: today).map(\.id) == ["broker"])
        #expect(AddChoice.files.accounts(in: library, on: today).isEmpty)
    }
}
