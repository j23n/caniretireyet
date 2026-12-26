import Foundation
import Model

/// What an account's number in a check-in would be if the month went as
/// usual (docs/UI.md, "Check-in"): a check-in opens with one for every
/// account without a number of its own yet, and can be saved once each is
/// replaced by a file's or a typed number, or confirmed
/// (``Model/Library/record(_:)``). In the account's currency.
public struct AccountEstimate: Hashable, Sendable, Identifiable {
    /// What the estimate stands on.
    public enum Basis: Hashable, Sendable {
        /// Its last value, and what a usual month does to it.
        case usualMonth
        /// Its last balance and this many bank lines since, without the
        /// bank's balance.
        case lines(Int)
        /// What it holds, at the prices of the check-in's date, and what a
        /// usual month puts in.
        case prices
        /// Its last value alone: there's no usual month to tell from.
        case lastValue
    }

    /// Which amounts it has besides what it's worth.
    public enum Moves: Hashable, Sendable {
        /// None: a debt, a card, or a wallet.
        case none
        /// What came in, was spent and went to tax, for a cash account or
        /// a tax pot.
        case moneyInOut
        /// The same, with the interest: savings.
        case moneyInOutAndInterest
        /// What was paid in: an investment or a pension.
        case paidIn
    }

    public var account: AccountID
    /// The check-in's date.
    public var date: CalendarDate
    /// The date of the last value, or trade, it starts from.
    public var last: CalendarDate
    /// How many usual months lie between ``last`` and ``date``: 0 when
    /// they're less than about two weeks apart.
    public var months: Int
    public var basis: Basis
    public var moves: Moves
    /// Whether its holdings come from its trades, so ``worth`` is worked
    /// out and only ``paidIn`` can be typed.
    public var recordsTrades: Bool
    /// What it was worth on ``last``, for an account whose money in and out
    /// it says.
    public var opening: Decimal?
    /// What it held was worth at the prices of ``date``, for an account
    /// whose values list its holdings; `nil` for any other.
    public var held: Decimal?
    /// What it's worth on ``date``, below zero for a debt.
    public var worth: Decimal
    public var cameIn: Decimal
    /// What was spent, without the tax.
    public var spent: Decimal
    public var tax: Decimal
    public var interest: Decimal
    /// What was paid in, less what was taken out.
    public var paidIn: Decimal

    public init(account: AccountID, date: CalendarDate, last: CalendarDate, months: Int = 1, basis: Basis,
                moves: Moves, recordsTrades: Bool = false, opening: Decimal? = nil,
                held: Decimal? = nil, worth: Decimal, cameIn: Decimal = 0, spent: Decimal = 0, tax: Decimal = 0,
                interest: Decimal = 0, paidIn: Decimal = 0) {
        self.account = account
        self.date = date
        self.last = last
        self.months = months
        self.basis = basis
        self.moves = moves
        self.recordsTrades = recordsTrades
        self.opening = opening
        self.held = held
        self.worth = worth
        self.cameIn = cameIn
        self.spent = spent
        self.tax = tax
        self.interest = interest
        self.paidIn = paidIn
    }

    public var id: AccountID { account }

    /// What moved between it and your other accounts: the change its other
    /// amounts don't explain. `nil` without them.
    public var moved: Decimal? {
        opening.map { worth - $0 - cameIn + spent + tax - interest }
    }
}

/// The estimates still standing in a check-in (``AccountEstimate``): it can
/// be saved once there are none.
public struct CheckInEstimates: Hashable, Sendable {
    public var date: CalendarDate
    /// The accounts estimated, in the check-in's order.
    public var accounts: [AccountEstimate]

    public init(date: CalendarDate, accounts: [AccountEstimate]) {
        self.date = date
        self.accounts = accounts
    }

    public var isEmpty: Bool { accounts.isEmpty }
    public var count: Int { accounts.count }

    public subscript(account: AccountID) -> AccountEstimate? { accounts.first { $0.account == account } }
}

extension CheckInGroups {
    /// Every account listed, in the page's order.
    public var accounts: [AccountID] {
        money.map(\.account) + investments.map(\.account) + typed.map(\.account) + others
    }
}

