import Foundation
import Model
import Tracker

/// A trade being typed in (*Add Trade*): its type, day, instrument and
/// numbers as typed, and the trade it makes.
struct TradeDraft: Hashable, Sendable {
    /// The types a trade typed in can have, in the sheet's order.
    static let types: [TradeType] = [.buy, .sell, .deposit, .withdrawal, .dividend, .interest, .fee, .tax]

    var type: TradeType = .buy
    var date: CalendarDate
    var instrument: InstrumentID?
    var quantity: Decimal?
    var price: Decimal?
    var fees: Decimal?
    /// For a trade without a quantity and price: the amount, positive.
    var amount: Decimal?
    /// Whether it was paid from another account, or into one, so this one's
    /// cash doesn't change (``Model/TradeSettlement/external``).
    var isPaidOutside = false

    /// Whether the type buys or sells units: it takes a quantity and a price.
    var isSecurity: Bool { type == .buy || type == .sell }

    /// Whether the type needs an instrument: a buy, a sell or a dividend.
    var needsInstrument: Bool { isSecurity || type == .dividend }

    /// What the trade does to the account's cash, or to the other account's
    /// (``isPaidOutside``), when its price is in the
    /// account's currency (`sameCurrency`); `nil` when it can't be worked
    /// out yet.
    func cashEffect(sameCurrency: Bool) -> Decimal? {
        if isSecurity {
            guard sameCurrency, let quantity, let price else { return nil }
            let gross = quantity * price
            let fees = abs(fees ?? 0)
            return type == .buy ? -(gross + fees) : gross - fees
        }
        guard let amount else { return nil }
        return Self.isMoneyOut(type) ? -abs(amount) : abs(amount)
    }

    /// The same with a price in another currency, at the day's `quote` from
    /// it to the account's.
    func cashEffect(at quote: FXQuote?) -> Decimal? {
        guard isSecurity else { return cashEffect(sameCurrency: true) }
        guard let quote else { return nil }
        var converted = self
        converted.price = price.map { quote.convert($0) }
        return converted.cashEffect(sameCurrency: true)
    }

    /// Whether a type without a quantity takes money out of the account.
    static func isMoneyOut(_ type: TradeType) -> Bool {
        type == .withdrawal || type == .fee || type == .tax
    }

    /// The trade it makes in `account`; `nil` while something it needs is
    /// missing.
    func trade(in account: AccountID, id: TradeID = .random()) -> Trade? {
        if needsInstrument, instrument == nil { return nil }
        if isSecurity {
            guard let quantity, quantity > 0, let price, price >= 0 else { return nil }
            return Trade(account: account, date: date, id: id, type: type, instrument: instrument, quantity: quantity,
                         price: price, fees: fees.flatMap { $0 == 0 ? nil : abs($0) }, source: .manual,
                         settlement: settlement)
        }
        guard let amount, amount != 0 else { return nil }
        return Trade(account: account, date: date, id: id, type: type, instrument: needsInstrument ? instrument : nil,
                     amount: Self.isMoneyOut(type) ? -abs(amount) : abs(amount), source: .manual,
                     settlement: settlement)
    }

    private var settlement: TradeSettlement? { isPaidOutside && type.canSettleExternally ? .external : nil }
}
