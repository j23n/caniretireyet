import Foundation
import Model

extension Library {
    /// For how long an account may owe cash before its trades are taken to
    /// start after its history did: a deposit can be booked days after the buy.
    private static let daysOwed = 5

    /// Whether what `account` holds follows from its trades, those in the
    /// library and `new` ones. It doesn't when a file starts after the
    /// account did: something was in it before the first trade, more is sold
    /// than was bought, or buys are paid with cash that never came in.
    func tradesTellAll(about account: AccountID, with new: [Trade] = []) -> Bool {
        let known = trades(for: account)
        let keys = Set(known.map(\.key))
        let trades = (known + new.filter { $0.account == account && !keys.contains($0.key) }).inProcessingOrder()
        guard let first = trades.first, let last = trades.last else { return true }
        guard !valuations(for: account).contains(where: { $0.date < first.date && $0.hasSomething }) else { return false }

        let currency = accounts[account]?.currency
        var held = HeldQuantities()
        var cash: Decimal? = 0
        var owesSince: CalendarDate?
        for trade in trades {
            guard held.apply(trade) == nil else { return false }
            guard trade.settlement == nil else { continue }
            let price = trade.instrument.flatMap { instruments[$0] }
            cash = cash.flatMap { cash in
                trade.cashMoved(in: currency, tradedIn: price?.currency).map { cash + $0 }
            }
            guard let cash else { continue }
            if let since = owesSince, since.days(to: trade.date) > Self.daysOwed { return false }
            owesSince = cash < -1 ? owesSince ?? trade.date : nil
        }
        // What's owed at the end may still be paid in by the next file, unless nothing ever was.
        guard let owesSince else { return true }
        return owesSince.days(to: last.date) <= Self.daysOwed && trades.contains { $0.type == .deposit || $0.type == .transferIn }
    }
}

extension Valuation {
    fileprivate var hasSomething: Bool {
        (balance ?? 0) != 0 || (cash ?? 0) != 0 || positions.contains { $0.quantity != 0 }
    }
}

extension Trade {
    /// What it did to the account's cash, in `currency`; `nil` when that
    /// takes an exchange rate or isn't said.
    fileprivate func cashMoved(in currency: CurrencyCode?, tradedIn instruments: CurrencyCode?) -> Decimal? {
        if let amount { return amount }
        let costs = (fees ?? 0) + (tax ?? 0)
        switch type {
        case .buy, .sell, .dividend, .interest:
            guard let quantity, let price, (self.currency ?? instruments) == currency else { return nil }
            return type == .buy ? -(quantity * price + costs) : quantity * price - costs
        default: return -costs
        }
    }
}
