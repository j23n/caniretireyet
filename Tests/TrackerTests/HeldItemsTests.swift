import Foundation
import Model
import Testing
import Tracker

/// What all of your accounts hold together, in a made-up library.
struct HeldItemsTests {
    private static let date: CalendarDate = "2026-11-30"

    private static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                    valuation: .balance),
            Account(id: "other-broker", name: "Other", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                    valuation: .balance),
            Account(id: "fondo", name: "Fondo", kind: .pensionFund, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
        ])
        library.instruments["world"] = Instrument(id: "world", name: "World", kind: .etf, currency: .eur, unit: .share,
                                                  assetClasses: .single(.equity))
        library.upsert(PriceRecord(instrument: "world", date: date, price: 100, currency: .eur))
        library.upsert(Valuation(account: "conto", date: date, balance: 900))
        library.upsert(Valuation(account: "broker", date: date, cash: 100,
                                 positions: [Position(instrument: "world", quantity: 10)]))
        library.upsert(Valuation(account: "other-broker", date: date,
                                 positions: [Position(instrument: "world", quantity: 20)]))
        library.upsert(Valuation(account: "fondo", date: date, balance: 6_000))
        library.upsert(Valuation(account: "mutuo", date: date, balance: -50_000))
        return library
    }

    @Test func oneThingIsOneItemOverEveryAccount() {
        let items = Valuator(library: Self.library()).heldItems(on: Self.date)
        #expect(items.map(\.kind) == [.account("fondo"), .instrument("world"), .cash])
        #expect(items.map(\.value) == [6_000, 3_000, 1_000])
        #expect(items.map(\.share) == [0.6, 0.3, 0.1])
        #expect(items.map { $0.parts.map(\.account) } == [["fondo"], ["other-broker", "broker"], ["conto", "broker"]])
        #expect(items.map { $0.parts.map(\.value) } == [[6_000], [2_000, 1_000], [900, 100]])
    }

    /// Before any value there's nothing to list.
    @Test func nothingHeld() {
        #expect(Valuator(library: Self.library()).heldItems(on: "2019-12-31").isEmpty)
    }
}
