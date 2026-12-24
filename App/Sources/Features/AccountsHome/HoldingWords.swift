import Foundation
import Model
import Tracker

/// The words and the look of what an account holds (``AccountHoldings``,
/// ``HoldingScreen``, ``AddTradeScreen``).
struct HoldingWords {
    /// The account's currency.
    let currency: CurrencyCode
    var locale: Locale = .current

    private func text(_ amount: Decimal) -> String {
        AmountFormat.amount(amount, currency: currency, locale: locale)
    }

    // MARK: An instrument

    /// The asset class an instrument is most of.
    static func mainClass(_ instrument: Instrument?) -> AssetClass {
        guard let shares = instrument?.assetClasses.shares else { return .other }
        return shares.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key ?? .other
    }

    static func emoji(_ instrument: Instrument?) -> String {
        switch mainClass(instrument) {
        case .equity: instrument?.kind == .stock ? "🏢" : "🌍"
        case .bonds: "🏛️"
        case .gold: "🪙"
        case .crypto: "₿"
        case .realEstate: "🏘️"
        case .cash: "💶"
        default: "📦"
        }
    }

    static func color(_ instrument: Instrument?) -> CategoryColor {
        switch mainClass(instrument) {
        case .equity: .violet
        case .bonds: .blue
        case .gold: .orange
        case .crypto: .magenta
        case .realEstate: .teal
        case .cash: .yellow
        default: .grey
        }
    }

    /// "ETF, VWCE".
    static func kind(_ instrument: Instrument) -> String {
        [InstrumentForm.name(of: instrument.kind), instrument.ticker].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: What it's worth

    /// "1,000 at 98,65 €"; the pieces alone without a price.
    func pieces(_ row: AccountHoldingRow) -> AmountSentence {
        let pieces = QuantityFormat.quantitySentence(row.quantity, unit: unit(row.unit), locale: locale)
        guard let price = row.price else { return "\(pieces), no price yet" }
        return "\(pieces) \(QuantityFormat.atPrice(price.price, currency: price.currency, locale: locale))"
    }

    /// Shares are counted without a unit.
    private func unit(_ unit: InstrumentUnit?) -> String? {
        unit.flatMap { $0 == .share ? nil : QuantityFormat.unit($0) }
    }

    /// "You're up 24.450 €", with the gain an amount.
    func gain(_ gain: Decimal) -> AmountSentence {
        guard abs(gain) >= 0.5 else { return "It’s worth what you paid" }
        return "You’re \(gain > 0 ? "up" : "down") \(amount: text(abs(gain)))"
    }

    /// "up 33%", "down 4%".
    func gainShare(_ fraction: Double) -> String {
        let percent = AmountFormat.percent(abs(fraction), digits: 0, locale: locale)
        return "\(fraction < 0 ? "down" : "up") \(percent)"
    }

    func dividends(_ amount: Decimal) -> AmountSentence? {
        amount >= 0.5 ? "\(amount: text(amount)) in dividends this year" : nil
    }

    /// What selling all of it would cost in tax on what it grew, at the
    /// plan's rate. `nil` without a rate or a known cost.
    static func taxIfSold(_ row: AccountHoldingRow, rate: Decimal?) -> Decimal? {
        guard let gain = row.gain, let rate else { return nil }
        return (max(0, gain) * rate).rounded(scale: 2)
    }

    // MARK: A trade

    /// What a chip of the page calls a type.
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

    /// "1.008 afterwards", with the pieces an amount.
    func afterwards(_ quantity: Decimal, unit: InstrumentUnit?) -> AmountSentence {
        guard quantity >= 0 else { return "That’s more than you hold" }
        return "\(QuantityFormat.quantitySentence(quantity, unit: self.unit(unit), locale: locale)) afterwards"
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
    init(_ row: AccountHoldingRow, prices: [PriceRecord], trades: [Trade], currency: CurrencyCode,
         through date: CalendarDate) {
        since = trades.map(\.date).min()
        guard let price = row.price, let since else { return }
        // A price from before a split isn't for the same piece.
        let start = trades.filter { $0.type == .split }.map(\.date).max() ?? since
        points = prices.filter { $0.currency == price.currency && $0.date >= start && $0.date <= date }
            .map { ChartPoint(date: $0.date.dateValue, value: $0.price.doubleValue) }
        if price.currency == currency { paid = row.averageCost?.doubleValue }
    }

    /// What the chart shows, with some room over and under the line.
    var range: ClosedRange<Double> {
        let values = points.map(\.value) + [paid].compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let room = max((high - low) * 0.08, abs(high) * 0.01, 1e-9)
        return (low - room)...(high + room)
    }
}

/// Where the slider for a trade's pieces goes: any other number is typed.
struct PieceDial: Hashable, Sendable {
    /// The slider's end. It starts at zero.
    let limit: Decimal
    private let step: Decimal

    /// Up to about four times `usual`, what's usually bought.
    init(buying usual: Decimal?) {
        let most = max((usual ?? 10).doubleValue * 4, 1e-8)
        let size = pow(10, log10(most).rounded(.down))
        self.init(limit: Decimal((most / size).rounded(.up)) * Self.power(of: most))
    }

    /// Up to all that's `held`.
    init(selling held: Decimal) { self.init(limit: max(held, Self.smallest)) }

    private init(limit: Decimal) {
        self.limit = limit
        step = Self.power(of: limit.doubleValue) / 10
    }

    private static let smallest = Decimal(sign: .plus, exponent: -8, significand: 1)

    /// The power of ten at or under `amount`, exactly.
    private static func power(of amount: Double) -> Decimal {
        Decimal(sign: .plus, exponent: Int(log10(amount).rounded(.down)), significand: 1)
    }

    /// Where the slider is for a typed number, from 0 to 1.
    func position(of quantity: Decimal?) -> Double {
        min(max(((quantity ?? 0) / limit).doubleValue, 0), 1)
    }

    /// The number at a place from 0 to 1: in steps, and all of it at the end.
    func quantity(at position: Double) -> Decimal {
        guard position < 1 else { return limit }
        let steps = (limit / step).doubleValue * max(0, position)
        return min(limit, Decimal(Int(steps.rounded())) * step)
    }
}
