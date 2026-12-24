import Foundation
import Model
import Tracker

/// The words of ``RegularPaymentsScreen``.
struct RegularPaymentWords {
    let settings: LibrarySettings
    let currency: CurrencyCode
    var locale: Locale = .current
    var today: CalendarDate = .today()

    private func text(_ amount: Decimal) -> String {
        let isWhole = amount == amount.rounded(scale: 0)
        return AmountFormat.amount(amount, currency: currency, precision: isWhole ? .whole : .cents, locale: locale)
    }

    private func total(_ amount: Decimal) -> String {
        AmountFormat.amount(amount, currency: currency, locale: locale)
    }

    static func title(_ payments: RegularPayments) -> String {
        payments.monthly.isEmpty ? "Paid once a year" : "Paid every month"
    }

    /// Under the title: "1.418 € before you’ve bought anything."
    func summary(_ payments: RegularPayments) -> AmountSentence {
        payments.monthly.isEmpty ? "\(amount: total(payments.perYear)) a year."
            : "\(amount: total(payments.perMonth)) before you’ve bought anything."
    }

    /// On Budget's row: "1.418 € for 8 things".
    func row(_ payments: RegularPayments) -> AmountSentence {
        let shown = payments.monthly.isEmpty ? payments.yearly : payments.monthly
        let sum = payments.monthly.isEmpty ? payments.perYear : payments.perMonth
        return "\(amount: total(sum)) for \(Wording.count(shown.count, "thing"))"
    }

    /// "312 € a year", over the ones paid once a year.
    func perYear(_ payments: RegularPayments) -> AmountSentence { "\(amount: total(payments.perYear)) a year" }

    /// Under a payment's name: its category, and what's worth knowing.
    func detail(_ payment: RegularPayment) -> AmountSentence {
        let category = AmountSentence(payment.category.map { settings.category($0).name } ?? "Not sorted")
        return ([category] + facts(payment)).joined(separator: " · ")
    }

    /// "4 € more since September", "a little different each time", and the
    /// month of one that's paid once a year.
    private func facts(_ payment: RegularPayment) -> [AmountSentence] {
        var facts: [AmountSentence] = []
        if payment.interval == .year {
            facts.append(AmountSentence("in " + AmountFormat.monthName(payment.last.line.date, locale: locale)))
        }
        if payment.varies { facts.append("on average") }
        if let change = payment.change {
            let more: AmountSentence = "\(amount: text(abs(change.amount))) \(change.amount > 0 ? "more" : "less")"
            facts.append(payment.interval == .year ? more + " than the year before" : more + " since \(since(change))")
        }
        return facts
    }

    private func since(_ change: RegularPayment.Change) -> String {
        change.since.year == today.year ? AmountFormat.monthName(change.since, locale: locale)
            : AmountFormat.monthAndYear(change.since, locale: locale)
    }

    func emoji(_ payment: RegularPayment) -> String {
        payment.category.map { settings.category($0).effectiveEmoji } ?? "❔"
    }

    /// The group whose color it has; `nil` for one not sorted.
    func group(_ payment: RegularPayment) -> SpendingCategory? {
        payment.category.map { settings.category(settings.group(of: $0)) }
    }
}
