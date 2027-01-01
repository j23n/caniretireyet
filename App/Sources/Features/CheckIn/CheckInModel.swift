import Foundation
import Glance
import Model
import Tracker

// The check-in's words (UI.md, "Check-in"), kept free of SwiftUI so they can
// be type-checked and tested on Linux.

// MARK: - Words

/// The words the check-in shows, formatted for the locale.
enum CheckInWording {
    /// Over the accounts while some have no number: "5 accounts to go", "2
    /// of 5 accounts to go".
    static func toGo(_ left: Int, of count: Int) -> String {
        let accounts = Wording.count(count, "account")
        if left == 0 { return "Every number is in" }
        return left == count ? "\(accounts) to go" : "\(left) of \(accounts) to go"
    }

    /// An account's last number: "$13,852 on Nov 30", "$123,837 at Dec 31
    /// prices" for one whose holdings are known, "About $45,000, from setup"
    /// for a starting estimate, and "42 lines, without the bank's balance".
    static func last(_ missing: MissingNumber, account: Account, locale: Locale = .current) -> AmountSentence {
        let amount = AmountFormat.amount(missing.worth, currency: account.currency, locale: locale)
        if missing.lines > 0 { return "\(Wording.count(missing.lines, "line")), without the bank's balance" }
        if account.isStartingEstimate { return "About \(amount: amount), from setup" }
        if missing.asks == .holdings {
            return "\(amount: amount) at \(AmountFormat.shortDate(missing.date, locale: locale)) prices"
        }
        return "\(amount: amount) on \(AmountFormat.shortDate(missing.last, locale: locale))"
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
        /// It has no number yet.
        case missing
        /// It has this month's number.
        case done
        /// Its numbers don't add up yet, or it never had one.
        case toFix
        /// It keeps its last value: a home, or an account that holds nothing.
        case kept
    }

    var standing: Standing
    var detail: AmountSentence

    init(_ account: Account, groups: CheckInGroups, missing: MissingNumber?, valuator: Valuator,
         locale: Locale = .current) {
        if let missing {
            standing = .missing
            detail = CheckInWording.last(missing, account: account, locale: locale)
        } else if let month = groups.month(of: account.id) {
            standing = month.status.isDone ? .done : .toFix
            let isTyped = month.through == groups.date && (month.status == .typed || month.status == .balanceOnly)
            detail = isTyped ? "\(Self.source(month.value))"
                : MonthText.status(month, currency: account.currency, checkIn: groups.date, locale: locale)
        } else if let month = groups.investments.first(where: { $0.account == account.id }) {
            standing = month.status.isDone ? .done : .toFix
            detail = month.status == .checked && month.trades.isEmpty ? "Confirmed"
                : BrokerageText.status(month, currency: account.currency, locale: locale)
        } else {
            let typed = groups.typed.first { $0.account == account.id }
            let last = valuator.latestValuation(for: account.id, onOrBefore: groups.date)
            let isNew = last.map { last in groups.from.map { last.date > $0 } ?? true } ?? false
            standing = isNew ? .done : .kept
            if let loses = Self.loses(typed, account: account, locale: locale) {
                detail = loses
            } else if let last {
                detail = isNew ? "\(Self.source(last))"
                    : "Your last value, from \(AmountFormat.shortDate(last.date, locale: locale))"
            } else {
                detail = "No value yet"
            }
        }
    }

    /// Where a value came from: "Typed", "Confirmed" for holdings you said
    /// are still the same, or "From its file".
    private static func source(_ value: Valuation?) -> String {
        guard let value, value.source == .manual else { return "From its file" }
        return value.positions.isEmpty ? "Typed" : "Confirmed"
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
