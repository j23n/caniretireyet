import Foundation
import Model
import Tracker

/// The typed value a check-in's row starts from (``CheckInTypedRow``)
/// or its page (``AccountBalanceScreen``).
enum CheckInTypedValue {
    /// A new value of `account` on `date` (or the day it closed, if
    /// earlier), its balance prefilled from the latest value on or before
    /// then, or from `estimate`, the value estimated for an account that
    /// loses value. A value already typed on that day (a check-in opened
    /// again) is edited instead, so what moved keeps what was typed.
    static func form(for account: Account, on date: CalendarDate, valuator: Valuator, estimate: Decimal? = nil,
                     today: CalendarDate = .today(), locale: Locale = .current) -> TypedValueForm {
        let day = min(date, TypedValueForm.latestDate(of: account, today: today))
        let previous = valuator.latestValuation(for: account.id, onOrBefore: day)
        if let previous, previous.date == day, previous.source == .manual {
            let firstOther = valuator.valuations(for: account.id).first { $0.key != previous.key }?.date
            return TypedValueForm(editing: previous, of: account, firstOtherValue: firstOther, locale: locale)
        }
        var form = TypedValueForm(new: account, on: day, previous: previous,
                                  firstValue: valuator.valuations(for: account.id).first?.date, locale: locale)
        if let estimate {
            form.balance = AmountInput.balanceText(for: estimate, isLiability: account.kind.isLiability,
                                                   locale: locale)
        }
        return form
    }

    /// A value of `account` on `date` that says nothing moved since its
    /// latest one. `nil` without one to keep.
    static func same(_ account: Account, on date: CalendarDate, valuator: Valuator, today: CalendarDate = .today(),
                     locale: Locale = .current) -> Valuation? {
        var form = form(for: account, on: date, valuator: valuator, today: today, locale: locale)
        guard form.typedBalance(locale: locale) != nil else { return nil }
        (form.added, form.cameIn, form.wentOut, form.interest) = ("0", "0", "0", "0")
        return form.valuation(locale: locale)
    }
}
