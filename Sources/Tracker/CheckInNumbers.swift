import Foundation
import Model

/// An account that a check-in has no number for yet (docs/UI.md,
/// "Check-in"): its last one, and what to ask for the new one. A check-in
/// can be saved once a file brought each number in, or it was typed or
/// confirmed (``Model/Library/record(_:for:)``). In the account's currency.
public struct MissingNumber: Hashable, Sendable, Identifiable {
    /// What its new number is made of.
    public enum Asks: Hashable, Sendable {
        /// What it's worth, and nothing else: a debt, a card, a wallet, a
        /// tax pot, a starting estimate, or an account whose bank lines say
        /// what moved.
        case worth
        /// What it's worth, what came in and what moved to your other
        /// accounts. The rest was spent: a current account.
        case spending
        /// What it's worth and what was paid in. The rest is interest: savings.
        case interest
        /// What it's worth and what was paid in. The rest is markets: a
        /// pension, or an investment without its holdings.
        case markets
        /// Only what was paid in: what it holds is known, and priced on the
        /// check-in's date.
        case holdings
    }

    public var account: AccountID
    /// The check-in's date.
    public var date: CalendarDate
    /// The date of its last value, or trade.
    public var last: CalendarDate
    public var asks: Asks
    /// What it was worth on ``last``, below zero for a debt; for
    /// ``Asks/holdings`` what it holds is worth at the prices of ``date``.
    public var worth: Decimal
    /// What other accounts' lines say was moved to it, for one that records
    /// trades and has no deposit for them yet.
    public var movedIn: Decimal
    /// How many bank lines it has since ``last``, without the bank's balance.
    public var lines: Int

    public init(account: AccountID, date: CalendarDate, last: CalendarDate, asks: Asks, worth: Decimal,
                movedIn: Decimal = 0, lines: Int = 0) {
        self.account = account
        self.date = date
        self.last = last
        self.asks = asks
        self.worth = worth
        self.movedIn = movedIn
        self.lines = lines
    }

    public var id: AccountID { account }
}

/// What was typed for an account's ``MissingNumber``, or confirmed.
public struct TypedNumber: Hashable, Sendable {
    /// What it's worth, below zero for a debt. One that asks for
    /// ``MissingNumber/Asks/holdings`` is worth what it holds and what was
    /// paid in, whatever this says.
    public var worth: Decimal
    /// What came in, for ``MissingNumber/Asks/spending``.
    public var cameIn: Decimal
    /// What moved to your other accounts, for ``MissingNumber/Asks/spending``.
    public var movedOut: Decimal
    /// What was paid in, less what was taken out.
    public var paidIn: Decimal

    public init(worth: Decimal, cameIn: Decimal = 0, movedOut: Decimal = 0, paidIn: Decimal = 0) {
        self.worth = worth
        self.cameIn = cameIn
        self.movedOut = movedOut
        self.paidIn = paidIn
    }
}

extension MissingNumber {
    /// The part of the change since ``last`` that `number` leaves: what was
    /// spent, the interest, or what markets did, by what it ``asks``. `nil`
    /// for one that doesn't say what moved.
    public func rest(_ number: TypedNumber) -> Decimal? {
        switch asks {
        case .worth, .holdings: nil
        case .spending: worth + number.cameIn - number.movedOut - number.worth
        case .interest, .markets: number.worth - worth - number.paidIn
        }
    }
}

extension CheckInGroups {
    /// Every account listed, in the page's order.
    public var accounts: [AccountID] {
        money.map(\.account) + investments.map(\.account) + typed.map(\.account) + others
    }
}

