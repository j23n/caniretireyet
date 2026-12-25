import Foundation
import Glance
import Model
import Tracker

// The check-in's words (UI.md, "Check-in"), kept free of SwiftUI so they can
// be type-checked and tested on Linux.

// MARK: - Words

/// The words the check-in shows, formatted for the locale.
enum CheckInWording {
    /// The line under a saved check-in's title: "31 Oct 2026 · all 8
    /// accounts done · change it later from the check-in's date menu";
    /// "1 account done" with one.
    static func savedLine(on date: CalendarDate, groups: CheckInGroups, locale: Locale = .current) -> String {
        var parts = [AmountFormat.mediumDate(date, locale: locale)]
        let accounts = Wording.count(groups.count, "account")
        if groups.count == 1, groups.doneCount == 1 {
            parts.append("1 account done")
        } else if groups.count > 0, groups.doneCount == groups.count {
            parts.append("all \(accounts) done")
        } else if groups.count > 0 {
            parts.append("\(groups.doneCount) of \(accounts) done")
        }
        parts.append("change it later from the check-in\u{2019}s date menu")
        return parts.joined(separator: " · ")
    }

    /// Over the accounts: "All 5 accounts are estimated", "2 of 5 accounts
    /// are still estimated", "Every number is in".
    static func left(_ estimates: CheckInEstimates?, of count: Int) -> String {
        let left = estimates?.count ?? 0
        let accounts = Wording.count(count, "account")
        if left == 0 { return "Every number is in" }
        if left == count { return count == 1 ? "Your account is estimated" : "All \(accounts) are estimated" }
        return "\(left) of \(accounts) \(left == 1 ? "is" : "are") still estimated"
    }

    /// Over the month's amounts: "December as usual" while numbers are
    /// estimated, then "December".
    static func monthTitle(_ month: String, left: Int) -> String {
        left > 0 ? "\(month) as usual" : month
    }

    /// What an estimate stands on: "You usually spend about 2.140 €",
    /// "Its latest prices and 500 € paid in", "From 38 lines, without the
    /// bank's balance", "Your last value, from 30 Sep".
    static func why(_ estimate: AccountEstimate, account: Account, locale: Locale = .current) -> AmountSentence {
        func amount(_ value: Decimal) -> String {
            AmountFormat.amount(abs(value), currency: account.currency, locale: locale)
        }
        let last = AmountFormat.shortDate(estimate.last, locale: locale)
        switch estimate.basis {
        case .lines(let count):
            return "From \(Wording.count(count, "line")), without the bank's balance"
        case .prices:
            guard estimate.paidIn.rounded(scale: 0) != 0 else { return "What it holds at its latest prices" }
            return estimate.paidIn > 0 ? "Its latest prices and \(amount: amount(estimate.paidIn)) paid in"
                : "Its latest prices, less \(amount: amount(estimate.paidIn)) taken out"
        case .lastValue:
            return "Your last value, from \(last)"
        case .usualMonth:
            let months = estimate.months == 1 ? "" : " over \(estimate.months) months"
            if account.kind.isLiability {
                return "Your last value and the usual payment\(estimate.months == 1 ? "" : "s")"
            }
            if estimate.moves == .paidIn {
                return "Your last value and \(amount: amount(estimate.paidIn)) paid in\(months)"
            }
            guard estimate.spent.rounded(scale: 0) != 0 else { return "Your last value and a usual month" }
            return "You usually spend about \(amount: amount(estimate.spent))\(months)"
        }
    }

    /// Under the savings rate, for an account whose value pays in more
    /// months than the check-in's: "Counts 3 months of Fondo pensione:
    /// 450 €."
    static func longer(_ saving: LongerSaving, account: Account, locale: Locale = .current) -> AmountSentence {
        let amount = AmountFormat.amount(saving.amount, currency: account.currency, locale: locale)
        return "Counts \(saving.months) months of \(account.name): \(amount: amount)."
    }

    /// The confirmation of a past check-in, in place of the answer: "Saved a
    /// past check-in (31 Mar 2024). The answer isn't recorded for past dates."
    static func pastCheckInSaved(on date: CalendarDate, latest: CalendarDate?, locale: Locale = .current) -> String {
        var text = "Saved a past check-in (\(AmountFormat.mediumDate(date, locale: locale))). "
            + "The answer isn't recorded for past dates"
        if let latest {
            text += ": it's worked out at your latest check-in, \(AmountFormat.mediumDate(latest, locale: locale))"
        }
        return text + "."
    }

    /// The short name of an instrument: its ticker, a crypto's unit (BTC),
    /// else its name, else its ID.
    static func instrumentLabel(_ id: InstrumentID, instrument: Instrument?) -> String {
        guard let instrument else { return id.rawValue }
        if let ticker = instrument.ticker, !ticker.isEmpty { return ticker }
        if instrument.kind == .crypto { return instrument.unit.rawValue }
        return instrument.name
    }

