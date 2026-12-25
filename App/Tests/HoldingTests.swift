import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// One thing an account holds (UI.md, "One holding" and "Adding a trade"):
/// its words, and its price against what was paid.
/// Made-up trades.
struct HoldingTests {
    private let locale = Locale(identifier: "en_US")
    private var words: HoldingWords { HoldingWords(locale: locale) }

    private static let fund = Instrument(id: "world", name: "World shares", kind: .etf, currency: "USD", unit: .share,
                                         assetClasses: ["equity": 1], ticker: "WRLD")

    private func d(_ text: String) -> Decimal { Decimal(string: text) ?? 0 }

    private func library(_ trades: [Trade], prices: [(CalendarDate, String)], currency: CurrencyCode = "USD")
        -> Library {
        var library = Library(accounts: [
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: currency, opened: "2020-01-01"),
        ])
        library.instruments["world"] = Self.fund
        trades.forEach { library.upsert($0) }
        for (date, price) in prices {
            library.upsert(PriceRecord(instrument: "world", date: date, price: d(price), currency: "USD"))
        }
        return library
    }

    private func onlyRow(_ library: Library, on date: CalendarDate = "2026-11-30") -> AccountHoldingRow? {
        Valuator(library: library).holdings(of: "broker", on: date).first
            .map { AccountHoldingRow(holding: $0, name: "World shares", unit: .share) }
    }

    private func buy(_ date: CalendarDate, _ quantity: Decimal, _ price: String) -> Trade {
        Trade(account: "broker", date: date, type: .buy, instrument: "world", quantity: quantity, price: d(price))
    }

    // MARK: What it's worth

    @Test func whatItSays() throws {
        let library = library([buy("2024-03-01", 100, "80")], prices: [("2024-03-01", "80"), ("2026-11-30", "98.65")])
        let row = try #require(onlyRow(library))
        #expect(words.quantity(row.quantity, unit: .share).text == "100")
        #expect(words.quantity(d("0.5"), unit: "BTC").text == "0.5 BTC")
        #expect(words.gain(0.331) == "33% more than you paid" && words.gain(-0.04) == "4% less than you paid")
        #expect(HoldingWords.pieces(.share) == "Shares" && HoldingWords.pieces("BTC") == "Quantity")
        #expect(HoldingWords.taxIfSold(row, rate: d("0.26")) == d("484.90"))
        #expect(HoldingWords.taxIfSold(row, rate: nil) == nil)
    }

    @Test func aLossPaysNoTax() throws {
        let library = library([buy("2024-03-01", 10, "80")], prices: [("2026-11-30", "70")])
        #expect(HoldingWords.taxIfSold(try #require(onlyRow(library)), rate: d("0.26")) == 0)
    }

    // MARK: Its price

    @Test func thePriceSinceItWasBought() throws {
        let trades = [buy("2024-03-01", 100, "80"), buy("2025-03-01", 100, "100")]
        let prices: [(CalendarDate, String)] = [
            ("2023-12-31", "70"), ("2024-06-30", "85"), ("2025-06-30", "99"), ("2026-11-30", "110"),
        ]
        let library = library(trades, prices: prices)
        let row = try #require(onlyRow(library))
        let line = PriceLine(row, prices: library.prices(for: "world"), trades: trades, currency: "USD",
                             through: "2026-11-30")
        #expect(line.points.map(\.value) == [85, 99, 110])
        #expect(line.paid == 90 && line.since == "2024-03-01")
        #expect(line.range.contains(85) && line.range.contains(110) && !line.range.contains(0))
        // The label of what was paid has room over its line, not under it.
        #expect(!line.labelIsUnder)
        // Paid in another currency than the price's, there's no line for it.
        let other = PriceLine(row, prices: library.prices(for: "world"), trades: trades, currency: "EUR",
                              through: "2026-11-30")
        #expect(other.paid == nil && other.points.count == 3)
    }

    /// The price before a split was for another number of pieces.
    @Test func aSplitStartsTheLineAgain() throws {
        let trades = [buy("2024-03-01", 100, "80"),
                      Trade(account: "broker", date: "2025-01-10", type: .split, instrument: "world", ratio: 2)]
        let library = library(trades, prices: [("2024-06-30", "85"), ("2025-01-31", "45"), ("2026-11-30", "50")])
        let row = try #require(onlyRow(library))
        let line = PriceLine(row, prices: library.prices(for: "world"), trades: trades,
                             currency: "USD", through: "2026-11-30")
        #expect(line.points.map(\.value) == [45, 50] && line.paid == 40)
    }

    // MARK: Adding a trade

    @Test func howMuchAStepIs() {
        #expect(HoldingWords.step(.share, usual: 3) == 1 && HoldingWords.step(nil, usual: nil) == 1)
        #expect(HoldingWords.step("BTC", usual: d("0.02")) == d("0.001"))
        #expect(HoldingWords.step("g", usual: 250) == 1 && HoldingWords.step("g", usual: 0) == 1)
    }

    @Test func whatATradeMoves() throws {
        var draft = TradeDraft(date: "2026-11-26", instrument: "world", quantity: 8, price: d("98.65"), fees: 1)
        let same = try #require(FXTable(library: library([], prices: [])).quote(from: "USD", to: "USD",
                                                                                on: "2026-11-26"))
        #expect(draft.cashEffect(at: same) == d("-790.20") && draft.cashEffect(at: nil) == nil)
        #expect(draft.trade(in: "broker")?.settlement == nil)
        draft.isPaidOutside = true
        #expect(draft.trade(in: "broker")?.settlement == .external)
        draft.type = .dividend
        draft.amount = 96
        #expect(draft.cashEffect(at: nil) == 96 && draft.trade(in: "broker")?.settlement == nil)
    }

    @Test func aTradesWords() {
        #expect(HoldingWords.verb(.buy) == "You pay" && HoldingWords.verb(.sell) == "You get")
        #expect(HoldingWords.button(.dividend) == "Add This Dividend" && HoldingWords.title(.deposit) == "Money in")
        #expect(words.afterwards(1_008, unit: .share).text == "1,008 shares afterwards")
        #expect(words.afterwards(d("0.5"), unit: "BTC").text == "0.5 BTC afterwards")
        #expect(words.lastTime(3).text == "3 last time")
        #expect(words.afterwards(-1, unit: .share).text == "That’s more than you hold")
    }
}
