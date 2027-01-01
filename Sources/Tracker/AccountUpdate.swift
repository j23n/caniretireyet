import Foundation
import Model

/// Bringing one account up to date on a day (docs/UI.md, "Update"): what it
/// asks, and what the answer starts from. Amounts are in the account's
/// currency.
public struct AccountUpdate: Hashable, Sendable, Identifiable {
    /// What an account asks, by what the app knows of it.
    public enum Question: Hashable, Sendable {
        /// Whether anything was bought, sold, paid in or taken out: the app
        /// knows what it holds, so prices move its value on their own.
        case transactions
        /// What the balance is: nothing but money in and out moves it.
        case balance
        /// What it's worth: markets move it, and only its total is known.
        case worth
        /// Its transactions, from the bank's file, since they say what came
        /// in and what was spent.
        case statement
        /// How much is in a wallet.
        case count
    }

    public var account: AccountID
    /// The day it's brought up to date on.
    public var date: CalendarDate
    public var question: Question
    /// The day through which its records are known
    /// (``Valuator/upToDateThrough(of:on:)``); `nil` before the first.
    public var last: CalendarDate?
    /// Its value before ``date``, which what moved is counted from; `nil`
    /// for one that records trades, and before the first.
    public var before: Valuation?
    /// Its value on ``date``, if it has one already.
    public var current: Valuation?
    /// What it was worth on ``last``, as far as prices say.
    public var worthBefore: Decimal?
    /// What it's worth on ``date`` with nothing new.
    public var worth: Decimal?
    /// What it's usually paid in since its last value.
    public var usuallyPaidIn: Decimal
    /// Whether it has bank lines since its last value, which a total typed
    /// for the same days would count twice.
    public var hasLines: Bool

    public var id: AccountID { account }

    /// What prices did since ``last``.
    public var pricesChange: Decimal? {
        guard let worth, let worthBefore else { return nil }
        return worth - worthBefore
    }

    /// The balance it has now: today's, or else the one before.
    public var balance: Decimal? { (current ?? before)?.balance ?? before.flatMap { _ in worth } }
}

extension Account {
    /// What bringing the account up to date asks (``AccountUpdate/Question``),
    /// when its latest value is `latest`.
    public func updateQuestion(latest: Valuation?) -> AccountUpdate.Question {
        if recordsTrades { return .transactions }
        if kind == .wallet { return .count }
        if isStartingEstimate { return kind.savedRule == .ask || kind.isInvestment ? .worth : .balance }
        if kind.hasStatements && !kind.takesTypedValues { return .statement }
        if let latest, latest.isHoldings, !latest.positions.isEmpty { return .transactions }
        return typedValuesRecordSaved || kind == .belongings ? .worth : .balance
    }
}

extension Valuator {
    /// Bringing `account` up to date on `date` (``AccountUpdate``); `nil`
    /// for one that isn't open then.
    public func accountUpdate(of account: AccountID, on date: CalendarDate, in library: Library) -> AccountUpdate? {
        guard let found = accounts[account], found.isOpen(on: date) else { return nil }
        let latest = latestValuation(for: account, onOrBefore: date)
        let last = upToDateThrough(of: account, on: date)
        let lines = library.accountMonth(of: account, through: date)?.lines ?? []
        func worth(on day: CalendarDate) -> Decimal? {
            let value = value(of: found, on: day, in: found.currency)
            return value.isComplete ? value.knownValue : nil
        }
        return AccountUpdate(
            account: account, date: date, question: found.updateQuestion(latest: latest), last: last,
            before: found.recordsTrades ? nil : latestValuation(for: account, onOrBefore: date.adding(days: -1)),
            current: valuations(for: account).first { $0.date == date },
            worthBefore: last.flatMap(worth), worth: last == nil ? nil : worth(on: date),
            usuallyPaidIn: found.typedValuesRecordSaved ? usualPaidIn(of: account, through: date) : 0,
            hasLines: lines.contains { !$0.isRemoved })
    }
}

// MARK: - Recording an update

