import Foundation
import Model
import Tracker

/// What's typed to bring an account up to date (UI.md, "Update"): its
/// balance or what it's worth, and what moved, or a month's totals.
struct UpdateForm: Hashable, Sendable {
    let update: AccountUpdate
    let account: Account
    var locale: Locale
    /// The balance, as it was until it's typed over. Empty for one that the
    /// app can't price: what it was worth isn't what it's worth now.
    var balance: String
    var interest = ""
    /// What was paid in; `nil` until it's typed, while it's the usual
    /// (``AccountUpdate/usuallyPaidIn``).
    var paidIn: String?
    /// A month's totals: what came in, and what moved to other accounts.
    var cameIn = ""
    var movedOut = ""

    init(_ update: AccountUpdate, of account: Account, locale: Locale = .current) {
        self.update = update
        self.account = account
        self.locale = locale
        let known = update.question == .balance ? update.current?.balance ?? update.before?.balance : nil
        balance = known.map { Self.text(for: $0, of: account, locale: locale) } ?? ""
    }

    /// `balance` as the field starts with it: grouped, as amounts are shown,
    /// when that reads back as the same number.
    private static func text(for balance: Decimal, of account: Account, locale: Locale) -> String {
        let isLiability = account.kind.isLiability
        let shown = isLiability ? -balance : balance
        let grouped = shown.formatted(.number.precision(.fractionLength(0...6)).locale(locale))
        let reads = shown >= 0 && AmountInput.balance(from: grouped, isLiability: isLiability, locale: locale) == balance
        return reads ? grouped : AmountInput.balanceText(for: balance, isLiability: isLiability, locale: locale)
    }

    private func value(_ text: String) -> Decimal? { AmountInput.parse(text, locale: locale).value }

    /// An amount that may be left empty, which is 0; `nil` when it can't be read.
    private func optional(_ text: String) -> Decimal? {
        switch AmountInput.parse(text, locale: locale) {
        case .empty: 0
        case .value(let value): value
        case .unreadable: nil
        }
    }

    /// The balance typed, below zero for a debt; `nil` while it can't be read.
    var typedBalance: Decimal? {
        AmountInput.balance(from: balance, isLiability: account.kind.isLiability, locale: locale)
    }

    /// What it changed by since the value before; `nil` without one.
    var change: Decimal? {
        guard let typedBalance, let before = update.balanceBefore, update.before != nil else { return nil }
        return typedBalance - before
    }

    // MARK: A balance

    /// Whether it asks for the interest: savings that changed.
    var asksInterest: Bool { account.kind.recordsInterest && change.map { $0 != 0 } ?? false }

    /// Whether it asks what was paid in.
    var asksPaidIn: Bool { account.typedValuesRecordSaved && change != nil }

    /// What was paid in as the field shows it: typed, or the usual, though
    /// never more than a gain, since the rest is markets.
    var paidInText: String {
        if let paidIn { return paidIn }
        guard let change, change != 0, update.usuallyPaidIn > 0 else { return "" }
        let usual = change > 0 ? min(update.usuallyPaidIn, change) : update.usuallyPaidIn
        return AmountInput.text(for: usual, locale: locale)
    }

    var paidInAmount: Decimal? { asksPaidIn ? optional(paidInText) : 0 }
    var interestAmount: Decimal? { asksInterest ? optional(interest) : 0 }

    /// The part of the change that what was typed doesn't explain.
    var rest: Decimal? {
        guard let change, let paidInAmount, let interestAmount else { return nil }
        return change - paidInAmount - interestAmount
    }

    /// Whether the balance can be saved.
    var isReady: Bool { typedBalance != nil && paidInAmount != nil && interestAmount != nil }

    // MARK: A month's totals

    /// What was spent: what the balance, what came in and what moved leave.
    var spent: Decimal? {
        guard let change, let cameIn = optional(cameIn), let moved = optional(movedOut) else { return nil }
        return cameIn - moved - change
    }

    /// Whether the totals can be saved: they leave nothing below zero spent.
    var totalsAreReady: Bool {
        guard value(balance) != nil, let spent, let cameIn = optional(cameIn) else { return false }
        return spent >= 0 && cameIn >= 0
    }

    var cameInAmount: Decimal { optional(cameIn) ?? 0 }
}