extension Valuator {
    /// The accounts of a check-in on `date` without a number of their own
    /// yet, each as it would be if the month went as usual
    /// (``AccountEstimate``). `groups` are the check-in's
    /// (``checkInGroups(on:in:)``).
    ///
    /// An account has its number once it has a value, or for one that
    /// records trades a trade or the broker's cash, after the check-in
    /// before. These are never estimated, because they keep what they have:
    /// a home and belongings, which keep their value until you change it or
    /// lose a share of it a year by their own rule; an account that holds
    /// nothing; one that you said has nothing new, no trades
    /// (``Model/Account/noTradesThrough``) or no new value yet
    /// (``Model/Account/asksAgain``); and one that never had a value, which there's nothing to
    /// estimate from.
    public func checkInEstimates(_ groups: CheckInGroups, in library: Library) -> CheckInEstimates {
        let date = groups.date
        let money = groups.money.filter { $0.value == nil }.compactMap { estimate($0, on: date) }
        let investments = groups.investments.filter { $0.trades.isEmpty && $0.statedCash == nil && $0.status != .noTrades }
            .compactMap { estimate($0, on: date) }
        let typed = groups.typed.filter { !$0.isUpdated && $0.estimate == nil }.map(\.account)
        let others = groups.others.filter { id in
            guard let last = latestValuation(for: id, onOrBefore: date)?.date else { return false }
            return groups.from.map { last <= $0 } ?? false
        }
        let valued = (typed + others).compactMap { estimate($0, on: date) }
        return CheckInEstimates(date: date, accounts: money + investments + valued)
    }

    /// The open account `id`, when it's one that can be estimated.
    private func estimated(_ id: AccountID, on date: CalendarDate) -> Account? {
        guard let account = accounts[id], account.isOpen(on: date), account.kind != .property,
              account.kind != .belongings, !asksLater(id, on: date), emptySince(of: id, on: date) == nil else { return nil }
        return account
    }

    /// A cash or savings account's or a tax pot's month: its lines when it
    /// has some, else a usual month.
    private func estimate(_ month: AccountMonth, on date: CalendarDate) -> AccountEstimate? {
        guard let account = estimated(month.account, on: date), let from = month.from, let opening = month.opening
        else { return nil }
        let moves: AccountEstimate.Moves = account.kind.recordsInterest ? .moneyInOutAndInterest : .moneyInOut
        if let lines = month.stretch.expectedClosing, !month.lines.isEmpty {
            let amounts = month.stretch.amounts
            return AccountEstimate(account: account.id, date: date, last: from, basis: .lines(month.lines.count),
                                   moves: moves, opening: opening, worth: lines, cameIn: amounts.moneyIn,
                                   spent: amounts.spent, tax: amounts.tax, interest: amounts.interest)
        }
        let months = UsualMonth.count(from: from, to: date)
        guard months > 0, let usual = usualMonth(of: account, before: from) else {
            return AccountEstimate(account: account.id, date: date, last: from, months: months, basis: .lastValue,
                                   moves: moves, opening: opening, worth: opening)
        }
        let times = Decimal(months)
        return AccountEstimate(account: account.id, date: date, last: from, months: months, basis: .usualMonth,
                               moves: moves, opening: opening, worth: opening + usual.change * times,
                               cameIn: usual.cameIn * times, spent: usual.spent * times, tax: usual.tax * times,
                               interest: usual.interest * times)
    }

    /// An account that records trades: what it holds at the date's prices,
    /// with the money other accounts moved to it, or else what a usual
    /// month pays in.
    private func estimate(_ month: BrokerageMonth, on date: CalendarDate) -> AccountEstimate? {
        guard let account = estimated(month.account, on: date), let ledger = ledger(for: account.id),
              let last = latestRecordDate(of: account.id, onOrBefore: date) else { return nil }
        // Nothing was paid in through the day you said so.
        let from = max(month.from ?? last, min(account.noTradesThrough ?? last, date))
        let months = UsualMonth.count(from: from, to: date)
        let paidIn: Decimal = if month.depositsToAdd.isEmpty {
            usualPaidIn(ledger, before: month.from ?? last) * Decimal(months)
        } else {
            month.depositsToAdd.reduce(Decimal(0)) { $0 - $1.amount }
        }
        let held = value(of: account, on: date, in: account.currency).knownValue
        return AccountEstimate(account: account.id, date: date, last: last, months: months, basis: .prices,
                               moves: .paidIn, recordsTrades: true, worth: held + paidIn, paidIn: paidIn)
    }

