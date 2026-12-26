import Foundation
import Glance
import Model
import Tracker

/// The words of bringing an account up to date (UI.md, "Update").
struct UpdateWords {
    var today: CalendarDate
    var locale: Locale = .current

    /// What `update` of `account` asks.
    func question(_ update: AccountUpdate, of account: Account) -> String {
        switch update.question {
        case .transactions: "Any transactions?"
        case .balance: account.kind.isLiability ? "What do you owe now?" : "What’s the balance now?"
        case .worth: "What is it worth now?"
        case .statement: "Bring in its transactions"
        case .count: "How much is in it?"
        }
    }

    /// Under the question: what's meant, and what it was.
    func detail(_ update: AccountUpdate, of account: Account) -> AmountSentence {
        let day = update.last.map(date)
        let known = update.before.map { ($0, amount(update.balanceBefore ?? 0, of: account)) }
        switch update.question {
        case .transactions:
            return AmountSentence("Bought, sold, paid in or taken out" + (day.map { " since \($0)" } ?? "") + ".")
        case .balance:
            guard let (value, amount) = known else { return "It has no balance yet." }
            return "It was \(amount: amount) on \(date(value.date))."
        case .worth:
            guard let (value, amount) = known else { return "It has no value yet." }
            let was: AmountSentence = "It was \(amount: amount) on \(date(value.date))."
            return account.kind.isInvestment || account.kind == .pensionFund || account.kind == .tfr
                ? was + " The app doesn’t know what it holds, so it can’t price it." : was
        case .statement:
            return AmountSentence("They say what came in and what you spent" + (day.map { " since \($0)" } ?? "") + ".")
        case .count:
            return "What’s gone since the last count was spent."
        }
    }

    /// The field for what was added to an account whose typed values say it.
    func paidIn(_ account: Account) -> String {
        switch account.kind {
        case .pensionFund, .tfr, .brokerage, .crypto, .metals: "You paid in"
        default: "You put in"
        }
    }

    /// The rest of the change of an account that `paidIn` doesn't explain.
    func rest(_ account: Account) -> String {
        account.kind == .property || account.kind == .other ? "Its value" : "Markets"
    }

    /// The rest of a balance's change: what moved, by its direction.
    func moved(_ amount: Decimal, of account: Account) -> String {
        if account.kind.isLiability { return amount < 0 ? "You owe more" : "You paid off" }
        return amount < 0 ? "You took out" : "You moved in"
    }

    /// What a finished update says: "No transactions, priced today", "Typed
    /// today, +1.200 €". `pricedOn` is the day of the oldest price the
    /// account's value has.
    func done(_ result: AccountUpdateStore.Result, of account: Account, pricedOn: CalendarDate?) -> AmountSentence {
        let priced = pricedOn.map { $0 >= today ? ", priced today" : ", prices from \(date($0))" } ?? ""
        switch result {
        case .noTransactions:
            return AmountSentence("No transactions" + (account.recordsTrades ? priced : ", same balance"))
        case .trades(let count):
            return AmountSentence("\(Wording.count(count, "transaction")) added" + priced)
        case .sameBalance:
            return "Same balance, checked today"
        case .typed(let change?):
            let text = AmountFormat.signedAmount(change, currency: account.currency, locale: locale)
            return "Typed today, \(amount: text)"
        case .typed(nil):
            return "Typed today"
        case .totals(let spent):
            return "Typed today, spent \(amount: amount(spent, of: account))"
        case .counted:
            return "Counted today"
        case .asksAgain(let last):
            guard let last else { return "No value yet, asks next month" }
            return AmountSentence("Still from \(month(last)), asks next month")
        }
    }

    /// Where an account stands in a month (UI.md, "Month by month"): "Up to
    /// date, 24 Dec", "From September".
    func standing(_ standing: AccountStanding) -> String {
        switch standing.state {
        case .new: standing.last.map { "Up to date, \(date($0))" } ?? "Up to date"
        case .keeps: standing.worth == 0 ? "Empty" : "Keeps its value until you change it"
        case .asksLater(let day):
            (standing.last.map { "Still from \(month($0))" } ?? "No value yet") + ", asks again \(date(day))"
        case .old: standing.last.map { "From \(month($0))" } ?? "No value yet"
        }
    }

    /// "30 Nov", with the year when it isn't this one.
    func date(_ date: CalendarDate) -> String {
        AmountFormat.shortDate(date, relativeTo: today, locale: locale)
    }

    /// "September", with the year when it isn't this one.
    func month(_ date: CalendarDate) -> String {
        GlanceText.month(date, relativeTo: today, locale: locale)
    }

    /// An amount of `account`, with cents when it has some; a debt's is what
    /// is owed.
    func amount(_ amount: Decimal, of account: Account) -> String {
        let shown = account.kind.isLiability ? abs(amount) : amount
        return AmountFormat.amount(shown, currency: account.currency,
                                   precision: shown == AmountFormat.rounded(shown, digits: 0) ? .whole : .cents,
                                   locale: locale)
    }
}

extension AccountUpdate {
    /// What it was worth at its value before.
    var balanceBefore: Decimal? { before?.balance ?? worthBefore }
}

extension Valuator {
    /// The day of the oldest price in what `account` is worth on `date`;
    /// `nil` when nothing in it has one.
    func oldestPrice(of account: AccountID, on date: CalendarDate) -> CalendarDate? {
        value(of: account, on: date, in: .account)?.components.compactMap(\.price?.date).min()
    }
}