extension Valuator {
    /// The accounts of a check-in on `date` without a number of their own
    /// yet, in the page's order (``MissingNumber``). `groups` are the
    /// check-in's (``checkInGroups(on:in:)``).
    ///
    /// An account has its number once it has a value, or for one that
    /// records trades a trade or the broker's cash, after the check-in
    /// before. These never miss one, because they keep what they have: a
    /// home and belongings, which keep their value until you change it or
    /// lose a share of it a year by their own rule; an account that holds
    /// nothing; one that you said has nothing new, no trades
    /// (``Model/Account/noTradesThrough``) or no new value yet
    /// (``Model/Account/asksAgain``); and one that never had a value, which
    /// its first file or value starts.
    public func missingNumbers(_ groups: CheckInGroups) -> [MissingNumber] {
        let date = groups.date
        let money = groups.money.filter { $0.value == nil }.compactMap { missing($0, on: date) }
        let investments = groups.investments.filter { $0.trades.isEmpty && $0.statedCash == nil && $0.status != .noTrades }
            .compactMap { missing($0, on: date) }
        let typed = groups.typed.filter { !$0.isUpdated && $0.estimate == nil }.map(\.account)
        let others = groups.others.filter { id in
            guard let last = latestValuation(for: id, onOrBefore: date)?.date else { return false }
            return groups.from.map { last <= $0 } ?? false
        }
        return money + investments + (typed + others).compactMap { missing($0, on: date) }
    }

    /// The open account `id`, when it's one that can miss a number.
    private func asked(_ id: AccountID, on date: CalendarDate) -> Account? {
        guard let account = accounts[id], account.isOpen(on: date), account.kind != .property,
              account.kind != .belongings, !asksLater(id, on: date), emptySince(of: id, on: date) == nil else { return nil }
        return account
    }

    /// A cash or savings account or a tax pot. Its bank lines, when it has
    /// some, say what moved, so only the balance is missing.
    private func missing(_ month: AccountMonth, on date: CalendarDate) -> MissingNumber? {
        guard let account = asked(month.account, on: date), let from = month.from, let opening = month.opening
        else { return nil }
        let lines = month.lines.count
        let asks: MissingNumber.Asks = if lines > 0 || account.isStartingEstimate || account.kind == .taxPot {
            .worth
        } else {
            account.kind.recordsInterest ? .interest : .spending
        }
        return MissingNumber(account: account.id, date: date, last: from, asks: asks, worth: opening, lines: lines)
    }

    /// An account that records trades: what it holds at the date's prices.
    private func missing(_ month: BrokerageMonth, on date: CalendarDate) -> MissingNumber? {
        guard let account = asked(month.account, on: date), ledger(for: account.id) != nil,
              let last = latestRecordDate(of: account.id, onOrBefore: date) else { return nil }
        return MissingNumber(account: account.id, date: date, last: last, asks: .holdings,
                             worth: value(of: account, on: date, in: account.currency).knownValue,
                             movedIn: month.depositsToAdd.reduce(Decimal(0)) { $0 - $1.amount })
    }

    /// Any other account: its last value, or what it holds at the date's prices.
    private func missing(_ id: AccountID, on date: CalendarDate) -> MissingNumber? {
        guard let account = asked(id, on: date), let last = latestValuation(for: id, onOrBefore: date) else {
            return nil
        }
        let asks: MissingNumber.Asks = if last.isHoldings, !last.positions.isEmpty {
            .holdings
        } else {
            account.typedValuesRecordSaved && !account.isStartingEstimate ? .markets : .worth
        }
        return MissingNumber(account: id, date: date, last: last.date, asks: asks,
                             worth: value(of: account, on: date, in: account.currency).knownValue)
    }
}

// MARK: - Saved over several months

/// What an account's value says was paid in over more months than a
/// check-in's, such as a pension's quarterly statement: the savings rate
/// counts all of it on the value's date (docs/PROGRESS.md, "Savings rate").
public struct LongerSaving: Hashable, Sendable, Identifiable {
    public var account: AccountID
    /// In the account's currency.
    public var amount: Decimal
    public var months: Int

    public init(account: AccountID, amount: Decimal, months: Int) {
        self.account = account
        self.amount = amount
        self.months = months
    }

    public var id: AccountID { account }
}

