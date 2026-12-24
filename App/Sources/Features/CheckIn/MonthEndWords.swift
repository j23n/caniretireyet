import Foundation
import Model
import Planner
import Tracker

/// The words of a month's end (UI.md, "The end of a month").
struct MonthEndWords {
    var locale: Locale = .current

    private func text(_ amount: Decimal, _ currency: CurrencyCode) -> String {
        let isWhole = amount == amount.rounded(scale: 0) || abs(amount) >= 1_000
        return AmountFormat.amount(amount, currency: currency, precision: isWhole ? .whole : .cents, locale: locale)
    }

    // MARK: What's left

    /// "November is over", or "November so far" before its last day.
    static func title(_ month: YearMonth, on date: CalendarDate, locale: Locale = .current) -> String {
        "\(name(month, locale: locale)) \(date >= month.lastDay ? "is over" : "so far")"
    }

    static func name(_ month: YearMonth, locale: Locale = .current) -> String {
        AmountFormat.monthName(month.firstDay, locale: locale)
    }

    /// "3 things left", "All in".
    static func left(_ end: MonthEnd) -> String {
        if end.left > 0 { return "\(Wording.count(end.left, "thing")) left" }
        return end.isWorking ? "Getting the latest prices" : "All in"
    }

    static func title(_ action: MonthEnd.Action) -> String {
        switch action {
        case .bringFiles: "Add File"
        case .sort: "Sort"
        case .same: "Same"
        case .type: "Type It"
        case .count: "Count"
        case .confirmCash: "Looks Right"
        case .look: "Look"
        }
    }

    // MARK: A row

    func transactions(_ count: Int) -> AmountSentence { AmountSentence(Wording.count(count, "transaction")) }

    func toSort(_ unsorted: Int, of count: Int) -> AmountSentence {
        AmountSentence("\(Wording.count(count, "transaction")), \(unsorted) to sort")
    }

    func needsBalance(_ count: Int) -> AmountSentence {
        AmountSentence("\(Wording.count(count, "transaction")), and no balance to check them against")
    }

    func off(_ count: Int, by difference: Decimal, _ currency: CurrencyCode) -> AmountSentence {
        "\(Wording.count(count, "transaction")), off by \(amount: text(abs(difference), currency))"
    }

    func balance(_ balance: Decimal, _ account: Account) -> AmountSentence {
        let amount = text(account.kind.isLiability ? abs(balance) : balance, account.currency)
        return account.kind.isLiability ? "\(amount: amount) to pay" : "\(amount: amount)"
    }

    /// "18.590 € on 31 Oct".
    func last(_ value: Valuation?, _ account: Account) -> AmountSentence {
        guard let value, let balance = value.balance else { return "No value yet" }
        let day = AmountFormat.shortDate(value.date, locale: locale)
        return self.balance(balance, account) + AmountSentence(" on \(day)")
    }

    func estimated(_ balance: Decimal, _ account: Account) -> AmountSentence {
        self.balance(balance, account) + ", estimated"
    }

    /// "2 trades, 120 € in cash".
    func trades(_ month: BrokerageMonth, _ currency: CurrencyCode) -> AmountSentence {
        let count = month.trades.count
        let trades = count == 0 ? "No trades" : Wording.count(count, "trade")
        switch month.status {
        case .depositsToAdd(let deposits):
            return AmountSentence("\(trades), \(Wording.count(deposits, "deposit")) to add")
        case .off(let difference):
            return "\(trades), cash off by \(amount: text(abs(difference), currency))"
        case .notDone, .needsCash, .checked:
            let cash = month.cashFromTrades
            return cash < 0 ? "\(trades), cash \(amount: text(-cash, currency)) below zero"
                : "\(trades), \(amount: text(cash, currency)) in cash"
        }
    }

    /// "Metalli and Bitcoin keep the value they had until a file brings a new one."
    static func keeping(_ names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        return "\(Wording.list(names)) \(names.count == 1 ? "keeps the value it" : "keep the value they") had until a "
            + "file brings a new one."
    }

    // MARK: Sorted

    /// "November is sorted".
    static func sorted(_ month: YearMonth, today: CalendarDate, locale: Locale = .current) -> String {
        "\(GoingWords.month(month, today: today, locale: locale)) is sorted\(month >= today.yearMonth ? " so far" : "")"
    }

    /// "You kept 1.402 €".
    func kept(_ month: BudgetMonth) -> AmountSentence {
        let amount = text(abs(month.kept), month.currency)
        return month.kept < 0 ? "\(amount: amount) more went out than came in" : "You kept \(amount: amount)"
    }

    /// "4.190 € came in and 2.788 € went out, 115 € of it in cash."
    func inAndOut(_ month: BudgetMonth, wallets: Set<AccountID>) -> AmountSentence {
        let cash = month.lines.filter { wallets.contains($0.line.account) }.reduce(Decimal(0)) { $0 + $1.spent }
        let sentence: AmountSentence = "\(amount: text(month.cameIn, month.currency)) came in and "
            + "\(amount: text(month.wentOut, month.currency)) went out"
        return cash > 0 ? sentence + ", \(amount: text(cash, month.currency)) of it in cash." : sentence + "."
    }

