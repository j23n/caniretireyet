import Foundation
import Model

/// A part of what you have, as the Accounts screen's blocks show it
/// (UI.md, "The Accounts screen").
public enum HavePart: String, Hashable, Sendable, CaseIterable, Identifiable {
    /// Property, less the mortgages on it: your part of it.
    case home
    case belongings
    case investments
    case pension
    case gold
    case crypto
    /// Current and savings accounts and tax pots, less what's owed on cards.
    case cash
    case other

    public var id: String { rawValue }

    /// The part an account counts in. `nil` for a loan, which isn't taken
    /// off any of them.
    public init?(kind: AccountKind) {
        switch kind {
        case .property, .mortgage: self = .home
        case .belongings: self = .belongings
        case .brokerage: self = .investments
        case .pensionFund, .tfr: self = .pension
        case .metals: self = .gold
        case .crypto: self = .crypto
        case .cash, .savings, .wallet, .taxPot, .creditCard: self = .cash
        case .loan: return nil
        default: self = .other
        }
    }
}

/// Net worth on a day as its parts, and what's owed besides them.
public struct WhatYouHave: Hashable, Sendable {
    public var date: CalendarDate
    /// Each part with an account, in the base currency. One that owes more
    /// than it has is below zero.
    public var parts: [HavePart: Decimal]
    /// What's owed on loans, and on mortgages without a property.
    public var owed: Decimal
    /// Whether a mortgage is taken off the home.
    public var homeHasMortgage: Bool

    /// Net worth: the parts less ``owed``.
    public var total: Decimal { parts.values.reduce(-owed, +) }

    init(_ netWorth: NetWorth, accounts: [AccountID: Account]) {
        let kinds = netWorth.accounts.compactMap { value in
            accounts[value.account].map { ($0.kind, value.knownValue) }
        }
        let hasHome = kinds.contains { $0.0 == .property }
        date = netWorth.date
        homeHasMortgage = hasHome && kinds.contains { $0.0 == .mortgage && $0.1 != 0 }
        parts = [:]
        owed = 0
        for (kind, value) in kinds {
            if kind != .mortgage || hasHome, let part = HavePart(kind: kind) {
                parts[part, default: 0] += value
            } else {
                owed -= value
            }
        }
    }
}

/// Where the growth of what you have came from, in a year (UI.md, "The
/// Accounts screen") or since a check-in (UI.md, "The end of a month").
public struct HaveGrowth: Hashable, Sendable {
    /// The day it's counted from.
    public var from: CalendarDate
    /// What was put aside, without what went to loans.
    public var saved: Decimal
    /// The part of ``saved`` that went into pension funds; below zero for
    /// money taken out of them.
    public var intoPension: Decimal
    /// By how much the loans and mortgages that were there on ``from`` went
    /// down.
    public var loansPaid: Decimal
    public var markets: Decimal
    /// What neither explains: belongings' lost value, and what accounts
    /// added since held already.
    public var other: Decimal

    public init(from: CalendarDate, saved: Decimal, intoPension: Decimal, loansPaid: Decimal, markets: Decimal,
                other: Decimal) {
        self.from = from
        self.saved = saved
        self.intoPension = intoPension
        self.loansPaid = loansPaid
        self.markets = markets
        self.other = other
    }

    public var total: Decimal { saved + loansPaid + markets + other }
}

extension Valuator {
    public func whatYouHave(on date: CalendarDate) -> WhatYouHave {
        WhatYouHave(total(on: date, in: .netWorth), accounts: accounts)
    }

    /// What you had at the end of each month through `end`, and on `end`,
    /// oldest first, of the last `years`; every third month when that's
    /// more than five years.
    public func whatYouHad(years: Int = 10, through end: CalendarDate) -> [WhatYouHave] {
        let first = end.adding(years: -years)
        let dates = dates(.monthEnds, through: end).filter { $0 >= first }
        let isLong = dates.count > 60
        return dates.filter { !isLong || $0.month % 3 == 0 || $0 == dates.first || $0 == end }
            .map(whatYouHave(on:))
    }

    /// The month what you have now is held against: the one before the
    /// month the latest values speak for, which a value from before the
    /// 16th doesn't yet. `nil` without a value by its end.
    public func monthBefore(asOf date: CalendarDate) -> YearMonth? {
        guard let latest = latestCheckIn(onOrBefore: date), let first = firstValuationDate(in: .netWorth) else {
            return nil
        }
        let month = latest.yearMonth.adding(months: latest.day < 16 ? -2 : -1)
        return first <= month.lastDay ? month : nil
    }

    /// Where the growth since 31 December came from; `nil` without a value
    /// by then.
    public func growthThisYear(asOf date: CalendarDate) -> HaveGrowth? {
        changeThisYear(asOf: date).map(growth)
    }

    /// Where the growth since the check-in before `date` came from; `nil`
    /// for the first one.
    public func growthSinceCheckIn(before date: CalendarDate) -> HaveGrowth? {
        previousCheckIn(before: date).map { growth(change(from: $0, to: date)) }
    }

    private func growth(_ report: ChangeReport) -> HaveGrowth {
        let byAccount = saved(after: report.from, through: report.to).byAccount
        let split = savedSplit(of: report, byAccount: byAccount)
        let loans = report.accounts.filter { change in
            [.loan, .mortgage].contains(accounts[change.account]?.kind) && change.change.start < 0
        }
        // From the stretches `split` adds up, so that the two agree. Borrowing more pays nothing off.
        let paid = max(0, loans.reduce(Decimal(0)) { $0 + (byAccount[$1.account] ?? 0) })
        let pension = byAccount.reduce(Decimal(0)) { sum, saved in
            SavingsRate.pensionKinds.contains(accounts[saved.key]?.kind ?? .other) ? sum + saved.value : sum
        }
        return HaveGrowth(from: report.from, saved: split.saved - paid, intoPension: pension, loansPaid: paid,
                          markets: split.market, other: split.other + split.lost)
    }
}
