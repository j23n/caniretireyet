import Foundation
import Model
import Tracker

/// The words of one thing an account holds (``HoldingScreen``) and of a
/// trade typed in (``AddTradeSheet``).
struct HoldingWords {
    var locale: Locale = .current

    // MARK: What it's worth

    /// Beside the gain: "65% more than you paid".
    func gain(_ fraction: Double) -> String {
        let percent = AmountFormat.percent(abs(fraction), digits: 0, locale: locale)
        return "\(percent) \(fraction < 0 ? "less" : "more") than you paid"
    }

    /// What the pieces are called: "Shares", else "Quantity".
    static func pieces(_ unit: InstrumentUnit?) -> String {
        unit == nil || unit == .share ? "Shares" : "Quantity"
    }

    /// "327", "0.5 BTC".
    func quantity(_ quantity: Decimal, unit: InstrumentUnit?) -> AmountSentence {
        QuantityFormat.quantitySentence(quantity, unit: self.unit(unit), locale: locale)
    }

    /// Shares are counted without a unit.
    private func unit(_ unit: InstrumentUnit?) -> String? {
        unit.flatMap { $0 == .share ? nil : QuantityFormat.unit($0) }
    }

    /// What selling all of it would cost in tax on what it grew, at the
    /// plan's rate. `nil` without a rate or a known cost.
    static func taxIfSold(_ row: AccountHoldingRow, rate: Decimal?) -> Decimal? {
        guard let gain = row.gain, let rate else { return nil }
        return (max(0, gain) * rate).rounded(scale: 2)
    }

    // MARK: A trade

    /// What the menu of the other types calls one.
    static func title(_ type: TradeType) -> String {
        switch type {
        case .deposit: "Money in"
        case .withdrawal: "Money out"
        default: TradeTypeDisplay.name(type)
        }
    }

    /// Over the amount the trade moves.
    static func verb(_ type: TradeType) -> String {
        switch type {
        case .buy, .fee, .tax: "You pay"
        case .deposit: "You move in"
        case .withdrawal: "You take out"
        default: "You get"
        }
    }

    static func button(_ type: TradeType) -> String {
        switch type {
        case .buy: "Add This Purchase"
        case .sell: "Add This Sale"
        case .dividend: "Add This Dividend"
        case .deposit, .withdrawal: "Add This Transfer"
        default: "Add It"
        }
    }

    /// "330 shares afterwards", with the pieces an amount.
    func afterwards(_ quantity: Decimal, unit: InstrumentUnit?) -> AmountSentence {
        guard quantity >= 0 else { return "That’s more than you hold" }
        let isShares = unit == nil || unit == .share
        let name = isShares ? (quantity == 1 ? "share" : "shares") : self.unit(unit)
        return "\(QuantityFormat.quantitySentence(quantity, unit: name, locale: locale)) afterwards"
    }

    /// Under the pieces: "3 last time".
    func lastTime(_ quantity: Decimal) -> AmountSentence {
        "\(amount: QuantityFormat.quantity(quantity, locale: locale)) last time"
    }

    /// How much − and + change the pieces by: one share, or for what's
    /// bought in fractions a tenth of the digit `usual`, the last purchase,
    /// starts with (0.001 for 0.02 BTC).
    static func step(_ unit: InstrumentUnit?, usual: Decimal?) -> Decimal {
        guard let unit, unit != .share, let usual, usual > 0 else { return 1 }
        let exponent = Int(log10(usual.doubleValue).rounded(.down)) - 1
        return Decimal(sign: .plus, exponent: min(exponent, 0), significand: 1)
    }

    /// Where a trade's money comes from or goes to, for the types that can
    /// be settled outside the account.
    static func paidOutside(_ type: TradeType) -> String {
        type == .sell ? "Paid out to another account" : "Paid from another account"
    }
}

/// A holding's price since it was first bought, or last split, against what
/// was paid for it on average.
struct PriceLine {
    var points: [ChartPoint] = []
    /// `nil` when it's in another currency than the price, or not known.
    var paid: Double?
    /// When it was first bought.
    var since: CalendarDate?

    /// `prices` are sorted by date, and `trades` are the holding's.
    init(_ row: AccountHoldingRow?, prices: [PriceRecord], trades: [Trade], currency: CurrencyCode,
         through date: CalendarDate) {
        since = trades.map(\.date).min()
        guard let row, let price = row.price, let since else { return }
        // A price from before a split isn't for the same piece.
        let start = trades.filter { $0.type == .split }.map(\.date).max() ?? since
        points = prices.filter { $0.currency == price.currency && $0.date >= start && $0.date <= date }
            .map { ChartPoint(date: $0.date.dateValue, value: $0.price.doubleValue) }
        if price.currency == currency { paid = row.averageCost?.doubleValue }
    }

    /// What the chart shows, with room over and under the line for a label.
    var range: ClosedRange<Double> {
        let values = points.map(\.value) + [paid].compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let room = max((high - low) * 0.15, abs(high) * 0.01, 1e-9)
        return (low - room)...(high + room)
    }

    /// Whether what was paid is named under its line and not over it, where
    /// the latest price is close.
    var labelIsUnder: Bool {
        guard let paid, let last = points.last?.value else { return false }
        return last >= paid && last - paid < (range.upperBound - range.lowerBound) * 0.25
    }
}
