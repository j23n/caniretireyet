import Foundation
import Model

/// What went into an account between two days and what it grew by on its
/// own, in the account's currency: the figures on its page (docs/UI.md,
/// "Account detail"). For a debt, what went in is what was paid off.
public struct AccountGrowth: Hashable, Sendable {
    /// The day it's counted from: 31 December of the year before, or the
    /// account's first record when that's later.
    public var from: CalendarDate
    /// The last day counted.
    public var to: CalendarDate
    /// Money put in (+) or taken out (−).
    public var putIn: Decimal
    /// The rest of the change: markets and exchange rates, or for savings the interest.
    public var growth: Decimal

    public init(from: CalendarDate, to: CalendarDate, putIn: Decimal, growth: Decimal) {
        self.from = from
        self.to = to
        self.putIn = putIn
        self.growth = growth
    }

    /// Whether it counts a whole year so far, and not from the account's first record.
    public var isFromNewYear: Bool { from == YearMonth(year: to.year - 1, month: 12)?.lastDay }
}

/// What came in and went out of an account in a month, as its values record
/// it, in the account's currency.
public struct AccountMoneyMonth: Hashable, Sendable, Identifiable {
    public var month: YearMonth
    public var cameIn: Decimal
    public var wentOut: Decimal
    /// Moved in (+) from your other accounts, or out (−) to them; `nil` when it isn't known.
    public var moved: Decimal?

    public init(month: YearMonth, cameIn: Decimal, wentOut: Decimal, moved: Decimal?) {
        self.month = month
        self.cameIn = cameIn
        self.wentOut = wentOut
        self.moved = moved
    }

    public var id: YearMonth { month }
}

extension Valuator {
    /// What went into `account` this year and what it grew by, through
    /// `date`: this year is the one of its latest record. `nil` when either
    /// isn't known: a value that doesn't say what was put in, a price or
    /// exchange rate missing, or only one record.
    public func growthThisYear(of account: AccountID, through date: CalendarDate) -> AccountGrowth? {
        guard let details = accounts[account], let first = firstRecordDate(of: account),
              let latest = snapshot(of: account, on: date)?.date else { return nil }
        // What records trades follows today's prices; a balance stops at its last value.
        let to = details.recordsTrades ? date : latest
        guard let yearEnd = YearMonth(year: to.year - 1, month: 12)?.lastDay else { return nil }
        let from = max(first, yearEnd)
        guard from < to, let result = change(of: account, from: from, to: to, in: .account),
              result.isSavedKnown, result.problems.isEmpty,
              result.change.other == 0, result.change.lost == 0 else { return nil }
        return AccountGrowth(from: from, to: to, putIn: result.change.saved, growth: result.change.market)
    }

    /// What was paid for what `account` holds on `date`, with its cash, in
    /// the account's currency; `nil` when the cost of something in it isn't known.
    public func paid(for account: AccountID, on date: CalendarDate) -> Decimal? {
        guard accounts[account]?.recordsTrades == true else { return nil }
        var total = tradeCash(of: account, on: date) ?? 0
        for holding in holdings(of: account, on: date) {
            guard let cost = holding.costBasis else { return nil }
            total += cost
        }
        return total
    }

    /// What `account` would be worth on each of `dates` (oldest first) with
    /// what was put in since the first of them alone, without markets or
    /// interest, in the account's currency. Empty when what was put in
    /// between them isn't known, or nothing was worth anything on the first.
    public func worthWithoutGrowth(of account: AccountID, on dates: [CalendarDate]) -> [SeriesPoint] {
        guard let first = dates.first, let last = dates.last, first < last,
              let start = value(of: account, on: first, in: .account)?.value,
              let whole = change(of: account, from: first, to: last, in: .account), whole.isSavedKnown
        else { return [] }
        let saved = savedByDate(of: account, through: last).filter { $0.date > first }
        return dates.map { date in
            SeriesPoint(date: date, value: saved.filter { $0.date <= date }.reduce(start) { $0 + $1.amount })
        }
    }

    /// The last `limit` months whose values record what came in and went out
    /// of `account` through `date`, oldest first. A month with several
    /// values adds them up.
    public func moneyMonths(of account: AccountID, through date: CalendarDate, limit: Int) -> [AccountMoneyMonth] {
        guard accounts[account]?.kind.recordsMoneyInOut == true else { return [] }
        var months: [AccountMoneyMonth] = []
        var previous: Valuation?
        for valuation in valuations(for: account) where valuation.date <= date {
            defer { previous = valuation }
            guard previous != nil, let cameIn = valuation.moneyIn, let wentOut = valuation.moneyOut else { continue }
            let moved = self.moved(valuation, previous: previous)
            if let index = months.indices.last, months[index].month == valuation.date.yearMonth {
                months[index].cameIn += cameIn
                months[index].wentOut += wentOut
                months[index].moved = months[index].moved.flatMap { sum in moved.map { sum + $0 } }
            } else {
                months.append(AccountMoneyMonth(month: valuation.date.yearMonth, cameIn: cameIn, wentOut: wentOut,
                                                moved: moved))
            }
        }
        return Array(months.suffix(limit))
    }

    /// The day the debt `account` is paid off at the pace of its last year:
    /// from its value a year or more before the latest one, else its first.
    /// `nil` for what isn't a debt, for one that's paid off or grows, with
    /// less than two months to go by, and when it's more than 60 years off.
    public func paidOff(_ account: AccountID, asOf date: CalendarDate) -> CalendarDate? {
        guard accounts[account]?.kind.isLiability == true else { return nil }
        let values = valuations(for: account).filter { $0.date <= date }
        guard let latest = values.last,
              let before = values.last(where: { $0.date <= latest.date.adding(years: -1) }) ?? values.first,
              let owed = amountInAccountCurrency(of: latest, on: latest.date).map({ -$0 }), owed > 0,
              let owedBefore = amountInAccountCurrency(of: before, on: before.date).map({ -$0 }), owedBefore > owed
        else { return nil }
        let days = before.date.days(to: latest.date)
        guard days >= 59 else { return nil }
        let left = (owed * Decimal(days) / (owedBefore - owed)).doubleValue
        guard left < 60 * 365.25 else { return nil }
        return latest.date.adding(days: Int(left.rounded(.up)))
    }
}
