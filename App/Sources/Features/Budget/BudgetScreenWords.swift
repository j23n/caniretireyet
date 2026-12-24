import Foundation
import Model
import Planner
import Tracker

/// The words of ``BudgetScreen``.
enum BudgetScreenWords {
    /// "You can stop on 21 Mar 2044", or `nil` before the plan has an answer.
    static func stop(_ shown: StopDayShown, locale: Locale = .current) -> String? {
        switch shown.day {
        case .monday(let date): "You can stop on \(AmountFormat.mediumDate(date, locale: locale))"
        case .now: "You can stop today"
        case .never: "No date yet"
        case nil: shown.age.map { "You can stop at \($0)" }
        }
    }

    /// Over what was kept, which shows without its sign.
    static func keptLabel(_ kept: Decimal) -> String { kept < 0 ? "More out than in" : "Kept" }

    /// "2026 so far" until December has its amounts, then "2026".
    static func title(of year: BudgetYear) -> String {
        (year.months.last?.month.month ?? 12) < 12 ? "\(year.year) so far" : "\(year.year)"
    }

    /// "N" for November, over a column of a year.
    static func letter(_ month: YearMonth, locale: Locale = .current) -> String {
        month.firstDay.dateValue.formatted(.dateTime.month(.narrow).locale(locale))
    }

    /// "26% of what came in", or by how much more went out.
    static func share(_ year: BudgetYear, locale: Locale = .current) -> String? {
        guard let share = year.keptShare else { return nil }
        let whole = AmountFormat.percent(abs(share), digits: 0, locale: locale)
        // "0% more went out" would say that nothing did.
        let isUnderOne = share != 0 && AmountFormat.displayed(fraction: share.doubleValue, digits: 0) == 0
        let percent = isUnderOne ? "Less than \(AmountFormat.percent(0.01, digits: 0, locale: locale))" : whole
        return share < 0 ? "\(percent) more went out than came in" : "\(percent) of what came in"
    }

    /// What VoiceOver adds to a block's amount: "of 520 €, 45 € over".
    static func spoken(_ use: BudgetUse, currency: CurrencyCode, locale: Locale = .current) -> String {
        "of \(AmountFormat.amount(use.budget, currency: currency, locale: locale)), "
            + BudgetWords.standing(use, currency: currency, locale: locale).text
    }

    /// The heading over the budgets. A month without a budget of its own is
    /// held against the plan's now.
    static func heading(keepsBudget: Bool, isLatest: Bool) -> String {
        keepsBudget || isLatest ? "Against your budget" : "Against today’s budget"
    }

    /// Under the budgets: the groups in *Everything else*.
    static func others(_ names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        let which = names.count == 1 ? "which has no budget of its own" : "which have no budgets of their own"
        return "Everything else has \(Wording.list(names)) in it, \(which)."
    }

    /// What a month's amounts leave out. `name` gives an account's name.
    static func notes(_ month: BudgetMonth, locale: Locale = .current, name: (AccountID) -> String)
        -> [AmountSentence] {
        func names(_ accounts: [AccountID]) -> String { Wording.list(accounts.map(name)) }
        var notes: [AmountSentence] = []
        if !month.cardsWaiting.isEmpty {
            notes.append(AmountSentence("What you bought with \(names(month.cardsWaiting)) comes with the next "
                + "statement, so it’s missing here."))
        }
        if !month.unrecorded.isEmpty {
            let balances = month.unrecorded.count == 1 ? "The balance of" : "The balances of"
            notes.append(AmountSentence("\(balances) \(names(month.unrecorded)) changed, and nothing says why."))
        }
        if !month.unconverted.isEmpty {
            notes.append(AmountSentence("Some amounts of \(names(month.unconverted)) couldn’t be converted to "
                + "\(month.currency.rawValue), so they’re left out."))
        }
        if month.oneOffs != 0 {
            let amount = AmountFormat.amount(abs(month.oneOffs), currency: month.currency, locale: locale)
            notes.append(month.oneOffs > 0
                ? "\(amount: amount) came in as a one-off. It isn’t counted as income or as kept."
                : "\(amount: amount) went out as a one-off. It isn’t counted as spent.")
        }
        return notes
    }

    /// For a year with months that leave something out.
    static func note(_ year: BudgetYear, locale: Locale = .current) -> AmountSentence? {
        let months = year.months.filter {
            !$0.cardsWaiting.isEmpty || !$0.unrecorded.isEmpty || !$0.unconverted.isEmpty
        }
        guard !months.isEmpty else { return nil }
        let names = months.map { AmountFormat.monthName($0.month.firstDay, locale: locale) }
        return AmountSentence("Something is missing in \(Wording.list(names)). Open "
            + (names.count == 1 ? "the month" : "a month") + " to see what.")
    }
}