    /// Any other account: its last value, or what it holds at the date's
    /// prices, and what a usual month adds.
    private func estimate(_ id: AccountID, on date: CalendarDate) -> AccountEstimate? {
        guard let account = estimated(id, on: date), let last = latestValuation(for: id, onOrBefore: date) else {
            return nil
        }
        let held = value(of: account, on: date, in: account.currency).knownValue
        let moves: AccountEstimate.Moves = account.typedValuesRecordSaved ? .paidIn : .none
        let months = UsualMonth.count(from: last.date, to: date)
        let hasPositions = last.isHoldings && !last.positions.isEmpty
        guard months > 0, !account.isStartingEstimate, account.kind != .creditCard, account.kind != .wallet,
              let usual = usualMonth(of: account, before: last.date) else {
            return AccountEstimate(account: id, date: date, last: last.date, months: months,
                                   basis: hasPositions ? .prices : .lastValue, moves: moves,
                                   held: hasPositions ? held : nil, worth: held)
        }
        let times = Decimal(months)
        let paidIn = moves == .paidIn ? usual.paidIn * times : 0
        let change = moves == .paidIn ? paidIn : usual.change * times
        // A debt being paid off ends at nothing owed.
        let worth = account.kind.isLiability ? min(held + change, 0) : held + change
        return AccountEstimate(account: id, date: date, last: last.date, months: months,
                               basis: hasPositions ? .prices : change == 0 ? .lastValue : .usualMonth, moves: moves,
                               held: hasPositions ? held : nil, worth: worth, paidIn: paidIn)
    }

    // MARK: A usual month

    /// What a usual month does to `account`, from its values up to `date`:
    /// each amount is the middle one of its last values', at most
    /// ``UsualMonth/window``, scaled to a month, so one odd month doesn't
    /// move it. `nil` with one value or none.
    private func usualMonth(of account: Account, before date: CalendarDate) -> UsualMonth? {
        let values = wholeMonths(of: account.id).filter { $0.date <= date }
        // A few days say nothing about a month.
        let stretches = zip(values, values.dropFirst())
            .filter { UsualMonth.count(from: $0.date, to: $1.date) > 0 }
            .suffix(UsualMonth.window)
        var months: [UsualMonth] = []
        for (before, after) in stretches {
            guard let start = before.amountForLines, let end = after.amountForLines, before.date < after.date else {
                // Holdings: only what was paid in can be told.
                if let saved = after.saved {
                    months.append(UsualMonth(paidIn: saved).perMonth(from: before.date, to: after.date))
                }
                continue
            }
            let tax = account.kind == .taxPot ? 0 : after.tax ?? 0
            let month = UsualMonth(change: end - start - (after.oneOff ?? 0), cameIn: after.moneyIn ?? 0,
                                   spent: (after.moneyOut ?? 0) - tax, tax: tax, interest: after.interest ?? 0,
                                   paidIn: after.saved ?? 0)
            months.append(month.perMonth(from: before.date, to: after.date))
        }
        return UsualMonth.middle(of: months)
    }

    /// `account`'s values without those that only brought it up to date
    /// between two check-ins (``Model/Valuation/betweenCheckIns``): what they
    /// say moved is in the next one, so a month in two parts counts as one.
    /// Those after the last check-in stay as they are.
    private func wholeMonths(of account: AccountID) -> [Valuation] {
        var values: [Valuation] = []
        var parts: [Valuation] = []
        func sum(_ last: Valuation, _ amount: (Valuation) -> Decimal?) -> Decimal? {
            let amounts = (parts + [last]).compactMap(amount)
            return amounts.isEmpty ? nil : amounts.reduce(0, +)
        }
        for value in valuations(for: account) {
            guard !value.betweenCheckIns else {
                parts.append(value)
                continue
            }
            var whole = value
            if !parts.isEmpty {
                whole.moneyIn = sum(value, \.moneyIn)
                whole.moneyOut = sum(value, \.moneyOut)
                whole.oneOff = sum(value, \.oneOff)
                whole.tax = sum(value, \.tax)
                whole.interest = sum(value, \.interest)
                whole.saved = sum(value, \.saved)
                parts = []
            }
            values.append(whole)
        }
        return values + parts
    }

    /// What `account` is usually paid in the time from its latest value on
    /// or before `date` through `date`, for the amount an update suggests;
    /// 0 when there's no telling, or less than about two weeks passed.
    public func usualPaidIn(of account: AccountID, through date: CalendarDate) -> Decimal {
        guard let found = accounts[account], let last = latestValuation(for: account, onOrBefore: date),
              let usual = usualMonth(of: found, before: last.date) else { return 0 }
        return max(usual.paidIn, 0) * Decimal(UsualMonth.count(from: last.date, to: date))
    }

    /// What a usual month pays into a trades account, from its deposits and
    /// withdrawals in the months before `date`.
    private func usualPaidIn(_ ledger: TradeLedger, before date: CalendarDate) -> Decimal {
        guard let first = ledger.firstDate else { return 0 }
        var amounts: [Decimal] = []
        var end = date
        while amounts.count < UsualMonth.window {
            let start = SavingPace.monthEnd(1, before: end)
            guard start >= first else { break }
            let moved = ledger.entries(after: start, through: end).reduce(Decimal(0)) { sum, entry in
                switch entry.type {
                case .deposit, .withdrawal: sum + (entry.cashEffect ?? 0)
                default: sum
                }
            }
            amounts.append(moved)
            end = start
        }
        guard !amounts.isEmpty else { return 0 }
        return SavingPace.median(amounts).rounded(scale: 0)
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
            let months = UsualMonth.count(from: before.date, to: value.date)
            guard months > 1, months > UsualMonth.count(from: from, to: value.date) else { return nil }
            return LongerSaving(account: id, amount: saved, months: months)
        }
    }
}