/// What an account was before it was brought up to date, to take that back
/// (``Model/Library/undo(_:)``).
public struct AccountUpdateRecord: Hashable, Sendable {
    /// The day it was brought up to date on.
    public let date: CalendarDate
    var before: Account
    let valueBefore: Valuation?
    let after: Account
    let valueAfter: Valuation?

    public var account: AccountID { before.id }

    /// The same, for an account that was `account` before the update, such as
    /// a starting estimate that became one of your own for it.
    public func starting(from account: Account) -> AccountUpdateRecord {
        var record = self
        record.before = account
        return record
    }
}

extension Library {
    /// Records that nothing was bought, sold, paid in or taken out of
    /// `account` through `date`. One that records trades keeps that day
    /// (``Model/Account/noTradesThrough``); one whose values list its
    /// holdings gets the same holdings on `date`, and any other the same
    /// balance, with nothing in or out.
    @discardableResult
    public mutating func recordNoTransactions(of account: AccountID, on date: CalendarDate) -> AccountUpdateRecord? {
        bringUpToDate(account, on: date) { library, value in
            guard library.accounts[account]?.recordsTrades == true else {
                guard let last = library.valuations(for: account).last(where: { $0.date <= date }) else { return false }
                value.balance = last.balance
                value.cash = last.cash
                value.positions = last.positions
                library.setWhatMoved(&value, paidIn: 0, interest: 0)
                return true
            }
            library.accounts[account]?.noTradesThrough = date
            return false
        }
    }

    /// Records `balance` as what `account` holds, or is worth, on `date`,
    /// typed by hand: with `paidIn` for one whose typed values say what was
    /// added (``Model/Account/typedValuesRecordSaved``), so the rest of the
    /// change is markets, and with `interest` for savings, so the rest moved
    /// between your accounts. An account whose values came from files takes
    /// typed ones from now on.
    @discardableResult
    public mutating func recordBalance(_ balance: Decimal, paidIn: Decimal = 0, interest: Decimal = 0,
                                       of account: AccountID, on date: CalendarDate) -> AccountUpdateRecord? {
        bringUpToDate(account, on: date) { library, value in
            value.balance = balance
            value.cash = nil
            value.positions = []
            library.setWhatMoved(&value, paidIn: paidIn, interest: interest)
            if library.accounts[account]?.offersTypedValues == true { library.accounts[account]?.values = .typed }
            return true
        }
    }

    /// Records a current account's or a card's month so far without its
    /// transactions (``saveTypedTotals(of:on:balance:cameIn:spent:tax:)``):
    /// its balance on `date`, what came in, and what was spent.
    @discardableResult
    public mutating func recordTotals(balance: Decimal, cameIn: Decimal, spent: Decimal, of account: AccountID,
                                      on date: CalendarDate) -> AccountUpdateRecord? {
        bringUpToDate(account, on: date) { library, value in
            value.balance = balance
            guard library.accounts[account]?.kind.recordsMoneyInOut == true else { return true }
            value.moneyIn = cameIn
            value.moneyOut = spent
            return true
        }
    }

    /// Records that `account` has no new value on `date`, and asks for one
    /// again a month later (``Model/Account/asksAgain``).
    @discardableResult
    public mutating func askAgain(about account: AccountID, on date: CalendarDate) -> AccountUpdateRecord? {
        guard let before = accounts[account] else { return nil }
        accounts[account]?.asksAgain = date.adding(months: 1)
        let value = valuations(for: account).first { $0.date == date }
        return AccountUpdateRecord(date: date, before: before, valueBefore: value,
                                   after: accounts[account] ?? before, valueAfter: value)
    }

    /// Takes an update back: the account and its value on that day are as
    /// they were before it. What was changed since stays.
    public mutating func undo(_ record: AccountUpdateRecord) {
        guard let now = accounts[record.account] else { return }
        if now == record.after {
            accounts[record.account] = record.before
        } else {
            accounts[record.account]?.noTradesThrough = record.before.noTradesThrough
            accounts[record.account]?.asksAgain = record.before.asksAgain
        }
        guard let after = record.valueAfter, after != record.valueBefore,
              valuations(for: record.account).first(where: { $0.date == record.date }) == after else { return }
        if let before = record.valueBefore { upsert(before) } else { removeValuation(after.key) }
    }

