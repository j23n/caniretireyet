import Foundation

// A wallet's money (docs/ACCOUNTS.md, "The wallet"): cash from the machine
// comes into it by the bank's lines, what's paid in cash leaves it by its
// own, and what's gone when it's counted was spent.

extension Library {
    /// The lines that change the balance of `account`, sorted by key: its
    /// own, removed ones too, and for a wallet the money that the lines of
    /// other accounts in its currency move to or from it, seen from the
    /// wallet. Those stay the other account's: they aren't in ``lines(for:)``.
    public func linesForBalance(of account: AccountID) -> [BankLine] {
        let own = lines(for: account)
        guard let wallet = accounts[account], wallet.kind == .wallet else { return own }
        let moved = months.values.flatMap(\.lines).filter { line in
            line.otherAccount == account && line.account != account && line.statementClass == .transfer
                && !line.isRemoved && accounts[line.account]?.currency == wallet.currency
        }.map { line in
            BankLine(account: account, date: line.date, id: BankLineID(rawValue: "\(line.account)-\(line.id)"),
                     amount: -line.amount, text: line.text, statementClass: .transfer, otherAccount: line.account,
                     confirmed: line.confirmed, source: line.source)
        }
        return moved.isEmpty ? own : (own + moved).sorted { $0.key < $1.key }
    }

    /// The wallet that cash taken out in `currency` on `date` went to: the
    /// one that's open, since a day before. `nil` when there's none, or
    /// more than one, as nothing says which.
    public func wallet(in currency: CurrencyCode, on date: CalendarDate) -> AccountID? {
        let open = accounts.values.filter {
            $0.kind == .wallet && $0.currency == currency && $0.opened < date && $0.isOpen(on: date)
        }
        return open.count == 1 ? open.first?.id : nil
    }

    /// What a wallet should have at the end of `date`: its latest value
    /// before, with the lines since (``linesForBalance(of:)``). `nil`
    /// without a value.
    public func expectedBalance(ofWallet account: AccountID, on date: CalendarDate) -> Decimal? {
        guard let last = valuations(for: account).last(where: { $0.date <= date }), let balance = last.balance
        else { return nil }
        return linesForBalance(of: account).filter { !$0.isRemoved && $0.date > last.date && $0.date <= date }
            .reduce(balance) { $0 + $1.amount }
    }

    /// Writes the money in and out of every wallet's values after its
    /// first: what its lines say, and as money out what's missing beyond
    /// them, since nothing else says where cash went. More than the lines
    /// lead to is left as a change nothing explains. Counted again after any
    /// change to lines or values; it changes nothing the second time.
    ///
    /// - Returns: the values it changed.
    @discardableResult
    public mutating func countWallets() -> [ValuationKey] {
        accounts.values.filter { $0.kind == .wallet && $0.valuationMode == .balance }.map(\.id).sorted()
            .flatMap { countWallet($0) }
    }

    /// ``countWallets()`` for one of them.
    @discardableResult
    public mutating func countWallet(_ account: AccountID) -> [ValuationKey] {
        let lines = linesForBalance(of: account).filter { !$0.isRemoved }
        let values = valuations(for: account)
        var changed: [ValuationKey] = []
        for (previous, value) in zip(values, values.dropFirst()) {
            guard let before = previous.balance, let after = value.balance else { continue }
            let inside = lines.filter { $0.date > previous.date && $0.date <= value.date }
            let amounts = inside.reduce(LineAmounts()) { $0 + $1.amounts(recordsInterest: false) }
            let missing = max(inside.reduce(before) { $0 + $1.amount } - after, 0)
            var counted = value
            counted.moneyIn = amounts.moneyIn
            counted.moneyOut = max(amounts.moneyOut + missing, 0)
            counted.oneOff = amounts.oneOff != 0 ? amounts.oneOff : nil
            counted.tax = amounts.tax != 0 ? amounts.tax : nil
            guard counted != value else { continue }
            upsert(counted)
            changed.append(value.key)
        }
        return changed
    }
}