/// What a usual month does to an account.
private struct UsualMonth {
    /// What the balance changes by, one-offs aside.
    var change: Decimal = 0
    var cameIn: Decimal = 0
    var spent: Decimal = 0
    var tax: Decimal = 0
    var interest: Decimal = 0
    var paidIn: Decimal = 0

    /// How many of the last values say what's usual.
    static let window = 6

    /// The whole months between two dates, 0 below about two weeks.
    static func count(from: CalendarDate, to: CalendarDate) -> Int {
        max(0, (from.days(to: to) * 12 + 182) / 365)
    }

    /// The amounts of a value `from` days `to`, as a month's: as they are
    /// for a month, whatever its length, and a share of a longer stretch's.
    func perMonth(from: CalendarDate, to: CalendarDate) -> UsualMonth {
        let months = Self.count(from: from, to: to)
        guard months > 1 else { return self }
        let share = Decimal(months)
        return UsualMonth(change: change / share, cameIn: cameIn / share, spent: spent / share, tax: tax / share,
                          interest: interest / share, paidIn: paidIn / share)
    }

    /// The middle of each amount, in whole units. What moved between your
    /// own accounts is the rest of the change, with a middle of its own, so
    /// the amounts add up.
    static func middle(of months: [UsualMonth]) -> UsualMonth? {
        guard !months.isEmpty else { return nil }
        func middle(_ amount: (UsualMonth) -> Decimal) -> Decimal {
            SavingPace.median(months.map(amount)).rounded(scale: 0)
        }
        var usual = UsualMonth(cameIn: middle(\.cameIn), spent: max(0, middle(\.spent)), tax: middle(\.tax),
                               interest: middle(\.interest), paidIn: middle(\.paidIn))
        let moved = middle { $0.change - $0.cameIn + $0.spent + $0.tax - $0.interest }
        usual.change = usual.cameIn - usual.spent - usual.tax + usual.interest + moved
        return usual
    }
}

// MARK: - Recording

extension Library {
    /// The library with `estimates` in place of the numbers still missing:
    /// what a check-in shows before they're in. Never saved.
    public func with(_ estimates: CheckInEstimates) -> Library {
        var library = self
        for estimate in estimates.accounts { library.record(estimate) }
        return library
    }

    /// Records `estimate` as its account's number on its date, once it's
    /// confirmed or typed over: the value, with what moved for the
    /// accounts whose values say it; for one that records trades, what was
    /// paid in as deposits (or withdrawals), and the broker's cash. A
    /// month with bank lines gets the balance, and its money in and out
    /// from the lines once they add up. An account whose values list its
    /// holdings keeps them, and the rest is cash, unless it's worth less.
    public mutating func record(_ estimate: AccountEstimate) {
        guard let account = accounts[estimate.account] else { return }
        let date = estimate.date
        if account.recordsTrades {
            // Money other accounts' lines moved to it is one deposit for each
            // line, so the lines match them, and what was typed besides one more.
            let moved = Valuator(library: self).ledger(for: account.id).map {
                Valuator.depositsToAdd(to: account.id, after: estimate.last, through: date, ledger: $0, library: self)
            } ?? []
            moved.forEach { addDeposit(for: $0) }
            let rest = moved.reduce(estimate.paidIn) { $0 + $1.amount }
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
        if let holdings, let held = estimate.held, (holdings.cash ?? 0) + estimate.worth >= held {
            // It keeps its holdings, so the next prices still move it, and
            // the rest is cash until a file says what it bought.
            value.balance = nil
            value.cash = (holdings.cash ?? 0) + estimate.worth - held
            value.positions = holdings.positions
        } else {
            value.balance = estimate.worth
            value.cash = nil
            value.positions = []
        }
        switch estimate.moves {
        case .none:
            break
        case .moneyInOut, .moneyInOutAndInterest:
            value.moneyIn = estimate.cameIn
            value.moneyOut = estimate.spent + estimate.tax
            value.tax = estimate.tax != 0 && account.kind != .taxPot ? estimate.tax : nil
            value.interest = estimate.moves == .moneyInOutAndInterest ? estimate.interest : nil
        case .paidIn:
            value.saved = estimate.paidIn
        }
        upsert(value)
        if case .lines = estimate.basis { countLines(of: account.id) }
        if account.kind == .wallet { countWallets() }
    }
}
