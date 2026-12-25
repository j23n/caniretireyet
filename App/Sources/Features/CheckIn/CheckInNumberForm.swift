import Foundation
import Model
import Tracker

/// An account's estimated number as you confirm it or type over it (UI.md,
/// "Check-in"): the fields of ``CheckInNumberSheet``, and the number they
/// make.
struct CheckInNumberForm: Hashable, Sendable {
    /// One of its amounts.
    enum Field: Hashable, Sendable, CaseIterable {
        case worth, cameIn, spent, tax, interest, paidIn
    }

    let estimate: AccountEstimate
    let isLiability: Bool
    /// What each field holds.
    private(set) var texts: [Field: String] = [:]
    /// The fields typed in, which no longer follow the balance.
    private(set) var typed: Set<Field> = []

    init(_ estimate: AccountEstimate, of account: Account, locale: Locale = .current) {
        self.estimate = estimate
        isLiability = account.kind.isLiability
        for field in fields { texts[field] = text(estimate.amount(field), in: field, locale: locale) }
    }

    /// The fields it has, in the sheet's order. What an account that
    /// records trades is worth follows from them, so only what was paid in
    /// is typed.
    var fields: [Field] {
        if estimate.recordsTrades { return [.paidIn] }
        return switch estimate.moves {
        case .none: [.worth]
        case .moneyInOut: [.worth, .cameIn, .spent, .tax]
        case .moneyInOutAndInterest: [.worth, .cameIn, .spent, .interest]
        case .paidIn: [.worth, .paidIn]
        }
    }

    /// Types `text` into `field`. A current account's spending follows its
    /// balance until it's typed itself: 100 less than estimated was most
    /// likely spent.
    mutating func type(_ text: String, in field: Field, locale: Locale = .current) {
        guard texts[field] != text else { return }
        texts[field] = text
        typed.insert(field)
        guard estimate.moves == .moneyInOut, !typed.contains(.spent), field != .spent,
              let worth = amount(.worth, locale: locale), let cameIn = amount(.cameIn, locale: locale),
              let tax = amount(.tax, locale: locale) else { return }
        let spent = estimate.spent - (worth - estimate.worth) + (cameIn - estimate.cameIn) - (tax - estimate.tax)
        texts[.spent] = self.text(max(0, spent), in: .spent, locale: locale)
    }

    /// Whether nothing was typed over.
    var isAsEstimated: Bool { typed.isEmpty }

    /// The number the fields make; `nil` while one can't be read. A field
    /// left empty is 0, except what the account is worth.
    func number(locale: Locale = .current) -> AccountEstimate? {
        guard !isAsEstimated else { return estimate }
        var number = estimate
        for field in fields {
            guard let amount = amount(field, locale: locale) else { return nil }
            number.set(field, to: amount)
        }
        // Money paid in is worth what was paid.
        if estimate.recordsTrades { number.worth = estimate.worth + number.paidIn - estimate.paidIn }
        return number
    }

    /// What the amounts leave: moved between your own accounts. `nil` for
    /// an account that doesn't record money in and out.
    func moved(locale: Locale = .current) -> Decimal? { number(locale: locale)?.moved }

    private func amount(_ field: Field, locale: Locale) -> Decimal? {
        guard fields.contains(field) else { return estimate.amount(field) }
        let text = texts[field] ?? ""
        if field == .worth { return AmountInput.balance(from: text, isLiability: isLiability, locale: locale) }
        return switch AmountInput.parse(text, locale: locale) {
        case .empty: 0
        case .value(let value): value
        case .unreadable: nil
        }
    }

    private func text(_ amount: Decimal, in field: Field, locale: Locale) -> String {
        if field == .worth {
            return AmountInput.balanceText(for: amount.rounded(scale: 2), isLiability: isLiability, locale: locale)
        }
        return AmountInput.text(for: amount.rounded(scale: 2), locale: locale)
    }
}

extension AccountEstimate {
    fileprivate func amount(_ field: CheckInNumberForm.Field) -> Decimal {
        switch field {
        case .worth: worth
        case .cameIn: cameIn
        case .spent: spent
        case .tax: tax
        case .interest: interest
        case .paidIn: paidIn
        }
    }

    fileprivate mutating func set(_ field: CheckInNumberForm.Field, to amount: Decimal) {
        switch field {
        case .worth: worth = amount
        case .cameIn: cameIn = amount
        case .spent: spent = amount
        case .tax: tax = amount
        case .interest: interest = amount
        case .paidIn: paidIn = amount
        }
    }
}
