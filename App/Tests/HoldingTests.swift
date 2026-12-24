import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// What an account holds in the new design (UI.md, "One holding" and
/// "Adding a trade"): its words, the price line and the pieces slider.
/// Made-up trades.
struct HoldingTests {
    private let locale = Locale(identifier: "en_US")
    private var words: HoldingWords { HoldingWords(currency: "USD", locale: locale) }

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
        #expect(words.pieces(row).text == "100 at $98.65")
        #expect(words.gain(1_865).text == "You’re up $1,865" && words.gain(-20).text == "You’re down $20")
        #expect(words.gain(0).text == "It’s worth what you paid")
        #expect(words.gainShare(0.331) == "up 33%" && words.gainShare(-0.04) == "down 4%")
        #expect(words.dividends(412)?.text == "$412 in dividends this year" && words.dividends(0) == nil)
        #expect(HoldingWords.taxIfSold(row, rate: d("0.26")) == d("484.90"))
        #expect(HoldingWords.taxIfSold(row, rate: nil) == nil)
    }

    @Test func aLossPaysNoTax() throws {
        let library = library([buy("2024-03-01", 10, "80")], prices: [("2026-11-30", "70")])
        #expect(HoldingWords.taxIfSold(try #require(onlyRow(library)), rate: d("0.26")) == 0)
    }

    @Test func anInstrumentsLook() {
        #expect(HoldingWords.emoji(Self.fund) == "🌍" && HoldingWords.color(Self.fund) == .violet)
        #expect(HoldingWords.kind(Self.fund) == "ETF, WRLD")
        var mixed = Self.fund
        mixed.assetClasses = ["equity": d("0.4"), "bonds": d("0.6")]
        #expect(HoldingWords.emoji(mixed) == "🏛️" && HoldingWords.color(mixed) == .blue)
        #expect(HoldingWords.color(nil) == .grey)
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
        let line = PriceLine(try #require(onlyRow(library)), prices: library.prices(for: "world"), trades: trades,
                             currency: "USD", through: "2026-11-30")
        #expect(line.points.map(\.value) == [45, 50] && line.paid == 40)
    }

    // MARK: Adding a trade

    @Test func theSliderForPieces() {
        let buying = PieceDial(buying: 8)
        #expect(buying.limit == 40 && buying.quantity(at: 0.2) == 8 && buying.quantity(at: 1) == 40)
        #expect(buying.position(of: 8) == 0.2 && buying.position(of: 100) == 1 && buying.position(of: nil) == 0)
        #expect(PieceDial(buying: nil).limit == 40)
        let coins = PieceDial(buying: d("0.02"))
        #expect(coins.limit == d("0.08") && coins.quantity(at: 0.25) == d("0.02"))
        let selling = PieceDial(selling: d("337.5"))
        #expect(selling.quantity(at: 1) == d("337.5") && selling.quantity(at: 0.5) == 170)
        #expect(PieceDial(selling: 0).position(of: 5) == 1)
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
        #expect(words.afterwards(1_008, unit: .share).text == "1,008 afterwards")
        #expect(words.afterwards(d("0.5"), unit: "BTC").text == "0.5 BTC afterwards")
        #expect(words.afterwards(-1, unit: .share).text == "That’s more than you hold")
    }
}