extension Valuator {
    /// The accounts whose latest value after `from` through `date` records
    /// what was saved since a value before `from`, over two months or more,
    /// by ID. Money taken out is listed too, below zero: it lowers what
    /// the check-in saved (``saved(after:through:)``).
    public func longerSavings(after from: CalendarDate, through date: CalendarDate) -> [LongerSaving] {
        accounts.keys.sorted().compactMap { id in
            guard let value = latestValuation(for: id, onOrBefore: date), value.date > from,
                  let saved = value.saved, saved != 0,
                  let before = valuations(for: id).last(where: { $0.date < value.date }), before.date < from
            else { return nil }
            let months = wholeMonths(from: before.date, to: value.date)
            guard months > 1, months > wholeMonths(from: from, to: value.date) else { return nil }
            return LongerSaving(account: id, amount: saved, months: months)
        }
    }
}

/// The whole months between two dates, 0 below about two weeks.
private func wholeMonths(from: CalendarDate, to: CalendarDate) -> Int {
    max(0, (from.days(to: to) * 12 + 182) / 365)
}

// MARK: - Recording

extension Library {
    /// Records `number` as the account's own on the check-in's date, in
    /// place of `missing`: the value, with what moved for the accounts
    /// whose values say it; for one that records trades, what was paid in
    /// as deposits (or withdrawals), and the broker's cash. A month with
    /// bank lines gets the balance, and its money in and out from the lines
    /// once they add up. An account whose values list its holdings keeps
    /// them, and what was paid in is cash.
    public mutating func record(_ number: TypedNumber, for missing: MissingNumber) {
        guard let account = accounts[missing.account] else { return }
        let date = missing.date
        if account.recordsTrades {
            // Money other accounts' lines moved to it is one deposit for each
            // line, so the lines match them, and what was typed besides one more.
            let moved = Valuator(library: self).ledger(for: account.id).map {
                Valuator.depositsToAdd(to: account.id, after: missing.last, through: date, ledger: $0, library: self)
            } ?? []
            moved.forEach { addDeposit(for: $0) }
            let rest = moved.reduce(number.paidIn) { $0 + $1.amount }
            if rest != 0 {
                upsert(Trade(account: account.id, date: date, type: rest > 0 ? .deposit : .withdrawal,
                             amount: rest, source: .manual))
            }
            let cash = Valuator(library: self).tradeCash(of: account.id, on: date) ?? 0
            setBrokerCash(cash, of: account.id, on: date)
            return
        }
        var value = valuations(for: account.id).first { $0.date == date }
            ?? Valuation(account: account.id, date: date)
        value.source = .manual
        let holdings = valuations(for: account.id).last { $0.date < date }
        if missing.asks == .holdings, let holdings, (holdings.cash ?? 0) + number.paidIn >= 0 {
            // It keeps its holdings, so the next prices still move it, and
            // the rest is cash until a file says what it bought.
            value.balance = nil
            value.cash = (holdings.cash ?? 0) + number.paidIn
            value.positions = holdings.positions
        } else {
            value.balance = missing.asks == .holdings ? missing.worth + number.paidIn : number.worth
            value.cash = nil
            value.positions = []
        }
        switch missing.asks {
        case .worth:
            // A starting estimate's first number: nothing is known to have
            // moved, and a typed value without a 0 would turn Trends off.
            guard missing.lines == 0 else { break }
            if account.typedValuesRecordMoneyInOut {
                value.moneyIn = 0
                value.moneyOut = 0
                value.interest = 0
            }
            if account.typedValuesRecordSaved { value.saved = 0 }
        case .spending:
            value.moneyIn = number.cameIn
            value.moneyOut = missing.rest(number)
        case .interest:
            value.moneyIn = 0
            value.moneyOut = 0
            value.interest = missing.rest(number)
        case .markets, .holdings:
            value.saved = account.typedValuesRecordSaved ? number.paidIn : nil
        }
        upsert(value)
        if missing.lines > 0 { countLines(of: account.id) }
        if account.kind == .wallet { countWallets() }
    }
}
