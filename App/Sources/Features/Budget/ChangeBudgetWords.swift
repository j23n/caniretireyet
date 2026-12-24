import Foundation
import Model
import Planner

/// The words of ``ChangeBudgetScreen``. Amounts are a month's.
enum ChangeBudgetWords {
    /// Under a budget's name: what the saved plan has for it, "was 260 €",
    /// while the change being tried has another amount; else what's usually
    /// spent, "523 € on average". `nil` when neither is known.
    static func detail(_ amount: Decimal, saved: Decimal, average: Decimal?, currency: CurrencyCode,
                       locale: Locale = .current) -> (text: AmountSentence, isChange: Bool)? {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        if saved > 0, amount != saved { return ("was \(amount: text(saved))", true) }
        return average.flatMap { $0 > 0 ? ("\(amount: text($0)) on average", false) : nil }
    }

    /// "To spend, of 4.030 €".
    static func toSpend(of comesIn: Decimal, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        "To spend, of \(amount: AmountFormat.amount(comesIn, currency: currency, locale: locale))"
    }

    /// Over what's left of what comes in, which shows without its sign.
    static func keptLabel(_ kept: Decimal) -> String { kept < 0 ? "More than comes in" : "You keep" }

    /// "25.000 € in 2030, 480 € a month until then".
    static func ahead(_ expense: ExpenseAhead, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        var sentence: AmountSentence = "\(amount: text(expense.amount)) in \(String(expense.date.year))"
        if expense.perMonth < expense.amount {
            sentence += ", \(amount: text(expense.perMonth)) a month until then"
        }
        return sentence
    }
}