    /// The unit quantities are counted in: "sh" for shares, else the unit
    /// itself ("g", "ozt", "BTC").
    static func unit(of instrument: Instrument?) -> String {
        QuantityFormat.unit(of: instrument) ?? ""
    }
}

// MARK: - The answer

/// The words of the check-in's end (UI.md, "After saving"): how the date
/// moved, "2 weeks sooner", and how sure, "Still at 63, in 9 of 10 futures."
enum CheckInAnswer {
    /// "2 weeks sooner", "2 years later", "The same date".
    static func move(_ move: LastMondayMove, locale: Locale = .current) -> String {
        guard !move.isSame else { return "The same date" }
        return "\(move.length(locale: locale).capitalizedFirst) \(move.isSooner ? "sooner" : "later")"
    }

    /// "Still at 63, in 9 of 10 futures." when the age stayed, "At 62, in 9
    /// of 10 futures." when it moved or there's none before.
    static func line(_ answer: RetirementAnswer, previousAge: Int?) -> String {
        let futures = GlanceText.futures(answer.confidence)
        if answer.canRetireNow { return "You could stop today, in \(futures) futures." }
        guard let age = LastMonday(answer)?.age ?? answer.earliestAge else {
            return "No age works out in \(futures) futures yet."
        }
        return "\(previousAge == age ? "Still at" : "At") \(age), in \(futures) futures."
    }

    /// What a check-in's hero says of your last Monday as it would be saved
    /// now: the words in place of a date when there's none, and the line
    /// under them.
    static func outlook(_ answer: RetirementAnswer) -> (title: String?, line: String) {
        let futures = GlanceText.futures(answer.confidence)
        if answer.canRetireNow { return ("Today", "You could stop now, in \(futures) futures") }
        guard let lastMonday = LastMonday(answer) else {
            return ("Not yet", "No date works out in \(futures) futures yet")
        }
        return (nil, "At \(lastMonday.age) · in \(futures) futures")
    }

    /// The answer recorded at the check-in before `date` for the main plan.
    static func previousHeadline(before date: CalendarDate, in library: Library) -> Headline? {
        guard let main = library.settings.mainPlan else { return nil }
        return library.headlines(for: main).last { $0.date < date }
    }
}

// MARK: - Accounts

/// How far an account's number in a check-in is, and what it stands on.
struct CheckInRowWords: Hashable, Sendable {
    enum Standing: Hashable, Sendable {
        /// Its number is still to confirm.
        case estimated
        /// It has this month's number.
        case done
        /// Its numbers don't add up yet, or it has none and no estimate.
        case toFix
        /// It keeps its last value: a home, or an account that holds nothing.
        case kept
    }

    var standing: Standing
    var detail: AmountSentence

    init(_ account: Account, groups: CheckInGroups, estimate: AccountEstimate?, valuator: Valuator,
         locale: Locale = .current) {
        if let estimate {
            standing = .estimated
            detail = CheckInWording.why(estimate, account: account, locale: locale)
        } else if let month = groups.money.first(where: { $0.account == account.id }) {
            standing = month.status.isDone ? .done : .toFix
            detail = MonthText.status(month, currency: account.currency, locale: locale)
        } else if let month = groups.investments.first(where: { $0.account == account.id }) {
            standing = month.status.isDone ? .done : .toFix
            detail = BrokerageText.status(month, currency: account.currency, locale: locale)
        } else {
            let typed = groups.typed.first { $0.account == account.id }
            let last = valuator.latestValuation(for: account.id, onOrBefore: groups.date)
            let isNew = last.map { last in groups.from.map { last.date > $0 } ?? true } ?? false
            standing = isNew ? .done : .kept
            if let loses = Self.loses(typed, account: account, locale: locale) {
                detail = loses
            } else if let last {
                let date = AmountFormat.shortDate(last.date, locale: locale)
                detail = isNew ? "\(last.source == .manual ? "Typed" : "From its file"), \(date)"
                    : "Your last value, from \(date)"
            } else {
                detail = "No value yet"
            }
        }
    }

    /// "Loses 15% a year · was 20.000,00 €", for an account that does and
    /// has no value of its own on the date. `nil` for any other.
    static func loses(_ typed: TypedCheckInAccount?, account: Account,
                      locale: Locale = .current) -> AmountSentence? {
        guard typed?.estimate != nil, let rate = account.depreciation, let was = typed?.last?.balance else {
            return nil
        }
        let percent = AmountFormat.percent(rate, digits: 0, locale: locale)
        let amount = AmountFormat.amount(was, currency: account.currency, precision: .cents, locale: locale)
        return "Loses \(percent) a year · was \(amount: amount)"
    }
}