    // MARK: Closed

    /// "8 Mondays sooner than in October": the one place at a month's end
    /// that counts in Mondays. `nil` when there's no month to hold it
    /// against, or the app calculates differently since.
    static func move(_ history: StopDayHistory, on date: CalendarDate, today: CalendarDate = .today(),
                     locale: Locale = .current) -> String? {
        guard let index = history.entries.lastIndex(where: { $0.date == date }), index > 0,
              let weeks = history.entries[index].weeks else { return nil }
        let before = "in \(GoingWords.month(history.entries[index - 1].month, today: today, locale: locale))"
        guard weeks != 0 else { return "The same day as \(before)" }
        return "\(Wording.count(abs(weeks), "Monday")) \(weeks < 0 ? "sooner" : "later") than \(before)"
    }

    /// "You have 341.150 €, 3.652 € more than in October."
    func have(_ total: Decimal, change: Decimal?, since before: YearMonth?, _ currency: CurrencyCode,
              today: CalendarDate = .today()) -> AmountSentence {
        func whole(_ amount: Decimal) -> String {
            AmountFormat.amount(amount, currency: currency, precision: .whole, locale: locale)
        }
        let have: AmountSentence = "You have \(amount: whole(total))"
        guard let change, let before else { return have + "." }
        let month = "in \(GoingWords.month(before, today: today, locale: locale))"
        guard abs(change) >= 0.5 else { return have + AmountSentence(", the same as \(month).") }
        return have + ", \(amount: whole(abs(change))) \(change > 0 ? "more" : "less") than \(month)."
    }
}

/// What moved what you have in a month, a block each.
struct MonthEndPart: Hashable, Identifiable {
    enum Kind: String, Hashable {
        case saved, markets, loans, pension, other
    }

    var kind: Kind
    var amount: Decimal

    var id: Kind { kind }

    /// The parts that add up to the change, those of nothing left out.
    static func parts(of growth: HaveGrowth) -> [MonthEndPart] {
        // Money taken out of a pension fund is a part of what was drawn.
        let pension = max(0, growth.intoPension)
        return [MonthEndPart(kind: .saved, amount: growth.saved - pension),
                MonthEndPart(kind: .markets, amount: growth.markets),
                MonthEndPart(kind: .loans, amount: growth.loansPaid),
                MonthEndPart(kind: .pension, amount: pension),
                MonthEndPart(kind: .other, amount: growth.other)].filter { abs($0.amount) >= 0.5 }
    }

    var name: String {
        switch kind {
        case .saved: amount < 0 ? "Drawn from savings" : "You saved"
        case .markets: amount < 0 ? "Markets took" : "Markets added"
        case .loans: "Loans paid off"
        case .pension: "Into your pension"
        case .other: amount < 0 ? "Everything else took" : "Everything else"
        }
    }

    var emoji: String {
        switch kind {
        case .saved: "🌴"
        case .markets: amount < 0 ? "📉" : "📈"
        case .loans: "🏠"
        case .pension: "☂️"
        case .other: "📦"
        }
    }
}

/// The group furthest over its budget and the one with the most left.
struct MonthEndBudgets: Hashable {
    var over: BudgetMonth.GroupUse?
    var under: BudgetMonth.GroupUse?

    init(_ groups: [BudgetMonth.GroupUse]) {
        func amount(_ group: BudgetMonth.GroupUse) -> Decimal {
            switch group.use.standing {
            case .over(let amount): amount
            case .left(let amount): -amount
            case .onBudget: 0
            }
        }
        // By name on a tie, so that the same one shows each time.
        let sorted = groups.filter { $0.use.budget > 0 }
            .sorted { (amount($0), $0.category) < (amount($1), $1.category) }
        over = sorted.last.flatMap { amount($0) > 0 ? $0 : nil }
        under = sorted.first.flatMap { amount($0) < 0 ? $0 : nil }
    }

    /// "565 € of 520 €".
    static func detail(_ use: BudgetUse, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        return "\(amount: text(use.spent)) of \(amount: text(use.budget))"
    }
}

/// The words before it's time to finish a month.
enum MonthEndStartWords {
    /// "October is finished".
    static func title(_ status: CheckInStatus, locale: Locale = .current) -> String {
        guard let last = status.lastCheckIn, !status.isDue else { return "It’s time to finish the month" }
        return "\(MonthEndWords.name(MonthEnd.month(after: nil, through: last), locale: locale)) is finished"
    }

    static func message(_ status: CheckInStatus, locale: Locale = .current) -> String {
        guard status.lastCheckIn != nil, !status.isDue else {
            return "Bring each account up to date, then see what changed."
        }
        return "The next one is on \(AmountFormat.longDate(status.nextCheckIn, locale: locale)). If something changed "
            + "since, you can check in now."
    }
}