    /// The value to bring `account` up to date with on `date`: the one it
    /// has that day, or else a new one without amounts. A new one is between
    /// two check-ins (``Model/Valuation/betweenCheckIns``), unless the
    /// library has no check-in yet.
    public func valueToUpdate(of account: AccountID, on date: CalendarDate) -> Valuation {
        var value = valuations(for: account).first { $0.date == date }
            ?? Valuation(account: account, date: date, betweenCheckIns: latestCheckInDate != nil)
        value.source = .manual
        return value
    }

    /// Changes `account` and its value on `date` (``valueToUpdate(of:on:)``)
    /// by `edit`, which returns whether the value is to be written.
    private mutating func bringUpToDate(_ account: AccountID, on date: CalendarDate,
                                        edit: (inout Library, inout Valuation) -> Bool) -> AccountUpdateRecord? {
        guard let before = accounts[account], before.isOpen(on: date) else { return nil }
        let valueBefore = valuations(for: account).first { $0.date == date }
        var value = valueToUpdate(of: account, on: date)
        accounts[account]?.asksAgain = nil
        if edit(&self, &value) { upsert(value) }
        return AccountUpdateRecord(date: date, before: before, valueBefore: valueBefore,
                                   after: accounts[account] ?? before,
                                   valueAfter: valuations(for: account).first { $0.date == date })
    }

    /// Writes what moved since the value before into `value`, as its
    /// account's typed values record it; an account's first says nothing.
    private func setWhatMoved(_ value: inout Valuation, paidIn: Decimal, interest: Decimal) {
        guard let account = accounts[value.account] else { return }
        let isFirst = !valuations(for: account.id).contains { $0.date < value.date }
        value.saved = account.typedValuesRecordSaved && !isFirst ? paidIn : nil
        let recordsMoney = account.kind.recordsMoneyInOut && !isFirst
        value.moneyIn = recordsMoney ? 0 : nil
        value.moneyOut = recordsMoney ? 0 : nil
        value.interest = recordsMoney && account.kind.recordsInterest ? interest : nil
        value.oneOff = nil
        value.tax = nil
    }
}

// MARK: - A month's accounts

/// Where an account stands in the time after one check-in through a day
/// (docs/UI.md, "Month by month").
public struct AccountStanding: Hashable, Sendable, Identifiable {
    public enum State: Hashable, Sendable {
        /// It has something from this time.
        case new
        /// It keeps its value until you change it, or holds nothing.
        case keeps
        /// Its value is from before, and you said there's no new one yet.
        case asksLater(CalendarDate)
        /// Its value is from before.
        case old
    }

    public var account: AccountID
    /// The day through which its records are known; `nil` before the first.
    public var last: CalendarDate?
    public var state: State
    /// What it's worth at the end of that time, in its currency; `nil` when
    /// a price is missing.
    public var worth: Decimal?

    public var id: AccountID { account }

    /// Whether it needs nothing.
    public var isUpToDate: Bool { state == .new || state == .keeps }
}

extension Valuator {
    /// Every account open through `date`, where it stands after the check-in
    /// on `from` (``AccountStanding``), in the accounts' order.
    public func accountStandings(after from: CalendarDate?, through date: CalendarDate) -> [AccountStanding] {
        accounts.values
            .filter { $0.isOpen(on: date) }
            .sorted { ($0.group, $0.name.lowercased(), $0.id) < ($1.group, $1.name.lowercased(), $1.id) }
            .map { account in
                let last = upToDateThrough(of: account.id, on: date)
                let value = value(of: account, on: date, in: account.currency)
                var state = AccountStanding.State.old
                if let last, from.map({ last > $0 }) ?? true {
                    state = .new
                } else if let day = account.asksAgain, day > date, day.adding(months: -1) <= date {
                    state = .asksLater(day)
                } else if last != nil, account.kind == .property || account.kind == .belongings
                            || emptySince(of: account.id, on: date) != nil {
                    state = .keeps
                }
                return AccountStanding(account: account.id, last: last, state: state,
                                       worth: last != nil && value.isComplete ? value.knownValue : nil)
            }
    }
}
